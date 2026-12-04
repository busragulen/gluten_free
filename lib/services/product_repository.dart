import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'gluten_analyzer.dart';

enum ProductSource { verified, openFoodFacts }

class ProductInfo {
  final String barcode;
  final String name;
  final String? brand;
  final String ingredientsText;
  final String tracesText;
  final bool glutenFreeClaim;
  final ProductSource source;
  final DateTime? verifiedAt;
  final List<String> allergenTags;
  final List<String> traceTags;
  final List<String> labelTags;

  const ProductInfo({
    required this.barcode,
    required this.name,
    required this.ingredientsText,
    required this.source,
    this.brand,
    this.tracesText = '',
    this.glutenFreeClaim = false,
    this.verifiedAt,
    this.allergenTags = const [],
    this.traceTags = const [],
    this.labelTags = const [],
  });

  Map<String, dynamic> toJson() => {
        'barcode': barcode,
        'name': name,
        'brand': brand,
        'ingredientsText': ingredientsText,
        'tracesText': tracesText,
        'glutenFreeClaim': glutenFreeClaim,
        'source': source.name,
        'verifiedAt': verifiedAt?.toIso8601String(),
        'allergenTags': allergenTags,
        'traceTags': traceTags,
        'labelTags': labelTags,
      };

  factory ProductInfo.fromJson(Map<String, dynamic> json) => ProductInfo(
        barcode: json['barcode'] as String,
        name: (json['name'] as String?) ?? 'İsimsiz Ürün',
        brand: json['brand'] as String?,
        ingredientsText: (json['ingredientsText'] as String?) ?? '',
        tracesText: (json['tracesText'] as String?) ?? '',
        glutenFreeClaim: json['glutenFreeClaim'] == true,
        source: ProductSource.values.byName(json['source'] as String),
        verifiedAt: json['verifiedAt'] == null
            ? null
            : DateTime.tryParse(json['verifiedAt'] as String),
        allergenTags: _strings(json['allergenTags']),
        traceTags: _strings(json['traceTags']),
        labelTags: _strings(json['labelTags']),
      );

  static List<String> _strings(dynamic value) =>
      value is List ? value.map((e) => e.toString()).toList() : const [];

  AnalysisResult analyze({
    SensitivityProfile profile = SensitivityProfile.strictCeliac,
  }) =>
      GlutenAnalyzer.analyze(
        ingredientsText: ingredientsText,
        tracesText: tracesText,
        source: source == ProductSource.verified
            ? AnalysisSource.verified
            : AnalysisSource.openFoodFacts,
        allergenTags: allergenTags,
        traceTags: traceTags,
        labelTags: labelTags,
        glutenFreeClaim: glutenFreeClaim,
        profile: profile,
      );
}

sealed class LookupResult {
  const LookupResult();
}

class LookupFound extends LookupResult {
  final ProductInfo product;

  // ağa ulaşılamadığı için eski önbellek kaydı gösteriliyorsa kayıt tarihi
  final DateTime? offlineCachedAt;

  const LookupFound(this.product, {this.offlineCachedAt});

  bool get isOffline => offlineCachedAt != null;
}

class LookupNotFound extends LookupResult {
  const LookupNotFound();
}

class LookupFailed extends LookupResult {
  final bool timedOut;
  const LookupFailed({this.timedOut = false});
}

class CachedProduct {
  final ProductInfo product;
  final DateTime savedAt;
  const CachedProduct(this.product, this.savedAt);
}

// son taranan ürünler cihazda saklanır: tekrar taramada hızlı sonuç,
// internet yokken son bilinen kayıt
class ProductCache {
  static const _storageKey = 'product_cache_v1';
  static const int maxEntries = 200;

  final Future<SharedPreferences> Function() _prefs;
  Map<String, CachedProduct>? _memory;

  ProductCache({Future<SharedPreferences> Function()? prefs})
      : _prefs = prefs ?? SharedPreferences.getInstance;

