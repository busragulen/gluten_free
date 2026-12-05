import 'package:flutter_test/flutter_test.dart';
import 'package:gluten_free/screens/favorites_screen.dart';
import 'package:gluten_free/screens/journal_screen.dart';
import 'package:gluten_free/screens/place_detail_screen.dart';
import 'package:gluten_free/screens/places_screen.dart';
import 'package:gluten_free/screens/recipe_converter_screen.dart';
import 'package:gluten_free/services/app_services.dart';
import 'package:gluten_free/services/favorites_service.dart';
import 'package:gluten_free/services/flour_converter.dart';
import 'package:gluten_free/services/gluten_analyzer.dart';
import 'package:gluten_free/services/guide_service.dart';
import 'package:gluten_free/services/history_service.dart';
import 'package:gluten_free/services/journal_service.dart';
import 'package:gluten_free/services/place_service.dart';
import 'package:gluten_free/services/product_repository.dart';
import 'package:gluten_free/services/profile_service.dart';
import 'package:gluten_free/services/recipe_converter.dart';
import 'package:gluten_free/services/submission_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProductInfo _product(String ingredients, {String barcode = '1'}) =>
    ProductInfo(
      barcode: barcode,
      name: 'Mısır Gevreği',
      ingredientsText: ingredients,
      source: ProductSource.verified,
      glutenFreeClaim: true,
    );

class _FakePlaces implements PlaceRepository {
  List<Place> places;
  final Map<String, List<PlaceReview>> reviewMap;
  final saved = <(String, ReviewDraft)>[];
  final added = <PlaceDraft>[];

  _FakePlaces({this.places = const [], this.reviewMap = const {}});

  @override
  bool get available => true;

  @override
  Future<List<Place>> inBounds({
    required double minLat,
    required double minLng,
    required double maxLat,
    required double maxLng,
  }) async =>
      places;

  @override
  Future<List<PlaceReview>> reviews(String placeId) async =>
      reviewMap[placeId] ?? const [];

  @override
  Future<String> addPlace(PlaceDraft draft) async {
    added.add(draft);
    return 'new';
  }

  @override
  Future<void> saveReview(String placeId, ReviewDraft draft) async =>
      saved.add((placeId, draft));

  @override
  Future<void> deleteMyReview(String placeId) async {}
}

AppServices _services({
  FavoritesService? favorites,
  JournalService? journal,
  HistoryService? history,
  PlaceRepository? places,
}) =>
    AppServices(
      products: ProductRepository(useSupabase: false),
      history: history ?? HistoryService(),
      submissions: SubmissionService(enabled: false),
      admin: AdminService(),
      profile: ProfileService(),
      favorites: favorites ?? FavoritesService(),
      guide: GuideService(),
      journal: journal ?? JournalService(),
      places: places ?? SupabasePlaceRepository(enabled: false),
    );

