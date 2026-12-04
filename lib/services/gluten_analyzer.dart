
library;

enum SafetyStatus {
  safe,

  likelySafe,

  warning,

  danger,
}

// sıkı çölyak varsayılandır; esnek profil yalnızca eser miktar / çapraz
// bulaşma uyarılarını sarı yerine not olarak gösterir, glüten tespitini değiştirmez
enum SensitivityProfile { strictCeliac, flexible }

enum AnalysisSource {
  ocr,
  openFoodFacts,
  // ekip tarafından doğrulanmış kayıt
  verified,
}

class AnalysisResult {
  final SafetyStatus status;
  final String title;
  final String summary;

  final List<String> detectedItems;

  final List<String> notes;

  // fotoğrafta işaretlenecek kelimeler (normalize edilmiş)
  final Set<String> flaggedWords;
  final Set<String> traceWords;

  const AnalysisResult({
    required this.status,
    required this.title,
    required this.summary,
    required this.detectedItems,
    this.notes = const [],
    this.flaggedWords = const {},
    this.traceWords = const {},
  });
}

enum _Family { wheat, barley, rye, oats, other }

enum _Mode {
  prefix,

  exact,

  substring,
}

class _Rule {
  final String key;
  final String label;
  final _Family family;
  final _Mode mode;
  final List<String> exceptions;

  const _Rule(
    this.key,
    this.label,
    this.family, {
    this.mode = _Mode.prefix,
    this.exceptions = const [],
  });

  bool matches(String token) => switch (mode) {
        _Mode.prefix =>
          token.startsWith(key) && !exceptions.any(token.startsWith),
        _Mode.exact => token == key,
        _Mode.substring =>
          token.contains(key) && !exceptions.any(token.contains),
      };
}

class _Token {
  final String text;
  final int start;
  const _Token(this.text, this.start);
}

class _GrainHit {
  final String label;
  final _Family family;
  final String token;
  const _GrainHit(this.label, this.family, this.token);
}

class GlutenAnalyzer {
  static const List<String> _maltExceptions = [
    'maltodekstrin', 'maltodextrin', 'maltodestrin', 'maltitol', 'maltit',
    'maltoz', 'maltose', 'maltol',
  ];

