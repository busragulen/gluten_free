import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'product_repository.dart';

class FavoriteProduct {
  final ProductInfo product;
  final DateTime addedAt;
  final DateTime checkedAt;

  const FavoriteProduct({
    required this.product,
    required this.addedAt,
    required this.checkedAt,
  });

  String get barcode => product.barcode;

  Map<String, dynamic> toJson() => {
        'product': product.toJson(),
        'addedAt': addedAt.toIso8601String(),
        'checkedAt': checkedAt.toIso8601String(),
      };

  factory FavoriteProduct.fromJson(Map<String, dynamic> json) {
    final added = DateTime.parse(json['addedAt'] as String);
    return FavoriteProduct(
      product:
          ProductInfo.fromJson(json['product'] as Map<String, dynamic>),
      addedAt: added,
      checkedAt: DateTime.tryParse(json['checkedAt'] as String? ?? '') ?? added,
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

  // favori ürün yeniden tarandığında içerik ve kontrol tarihi güncellenir
  Future<void> refresh(ProductInfo product) async {
    final existing = find(product.barcode);
    if (existing == null) return;
    final updated = FavoriteProduct(
      product: product,
      addedAt: existing.addedAt,
      checkedAt: _now(),
    );
    await _save([
      for (final f in items.value) f.barcode == product.barcode ? updated : f,
    ]);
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