Widget _app(AppServices services, Widget home) => ServicesScope(
      services: services,
      child: MaterialApp(home: home),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Favori içerik değişikliği', () {
    test('aynı içerik (boşluk ve büyük harf farkı) değişiklik sayılmaz', () {
      expect(
        FavoriteChange.compare(
            _product('Mısır, şeker,  tuz'), _product('mısır, şeker, tuz')),
        isNull,
      );
    });

    test('eser miktarda buğday eklenince durum kötüleşir', () {
      final c = FavoriteChange.compare(
        _product('mısır, şeker, tuz'),
        _product('mısır, şeker, tuz. Eser miktarda buğday içerebilir.'),
      )!;
      expect(c.worsened, isTrue);
      expect(c.added.single, contains('Buğday'));
      expect(c.summary, contains('→'));
    });

    test('refresh farkı döner ve favoride saklar', () async {
      final f = FavoritesService(now: () => DateTime(2026, 12, 1));
      await f.add(_product('mısır, şeker'));
      final same = await f.refresh(_product('mısır, şeker'));
      expect(same, isNull);
      expect(f.find('1')!.changedAt, isNull);

      final c = await f.refresh(_product('mısır, şeker, buğday unu'));
      expect(c!.newResult.status, SafetyStatus.danger);

      final again = FavoritesService();
      await again.load();
      expect(again.find('1')!.changedAt, DateTime(2026, 12, 1));
      expect(again.find('1')!.changeNote, contains('Buğday'));
    });

    testWidgets('favoriler ekranı değişikliği gösterir', (tester) async {
      final f = FavoritesService(now: () => DateTime(2026, 12, 1));
      await f.add(_product('mısır, şeker'));
      await f.refresh(_product('mısır, şeker, şeker kamışı'));
      await tester
          .pumpWidget(_app(_services(favorites: f), const FavoritesScreen()));
      expect(find.text('İçerik değişti: 01.12.2026'), findsOneWidget);
    });
  });

  group('Belirti günlüğü', () {
    final symptomAt = DateTime(2026, 12, 5, 20);

    JournalEntry symptom(JournalService j, {String? suspect}) => JournalEntry(
          id: j.newId(),
          kind: JournalKind.symptom,
          at: symptomAt,
          symptoms: {Symptom.bloating, Symptom.abdominalPain},
          severity: 3,
          suspect: suspect,
        );

    ScanHistoryItem scan(String name, DateTime at, SafetyStatus status) =>
        ScanHistoryItem(
          productName: name,
          status: status,
          title: status.name,
          detectedItems: const [],
          scannedAt: at,
        );

    test('son 24 saatteki taramalar ve öğünler eşleşir', () async {
      final j = JournalService(now: () => symptomAt);
      final e = symptom(j);
      await j.add(e);
      await j.add(JournalEntry(
        id: j.newId(),
        kind: JournalKind.meal,
        at: DateTime(2026, 12, 5, 13),
        place: 'Köfteci',
        note: 'köfte, pilav',
      ));

      final candidates = j.candidatesFor(e, [
        scan('Bisküvi', DateTime(2026, 12, 5, 9), SafetyStatus.warning),
        scan('Cips', DateTime(2026, 12, 5, 18), SafetyStatus.safe),
        scan('Eski', DateTime(2026, 12, 4, 10), SafetyStatus.danger),
        scan('Sonra', DateTime(2026, 12, 5, 21), SafetyStatus.danger),
      ]);

      expect(candidates.map((c) => c.label), ['Cips', 'Köfteci', 'Bisküvi']);
      expect(candidates[0].inTypicalWindow, isFalse); // 2 saat
      expect(candidates[1].inTypicalWindow, isTrue); // 7 saat
      expect(candidates[2].risky, isTrue);
    });

    test('kalıcıdır, şüphe işaretlenir, özet sayar', () async {
      final j = JournalService(now: () => symptomAt);
      await j.add(symptom(j));
      final id = j.entries.value.first.id;
      await j.setSuspect(id, 'Köfteci');
      await j.add(JournalEntry(
        id: j.newId(),
        kind: JournalKind.symptom,
        at: DateTime(2026, 12, 1, 8),
        symptoms: {Symptom.bloating},
        severity: 1,
      ));

      final again = JournalService(now: () => symptomAt);
      await again.load();
      expect(again.entries.value.length, 2);
      expect(again.find(id)!.suspect, 'Köfteci');

      final s = JournalSummary.build(again.entries.value, now: symptomAt);
      expect(s.symptomDays, 2);
      expect(s.frequency.first.key, Symptom.bloating);
      expect(s.frequency.first.value, 2);
      expect(s.suspects.single.key, 'Köfteci');
      final text = s.toText();
      expect(text, contains('Şişkinlik (2)'));
      expect(text, contains('Şüphe: Köfteci'));

      expect(
          JournalSummary.build(again.entries.value, now: symptomAt, days: 2)
              .symptoms
              .length,
          1);
    });

    test('bozuk kayıt atlanır', () async {
      SharedPreferences.setMockInitialValues({
        'journal_v1': ['{bozuk', '{"id":"a","kind":"meal","at":"2026-12-01T10:00:00.000"}'],
      });
      final j = JournalService();
      await j.load();
      expect(j.entries.value.single.id, 'a');
    });

    testWidgets('belirti ekleyince tetikleyiciler açılır ve seçilir',
        (tester) async {
      final history = HistoryService();
      await history.addRecord(
          scan('Bisküvi', DateTime(2026, 12, 5, 9), SafetyStatus.warning));
      final j = JournalService(now: () => symptomAt);
      await tester.pumpWidget(_app(
          _services(journal: j, history: history), const JournalScreen()));

      await tester.tap(find.text('Belirti ekle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Şişkinlik'));
      await tester.pump();
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();

      expect(find.text('Olası tetikleyiciler'), findsOneWidget);
      expect(find.text('Bisküvi'), findsOneWidget);
      expect(find.textContaining('· tipik süre'), findsOneWidget);

      await tester.tap(find.text('Bisküvi'));
      await tester.pumpAndSettle();
      expect(j.entries.value.single.suspect, 'Bisküvi');
    });
  });

  group('Tarif dönüştürücü', () {
    test('miktar okunur', () {
      expect(RecipeConverter.gramsIn('2 su bardağı un'), 220);
      expect(RecipeConverter.gramsIn('250 gr un'), 250);
      expect(RecipeConverter.gramsIn('1 buçuk su bardağı un'), 165);
      expect(RecipeConverter.gramsIn('yarım su bardağı un'), 55);
      expect(RecipeConverter.gramsIn('1/2 sb un'), 55);
      expect(RecipeConverter.gramsIn('3 yemek kaşığı un'), 30);
      expect(RecipeConverter.gramsIn('1 kg un'), 1000);
      expect(RecipeConverter.gramsIn('un'), isNull);
    });

    test('glütenli malzemeler bulunur, glutensizler atlanır', () {
      final r = RecipeConverter.convert('''2 su bardağı un
1 su bardağı galeta unu
1 su bardağı mısır unu
1 su bardağı irmik
1 yemek kaşığı mısır irmiği
1 su bardağı ince bulgur
2 yemek kaşığı soya sosu
1 paket kabartma tozu
Unu eleyip ekleyin, bulguru yıkayın.''', type: RecipeType.bread);

      final names = r.hits.map((h) => h.ingredient).toList();
      expect(names, [
        'Un',
        'Galeta unu',
        'İrmik',
        'Bulgur',
        'Soya sosu',
        'Kabartma tozu',
      ]);
      final flour = r.hits.first;
      expect(flour.grams, 220);
      expect(flour.flour!.totalFlour, 220);
      expect(flour.flour!.additives.map((a) => a.name),
          contains('Psyllium kabuğu tozu'));
      expect(r.hits.firstWhere((h) => h.ingredient == 'Soya sosu').labelCheck,
          isTrue);
      expect(r.convertedText.split('\n')[2], '1 su bardağı mısır unu');
      expect(r.convertedText.split('\n')[0], contains('→'));
    });

    test('tek un seçimi uygulanır', () {
      final r = RecipeConverter.convert('300 g buğday unu',
          source: FlourSource.single, single: SingleFlour.buckwheat);
      expect(r.hits.single.flour!.flours.single.name, 'Karabuğday unu');
    });

    test('glütensiz tarifte öneri yok', () {
      final r = RecipeConverter.convert('2 adet yumurta\n1 su bardağı pirinç unu\nşeker');
      expect(r.hits, isEmpty);
    });

    testWidgets('ekran tarifi dönüştürür', (tester) async {
      await tester
          .pumpWidget(_app(_services(), const RecipeConverterScreen()));
      await tester.enterText(
          find.byKey(const Key('recipe_text')), '2 su bardağı un\n1 su bardağı bulgur');
      await tester.scrollUntilVisible(find.text('Dönüştür'), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Dönüştür'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('2 malzeme değişmeli'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('2 malzeme değişmeli'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Bulgur'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Bulgur'), findsOneWidget);
    });
  });

  group('Glutensiz mekânlar', () {
    const good = Place(
      id: 'a',
      name: 'Mutlu Fırın',
      lat: 41.01,
      lng: 28.98,
      reviewCount: 3,
      fryerYes: 2,
      prepYes: 3,
    );
    const risky = Place(
      id: 'b',
      name: 'Köşe Kafe',
      lat: 41.02,
      lng: 28.97,
      reviewCount: 2,
      fryerNo: 1,
      prepYes: 1,
      sickCount: 1,
    );

    test('güvenlik özeti', () {
      expect(good.safety, PlaceSafety.good);
      expect(risky.safety, PlaceSafety.risk);
      expect(
          const Place(id: 'c', name: 'x', lat: 0, lng: 0, reviewCount: 2,
                  fryerNo: 2, prepYes: 2)
              .safety,
          PlaceSafety.caution);
      expect(const Place(id: 'd', name: 'y', lat: 0, lng: 0).safety,
          PlaceSafety.unknown);
    });

    test('her kategorinin kendi ikonu var', () {
      expect(placeCategoryIcon(PlaceCategory.restaurant), Icons.restaurant);
      expect(placeCategoryIcon(PlaceCategory.cafe), Icons.local_cafe);
      expect(placeCategoryIcon(PlaceCategory.bakery), Icons.bakery_dining);
      final icons = PlaceCategory.values.map(placeCategoryIcon).toSet();
      expect(icons.length, PlaceCategory.values.length);
    });

    test('değerlendirmelerden yeniden hesaplanır', () {
      final p = good.withReviews([
        PlaceReview(
            id: '1',
            rating: 4,
            createdAt: DateTime(2026),
            separateFryer: Answer.no,
            separatePrep: Answer.yes),
        PlaceReview(
            id: '2', rating: 2, createdAt: DateTime(2026), gotSick: true),
      ]);
      expect(p.reviewCount, 2);
      expect(p.fryerNo, 1);
      expect(p.avgRating, 3);
      expect(p.safety, PlaceSafety.risk);
    });

    testWidgets('sunucu yoksa açıklama gösterilir', (tester) async {
      await tester.pumpWidget(_app(_services(), const PlacesScreen()));
      expect(find.textContaining('sunucu bağlantısı gerekiyor'), findsOneWidget);
    });

    testWidgets('liste ve ayrı fritöz filtresi', (tester) async {
      final repo = _FakePlaces(places: [good, risky]);
      await tester.pumpWidget(_app(
          _services(places: repo),
          PlacesScreen(locate: () async => null, showTiles: false)));
      await tester.pumpAndSettle();
      expect(find.text('Mutlu Fırın'), findsOneWidget);
      expect(find.text('Köşe Kafe'), findsOneWidget);

      await tester.tap(find.text('Ayrı fritöz'));
      await tester.pumpAndSettle();
      expect(find.text('Mutlu Fırın'), findsOneWidget);
      expect(find.text('Köşe Kafe'), findsNothing);
    });

    testWidgets('detay ve değerlendirme gönderme', (tester) async {
      final repo = _FakePlaces(reviewMap: {
        'b': [
          PlaceReview(
            id: '1',
            rating: 2,
            createdAt: DateTime(2026, 11, 2),
            separateFryer: Answer.no,
            gotSick: true,
            comment: 'Patates ortak yağdaydı',
          ),
        ],
      });
      await tester.pumpWidget(
          _app(_services(places: repo), const PlaceDetailScreen(place: risky)));
      await tester.pumpAndSettle();
      expect(find.text('Rahatsızlanan var'), findsOneWidget);
      expect(find.textContaining('1 kişi yedikten sonra'), findsOneWidget);
      expect(find.text('Patates ortak yağdaydı'), findsOneWidget);

      await tester.tap(find.text('Değerlendirme yaz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Evet').first);
      await tester.ensureVisible(find.byTooltip('4 yıldız'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('4 yıldız'));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Gönder'), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Gönder'));
      await tester.pumpAndSettle();

      final (placeId, draft) = repo.saved.single;
      expect(placeId, 'b');
      expect(draft.rating, 4);
      expect(draft.separateFryer, Answer.yes);
    });
  });
}
