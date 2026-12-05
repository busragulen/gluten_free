import 'flour_converter.dart';
import 'gluten_analyzer.dart';

// tarifte bulunan glütenli malzeme ve önerisi
class RecipeHit {
  final int line;
  final String original;
  final String ingredient;
  final String suggestion;
  // hazır ürün; ambalajında "glutensiz" yazanı seçmek gerekir
  final bool labelCheck;
  final double? grams;
  final FlourConversion? flour;

  const RecipeHit({
    required this.line,
    required this.original,
    required this.ingredient,
    required this.suggestion,
    this.labelCheck = false,
    this.grams,
    this.flour,
  });
}

class RecipeConversion {
  final List<RecipeHit> hits;
  final String convertedText;
  const RecipeConversion(this.hits, this.convertedText);
}

class _Rule {
  final String ingredient;
  final String suggestion;
  final bool labelCheck;
  // kelime listesinde i. kelimeden başlayan eşleşme
  final bool Function(List<String> w, int i) match;

  const _Rule(this.ingredient, this.suggestion, this.match,
      {this.labelCheck = false});
}

bool _starts(String w, String key) => w.startsWith(key);
String? _prev(List<String> w, int i) => i > 0 ? w[i - 1] : null;
String? _next(List<String> w, int i) => i + 1 < w.length ? w[i + 1] : null;

class RecipeConverter {
  // tek başına "un" glütensiz bir unu anlatıyorsa atlanır
  static const _gfFlourWords = {
    'pirinc', 'misir', 'karabugday', 'nohut', 'badem', 'glutensiz', 'patates',
    'tapyoka', 'kestane', 'mercimek', 'keten', 'hindistancevizi', 'findik',
    'kinoa', 'teff', 'sorgum', 'dari', 'amarant', 'muz', 'galeta',
  };

  static const _gfStarch = {'misir', 'patates', 'pirinc', 'tapyoka'};

  static final _rules = <_Rule>[
    _Rule('Galeta unu',
        'Glutensiz galeta unu, ezilmiş glutensiz mısır gevreği veya mısır unu',
        (w, i) => _starts(w[i], 'galeta')),
    _Rule('İrmik', 'Mısır irmiği (polenta) veya glutensiz pirinç irmiği',
        (w, i) =>
            _starts(w[i], 'irmi') &&
            !{'misir', 'pirinc'}.contains(_prev(w, i))),
    _Rule('Bulgur', 'Karabuğday (greçka), kinoa veya pirinç',
        (w, i) => _starts(w[i], 'bulgur')),
    _Rule('Kuskus', 'Pirinç veya kinoa', (w, i) => _starts(w[i], 'kuskus')),
    _Rule('Şehriye', 'Glutensiz şehriye veya pirinç şehriyesi',
        (w, i) => _starts(w[i], 'sehriye'),
        labelCheck: true),
    _Rule('Makarna', 'Glutensiz makarna (pirinç, mısır veya mercimek)',
        (w, i) => _starts(w[i], 'makarna') || _starts(w[i], 'eriste'),
        labelCheck: true),
    _Rule('Yufka / hamur',
        'Glutensiz hazır yufka ya da un dönüştürücüdeki börek karışımıyla '
            'hazırlanan hamur',
        (w, i) =>
            _starts(w[i], 'yufka') ||
            _starts(w[i], 'milfoy') ||
            _starts(w[i], 'lavas') ||
            _starts(w[i], 'baklavalik'),
        labelCheck: true),
    _Rule('Ekmek', 'Glutensiz ekmek (ekmek içi veya kırıntısı da)',
        (w, i) => w[i] == 'ekmek' || w[i] == 'ekmegi',
        labelCheck: true),
    _Rule('Bisküvi / kraker', 'Glutensiz bisküvi veya kraker',
        (w, i) =>
            _starts(w[i], 'biskuvi') ||
            _starts(w[i], 'kraker') ||
            _starts(w[i], 'petibor'),
        labelCheck: true),
    _Rule('Kadayıf', 'Glutensiz kadayıf', (w, i) => _starts(w[i], 'kadayif'),
        labelCheck: true),
    _Rule('Tarhana', 'Glutensiz tarhana', (w, i) => _starts(w[i], 'tarhana'),
        labelCheck: true),
    _Rule('Yulaf',
        'Sertifikalı glutensiz yulaf (profilinize uygunsa) veya kinoa gevreği',
        (w, i) => _starts(w[i], 'yulaf'),
        labelCheck: true),
    _Rule('Arpa', 'Pirinç veya karabuğday', (w, i) => w[i] == 'arpa'),
    _Rule('Çavdar', 'Karabuğday unu veya glutensiz un karışımı',
        (w, i) => _starts(w[i], 'cavdar')),
    _Rule('Soya sosu', 'Glutensiz soya sosu (tamari)',
        (w, i) => w[i] == 'soya' && (_next(w, i)?.startsWith('sos') ?? false),
        labelCheck: true),
    _Rule('Malt', 'Malt yerine pekmez veya bal', (w, i) => _starts(w[i], 'malt')),
    _Rule('Bira', 'Glutensiz bira', (w, i) => w[i] == 'bira' || w[i] == 'birasi',
        labelCheck: true),
    _Rule('Buğday nişastası', 'Mısır veya patates nişastası',
        (w, i) =>
            _starts(w[i], 'nisasta') &&
            !_gfStarch.contains(_prev(w, i))),
    _Rule('Kabartma tozu', 'Glutensiz kabartma tozu',
        (w, i) => w[i] == 'kabartma', labelCheck: true),
    _Rule('Bulyon / hazır çorba', 'Glutensiz bulyon veya ev yapımı et suyu',
        (w, i) =>
            _starts(w[i], 'bulyon') ||
            (_starts(w[i], 'tablet') &&
                {'suyu', 'et', 'tavuk', 'sebze'}.contains(_prev(w, i))) ||
            (w[i] == 'hazir' && (_next(w, i)?.startsWith('corba') ?? false)),
        labelCheck: true),
    _Rule('Hazır sos / çeşni', 'Ambalajında "glutensiz" yazan sos veya çeşni',
        (w, i) =>
            _starts(w[i], 'cesni') ||
            (w[i] == 'hazir' && (_next(w, i)?.startsWith('sos') ?? false)),
        labelCheck: true),
  ];

