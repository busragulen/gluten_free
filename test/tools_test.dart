import 'package:flutter_test/flutter_test.dart';
import 'package:gluten_free/data/first_30_days.dart';
import 'package:gluten_free/screens/favorites_screen.dart';
import 'package:gluten_free/screens/flour_converter_screen.dart';
import 'package:gluten_free/screens/guide_screen.dart';
import 'package:gluten_free/services/app_services.dart';
import 'package:gluten_free/services/favorites_service.dart';
import 'package:gluten_free/services/flour_converter.dart';
import 'package:gluten_free/services/guide_service.dart';
import 'package:gluten_free/services/history_service.dart';
import 'package:gluten_free/services/journal_service.dart';
import 'package:gluten_free/services/place_service.dart';
import 'package:gluten_free/services/product_repository.dart';
import 'package:gluten_free/services/profile_service.dart';
import 'package:gluten_free/services/submission_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProductInfo _product(String barcode,
        {String name = 'Pirinç Patlağı', String ingredients = 'pirinç, tuz'}) =>
    ProductInfo(
      barcode: barcode,
      name: name,
      ingredientsText: ingredients,
      source: ProductSource.verified,
      glutenFreeClaim: true,
    );

AppServices _services({FavoritesService? favorites, GuideService? guide}) =>
    AppServices(
      products: ProductRepository(useSupabase: false),
      history: HistoryService(),
      submissions: SubmissionService(enabled: false),
      admin: AdminService(),
      profile: ProfileService(),
      favorites: favorites ?? FavoritesService(),
      guide: guide ?? GuideService(),
      journal: JournalService(),
      places: SupabasePlaceRepository(enabled: false),
    );

