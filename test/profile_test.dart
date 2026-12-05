import 'package:flutter_test/flutter_test.dart';
import 'package:gluten_free/data/chef_card_texts.dart';
import 'package:gluten_free/screens/chef_card_screen.dart';
import 'package:gluten_free/screens/profile_screen.dart';
import 'package:gluten_free/services/app_services.dart';
import 'package:gluten_free/services/favorites_service.dart';
import 'package:gluten_free/services/gluten_analyzer.dart';
import 'package:gluten_free/services/guide_service.dart';
import 'package:gluten_free/services/history_service.dart';
import 'package:gluten_free/services/journal_service.dart';
import 'package:gluten_free/services/place_service.dart';
import 'package:gluten_free/services/product_repository.dart';
import 'package:gluten_free/services/profile_service.dart';
import 'package:gluten_free/services/submission_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _h = 'İçindekiler: ';
const _flex = SensitivityProfile.flexible;

AnalysisResult _analyze(String text,
        {SensitivityProfile profile = SensitivityProfile.strictCeliac,
        bool claim = false}) =>
    GlutenAnalyzer.analyze(
      ingredientsText: text,
      profile: profile,
      glutenFreeClaim: claim,
      source: AnalysisSource.verified,
    );

AppServices _services(ProfileService profile) => AppServices(
      products: ProductRepository(useSupabase: false),
      history: HistoryService(),
      submissions: SubmissionService(enabled: false),
      admin: AdminService(),
      profile: profile,
      favorites: FavoritesService(),
      guide: GuideService(),
      journal: JournalService(),
      places: SupabasePlaceRepository(enabled: false),
    );

Widget _app(ProfileService profile, Widget home) => ServicesScope(
      services: _services(profile),
      child: MaterialApp(home: home),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Hassasiyet profili analizi', () {
    const traceText = '${_h}Pirinç, tuz. Eser miktarda buğday içerebilir.';

    test('varsayılan sıkı profil: eser miktar -> SARI', () {
      expect(_analyze(traceText).status, SafetyStatus.warning);
    });

    test('esnek profil: eser miktar -> AÇIK YEŞİL + not', () {
      final r = _analyze(traceText, profile: _flex);
      expect(r.status, SafetyStatus.likelySafe);
      expect(r.notes.any((n) => n.contains('esnek profil')), isTrue);
      expect(r.traceWords, isNotEmpty);
    });

    test('esnek profil glüten tespitini değiştirmez', () {
      final r = _analyze('${_h}Buğday unu, su, tuz.', profile: _flex);
      expect(r.status, SafetyStatus.danger);
    });

    test('esnek profil: beyan + eser miktar uyarısı -> YEŞİL değil', () {
      final r = _analyze(traceText, profile: _flex, claim: true);
      expect(r.status, SafetyStatus.likelySafe);
    });

    test('esnek profil: uyarısız beyanlı ürün -> YEŞİL', () {
      final r = _analyze('${_h}Pirinç unu, mısır nişastası, tuz.',
          profile: _flex, claim: true);
      expect(r.status, SafetyStatus.safe);
    });

    test('esnek profil: bira mayası yine SARI', () {
      final r = _analyze('${_h}Su, bira mayası, tuz, şeker.', profile: _flex);
      expect(r.status, SafetyStatus.warning);
    });

    test('esnek profil: OFF eser miktar etiketi not olur', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'pirinç, tuz',
        source: AnalysisSource.openFoodFacts,
        traceTags: const ['en:gluten'],
        profile: _flex,
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
  });

  group('ProfileService', () {
    test('varsayılan Sıkı Çölyak', () async {
      final p = ProfileService();
      await p.load();
      expect(p.current, SensitivityProfile.strictCeliac);
    });

    test('onaysız esnek geçiş reddedilir', () async {
      final p = ProfileService();
      await p.load();
      expect(() => p.enableFlexible(consented: false), throwsStateError);
      expect(p.current, SensitivityProfile.strictCeliac);
    });

    test('onaylı esnek geçiş kalıcıdır, sıkıya dönüş onayı siler', () async {
      final p = ProfileService();
      await p.load();
      await p.enableFlexible(consented: true, now: DateTime(2026, 12, 4));

      final reloaded = ProfileService();
      await reloaded.load();
      expect(reloaded.current, _flex);
      expect(reloaded.flexibleConsentAt, DateTime(2026, 12, 4));

      await reloaded.useStrict();
      final again = ProfileService();
      await again.load();
      expect(again.current, SensitivityProfile.strictCeliac);
      expect(again.flexibleConsentAt, isNull);
    });

    test('onay kaydı olmayan esnek değer sıkıya döner', () async {
      SharedPreferences.setMockInitialValues(
          {'sensitivity_profile_v1': 'flexible'});
      final p = ProfileService();
      await p.load();
      expect(p.current, SensitivityProfile.strictCeliac);
    });
  });

  group('Profil ekranı', () {
    testWidgets('esnek geçiş onay kutusu işaretlenmeden yapılamaz',
        (tester) async {
      final profile = ProfileService();
      await profile.load();
      await tester.pumpWidget(_app(profile, const ProfileScreen()));

      await tester.tap(find.text('Esnek'));
      await tester.pumpAndSettle();

      final confirm = find.widgetWithText(FilledButton, 'Esnek profile geç');
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);

      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(profile.current, _flex);
    });

    testWidgets('vazgeçilirse profil değişmez', (tester) async {
      final profile = ProfileService();
      await profile.load();
      await tester.pumpWidget(_app(profile, const ProfileScreen()));

      await tester.tap(find.text('Esnek'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(profile.current, SensitivityProfile.strictCeliac);
    });
  });

  group('Şef kartı', () {
    test('her dil eksiksiz ve kodlar benzersiz', () {
      final codes = chefCardTexts.map((t) => t.code).toList();
      expect(codes.toSet().length, codes.length);
      expect(codes.first, 'tr');
      for (final t in chefCardTexts) {
        for (final field in [
          t.language, t.title, t.intro, t.cannotEatTitle, t.crossTitle,
          t.canEatTitle, t.canEat, t.askMe, t.thanks,
        ]) {
          expect(field.trim(), isNotEmpty, reason: t.code);
        }
        expect(t.cannotEat.length, chefCardTexts.first.cannotEat.length,
            reason: t.code);
        expect(t.cross.length, chefCardTexts.first.cross.length,
            reason: t.code);
      }
    });

    test('bilinmeyen dil kodu Türkçeye düşer', () {
      expect(ChefCardText.byCode('xx').code, 'tr');
      expect(ChefCardText.byCode(null).code, 'tr');
    });

    testWidgets('dil seçimi kartı değiştirir ve hatırlanır', (tester) async {
      final profile = ProfileService();
      await profile.load();
      await tester.pumpWidget(_app(profile, const ChefCardScreen()));
      expect(find.text('Çölyak hastasıyım'), findsOneWidget);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('I have coeliac disease'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Türkçesini göster'), 300,
          scrollable: find.byType(Scrollable).last);
      expect(find.text('Türkçesini göster'), findsOneWidget);
      expect(profile.chefCardLanguage, 'en');
    });
  });
}
