import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

enum PlaceCategory { restaurant, cafe, bakery, market, other }

const placeCategoryLabels = {
  PlaceCategory.restaurant: 'Restoran',
  PlaceCategory.cafe: 'Kafe',
  PlaceCategory.bakery: 'Fırın / Pastane',
  PlaceCategory.market: 'Market',
  PlaceCategory.other: 'Diğer',
};

// sorular "evet / hayır / bilmiyorum" ile cevaplanır
enum Answer { yes, no, unknown }

Answer _answer(Object? v) =>
    Answer.values.firstWhere((a) => a.name == v, orElse: () => Answer.unknown);

enum PlaceSafety { good, caution, risk, unknown }

class Place {
  final String id;
  final String name;
  final PlaceCategory category;
  final String? city;
  final String? address;
  final double lat;
  final double lng;
  final int reviewCount;
  final double? avgRating;
  final int fryerYes;
  final int fryerNo;
  final int prepYes;
  final int prepNo;
  final int staffYes;
  final int staffNo;
  final int gfMenuYes;
  final int sickCount;

  const Place({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    this.category = PlaceCategory.restaurant,
    this.city,
    this.address,
    this.reviewCount = 0,
    this.avgRating,
    this.fryerYes = 0,
    this.fryerNo = 0,
    this.prepYes = 0,
    this.prepNo = 0,
    this.staffYes = 0,
    this.staffNo = 0,
    this.gfMenuYes = 0,
    this.sickCount = 0,
  });

  factory Place.fromRow(Map<String, dynamic> r) {
    int i(String k) => (r[k] as num?)?.toInt() ?? 0;
    return Place(
      id: r['id'] as String,
      name: r['name'] as String,
      category: PlaceCategory.values.firstWhere(
          (c) => c.name == r['category'],
          orElse: () => PlaceCategory.other),
      city: r['city'] as String?,
      address: r['address'] as String?,
      lat: (r['lat'] as num).toDouble(),
      lng: (r['lng'] as num).toDouble(),
      reviewCount: i('review_count'),
      avgRating: (r['avg_rating'] as num?)?.toDouble(),
      fryerYes: i('fryer_yes'),
      fryerNo: i('fryer_no'),
      prepYes: i('prep_yes'),
      prepNo: i('prep_no'),
      staffYes: i('staff_yes'),
      staffNo: i('staff_no'),
      gfMenuYes: i('gf_menu_yes'),
      sickCount: i('sick_count'),
    );
  }

  // ayrı fritöz ve ayrı tezgah, "glutensiz menü var"dan daha önemlidir
  PlaceSafety get safety {
    if (reviewCount == 0) return PlaceSafety.unknown;
    if (sickCount > 0) return PlaceSafety.risk;
    if (fryerNo > fryerYes || prepNo > prepYes) return PlaceSafety.caution;
    if (fryerYes > fryerNo && prepYes > prepNo) return PlaceSafety.good;
    return PlaceSafety.unknown;
  }

  // detay ekranında sayılar yüklenen değerlendirmelerden yeniden hesaplanır
  Place withReviews(List<PlaceReview> reviews) {
    int count(bool Function(PlaceReview r) f) => reviews.where(f).length;
    return Place(
      id: id,
      name: name,
      category: category,
      city: city,
      address: address,
      lat: lat,
      lng: lng,
      reviewCount: reviews.length,
      avgRating: reviews.isEmpty
          ? null
          : reviews.fold<int>(0, (s, r) => s + r.rating) / reviews.length,
      fryerYes: count((r) => r.separateFryer == Answer.yes),
      fryerNo: count((r) => r.separateFryer == Answer.no),
      prepYes: count((r) => r.separatePrep == Answer.yes),
      prepNo: count((r) => r.separatePrep == Answer.no),
      staffYes: count((r) => r.staffAware == Answer.yes),
      staffNo: count((r) => r.staffAware == Answer.no),
      gfMenuYes: count((r) => r.gfMenu == Answer.yes),
      sickCount: count((r) => r.gotSick),
    );
  }

  bool get hasSeparateFryer => fryerYes > fryerNo;
  bool get hasSeparatePrep => prepYes > prepNo;
}

class PlaceReview {
  final String id;
  final int rating;
  final Answer separateFryer;
  final Answer separatePrep;
  final Answer staffAware;
  final Answer gfMenu;
  final bool gotSick;
  final String? comment;
  final DateTime? visitedOn;
  final DateTime createdAt;
  final bool mine;

  const PlaceReview({
    required this.id,
    required this.rating,
    required this.createdAt,
    this.separateFryer = Answer.unknown,
    this.separatePrep = Answer.unknown,
    this.staffAware = Answer.unknown,
    this.gfMenu = Answer.unknown,
    this.gotSick = false,
    this.comment,
    this.visitedOn,
    this.mine = false,
  });

  factory PlaceReview.fromRow(Map<String, dynamic> r) => PlaceReview(
        id: r['id'] as String,
        rating: (r['rating'] as num).toInt(),
        separateFryer: _answer(r['separate_fryer']),
        separatePrep: _answer(r['separate_prep']),
        staffAware: _answer(r['staff_aware']),
        gfMenu: _answer(r['gf_menu']),
        gotSick: r['got_sick'] == true,
        comment: r['comment'] as String?,
        visitedOn: DateTime.tryParse('${r['visited_on']}'),
        createdAt: DateTime.tryParse('${r['updated_at'] ?? r['created_at']}') ??
            DateTime.now(),
        mine: r['mine'] == true,
      );
}