  Future<Map<String, CachedProduct>> _load() async {
    final loaded = _memory;
    if (loaded != null) return loaded;
    final map = <String, CachedProduct>{};
    try {
      final raw = (await _prefs()).getString(_storageKey);
      if (raw != null) {
        final data = json.decode(raw) as Map<String, dynamic>;
        for (final entry in data.entries) {
          try {
            final e = entry.value as Map<String, dynamic>;
            map[entry.key] = CachedProduct(
              ProductInfo.fromJson(e['product'] as Map<String, dynamic>),
              DateTime.parse(e['savedAt'] as String),
            );
          } catch (_) {
            // bozuk kayıt atlanır
          }
        }
      }
    } catch (e) {
      debugPrint('Ürün önbelleği okunamadı: $e');
    }
    return _memory = map;
  }

  Future<CachedProduct?> get(String barcode) async => (await _load())[barcode];

  Future<void> put(ProductInfo product, DateTime savedAt) async {
    final map = await _load();
    map[product.barcode] = CachedProduct(product, savedAt);
    if (map.length > maxEntries) {
      final oldest = map.entries.toList()
        ..sort((a, b) => a.value.savedAt.compareTo(b.value.savedAt));
      for (final e in oldest.take(map.length - maxEntries)) {
        map.remove(e.key);
      }
    }
    try {
      await (await _prefs()).setString(
        _storageKey,
        json.encode({
          for (final e in map.entries)
            e.key: {
              'savedAt': e.value.savedAt.toIso8601String(),
              'product': e.value.product.toJson(),
            },
        }),
      );
    } catch (e) {
      debugPrint('Ürün önbelleği yazılamadı: $e');
    }
  }

  Future<void> clear() async {
    _memory = {};
    await (await _prefs()).remove(_storageKey);
  }
}

// doğrulanmış ürün satırını döner; bulunamazsa null, ağ hatasında hata fırlatır
typedef VerifiedLookup = Future<Map<String, dynamic>?> Function(String barcode);

Future<Map<String, dynamic>?> _supabaseVerifiedLookup(String barcode) =>
    Supabase.instance.client
        .from('products')
        .select()
        .eq('barcode', barcode)
        .maybeSingle();

sealed class _VerifiedOutcome {
  const _VerifiedOutcome();
}

class _VerifiedFound extends _VerifiedOutcome {
  final ProductInfo product;
  const _VerifiedFound(this.product);
}

class _VerifiedMissing extends _VerifiedOutcome {
  const _VerifiedMissing();
}

class _VerifiedFailed extends _VerifiedOutcome {
  const _VerifiedFailed();
}

class ProductRepository {
  // bu süreden yeni önbellek kaydı ağa gitmeden kullanılır
  static const Duration freshFor = Duration(hours: 6);

  final http.Client _http;
  final VerifiedLookup? _verifiedLookup;
  final ProductCache _cache;
  final DateTime Function() _now;
  final Duration timeout;

  ProductRepository({
    http.Client? httpClient,
    VerifiedLookup? verifiedLookup,
    bool? useSupabase,
    ProductCache? cache,
    DateTime Function()? now,
    this.timeout = AppConfig.networkTimeout,
  })  : _http = httpClient ?? http.Client(),
        _verifiedLookup = verifiedLookup ??
            ((useSupabase ?? AppConfig.hasSupabase)
                ? _supabaseVerifiedLookup
                : null),
        _cache = cache ?? ProductCache(),
        _now = now ?? DateTime.now;