  static const List<_Rule> _rules = [
    // Türkçe
    _Rule('bugday', 'Buğday', _Family.wheat),
    _Rule('arpa', 'Arpa', _Family.barley, exceptions: ['arpacik']),
    _Rule('cavdar', 'Çavdar', _Family.rye),
    _Rule('malt', 'Malt (Arpa)', _Family.barley, exceptions: _maltExceptions),
    _Rule('irmik', 'İrmik (Buğday)', _Family.wheat),
    _Rule('irmig', 'İrmik (Buğday)', _Family.wheat),
    _Rule('bulgur', 'Bulgur (Buğday)', _Family.wheat),
    _Rule('kuskus', 'Kuskus (Buğday)', _Family.wheat),
    _Rule('siyez', 'Siyez Buğdayı', _Family.wheat),
    _Rule('karakilcik', 'Karakılçık Buğdayı', _Family.wheat),
    _Rule('kavilca', 'Kavılca Buğdayı', _Family.wheat),
    _Rule('firik', 'Firik (Buğday)', _Family.wheat),
    _Rule('galeta', 'Galeta Unu (Buğday)', _Family.wheat),
    _Rule('tritikale', 'Tritikale', _Family.wheat),
    _Rule('seitan', 'Seitan (Buğday Glüteni)', _Family.wheat),
    _Rule('yulaf', 'Yulaf', _Family.oats),

    // İngilizce
    _Rule('wheat', 'Buğday (wheat)', _Family.wheat),
    _Rule('barley', 'Arpa (barley)', _Family.barley),
    _Rule('rye', 'Çavdar (rye)', _Family.rye),
    _Rule('semolina', 'İrmik (semolina)', _Family.wheat),
    _Rule('spelt', 'Kılçıksız Buğday (spelt)', _Family.wheat),
    _Rule('couscous', 'Kuskus (couscous)', _Family.wheat),
    _Rule('kamut', 'Kamut Buğdayı', _Family.wheat),
    _Rule('freekeh', 'Firik (freekeh)', _Family.wheat),
    _Rule('triticale', 'Tritikale', _Family.wheat),
    _Rule('einkorn', 'Siyez (einkorn)', _Family.wheat),
    _Rule('emmer', 'Gernik Buğdayı (emmer)', _Family.wheat),
    _Rule('oat', 'Yulaf (oat)', _Family.oats),

    // Almanca 
    _Rule('weizen', 'Buğday (Weizen)', _Family.wheat,
        mode: _Mode.substring, exceptions: ['buchweizen']),
    _Rule('gerst', 'Arpa (Gerste)', _Family.barley, mode: _Mode.substring),
    _Rule('malz', 'Malt (Malz)', _Family.barley,
        mode: _Mode.substring, exceptions: ['schmalz']),
    _Rule('roggen', 'Çavdar (Roggen)', _Family.rye, mode: _Mode.substring),
    _Rule('dinkel', 'Kılçıksız Buğday (Dinkel)', _Family.wheat,
        mode: _Mode.substring),
    _Rule('grunkern', 'Kılçıksız Buğday (Grünkern)', _Family.wheat,
        mode: _Mode.substring),
    _Rule('hafer', 'Yulaf (Hafer)', _Family.oats, mode: _Mode.substring),

    // Fransızca
    _Rule('ble', 'Buğday (blé)', _Family.wheat, mode: _Mode.exact),
    _Rule('froment', 'Buğday (froment)', _Family.wheat),
    _Rule('orge', 'Arpa (orge)', _Family.barley, exceptions: ['orgeat']),
    _Rule('seigle', 'Çavdar (seigle)', _Family.rye),
    _Rule('epeautre', 'Kılçıksız Buğday (épeautre)', _Family.wheat),
    _Rule('avoine', 'Yulaf (avoine)', _Family.oats),

    // İtalyanca
    _Rule('frumento', 'Buğday (frumento)', _Family.wheat),
    _Rule('grano', 'Buğday (grano)', _Family.wheat, mode: _Mode.exact),
    _Rule('orzo', 'Arpa (orzo)', _Family.barley),
    _Rule('segale', 'Çavdar (segale)', _Family.rye),
    _Rule('farro', 'Kılçıksız Buğday (farro)', _Family.wheat),
    _Rule('avena', 'Yulaf (avena)', _Family.oats),

    // İspanyolca
    _Rule('trigo', 'Buğday (trigo)', _Family.wheat, exceptions: ['trigonel']),
    _Rule('cebada', 'Arpa (cebada)', _Family.barley),
    _Rule('centeno', 'Çavdar (centeno)', _Family.rye),

    // Felemenkçe
    _Rule('tarwe', 'Buğday (tarwe)', _Family.wheat),
    _Rule('rogge', 'Çavdar (rogge)', _Family.rye),
    _Rule('haver', 'Yulaf (haver)', _Family.oats),
  ];


  // tahıl kelimesi + bu kelime = karabuğday (glütensiz)
  static const Map<String, String> _buckwheatQualifiers = {
    'ble': 'noir',
    'grano': 'saraceno',
    'trigo': 'sarraceno',
  };

  static const List<String> _exemptHeads = [
    'glukoz', 'glikoz', 'glucose', 'glukose', 'glucosio', 'glucosa',
    'isoglukoz', 'isoglucose', 'dekstroz', 'dextrose', 'dextrosio', 'dextrosa',
    'maltodekstrin', 'maltodextrin', 'maltodestrin', 'fruktoz', 'fructose',
    'alkol', 'alcohol', 'alkohol', 'etanol', 'ethanol', 'distil', 'destil',
  ];