class ReviewDraft {
  final int rating;
  final Answer separateFryer;
  final Answer separatePrep;
  final Answer staffAware;
  final Answer gfMenu;
  final bool gotSick;
  final String comment;
  final DateTime? visitedOn;

  const ReviewDraft({
    required this.rating,
    this.separateFryer = Answer.unknown,
    this.separatePrep = Answer.unknown,
    this.staffAware = Answer.unknown,
    this.gfMenu = Answer.unknown,
    this.gotSick = false,
    this.comment = '',
    this.visitedOn,
  });
}

class PlaceDraft {
  final String name;
  final PlaceCategory category;
  final String city;
  final String address;
  final double lat;
  final double lng;

  const PlaceDraft({
    required this.name,
    required this.category,
    required this.lat,
    required this.lng,
    this.city = '',
    this.address = '',
  });
}

enum PlaceError { unavailable, rateLimited, duplicate, network }

class PlaceException implements Exception {
  final PlaceError error;
  final Object? cause;
  const PlaceException(this.error, [this.cause]);

  String get userMessage => switch (error) {
        PlaceError.unavailable => 'Mekân servisi şu anda kullanılamıyor.',
        PlaceError.rateLimited =>
          'Kısa sürede çok fazla kayıt gönderdiniz. Lütfen daha sonra '
              'tekrar deneyin.',
        PlaceError.duplicate => 'Bu mekân haritada zaten kayıtlı.',
        PlaceError.network =>
          'Sunucuya ulaşılamadı. İnternet bağlantınızı kontrol edin.',
      };

  @override
  String toString() => 'PlaceException($error, $cause)';
}

abstract class PlaceRepository {
  bool get available;

  Future<List<Place>> inBounds({
    required double minLat,
    required double minLng,
    required double maxLat,
    required double maxLng,
  });

  Future<List<PlaceReview>> reviews(String placeId);

  Future<String> addPlace(PlaceDraft draft);

  Future<void> saveReview(String placeId, ReviewDraft draft);

  Future<void> deleteMyReview(String placeId);
}

class SupabasePlaceRepository implements PlaceRepository {
  final SupabaseClient Function() _client;
  final bool _enabled;

  SupabasePlaceRepository({SupabaseClient Function()? client, bool? enabled})
      : _client = client ?? (() => Supabase.instance.client),
        _enabled = enabled ?? AppConfig.hasSupabase;

  @override
  bool get available => _enabled;

  Future<T> _run<T>(Future<T> Function(SupabaseClient db) body,
      {bool needsSession = false}) async {
    if (!_enabled) throw const PlaceException(PlaceError.unavailable);
    try {
      final db = _client();
      if (needsSession && db.auth.currentUser == null) {
        await db.auth.signInAnonymously();
      }
      return await body(db).timeout(AppConfig.networkTimeout * 2);
    } on PlaceException {
      rethrow;
    } on PostgrestException catch (e) {
      throw PlaceException(switch (e.hint) {
        'rate_limited' => PlaceError.rateLimited,
        'duplicate' => PlaceError.duplicate,
        _ => PlaceError.unavailable,
      }, e);
    } on AuthException catch (e) {
      throw PlaceException(PlaceError.unavailable, e);
    } catch (e) {
      debugPrint('Mekân isteği başarısız: $e');
      throw PlaceException(PlaceError.network, e);
    }
  }

  @override
  Future<List<Place>> inBounds({
    required double minLat,
    required double minLng,
    required double maxLat,
    required double maxLng,
  }) =>
      _run((db) async {
        final rows = await db.rpc('places_in_bounds', params: {
          'p_min_lat': minLat,
          'p_min_lng': minLng,
          'p_max_lat': maxLat,
          'p_max_lng': maxLng,
        }) as List<dynamic>;
        return [for (final r in rows) Place.fromRow(r as Map<String, dynamic>)];
      });

  @override
  Future<List<PlaceReview>> reviews(String placeId) => _run((db) async {
        final rows = await db.rpc('place_reviews_for',
            params: {'p_place_id': placeId}) as List<dynamic>;
        return [
          for (final r in rows) PlaceReview.fromRow(r as Map<String, dynamic>)
        ];
      });

  @override
  Future<String> addPlace(PlaceDraft d) => _run((db) async {
        final row = await db
            .from('places')
            .insert({
              'name': d.name.trim(),
              'category': d.category.name,
              'city': d.city.trim().isEmpty ? null : d.city.trim(),
              'address': d.address.trim().isEmpty ? null : d.address.trim(),
              'lat': d.lat,
              'lng': d.lng,
            })
            .select('id')
            .single();
        return row['id'] as String;
      }, needsSession: true);

  @override
  Future<void> saveReview(String placeId, ReviewDraft d) => _run((db) async {
        await db.from('place_reviews').upsert({
          'place_id': placeId,
          'user_id': db.auth.currentUser!.id,
          'rating': d.rating,
          'separate_fryer': d.separateFryer.name,
          'separate_prep': d.separatePrep.name,
          'staff_aware': d.staffAware.name,
          'gf_menu': d.gfMenu.name,
          'got_sick': d.gotSick,
          'comment': d.comment.trim().isEmpty ? null : d.comment.trim(),
          'visited_on': d.visitedOn?.toIso8601String().substring(0, 10),
        }, onConflict: 'place_id,user_id');
      }, needsSession: true);

  @override
  Future<void> deleteMyReview(String placeId) => _run((db) async {
        await db
            .from('place_reviews')
            .delete()
            .eq('place_id', placeId)
            .eq('user_id', db.auth.currentUser!.id);
      }, needsSession: true);
}