  static final _amount = RegExp(
    r'(\d+(?:[.,]\d+)?(?:\s*/\s*\d+)?|yarim|bir|iki|uc|dort|bes|alti|yedi|sekiz|dokuz|on)'
    r'(\s+bucuk)?\s*'
    r'(kg|kilo|gr|gram|g|su bardagi|bardak|sb|yemek kasigi|yk|tatli kasigi|cay kasigi)\b',
  );

  static const _words = {
    'yarim': 0.5, 'bir': 1.0, 'iki': 2.0, 'uc': 3.0, 'dort': 4.0, 'bes': 5.0,
    'alti': 6.0, 'yedi': 7.0, 'sekiz': 8.0, 'dokuz': 9.0, 'on': 10.0,
  };

  // satırdaki ilk miktarı grama çevirir ("2 su bardağı", "250 gr", "1 buçuk sb")
  static double? gramsIn(String line) {
    final m = _amount.firstMatch(GlutenAnalyzer.normalize(line));
    if (m == null) return null;
    final rawNum = m[1]!;
    double? n = _words[rawNum];
    if (n == null) {
      if (rawNum.contains('/')) {
        final parts = rawNum.split('/');
        final a = double.tryParse(parts[0].trim());
        final b = double.tryParse(parts[1].trim());
        if (a == null || b == null || b == 0) return null;
        n = a / b;
      } else {
        n = double.tryParse(rawNum.replaceAll(',', '.'));
      }
    }
    if (n == null || n <= 0) return null;
    if (m[2] != null) n += 0.5;
    final per = switch (m[3]!) {
      'kg' || 'kilo' => 1000.0,
      'gr' || 'gram' || 'g' => 1.0,
      'su bardagi' || 'bardak' || 'sb' => FlourConverter.gramsPerCup,
      'yemek kasigi' || 'yk' => FlourConverter.gramsPerTablespoon,
      'tatli kasigi' => 5.0,
      _ => 3.0,
    };
    return n * per;
  }

  static bool _isWheatFlour(List<String> w, int i) {
    if (w[i] != 'un' && w[i] != 'unu' && w[i] != 'unun') return false;
    final prev = _prev(w, i);
    return prev == null || !_gfFlourWords.contains(prev);
  }

  static List<String> _wordsOf(String line) =>
      RegExp(r'[a-z0-9]+').allMatches(GlutenAnalyzer.normalize(line))
          .map((m) => m[0]!)
          .toList();

  static RecipeConversion convert(
    String recipe, {
    RecipeType type = RecipeType.cake,
    FlourSource source = FlourSource.blend,
    SingleFlour single = SingleFlour.rice,
    bool readyMixHasXanthan = true,
  }) {
    final lines = recipe.split('\n');
    final hits = <RecipeHit>[];
    final out = <String>[];
    // aynı malzeme tarif adımlarında tekrar geçince yeniden listelenmez
    final reported = <String>{};

    for (var li = 0; li < lines.length; li++) {
      final original = lines[li];
      final w = _wordsOf(original);
      final lineHits = <RecipeHit>[];
      final seen = <String>{};

      for (var i = 0; i < w.length; i++) {
        if (_isWheatFlour(w, i) && seen.add('Un')) {
          final grams = gramsIn(original);
          if (grams == null && !reported.add('Un')) continue;
          reported.add('Un');
          final conversion = grams == null
              ? null
              : FlourConverter.convert(grams, type,
                  source: source,
                  single: single,
                  readyMixHasXanthan: readyMixHasXanthan);
          lineHits.add(RecipeHit(
            line: li,
            original: original.trim(),
            ingredient: 'Un',
            suggestion: conversion == null
                ? 'Aynı miktar glutensiz un karışımı (oranlar için un '
                    'dönüştürücüye bakın)'
                : _flourText(conversion),
            grams: grams,
            flour: conversion,
          ));
          continue;
        }
        for (final r in _rules) {
          if (!seen.contains(r.ingredient) && r.match(w, i)) {
            seen.add(r.ingredient);
            if (!reported.add(r.ingredient)) continue;
            lineHits.add(RecipeHit(
              line: li,
              original: original.trim(),
              ingredient: r.ingredient,
              suggestion: r.suggestion,
              labelCheck: r.labelCheck,
            ));
          }
        }
      }

      hits.addAll(lineHits);
      if (lineHits.isEmpty) {
        out.add(original);
      } else {
        out.add('${original.trimRight()}  →  '
            '${lineHits.map((h) => h.suggestion).join('; ')}');
      }
    }
    return RecipeConversion(hits, out.join('\n'));
  }

  static String _flourText(FlourConversion c) {
    String fmt(FlourLine l) =>
        '${FlourConverter.formatGrams(l.grams)} ${l.name.toLowerCase()}';
    final flours = c.flours.map(fmt).join(', ');
    if (c.additives.isEmpty) return flours;
    return '$flours + ${c.additives.map(fmt).join(', ')}';
  }
}