  static const List<String> _grainProductWords = [
    'un', 'unu', 'unlu', 'flour', 'mehl', 'farine', 'farina', 'harina', 'meel',
    'irmik', 'irmig', 'semolina', 'gries', 'kepek', 'bran', 'kleie', 'germ',
    'rusey', 'protein', 'gluten', 'nisasta', 'starch', 'starke', 'amidon',
    'amido', 'almidon', 'ozut', 'extract', 'ekstrakt', 'yarma', 'ekmek',
    'bread', 'biskuvi', 'biscuit', 'gofret', 'wafer', 'makarna', 'pasta',
    'kraker', 'cracker',
  ];

  static const Set<_Family> _exemptableFamilies = {
    _Family.wheat,
    _Family.barley,
  };

  static final RegExp _itemSeparator = RegExp(
      r'[,;:]|\b(?:ve|veya|and|or|und|oder|et|ou|e|o|y|en|of)\b');

  
  static const List<String> _tracePatternsLeading = [
    'eser miktar', 'iz miktar', 'may contain', 'traces of', 'trace of',
    'in a factory', 'in a facility', 'on shared', 'on the same',
    'shared equipment', 'same equipment', 'same line', 'same production',
    'kann spuren', 'spuren von', 'peut contenir', 'traces de',
    'traces eventuelles', 'puo contenere', 'tracce di', 'puede contener',
    'trazas de', 'kan sporen', 'sporen van',
  ];

  static const List<String> _tracePatternsTrailing = [
    'icerebilir', 'bulunabilir', 'ayni hat', 'ayni tesis', 'ayni uretim',
    'ayni fabrika', 'ayni ortam',
  ];

  static const List<String> _otherAllergens = [
    'findik', 'fistik', 'ceviz', 'badem', 'kaju', 'antep', 'sert kabuk',
    'kabuklu', 'sut', 'laktoz', 'yumurta', 'soya', 'susam', 'hardal',
    'kereviz', 'balik', 'yumusakca', 'lupen', 'lupin', 'sulfit', 'kukurt',
    'nut', 'hazelnut', 'peanut', 'almond', 'walnut', 'cashew', 'pistachio',
    'pecan', 'milk', 'lactose', 'egg', 'soy', 'sesame', 'mustard', 'celery',
    'fish', 'crustacean', 'mollus', 'sulphite', 'sulfite', 'nuss', 'nusse',
    'haselnuss', 'erdnuss', 'mandel', 'milch', 'soja', 'sesam', 'senf',
    'sellerie', 'fisch', 'krebstier', 'lait', 'oeuf', 'moutarde', 'arachide',
    'noisette', 'amande', 'noix', 'celeri', 'poisson', 'latte', 'uova',
    'uovo', 'soia', 'nocciol', 'arachid', 'mandorl', 'senape', 'leche',
    'huevo', 'cacahuete', 'avellana', 'almendra', 'mostaza', 'pescado',
    'noten', 'pinda', 'melk', 'ei', 'eieren',
  ];

  static const List<String> _ingredientHeaders = [
    'icindekiler', 'bilesen', 'ingredient', 'zutat', 'sastojci', 'skladnik',
    'sklad', 'ingredienser',
  ];

  static const List<List<String>> _suspicious = [
    ['bira mayasi', 'Bira Mayası (arpa kalıntısı taşıyabilir)'],
    ['brewer s yeast', "Bira Mayası (brewer's yeast)"],
    ['brewers yeast', "Bira Mayası (brewer's yeast)"],
    ['bierhefe', 'Bira Mayası (Bierhefe)'],
    ['levure de biere', 'Bira Mayası (levure de bière)'],
  ];

  static const List<List<String>> _infoNotes = [
    [
      'modifiye nisasta',
      'Modifiye nişasta: Türkiye ve AB etiketlerinde buğday kaynaklıysa bunun '
          'yazılması zorunludur. AB dışı ithal üründe kaynağı kontrol edin.'
    ],
    [
      'modified starch',
      'Modified starch: AB etiketlerinde buğday kaynaklıysa yazılması '
          'zorunludur. AB dışı ürünlerde kaynağı kontrol edin.'
    ],
    [
      'maya ozutu',
      'Maya özütü: Genellikle glüten içermez; bira mayası kaynaklı olabilir.'
    ],
    [
      'yeast extract',
      'Yeast extract (maya özütü): Genellikle glüten içermez; bira mayası '
          'kaynaklı olabilir.'
    ],
    [
      'soya sos',
      'Soya sosu: Buğday içeriyorsa etikette yazması zorunludur.'
    ],
    [
      'soy sauce',
      'Soy sauce: Buğday içeriyorsa etikette yazması zorunludur.'
    ],
  ];

