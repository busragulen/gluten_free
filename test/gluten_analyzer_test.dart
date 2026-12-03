import 'package:flutter_test/flutter_test.dart';
import 'package:gluten_free/services/gluten_analyzer.dart';

void main() {
  group('GlutenAnalyzer Çok Dilli ve Güvenlik Testleri', () {
    test('Türkçe doğrudan gluten içeren ürün -> KIRMIZI (danger)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: 'Şeker, buğday unu, bitkisel yağ, kakao, kabartıcılar.',
      );

      expect(result.status, SafetyStatus.danger);
      expect(result.detectedItems, contains('Buğday'));
    });

    test('Almanya menşeli ithal çikolata (Gerstenmalz) -> KIRMIZI (danger)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: 'Zucker, Kakaobutter, Vollmilchpulver, Gerstenmalzextrakt, Emulgator (Sojalecithin).',
      );

      expect(result.status, SafetyStatus.danger);
      expect(result.detectedItems, contains('Arpa Maltı (Gerstenmalz)'));
    });

    test('İngilizce çapraz bulaşma uyarısı -> SARI (warning)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: 'Cocoa mass, sugar, cocoa butter, vanilla extract.',
        tracesText: 'May contain traces of wheat and nuts.',
      );

      expect(result.status, SafetyStatus.warning);
      expect(result.detectedItems.isNotEmpty, true);
    });

    test('Almanca çapraz bulaşma uyarısı (Kann Spuren) -> SARI (warning)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: 'Kakaomasse, Zucker. Kann Spuren von Gluten enthalten.',
      );

      expect(result.status, SafetyStatus.warning);
    });

    test('Şüpheli bileşen (modifiye nişasta) -> SARI (warning)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: 'Su, domates salçası, şeker, modifiye nişasta, tuz.',
      );

      expect(result.status, SafetyStatus.warning);
      expect(result.detectedItems.first, contains('Modifiye Nişasta'));
    });

    test('Boş içindekiler metni (Fail-safe kuralı) -> SARI (warning)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: '   ',
      );

      expect(result.status, SafetyStatus.warning);
    });

    test('"Glutensiz" beyanı olan temiz ürün -> YEŞİL (safe)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: 'Mısır unu, pirinç unu, tuz. Glutensiz ürün.',
      );

      expect(result.status, SafetyStatus.safe);
      expect(result.detectedItems, isEmpty);
    });
    test('Büyük harfli Türkçe OCR metni (İRMİK) -> KIRMIZI (danger)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: 'SU, DURUM BUĞDAYI İRMİĞİ, TUZ, İRMİK.',
      );

      expect(result.status, SafetyStatus.danger);
      expect(result.detectedItems, contains('İrmik (Buğday)'));
    });

    test('Büyük harfli Türkçe çapraz bulaşma (AYNI HATTA / İZ MİKTARDA) -> SARI (warning)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: 'MISIR UNU, TUZ. AYNI HATTA GLUTEN İÇEREN ÜRÜNLER İŞLENMEKTEDİR.',
      );

      expect(result.status, SafetyStatus.warning);
    });

    test('Büyük harfli Almanca/İngilizce OCR (WEIZENMEHL) -> KIRMIZI (danger)', () {
      final result = GlutenAnalyzer.analyze(
        ingredientsText: 'ZUCKER, WEIZENMEHL, PALMFETT.',
      );

      expect(result.status, SafetyStatus.danger);
      expect(result.detectedItems, contains('Buğday Unu (Weizenmehl)'));
    });
  });
}