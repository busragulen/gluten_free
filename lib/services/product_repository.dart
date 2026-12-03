import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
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

  AnalysisResult analyze() => GlutenAnalyzer.analyze(
        ingredientsText: ingredientsText,
        tracesText: tracesText,
        source: source == ProductSource.verified
            ? AnalysisSource.verified
            : AnalysisSource.openFoodFacts,
        allergenTags: allergenTags,
        traceTags: traceTags,
        labelTags: labelTags,
        glutenFreeClaim: glutenFreeClaim,
      );
}

sealed class LookupResult {
  const LookupResult();
}

class LookupFound extends LookupResult {
  final ProductInfo product;
  const LookupFound(this.product);
}

class LookupNotFound extends LookupResult {
  const LookupNotFound();
}

class LookupFailed extends LookupResult {
  final bool timedOut;
  const LookupFailed({this.timedOut = false});
}

class ProductRepository {
  static Future<LookupResult> lookup(String barcode) async {
    final verified = await _lookupVerified(barcode);
    if (verified != null) return LookupFound(verified);
    return _lookupOpenFoodFacts(barcode);
  }

  static Future<ProductInfo?> _lookupVerified(String barcode) async {
    if (!AppConfig.hasSupabase) return null;
    try {
      final row = await Supabase.instance.client
          .from('products')
          .select()
          .eq('barcode', barcode)
          .maybeSingle()
          .timeout(AppConfig.networkTimeout);
      if (row == null) return null;
      return ProductInfo(
        barcode: barcode,
        name: (row['name'] as String?) ?? 'İsimsiz Ürün',
        brand: row['brand'] as String?,
        ingredientsText: (row['ingredients_text'] as String?) ?? '',
        tracesText: (row['traces_text'] as String?) ?? '',
        glutenFreeClaim: row['gluten_free_claim'] == true,
        verifiedAt: DateTime.tryParse('${row['verified_at']}'),
        source: ProductSource.verified,
      );
    } catch (e) {
      // doğrulanmış db'ye ulaşılamazsa off ile devam
      debugPrint('Doğrulanmış ürün sorgusu başarısız: $e');
      return null;
    }
  }

  static Future<LookupResult> _lookupOpenFoodFacts(String barcode) async {
    late final http.Response response;
    try {
      final url = Uri.parse(
        'https://world.openfoodfacts.org/api/v2/product/'
        '${Uri.encodeComponent(barcode)}'
        '?fields=product_name,product_name_tr,brands,ingredients_text_tr,'
        'ingredients_text,ingredients_text_en,allergens_tags,traces_tags,'
        'labels_tags',
      );
      response = await http
          .get(url, headers: {'User-Agent': AppConfig.userAgent})
          .timeout(AppConfig.networkTimeout);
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
        allergenTags: _stringList(p['allergens_tags']),
        traceTags: _stringList(p['traces_tags']),
        labelTags: _stringList(p['labels_tags']),
        source: ProductSource.openFoodFacts,
      ));
    } catch (e) {
      debugPrint('Open Food Facts yanıtı okunamadı: $e');
      return const LookupNotFound();
    }
  }

  static List<String> _stringList(dynamic value) =>
      value is List ? value.map((e) => e.toString()).toList() : const [];

  static String _firstNonEmpty(Map<String, dynamic> product, List<String> keys) {
    for (final k in keys) {
      final v = product[k];
      if (v is String && v.trim().isNotEmpty) return v;
    }
    return '';
  }
}