  static const Set<String> _offGlutenTags = {
    'en:gluten', 'en:wheat', 'en:barley', 'en:rye', 'en:oats', 'en:spelt',
    'en:kamut',
  };
  static const Set<String> _offGlutenFreeLabels = {
    'en:no-gluten', 'en:gluten-free', 'en:crossed-grain-symbol',
  };

  static const double ocrConfidenceThreshold = 0.6;

  static const Map<String, String> _charMap = {
    'ı': 'i', 'ğ': 'g', 'ç': 'c', 'ş': 's', 'ö': 'o', 'ü': 'u',
    'â': 'a', 'î': 'i', 'û': 'u', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'à': 'a', 'á': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ô': 'o', 'ó': 'o',
    'ò': 'o', 'õ': 'o', 'ù': 'u', 'ú': 'u', 'í': 'i', 'ì': 'i', 'ï': 'i',
    'ñ': 'n', 'ß': 'ss', 'œ': 'oe', 'æ': 'ae', 'ø': 'o', '̇': '',
    '’': "'", '‘': "'", '‐': '-', '‑': '-', '–': '-', '\r': '',
  };

  static String normalize(String text) {
    final lower = text.replaceAll('İ', 'i').replaceAll('I', 'i').toLowerCase();
    final sb = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      sb.write(_charMap[ch] ?? ch);
    }
    return sb
        .toString()
        .replaceAllMapped(RegExp(r'([a-z])-[ \t]*\n[ \t]*([a-z])'),
            (m) => '${m[1]}${m[2]}')
        .trim();
  }

  static List<_Token> _tokens(String text) => RegExp(r'[a-z0-9]+')
      .allMatches(text)
      .map((m) => _Token(m[0]!, m.start))
      .toList();

  static bool _startsWithAny(String token, List<String> keys) =>
      keys.any(token.startsWith);

  static List<String> wordsOf(String raw) =>
      _tokens(normalize(raw)).map((t) => t.text).toList();

  // canlı taramada otomatik çekim için: başlık + yeterli kelime
  static bool looksLikeIngredientList(String raw, {int minWords = 5}) {
    final tokens = _tokens(normalize(raw));
    final i =
        tokens.indexWhere((t) => _startsWithAny(t.text, _ingredientHeaders));
    return i != -1 && tokens.length - i - 1 >= minWords;
  }


  static bool _isPositiveGlutenToken(List<_Token> tokens, int i) {
    final t = tokens[i].text;
    if (!(t.startsWith('gluten') || t.startsWith('glutine'))) return false;
    if (_startsWithAny(t, const ['glutensiz', 'glutenfrei', 'glutenvrij',
        'glutenfri', 'glutenfree'])) {
      return false;
    }
    final next = i + 1 < tokens.length ? tokens[i + 1].text : '';
    final prev = i > 0 ? tokens[i - 1].text : '';
    if (const ['free', 'icermez', 'yoktur', 'yok', 'frei'].contains(next)) {
      return false;
    }
    if (const ['sans', 'senza', 'sin', 'without', 'no', 'ohne', 'zonder']
        .contains(prev)) {
      return false;
    }
    return true;
  }

  static List<_GrainHit> _findGrains(
    String text, {
    bool applyExemptions = true,
    List<String>? notes,
  }) {
    final hits = <_GrainHit>[];
    for (final item in text.split(_itemSeparator)) {
      final tokens = _tokens(item);
      if (tokens.isEmpty) continue;

      final hasExemptHead = tokens.any((t) => _exemptHeads
          .any((h) => t.text.startsWith(h) || t.text.contains(h)));
      final hasGrainProduct = tokens.any((t) =>
          _grainProductWords.contains(t.text) ||
          _startsWithAny(t.text, const [
            'flour', 'farin', 'harin', 'semolin', 'nisasta', 'starch',
            'amid', 'almid', 'protein', 'kepek', 'ekmek', 'biskuvi', 'gofret',
            'makarna', 'kraker',
          ]) ||
          (t.text.length > 6 &&
              const ['mehl', 'starke', 'gries', 'kleie', 'brot']
                  .any(t.text.contains)));

      for (var i = 0; i < tokens.length; i++) {
        final tok = tokens[i].text;

        if (_isPositiveGlutenToken(tokens, i)) {
          hits.add(_GrainHit('Glüten', _Family.other, tok));
          continue;
        }

        for (final rule in _rules) {
          if (!rule.matches(tok)) continue;
          // "blé noir", "grano saraceno", "trigo sarraceno" = karabuğday
          final buckwheatWord = _buckwheatQualifiers[rule.key];
          if (buckwheatWord != null &&
              i + 1 < tokens.length &&
              tokens[i + 1].text == buckwheatWord) {
            break;
          }
          if (applyExemptions &&
              _exemptableFamilies.contains(rule.family) &&
              hasExemptHead &&
              !hasGrainProduct) {
            notes?.add('"${item.trim()}": Buğday/arpa bazlı glükoz şurubu, '
                'dekstroz, maltodekstrin ve damıtılmış alkol yasal olarak '
                'glüten kaynağı sayılmaz.');
            break;
          }
          final label = (rule.mode == _Mode.substring && tok != rule.key)
              ? '${rule.label} – "$tok"'
              : rule.label;
          hits.add(_GrainHit(label, rule.family, tok));
          break;
        }
      }
    }
    return hits;
  }

  static bool _hasGlutenFreeClaim(String text) {
    final tokens = _tokens(text);
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i].text;
      final next = i + 1 < tokens.length ? tokens[i + 1].text : '';
      final prev = i > 0 ? tokens[i - 1].text : '';
      if (_startsWithAny(t, const ['glutensiz', 'glutenfrei', 'glutenvrij',
          'glutenfri', 'glutenfree'])) {
        if (next != 'degil' && next != 'degildir') return true;
      }
      if ((t == 'gluten' || t == 'glutine') &&
          (const ['free', 'icermez', 'yoktur'].contains(next) ||
              const ['sans', 'senza', 'sin', 'without', 'zonder']
                  .contains(prev))) {
        return true;
      }
    }
    return false;
  }

  static ({String main, List<String> traces}) _splitTraces(String text) {
    final main = StringBuffer();
    final traces = <String>[];

    final segments = <({String text, String term})>[];
    var start = 0;
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (c == '.' || c == ';' || c == '\n') {
        segments.add((text: text.substring(start, i), term: c));
        start = i + 1;
      }
    }
    segments.add((text: text.substring(start), term: ''));

    var continueTrace = false;
    for (final seg in segments) {
      final s = seg.text;
      if (continueTrace) {
        continueTrace = false;
        if (!_tokens(s).any((t) => _startsWithAny(t.text, _ingredientHeaders))) {
          traces[traces.length - 1] = '${traces.last} $s';
          continue;
        }
      }

      var idx = -1;
      var patternEnd = -1;
      for (final p in _tracePatternsLeading) {
        final j = s.indexOf(p);
        if (j != -1 && (idx == -1 || j < idx)) {
          idx = j;
          patternEnd = j + p.length;
        }
      }
      for (final p in _tracePatternsTrailing) {
        final j = s.indexOf(p);
        if (j == -1) continue;

        var clauseStart = s.lastIndexOf(RegExp(r'[,:]'), j) + 1;
        final before =
            _tokens(s.substring(0, j)).where((t) => t.start >= clauseStart);
        if (before.length > 6) {
          clauseStart = before.elementAt(before.length - 6).start;
        }
        if (idx == -1 || clauseStart < idx) {
          idx = clauseStart;
          patternEnd = j + p.length;
        }
      }

      if (idx == -1) {
        main.write(' $s');
        continue;
      }
      main.write(' ${s.substring(0, idx)}');
      traces.add(s.substring(idx));

      final after = s.substring(patternEnd);
      if (seg.term == '\n' && _tokens(after).length <= 2) {
        continueTrace = true;
      }
    }
    return (main: main.toString(), traces: traces);
  }

  static AnalysisResult analyze({
    required String ingredientsText,
    String tracesText = '',
    AnalysisSource source = AnalysisSource.ocr,
    double? ocrConfidence,
    List<String> allergenTags = const [],
    List<String> traceTags = const [],
    List<String> labelTags = const [],
    bool glutenFreeClaim = false,
    SensitivityProfile profile = SensitivityProfile.strictCeliac,
  }) {
    final text = normalize(ingredientsText);
    final notes = <String>[];

    final split = _splitTraces(text);
    final traceSegments = [
      ...split.traces,
      if (tracesText.trim().isNotEmpty) normalize(tracesText),
    ];

    final hasClaim = glutenFreeClaim ||
        _hasGlutenFreeClaim(text) ||
        labelTags.any(_offGlutenFreeLabels.contains);
    final dangers = <String>[];
    final flagged = <String>{};
    var oatsAcceptedUnderClaim = false;
    for (final hit in _findGrains(split.main, notes: notes)) {
      if (hit.family == _Family.oats && hasClaim) {
        oatsAcceptedUnderClaim = true;
        continue;
      }
      flagged.add(hit.token);
      if (!dangers.contains(hit.label)) dangers.add(hit.label);
    }
    for (final tag in allergenTags) {
      if (_offGlutenTags.contains(tag.trim().toLowerCase())) {
        const label = 'Veritabanı alerjen kaydı: glüten içerir';
        if (!dangers.contains(label)) dangers.add(label);
      }
    }
    if (dangers.isNotEmpty) {
      return AnalysisResult(
        status: SafetyStatus.danger,
        title: 'GLÜTEN İÇERİR (UYGUN DEĞİL)',
        summary: 'Üründe çölyak hastaları için riskli bileşenler tespit edildi.',
        detectedItems: dangers,
        notes: notes,
        flaggedWords: flagged,
      );
    }

    if (text.isEmpty) {
      return const AnalysisResult(
        status: SafetyStatus.warning,
        title: 'DİKKAT: İÇERİK BİLGİSİ EKSİK',
        summary: 'İçindekiler metni okunamadı veya veritabanında yok. '
            'Lütfen ambalajdaki içindekiler kısmını tarayın.',
        detectedItems: [],
      );
    }

    if (source == AnalysisSource.ocr) {
      final tokens = _tokens(text);
      final headerIdx =
          tokens.indexWhere((t) => _startsWithAny(t.text, _ingredientHeaders));
      if (headerIdx == -1 || tokens.length - headerIdx - 1 < 3) {
        return AnalysisResult(
          status: SafetyStatus.warning,
          title: 'DİKKAT: İÇİNDEKİLER LİSTESİ BULUNAMADI',
          summary: 'Fotoğrafta "İçindekiler" listesi tespit edilemedi veya '
              'liste eksik okundu. Ürünün içindekiler kısmını tam olarak '
              'çerçeveye alıp tekrar tarayın.',
          detectedItems: const [],
          notes: notes,
        );
      }
      if (ocrConfidence != null && ocrConfidence < ocrConfidenceThreshold) {
        return AnalysisResult(
          status: SafetyStatus.warning,
          title: 'DİKKAT: ETİKET NET OKUNAMADI',
          summary: 'Metin düşük güvenle okundu. Daha iyi ışıkta, parlamayı '
              'önleyerek tekrar tarayın veya ambalajdan kontrol edin.',
          detectedItems: const [],
          notes: notes,
        );
      }
    }

    final warnings = <String>[];
    final traceWarnings = <String>[];
    final traceWords = <String>{};
    for (final seg in traceSegments) {
      final grains = _findGrains(seg, applyExemptions: false);
      traceWords.addAll(grains.map((g) => g.token));
      if (grains.isNotEmpty) {
        final labels = grains.map((g) => g.label).toSet().join(', ');
        traceWarnings.add('Çapraz bulaşma / iz miktarda uyarısı: $labels');
      } else {
        final mentionsOther = _tokens(seg)
            .any((t) => _startsWithAny(t.text, _otherAllergens));
        if (!mentionsOther) {
          traceWarnings.add('Çapraz bulaşma uyarısı (alerjen belirtilmemiş)');
        }
      }
    }
    for (final tag in traceTags) {
      if (_offGlutenTags.contains(tag.trim().toLowerCase())) {
        traceWarnings.add('Veritabanı kaydı: eser miktarda glüten içerebilir');
      }
    }
    final relaxedTraces =
        profile == SensitivityProfile.flexible && traceWarnings.isNotEmpty;
    if (relaxedTraces) {
      for (final w in traceWarnings.toSet()) {
        notes.add('$w (esnek profil: sarı uyarı olarak gösterilmedi)');
      }
    } else {
      warnings.addAll(traceWarnings);
    }
    final mainNorm = ' ${_tokens(split.main).map((t) => t.text).join(' ')} ';
    for (final s in _suspicious) {
      if (mainNorm.contains(' ${s[0]}')) warnings.add(s[1]);
    }
    for (final n in _infoNotes) {
      if (mainNorm.contains(' ${n[0]}')) notes.add(n[1]);
    }
    final uniqueWarnings = warnings.toSet().toList();
    if (uniqueWarnings.isNotEmpty) {
      return AnalysisResult(
        status: SafetyStatus.warning,
        title: 'DİKKAT: RİSKLİ / ŞÜPHELİ',
        summary: 'Doğrudan glüten görülmedi ancak çapraz bulaşma uyarısı veya '
            'şüpheli bileşen var.',
        detectedItems: uniqueWarnings,
        notes: notes,
        traceWords: traceWords,
      );
    }

    if (oatsAcceptedUnderClaim) {
      notes.add('Yulaf: Glutensiz beyanı olduğu için glutensiz yulaf olduğu '
          'varsayıldı. Bazı çölyak hastaları glutensiz yulafa da tepki '
          'verebilir.');
    }
    if (source == AnalysisSource.openFoodFacts) {
      notes.add('Bu sonuç Open Food Facts verisine dayanıyor ve doğrulanmamış '
          'olabilir. Kesin sonuç için içindekiler kısmını tarayın.');
    }

    if (hasClaim &&
        source != AnalysisSource.openFoodFacts &&
        !oatsAcceptedUnderClaim &&
        !relaxedTraces) {
      return AnalysisResult(
        status: SafetyStatus.safe,
        title: 'GLUTENSİZ (BEYANLI)',
        summary: 'Ambalajda glutensiz beyanı var ve bileşenlerde glüten '
            'kaynağı bulunmadı. Son kontrolü ambalajdan yapınız.',
        detectedItems: const [],
        notes: notes,
      );
    }

    return AnalysisResult(
      status: SafetyStatus.likelySafe,
      title: 'İÇERİKTE GLÜTEN YOK (BEYAN YOK)',
      summary: relaxedTraces
          ? 'Bileşenlerde glüten kaynağı bulunmadı. Eser miktar / çapraz '
              'bulaşma uyarısı var; esnek profil seçili olduğu için sarı '
              'gösterilmedi.'
          : hasClaim
          ? 'Bileşenlerde glüten kaynağı bulunmadı ve glutensiz beyanı '
              'görünüyor; ancak veri doğrulanmamış olduğu için ambalajdan '
              'kontrol edin.'
          : 'Bileşenlerde glüten kaynağı bulunmadı; ancak üretici glutensiz '
              'beyanı vermiyor ve çapraz bulaşma bilgisi yok.',
      detectedItems: const [],
      notes: notes,
      traceWords: traceWords,
    );
  }
}
