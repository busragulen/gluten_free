import 'package:flutter_test/flutter_test.dart';
import 'package:gluten_free/services/gluten_analyzer.dart';


const _h = 'İçindekiler: ';

void main() {
  group('Temel tespitler', () {
    test('TR buğday -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '$_hŞeker, buğday unu, bitkisel yağ, kakao, kabartıcılar.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('DE Gerstenmalzextrakt -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Zutaten: Zucker, Kakaobutter, Vollmilchpulver, Gerstenmalzextrakt, Emulgator (Sojalecithin).',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('EN may contain wheat -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredients: Cocoa mass, sugar, cocoa butter, vanilla extract.',
        tracesText: 'May contain traces of wheat and nuts.',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('DE kann spuren gluten -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Zutaten: Kakaomasse, Zucker, Kakaobutter. Kann Spuren von Gluten enthalten.',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('DE spuren satır bölünmüş -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Zutaten: Kakaomasse, Zucker, Kakaobutter.\nKann Spuren von\nWeizen enthalten.',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('modifiye nişasta -> bilgi -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Su, domates salçası, şeker, modifiye nişasta, tuz.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('boş -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '   ',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('glutensiz beyanlı -> YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Mısır unu, pirinç unu, tuz. Glutensiz ürün.',
      );
      expect(r.status, SafetyStatus.safe);
    });
    test('glüten içermez (ü) -> YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Mısır unu, pirinç unu, tuz. Glüten içermez.',
      );
      expect(r.status, SafetyStatus.safe);
    });
    test('İRMİĞİ büyük harf -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'İÇİNDEKİLER: SU, DURUM BUĞDAYI İRMİĞİ, TUZ.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('AYNI HATTA büyük -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'İÇİNDEKİLER: MISIR UNU, TUZ, ŞEKER. AYNI HATTA GLUTEN İÇEREN ÜRÜNLER İŞLENMEKTEDİR.',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('WEIZENMEHL -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'ZUTATEN: ZUCKER, WEIZENMEHL, PALMFETT.',
      );
      expect(r.status, SafetyStatus.danger);
    });
  });

  group('Yanlış YEŞİL vermemeli (kritik)', () {
    test('BUGDAY (ğ düşmüş) -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'ICINDEKILER: SEKER, BUGDAY UNU, BITKISEL YAG.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('CAVDAR -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'ICINDEKILER: CAVDAR UNU, SU, TUZ.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('tireleme -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '$_hŞeker, buğ-\nday unu, kakao.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('glüten içerir -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Mısır nişastası, aroma. Alerjen: glüten içerir.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('ön yüz -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'ÇİKOLATALI GOFRET 40 g NET',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('besin tablosu -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Enerji 520 kcal Yağ 28 g Karbonhidrat 60 g Protein 6 g',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('OFF traces tag -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Kakao kitlesi, şeker, kakao yağı.',
        source: AnalysisSource.openFoodFacts,
        traceTags: ['en:gluten', 'en:nuts'],
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('OFF allergen tag -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Kakao kitlesi, şeker.',
        source: AnalysisSource.openFoodFacts,
        allergenTags: ['en:gluten'],
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('OFF boş metin + tag -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '',
        source: AnalysisSource.openFoodFacts,
        allergenTags: ['en:gluten'],
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('OFF boş metin -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '',
        source: AnalysisSource.openFoodFacts,
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('OFF temiz -> açık yeşil -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Pirinç, tuz.',
        source: AnalysisSource.openFoodFacts,
        labelTags: ['en:gluten-free'],
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('OCR düşük güven -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Mısır unu, tuz, şeker.',
        ocrConfidence: 0.4,
      );
      expect(r.status, SafetyStatus.warning);
    });
  });

  group('Yanlış alarm vermemeli', () {
    test('karabuğday -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Karabuğday unu, su, tuz, maya.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('buckwheat -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredients: Buckwheat flour, water, salt.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('Buchweizenmehl -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Zutaten: Buchweizenmehl, Wasser, Salz.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('blé noir -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingrédients : farine de blé noir, eau, sel.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('grano saraceno -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredienti: farina di grano saraceno, acqua, sale.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('trigo sarraceno -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredientes: harina de trigo sarraceno, agua, sal.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('grano saraceno + grano tenero -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredienti: farina di grano saraceno, '
            'farina di grano tenero, acqua.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('trigo duro -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredientes: sémola de trigo duro, agua.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('maltodekstrin -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '$_hŞeker, maltodekstrin, kakao, aroma verici.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('maltitol -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredients: Maltitol, cocoa butter, cocoa mass.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('goats milk -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredients: Pasteurised goats milk, salt, cultures.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('arpacık soğan -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Arpacık soğan, su, sirke, tuz.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('granoturco -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredienti: Granoturco, olio di semi, sale.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('durum kelimesi -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Mısır unu, tuz, şeker. Alerji durumunda doktora danışınız.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('glükoz şurubu (buğday) -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '$_hŞeker, glukoz şurubu (buğday), kakao yağı.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('wheat glucose syrup -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredients: sugar, wheat glucose syrup, cocoa butter.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('Weizenglukosesirup -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Zutaten: Zucker, Weizenglukosesirup, Kakaobutter.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('buğday unu + glükoz ayrı -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Buğday unu, glukoz şurubu, şeker.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('buğday unu ve glükoz -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Buğday unu ve glukoz şurubu, şeker.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('fındık izi -> uyarı yok -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Mısır unu, şeker, tuz. Eser miktarda fındık içerebilir.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('Made in Austria -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredients: rice, sugar, salt. Made in Austria.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('belirsiz iz -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Pirinç, tuz, şeker. Aynı hatta başka ürünler de üretilmektedir.',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('bira mayası -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Pirinç unu, bira mayası, tuz.',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('yulaf -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Yulaf ezmesi, bal, tuz.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('glutensiz yulaf -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Glutensiz yulaf ezmesi, bal, tuz. Glutensizdir.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('glutensiz değildir -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Pirinç, tuz, şeker. Bu ürün glutensiz değildir.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('virgülsüz OCR içerebilir -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'İÇİNDEKİLER MISIR UNU BUĞDAY UNU ŞEKER TUZ KAKAO VANİLİN FINDIK İÇEREBİLİR',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('gluten free (en) -> YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredients: rice flour, potato starch, salt. Gluten free.',
      );
      expect(r.status, SafetyStatus.safe);
    });
    test('sans gluten -> YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingrédients : farine de riz, sel. Sans gluten.',
      );
      expect(r.status, SafetyStatus.safe);
    });
    test('senza glutine + farina -> YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredienti: farina di riso, sale. Senza glutine.',
      );
      expect(r.status, SafetyStatus.safe);
    });
    test('Schmalz -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Zutaten: Schweineschmalz, Salz, Zwiebeln.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('malt aroması -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Mısır, şeker, malt aroması, tuz.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('Gerstenmalz arada -> KIRMIZI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Zutaten: Reis, Zucker, Gerstenmalz, Salz.',
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('may contain\\nwheat -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredients: rice, sugar, salt.\nMay contain\ntraces of wheat.',
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('trigonella -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Ingredientes: arroz, sal, trigonella.',
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
  });

  group('Ayrıntılar', () {
    test('Almanca etikette Türkçe karşılık gösterilir', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Zutaten: Zucker, Gerstenmalzextrakt, Kakaobutter.',
      );
      expect(r.detectedItems.single, contains('Arpa'));
    });

    test('Muafiyet uygulanınca bilgi notu eklenir', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '$_hŞeker, glukoz şurubu (buğday), kakao yağı.',
      );
      expect(r.status, SafetyStatus.likelySafe);
      expect(r.notes, isNotEmpty);
    });

    test('Open Food Facts verisi asla YEŞİL olmaz', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Pirinç, tuz. Glutensiz.',
        source: AnalysisSource.openFoodFacts,
        labelTags: ['en:gluten-free'],
      );
      expect(r.status, SafetyStatus.likelySafe);
    });

    test('Normalizasyon: Türkçe ve aksanlı harfler sadeleşir', () {
      expect(GlutenAnalyzer.normalize('BUĞDAY İRMİĞİ Çavdar Blé'),
          'bugday irmigi cavdar ble');
      expect(GlutenAnalyzer.normalize('buğ-\nday'), 'bugday');
    });
  });

  group('Doğrulanmış kayıt ve canlı tarama', () {
    test('doğrulanmış + beyan -> YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Pirinç unu, tuz, şeker.',
        source: AnalysisSource.verified,
        glutenFreeClaim: true,
      );
      expect(r.status, SafetyStatus.safe);
    });
    test('doğrulanmış beyansız -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Pirinç unu, tuz, şeker.',
        source: AnalysisSource.verified,
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('doğrulanmış kayıtta başlık aranmaz', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Buğday unu, şeker.',
        source: AnalysisSource.verified,
      );
      expect(r.status, SafetyStatus.danger);
    });
    test('doğrulanmış iz uyarısı -> SARI', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Pirinç, şeker.',
        tracesText: 'Eser miktarda gluten içerebilir.',
        source: AnalysisSource.verified,
      );
      expect(r.status, SafetyStatus.warning);
    });
    test('doğrulanmış beyan + yulaf -> AÇIK YEŞİL', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: 'Yulaf ezmesi, bal.',
        source: AnalysisSource.verified,
        glutenFreeClaim: true,
      );
      expect(r.status, SafetyStatus.likelySafe);
    });
    test('içindekiler listesi algılama', () {
      expect(
          GlutenAnalyzer.looksLikeIngredientList(
              'İçindekiler: mısır unu, şeker, tuz, kakao, vanilin.'),
          isTrue);
      expect(GlutenAnalyzer.looksLikeIngredientList('İçindekiler: mısır unu'),
          isFalse);
      expect(
          GlutenAnalyzer.looksLikeIngredientList(
              'mısır unu şeker tuz kakao vanilin aroma'),
          isFalse);
    });
    test('fotoğrafta işaretlenecek kelimeler', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '$_hŞeker, BUĞDAY UNU, kakao. Eser miktarda çavdar içerebilir.',
      );
      expect(r.flaggedWords, contains('bugday'));
      expect(GlutenAnalyzer.wordsOf('BUĞDAY,'), ['bugday']);
    });
    test('iz kelimeleri SARI sonuçta döner', () {
      final r = GlutenAnalyzer.analyze(
        ingredientsText: '${_h}Pirinç, şeker, tuz. Eser miktarda çavdar içerebilir.',
      );
      expect(r.status, SafetyStatus.warning);
      expect(r.traceWords, contains('cavdar'));
    });
  });
}