  Future<LookupResult> lookup(String barcode) async {
    final cached = await _cache.get(barcode);
    if (cached != null && _now().difference(cached.savedAt) < freshFor) {
      return LookupFound(cached.product);
    }

    final verified = await _lookupVerified(barcode);
    if (verified is _VerifiedFound) {
      await _cache.put(verified.product, _now());
      return LookupFound(verified.product);
    }
    // doğrulanmış db'ye ulaşılamadıysa eski doğrulanmış kayıt OFF'tan iyidir
    if (verified is _VerifiedFailed &&
        cached?.product.source == ProductSource.verified) {
      return LookupFound(cached!.product, offlineCachedAt: cached.savedAt);
    }

    final off = await _lookupOpenFoodFacts(barcode);
    switch (off) {
      case LookupFound(:final product):
        await _cache.put(product, _now());
        return off;
      case LookupFailed() when cached != null:
        return LookupFound(cached.product, offlineCachedAt: cached.savedAt);
      default:
        return off;
    }
  }

  Future<_VerifiedOutcome> _lookupVerified(String barcode) async {
    final lookup = _verifiedLookup;
    if (lookup == null) return const _VerifiedMissing();
    try {
      final row = await lookup(barcode).timeout(timeout);
      if (row == null) return const _VerifiedMissing();
      return _VerifiedFound(ProductInfo(
        barcode: barcode,
        name: (row['name'] as String?) ?? 'İsimsiz Ürün',
        brand: row['brand'] as String?,
        ingredientsText: (row['ingredients_text'] as String?) ?? '',
        tracesText: (row['traces_text'] as String?) ?? '',
        glutenFreeClaim: row['gluten_free_claim'] == true,
        verifiedAt: DateTime.tryParse('${row['verified_at']}'),
        source: ProductSource.verified,
      ));
    } catch (e) {
      // doğrulanmış db'ye ulaşılamazsa off ile devam
      debugPrint('Doğrulanmış ürün sorgusu başarısız: $e');
      return const _VerifiedFailed();
    }
  }

  Future<LookupResult> _lookupOpenFoodFacts(String barcode) async {
    late final http.Response response;
    try {
      final url = Uri.parse(
        'https://world.openfoodfacts.org/api/v2/product/'
        '${Uri.encodeComponent(barcode)}'
        '?fields=product_name,product_name_tr,brands,ingredients_text_tr,'
        'ingredients_text,ingredients_text_en,allergens_tags,traces_tags,'
        'labels_tags',
      );
      response = await _http
          .get(url, headers: {'User-Agent': AppConfig.userAgent})
          .timeout(timeout);
    } on TimeoutException {
      return const LookupFailed(timedOut: true);
    } catch (e) {
      debugPrint('Open Food Facts isteği başarısız: $e');
      return const LookupFailed();
    }

    if (response.statusCode == 404) return const LookupNotFound();
    if (response.statusCode != 200) {
      debugPrint('Open Food Facts HTTP ${response.statusCode}');
      return const LookupFailed();
    }

    try {
      final data = json.decode(response.body);
      if (data is! Map<String, dynamic> ||
          data['status'] != 1 ||
          data['product'] is! Map<String, dynamic>) {
        return const LookupNotFound();
      }
      final p = data['product'] as Map<String, dynamic>;
      final name = _firstNonEmpty(p, ['product_name_tr', 'product_name']);
      final brand = _firstNonEmpty(p, ['brands']);
      return LookupFound(ProductInfo(
        barcode: barcode,
        name: name.isEmpty ? 'İsimsiz Ürün' : name,
        brand: brand.isEmpty ? null : brand,
        ingredientsText: _firstNonEmpty(
            p, ['ingredients_text_tr', 'ingredients_text', 'ingredients_text_en']),
        allergenTags: ProductInfo._strings(p['allergens_tags']),
        traceTags: ProductInfo._strings(p['traces_tags']),
        labelTags: ProductInfo._strings(p['labels_tags']),
        source: ProductSource.openFoodFacts,
      ));
    } catch (e) {
      debugPrint('Open Food Facts yanıtı okunamadı: $e');
      return const LookupNotFound();
    }
  }

  static String _firstNonEmpty(Map<String, dynamic> product, List<String> keys) {
    for (final k in keys) {
      final v = product[k];
      if (v is String && v.trim().isNotEmpty) return v;
    }
    return '';
  }
}
