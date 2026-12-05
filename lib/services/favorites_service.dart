import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gluten_analyzer.dart';
import 'product_repository.dart';

class FavoriteProduct {
  final ProductInfo product;
  final DateTime addedAt;
  final DateTime checkedAt;
  // son içerik değişikliği; favoriler ekranında gösterilir
  final DateTime? changedAt;
  final String? changeNote;

  const FavoriteProduct({
    required this.product,
    required this.addedAt,
    required this.checkedAt,
    this.changedAt,
    this.changeNote,
  });

  String get barcode => product.barcode;

  Map<String, dynamic> toJson() => {
        'product': product.toJson(),
        'addedAt': addedAt.toIso8601String(),
        'checkedAt': checkedAt.toIso8601String(),
        if (changedAt != null) 'changedAt': changedAt!.toIso8601String(),
        if (changeNote != null) 'changeNote': changeNote,
      };

  factory FavoriteProduct.fromJson(Map<String, dynamic> json) {
    final added = DateTime.parse(json['addedAt'] as String);
    return FavoriteProduct(
      product:
          ProductInfo.fromJson(json['product'] as Map<String, dynamic>),
      addedAt: added,
      checkedAt: DateTime.tryParse(json['checkedAt'] as String? ?? '') ?? added,
      changedAt: DateTime.tryParse(json['changedAt'] as String? ?? ''),
      changeNote: json['changeNote'] as String?,
    );
  }
}

// favori ürünün eski ve yeni kaydı arasındaki fark
class FavoriteChange {
  final ProductInfo before;
  final ProductInfo after;
  final AnalysisResult oldResult;
  final AnalysisResult newResult;
  final List<String> added;
  final List<String> removed;

  const FavoriteChange._({
    required this.before,
    required this.after,
    required this.oldResult,
    required this.newResult,
    required this.added,
    required this.removed,
  });

  // durum sırası: safe < likelySafe < warning < danger
  bool get worsened => newResult.status.index > oldResult.status.index;
  bool get improved => newResult.status.index < oldResult.status.index;

  String get summary {
    final parts = <String>[
      if (oldResult.status != newResult.status)
        '${oldResult.title} → ${newResult.title}',
      if (added.isNotEmpty) 'Yeni: ${added.join(', ')}',
      if (removed.isNotEmpty) 'Artık yok: ${removed.join(', ')}',
    ];
    return parts.isEmpty ? 'İçindekiler listesi güncellendi.' : parts.join('\n');
  }

  static String _key(ProductInfo p) {
    String clean(String s) =>
        GlutenAnalyzer.normalize(s).replaceAll(RegExp(r'\s+'), ' ');
    List<String> sorted(List<String> l) => [...l]..sort();
    return [
      clean(p.ingredientsText),
      clean(p.tracesText),
      sorted(p.allergenTags).join(','),
      sorted(p.traceTags).join(','),
      sorted(p.labelTags).join(','),
      p.glutenFreeClaim,
    ].join('|');
  }

  // içerik aynıysa null
  static FavoriteChange? compare(
    ProductInfo before,
    ProductInfo after, {
    SensitivityProfile profile = SensitivityProfile.strictCeliac,
  }) {
    if (_key(before) == _key(after)) return null;
    final oldResult = before.analyze(profile: profile);
    final newResult = after.analyze(profile: profile);
    return FavoriteChange._(
      before: before,
      after: after,
      oldResult: oldResult,
      newResult: newResult,
      added: [
        for (final i in newResult.detectedItems)
          if (!oldResult.detectedItems.contains(i)) i,
      ],
      removed: [
        for (final i in oldResult.detectedItems)
          if (!newResult.detectedItems.contains(i)) i,
      ],
    );
  }
}

// ürünün tamamı saklanır; favoriler internetsiz de açılır ve güncel profille
// yeniden değerlendirilir
class FavoritesService {
  static const _storageKey = 'favorites_v1';
  static const int maxItems = 100;

  final Future<SharedPreferences> Function() _prefs;
  final DateTime Function() _now;

  final ValueNotifier<List<FavoriteProduct>> items = ValueNotifier(const []);

  FavoritesService({
    Future<SharedPreferences> Function()? prefs,
    DateTime Function()? now,
  })  : _prefs = prefs ?? SharedPreferences.getInstance,
        _now = now ?? DateTime.now;

  bool contains(String barcode) => find(barcode) != null;

  FavoriteProduct? find(String barcode) {
    for (final f in items.value) {
      if (f.barcode == barcode) return f;
    }
    return null;
  }

  Future<void> load() async {
    try {
      final raw = (await _prefs()).getStringList(_storageKey) ?? const [];
      final list = <FavoriteProduct>[];
      for (final r in raw) {
        try {
          list.add(FavoriteProduct.fromJson(json.decode(r)));
        } catch (_) {
          // bozuk kayıt atlanır
        }
      }
      items.value = List.unmodifiable(list);
    } catch (e) {
      debugPrint('Favoriler okunamadı: $e');
    }
  }

  Future<void> add(ProductInfo product) async {
    final now = _now();
    final existing = find(product.barcode);
    final entry = FavoriteProduct(
      product: product,
      addedAt: existing?.addedAt ?? now,
      checkedAt: now,
    );
    final list = [
      entry,
      ...items.value.where((f) => f.barcode != product.barcode),
    ].take(maxItems).toList();
    await _save(list);
  }

  // geri alma: eski kayıt tarihleriyle birlikte, mümkünse eski yerine döner.
  // add() kullanılsaydı son kontrol tarihi yanıltıcı biçimde bugün olurdu
  Future<void> restore(FavoriteProduct entry, {int? index}) async {
    final list =
        items.value.where((f) => f.barcode != entry.barcode).toList();
    list.insert((index ?? 0).clamp(0, list.length), entry);
    await _save(list.take(maxItems).toList());
  }

  Future<void> remove(String barcode) =>
      _save(items.value.where((f) => f.barcode != barcode).toList());

  Future<bool> toggle(ProductInfo product) async {
    if (contains(product.barcode)) {
      await remove(product.barcode);
      return false;
    }
    await add(product);
    return true;
  }

  // favori ürün yeniden tarandığında içerik ve kontrol tarihi güncellenir;
  // içerik değiştiyse fark döner
  Future<FavoriteChange?> refresh(
    ProductInfo product, {
    SensitivityProfile profile = SensitivityProfile.strictCeliac,
  }) async {
    final existing = find(product.barcode);
    if (existing == null) return null;
    final now = _now();
    final change =
        FavoriteChange.compare(existing.product, product, profile: profile);
    final updated = FavoriteProduct(
      product: product,
      addedAt: existing.addedAt,
      checkedAt: now,
      changedAt: change == null ? existing.changedAt : now,
      changeNote: change == null ? existing.changeNote : change.summary,
    );
    await _save([
      for (final f in items.value) f.barcode == product.barcode ? updated : f,
    ]);
    return change;
  }

  void dispose() => items.dispose();

  Future<void> _save(List<FavoriteProduct> list) async {
    items.value = List.unmodifiable(list);
    try {
      await (await _prefs()).setStringList(
        _storageKey,
        [for (final f in list) json.encode(f.toJson())],
      );
    } catch (e) {
      debugPrint('Favoriler kaydedilemedi: $e');
    }
  }
}
