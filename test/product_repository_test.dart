import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gluten_free/services/history_service.dart';
import 'package:gluten_free/services/gluten_analyzer.dart';
import 'package:gluten_free/services/product_repository.dart';
import 'package:gluten_free/services/submission_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _barcode = '8690000000001';

String _offBody({String name = 'Pirinç Patlağı', String ingredients = 'pirinç, tuz'}) =>
    json.encode({
      'status': 1,
      'product': {
        'product_name': name,
        'ingredients_text': ingredients,
        'allergens_tags': <String>[],
      },
    });

http.Response _ok(String body) => http.Response.bytes(utf8.encode(body), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

class _Harness {
  DateTime now = DateTime(2026, 12, 4, 10);
  int offCalls = 0;
  int verifiedCalls = 0;
  http.Response Function()? offResponse;
  Object? offError;
  Map<String, dynamic>? verifiedRow;
  Object? verifiedError;

  late final cache = ProductCache();

  ProductRepository repo({bool withVerified = false}) => ProductRepository(
        httpClient: MockClient((request) async {
          offCalls++;
          final error = offError;
          if (error != null) throw error;
          return offResponse!();
        }),
        useSupabase: false,
        verifiedLookup: withVerified
            ? (barcode) async {
                verifiedCalls++;
                final error = verifiedError;
                if (error != null) throw error;
                return verifiedRow;
              }
            : null,
        cache: cache,
        now: () => now,
        timeout: const Duration(milliseconds: 200),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ProductRepository önbellek', () {
    test('taze kayıt ağa gitmeden döner', () async {
      final h = _Harness()..offResponse = () => _ok(_offBody());
      final repo = h.repo();

      final first = await repo.lookup(_barcode);
      expect(first, isA<LookupFound>());
      expect(h.offCalls, 1);

      h.now = h.now.add(const Duration(hours: 1));
      final second = await repo.lookup(_barcode);
      expect(second, isA<LookupFound>());
      expect((second as LookupFound).isOffline, isFalse);
      expect(h.offCalls, 1);
    });

    test('eski kayıt + ağ hatası -> çevrimdışı kayıt döner', () async {
      final h = _Harness()..offResponse = () => _ok(_offBody());
      final repo = h.repo();
      await repo.lookup(_barcode);
      final savedAt = h.now;

      h.now = h.now.add(const Duration(days: 2));
      h.offError = const SocketExceptionLike();
      final result = await repo.lookup(_barcode);

      expect(result, isA<LookupFound>());
      final found = result as LookupFound;
      expect(found.isOffline, isTrue);
      expect(found.offlineCachedAt, savedAt);
      expect(found.product.name, 'Pirinç Patlağı');
    });

    test('eski kayıt + ağ çalışıyor -> güncel veri kullanılır', () async {
      final h = _Harness()..offResponse = () => _ok(_offBody());
      final repo = h.repo();
      await repo.lookup(_barcode);

      h.now = h.now.add(const Duration(days: 2));
      h.offResponse = () =>
          _ok(_offBody(ingredients: 'pirinç, buğday unu'));
      final result = await repo.lookup(_barcode) as LookupFound;

      expect(result.isOffline, isFalse);
      expect(result.product.analyze().status, SafetyStatus.danger);
    });

    test('önbellek yok + ağ hatası -> LookupFailed', () async {
      final h = _Harness()..offError = const SocketExceptionLike();
      expect(await h.repo().lookup(_barcode), isA<LookupFailed>());
    });

    test('zaman aşımı -> LookupFailed(timedOut)', () async {
      final h = _Harness();
      final repo = ProductRepository(
        httpClient: MockClient((_) => Completer<http.Response>().future),
        useSupabase: false,
        cache: h.cache,
        timeout: const Duration(milliseconds: 50),
      );
      final result = await repo.lookup(_barcode);
      expect(result, isA<LookupFailed>());
      expect((result as LookupFailed).timedOut, isTrue);
    });

    test('404 önbelleğe yazılmaz', () async {
      final h = _Harness()..offResponse = () => http.Response('', 404);
      final repo = h.repo();
      expect(await repo.lookup(_barcode), isA<LookupNotFound>());
      expect(await h.cache.get(_barcode), isNull);
    });

    test('kayıtlar diske yazılır ve yeni örnekte okunur', () async {
      final h = _Harness()..offResponse = () => _ok(_offBody());
      await h.repo().lookup(_barcode);

      final fresh = await ProductCache().get(_barcode);
      expect(fresh, isNotNull);
      expect(fresh!.product.source, ProductSource.openFoodFacts);
    });

    test('önbellek boyutu sınırlı, en eski kayıt silinir', () async {
      final cache = ProductCache();
      final base = DateTime(2026);
      for (var i = 0; i <= ProductCache.maxEntries; i++) {
        await cache.put(
          ProductInfo(
            barcode: '$i',
            name: 'Ürün $i',
            ingredientsText: '',
            source: ProductSource.openFoodFacts,
          ),
          base.add(Duration(minutes: i)),
        );
      }
      expect(await cache.get('0'), isNull);
      expect(await cache.get('${ProductCache.maxEntries}'), isNotNull);
    });
  });

  group('ProductRepository doğrulanmış kayıt', () {
    final verifiedRow = {
      'name': 'Glutensiz Kraker',
      'ingredients_text': 'İçindekiler: mısır unu, pirinç unu, tuz',
      'gluten_free_claim': true,
      'verified_at': '2026-11-01T10:00:00Z',
    };

    test('doğrulanmış kayıt OFF yerine kullanılır', () async {
      final h = _Harness()
        ..verifiedRow = verifiedRow
        ..offResponse = () => _ok(_offBody());
      final result = await h.repo(withVerified: true).lookup(_barcode);

      final found = result as LookupFound;
      expect(found.product.source, ProductSource.verified);
      expect(found.product.analyze().status, SafetyStatus.safe);
      expect(h.offCalls, 0);
    });

    test('doğrulanmış sorgu hata verirse OFF ile devam', () async {
      final h = _Harness()
        ..verifiedError = Exception('db kapalı')
        ..offResponse = () => _ok(_offBody());
      final result = await h.repo(withVerified: true).lookup(_barcode);

      expect((result as LookupFound).product.source,
          ProductSource.openFoodFacts);
    });

    test('db erişilemezse eski doğrulanmış kayıt OFF\'a tercih edilir',
        () async {
      final h = _Harness()
        ..verifiedRow = verifiedRow
        ..offResponse = () => _ok(_offBody());
      final repo = h.repo(withVerified: true);
      await repo.lookup(_barcode);

      h.now = h.now.add(const Duration(days: 3));
      h.verifiedError = Exception('db kapalı');
      final result = await repo.lookup(_barcode) as LookupFound;

      expect(result.product.source, ProductSource.verified);
      expect(result.isOffline, isTrue);
      expect(h.offCalls, 0);
    });
  });

  test('ProductInfo JSON gidiş-dönüş', () {
    final p = ProductInfo(
      barcode: _barcode,
      name: 'Ad',
      brand: 'Marka',
      ingredientsText: 'pirinç',
      tracesText: 'fındık',
      glutenFreeClaim: true,
      source: ProductSource.verified,
      verifiedAt: DateTime.utc(2026, 1, 2),
      allergenTags: const ['en:milk'],
      traceTags: const ['en:nuts'],
      labelTags: const ['en:gluten-free'],
    );
    final back = ProductInfo.fromJson(
        json.decode(json.encode(p.toJson())) as Map<String, dynamic>);
    expect(back.toJson(), p.toJson());
  });

  group('HistoryService', () {
    test('en yeni en üstte, en fazla 50 kayıt', () async {
      final history = HistoryService();
      for (var i = 0; i < HistoryService.maxItems + 5; i++) {
        await history.addRecord(ScanHistoryItem(
          productName: 'Ürün $i',
          status: SafetyStatus.likelySafe,
          title: 't',
          detectedItems: const [],
          scannedAt: DateTime(2026),
        ));
      }
      final items = await history.getHistory();
      expect(items.length, HistoryService.maxItems);
      expect(items.first.productName, 'Ürün ${HistoryService.maxItems + 4}');
      await history.clearHistory();
      expect(await history.getHistory(), isEmpty);
    });
  });

  group('SubmissionService', () {
    test('fotoğraf yolu sunucu kuralına uyar', () {
      final key = SubmissionService.photoKey(
        userId: '0b7f6c1e-2a4d-4c1b-9f2e-1a2b3c4d5e6f',
        barcode: '869-000 0001',
        folderId: SubmissionService.randomId(),
        file: 'ingredients',
      );
      expect(
        RegExp(r'^[0-9a-f-]{36}/[0-9A-Za-z]{1,32}/[0-9a-f]{24}/'
                r'(ingredients|front)\.jpg$')
            .hasMatch(key),
        isTrue,
      );
      expect(key.split('/')[1], '8690000001');
    });

    test('sunucu hata ipuçları doğru eşlenir', () {
      PostgrestException e(String? hint, [String? code]) =>
          PostgrestException(message: 'x', hint: hint, code: code);
      expect(SubmissionService.mapPostgrestError(e('rate_limited')),
          SubmissionError.rateLimited);
      expect(SubmissionService.mapPostgrestError(e('barcode_queue_full')),
          SubmissionError.queueFull);
      expect(SubmissionService.mapPostgrestError(e(null, '42501')),
          SubmissionError.rejected);
      expect(SubmissionService.mapPostgrestError(e(null)),
          SubmissionError.network);
    });

    test('yapılandırma yoksa gönderim reddedilir', () async {
      final service = SubmissionService(enabled: false);
      await expectLater(
        service.submit(
          barcode: _barcode,
          kind: SubmissionKind.missing,
          ingredientsPhotoPath: '/yok.jpg',
        ),
        throwsA(isA<SubmissionException>().having(
            (e) => e.error, 'error', SubmissionError.unavailable)),
      );
    });

    test('metin kırpma', () {
      expect(SubmissionService.clip('  ', 5), isNull);
      expect(SubmissionService.clip(' abcdef ', 3), 'abc');
    });
  });
}

class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}