Widget _app(AppServices services, Widget home) => ServicesScope(
      services: services,
      child: MaterialApp(home: home),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('FavoritesService', () {
    test('ekle, kalıcı olsun, çıkar', () async {
      final f = FavoritesService(now: () => DateTime(2026, 12, 4));
      await f.load();
      await f.add(_product('1'));
      await f.add(_product('2', name: 'Mısır Cipsi'));

      final again = FavoritesService();
      await again.load();
      expect(again.items.value.map((e) => e.barcode), ['2', '1']);
      expect(again.find('1')!.product.name, 'Pirinç Patlağı');

      await again.remove('1');
      expect(again.contains('1'), isFalse);
      final third = FavoritesService();
      await third.load();
      expect(third.items.value.length, 1);
    });

    test('toggle ekler ve çıkarır', () async {
      final f = FavoritesService();
      await f.load();
      expect(await f.toggle(_product('1')), isTrue);
      expect(await f.toggle(_product('1')), isFalse);
      expect(f.items.value, isEmpty);
    });

    test('refresh içeriği ve kontrol tarihini günceller, ekleme tarihini korur',
        () async {
      var now = DateTime(2026, 12, 1);
      final f = FavoritesService(now: () => now);
      await f.load();
      await f.add(_product('1'));
      now = DateTime(2026, 12, 4);
      await f.refresh(_product('1', ingredients: 'pirinç, buğday unu'));

      final fav = f.find('1')!;
      expect(fav.addedAt, DateTime(2026, 12, 1));
      expect(fav.checkedAt, DateTime(2026, 12, 4));
      expect(fav.product.ingredientsText, contains('buğday'));
    });

    test('favoride olmayan ürün refresh ile eklenmez', () async {
      final f = FavoritesService();
      await f.load();
      await f.refresh(_product('9'));
      expect(f.items.value, isEmpty);
    });

    test('restore eski tarihleri ve sırayı korur', () async {
      var now = DateTime(2026, 9, 1);
      final f = FavoritesService(now: () => now);
      await f.load();
      await f.add(_product('1'));
      await f.add(_product('2'));
      await f.add(_product('3'));
      final old = f.find('2')!;

      now = DateTime(2026, 12, 4);
      await f.remove('2');
      await f.restore(old, index: 1);

      final back = f.find('2')!;
      expect(back.checkedAt, DateTime(2026, 9, 1));
      expect(back.addedAt, DateTime(2026, 9, 1));
      expect(f.items.value.map((e) => e.barcode), ['3', '2', '1']);

      final reloaded = FavoritesService();
      await reloaded.load();
      expect(reloaded.find('2')!.checkedAt, DateTime(2026, 9, 1));
    });

    test('bozuk kayıt atlanır', () async {
      SharedPreferences.setMockInitialValues({
        'favorites_v1': ['bozuk', '{"x":1}'],
      });
      final f = FavoritesService();
      await f.load();
      expect(f.items.value, isEmpty);
    });
  });

  group('Favoriler ekranı', () {
    testWidgets('içeriği değişen favori kırmızı görünür ve filtrelenir',
        (tester) async {
      final favorites = FavoritesService();
      await favorites.load();
      await favorites.add(_product('1', name: 'Güvenli Ürün'));
      await favorites.add(
          _product('2', name: 'Değişen Ürün', ingredients: 'buğday unu, tuz'));

      await tester.pumpWidget(
          _app(_services(favorites: favorites), const FavoritesScreen()));
      expect(find.text('Güvenli Ürün'), findsOneWidget);
      expect(find.text('Değişen Ürün'), findsOneWidget);

      await tester.tap(find.text('Yalnızca güvenli'));
      await tester.pumpAndSettle();
      expect(find.text('Güvenli Ürün'), findsOneWidget);
      expect(find.text('Değişen Ürün'), findsNothing);
    });

    testWidgets('yıldız favoriden çıkarır, geri al geri ekler',
        (tester) async {
      final favorites =
          FavoritesService(now: () => DateTime(2026, 9, 1));
      await favorites.load();
      await favorites.add(_product('1', name: 'Güvenli Ürün'));
      await tester.pumpWidget(
          _app(_services(favorites: favorites), const FavoritesScreen()));

      await tester.tap(find.byTooltip('Favorilerden çıkar'));
      await tester.pumpAndSettle();
      expect(favorites.contains('1'), isFalse);

      await tester.tap(find.text('Geri al'));
      await tester.pumpAndSettle();
      expect(favorites.find('1')!.checkedAt, DateTime(2026, 9, 1));
      expect(find.textContaining('Son kontrol: 01.09.2026'), findsOneWidget);
    });
  });

  group('Un dönüştürücü', () {
    test('karışım toplamı buğday ununa eşit', () {
      for (final type in RecipeType.values) {
        if (type == RecipeType.sauce) continue;
        final c = FlourConverter.convert(250, type);
        expect(c.totalFlour, closeTo(250, 0.001), reason: type.name);
        expect(c.flours.any((f) => f.name.contains('Buğday')), isFalse);
      }
    });

    test('ekmek için ksantan ve psyllium eklenir', () {
      final c = FlourConverter.convert(500, RecipeType.bread);
      final names = c.additives.map((a) => a.name);
      expect(names, containsAll(['Ksantan sakızı', 'Psyllium kabuğu tozu']));
      expect(c.additives.first.grams, closeTo(10, 0.001));
    });

    test('pane için katkı gerekmez', () {
      expect(FlourConverter.convert(100, RecipeType.coating).additives,
          isEmpty);
    });

    test('sos: yarı miktar mısır nişastası', () {
      final c = FlourConverter.convert(40, RecipeType.sauce);
      expect(c.flours.single.name, 'Mısır nişastası');
      expect(c.flours.single.grams, 20);
    });

    test('hazır karışım: ksantan içeriyorsa tekrar eklenmez', () {
      final withX =
          FlourConverter.convert(200, RecipeType.cake,
              source: FlourSource.readyMix);
      expect(withX.flours.single.grams, 200);
      expect(withX.additives, isEmpty);

      final withoutX = FlourConverter.convert(200, RecipeType.cake,
          source: FlourSource.readyMix, readyMixHasXanthan: false);
      expect(withoutX.additives.single.grams, closeTo(2, 0.001));
    });

    test('gösterilen gramlar toplamı tutar', () {
      final c = FlourConverter.convert(250, RecipeType.bread);
      for (final f in c.flours) {
        expect(f.grams, f.grams.roundToDouble(), reason: f.name);
      }
      final shown = c.flours
          .map((f) => int.parse(FlourConverter.formatGrams(f.grams)
              .replaceAll(' g', '')))
          .fold<int>(0, (a, b) => a + b);
      expect(shown, 250);
    });

    test('tek un: tamamı seçilen undan, katkılar korunur', () {
      final c = FlourConverter.convert(300, RecipeType.bread,
          source: FlourSource.single, single: SingleFlour.buckwheat);
      expect(c.flours.single.name, 'Karabuğday unu');
      expect(c.flours.single.grams, 300);
      expect(c.additives.map((a) => a.name),
          containsAll(['Ksantan sakızı', 'Psyllium kabuğu tozu']));
      expect(c.tips.any((t) => t.contains('en iyi seçim değil')), isFalse);
    });

    test('tek un: uygun olmayan tarifte uyarı verilir', () {
      final c = FlourConverter.convert(200, RecipeType.cake,
          source: FlourSource.single, single: SingleFlour.chickpea);
      expect(c.tips.any((t) => t.contains('en iyi seçim değil')), isTrue);
    });

    test('birim çevirisi ve geçersiz miktar', () {
      expect(FlourConverter.toGrams(2, FlourUnit.cup), 220);
      expect(FlourConverter.toGrams(3, FlourUnit.tablespoon), 30);
      expect(() => FlourConverter.convert(0, RecipeType.cake),
          throwsArgumentError);
    });

    test('gram biçimi', () {
      expect(FlourConverter.formatGrams(125), '125 g');
      expect(FlourConverter.formatGrams(2.5), '2,5 g');
      expect(FlourConverter.formatGrams(0.25), '0,3 g');
      expect(FlourConverter.formatGrams(0.01), '0,1 g');
    });

    testWidgets('ekran miktar değişince sonucu günceller', (tester) async {
      await tester.pumpWidget(
          _app(_services(), const FlourConverterScreen()));
      expect(find.text('250 g buğday unu yerine'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('flour_amount')), '2');
      await tester.tap(find.text('gram'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('su bardağı').last);
      await tester.pumpAndSettle();
      expect(find.text('220 g buğday unu yerine'), findsOneWidget);

      await tester.tap(find.text('Tek çeşit un'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Karabuğday unu'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('220 g'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('220 g'), findsOneWidget);

      await tester.scrollUntilVisible(
          find.byKey(const Key('flour_amount')), -200,
          scrollable: find.byType(Scrollable).first);
      await tester.enterText(find.byKey(const Key('flour_amount')), '');
      await tester.pump();
      expect(find.text('Bir miktar girin'), findsOneWidget);
    });
  });

  group('İlk 30 gün rehberi', () {
    test('adım kimlikleri benzersiz ve dolu', () {
      final ids = [
        for (final w in first30Days)
          for (final s in w.steps) s.id,
      ];
      expect(ids.toSet().length, ids.length);
      expect(ids.length, first30DaysStepCount);
      expect(first30Days.length, 4);
    });

    test('ilerleme kalıcı, bilinmeyen kimlikler atılır', () async {
      SharedPreferences.setMockInitialValues({
        'guide_done_v1': ['eski_adim'],
      });
      final g = GuideService();
      await g.load();
      expect(g.done.value, isEmpty);

      await g.setDone('kitchen_sort', true);
      await g.setDone('shop_scan', true);
      await g.setDone('shop_scan', false);

      final again = GuideService();
      await again.load();
      expect(again.done.value, {'kitchen_sort'});
    });

    test('gün sayacı 1 ile 30 arasında kalır', () async {
      var now = DateTime(2026, 12, 1, 9);
      final g = GuideService(now: () => now);
      await g.load();
      expect(g.currentDay, isNull);
      await g.start();
      expect(g.currentDay, 1);
      now = DateTime(2026, 12, 8, 9);
      expect(g.currentDay, 8);
      now = DateTime(2027, 3, 1);
      expect(g.currentDay, 30);

      await g.reset();
      expect(g.currentDay, isNull);
    });

    testWidgets('adım işaretlenince ilerleme artar', (tester) async {
      final guide = GuideService();
      await guide.load();
      await tester.pumpWidget(_app(_services(guide: guide), const GuideScreen()));
      await tester.pumpAndSettle();

      expect(find.text('0 / ${guide.total} adım tamamlandı'), findsOneWidget);
      await tester.tap(find.text('Dolabı ayıklayın'));
      await tester.pumpAndSettle();
      expect(find.text('1 / ${guide.total} adım tamamlandı'), findsOneWidget);
      expect(guide.done.value, contains('kitchen_sort'));
      expect(guide.startedAt, isNotNull);
    });

    testWidgets('adım işaretlemeden sıfırlama gün sayacını yeniler',
        (tester) async {
      var now = DateTime(2026, 12, 1, 9);
      SharedPreferences.setMockInitialValues({
        'guide_started_at_v1': DateTime(2026, 11, 25, 9).toIso8601String(),
      });
      final guide = GuideService(now: () => now);
      await guide.load();
      await tester.pumpWidget(_app(_services(guide: guide), const GuideScreen()));
      await tester.pumpAndSettle();
      expect(find.text('7. gün'), findsOneWidget);

      await tester.tap(find.byTooltip('İlerlemeyi sıfırla'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sıfırla'));
      await tester.pumpAndSettle();
      expect(find.text('1. gün'), findsOneWidget);
      expect(find.text('7. gün'), findsNothing);
    });

    test('AppServices.dispose bildirimcileri kapatır', () {
      final services = _services();
      services.dispose();
      expect(() => services.favorites.items.addListener(() {}),
          throwsFlutterError);
      expect(() => services.guide.done.addListener(() {}), throwsFlutterError);
      expect(() => services.profile.profile.addListener(() {}),
          throwsFlutterError);
    });
  });
}
