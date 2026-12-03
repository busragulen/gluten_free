enum SafetyStatus { safe, warning, danger }

class AnalysisResult {
  final SafetyStatus status;
  final String title;
  final String summary;
  final List<String> detectedItems; // Türkçe açıklamalı riskli maddeler

  const AnalysisResult({
    required this.status,
    required this.title,
    required this.summary,
    required this.detectedItems,
  });
}

class GlutenAnalyzer {
  // Kesin gluten içeren bileşenler
  static const Map<String, String> _dangerKeywords = {
    // Türkçe
    'buğday': 'Buğday',
    'arpa': 'Arpa',
    'çavdar': 'Çavdar',
    'malt': 'Malt / Arpa Maltı',
    'gluten': 'Gluten',
    'irmik': 'İrmik (Buğday)',
    'bulgur': 'Bulgur',
    'kuskus': 'Kuskus',
    'siyez': 'Siyez Buğdayı',
    'karakılçık': 'Karakılçık Buğdayı',
    'tritikale': 'Tritikale',
    'yulaf': 'Yulaf (Sertifikasızsa çapraz bulaşma riski yüksektir)',

    // İngilizce
    'wheat': 'Buğday (Wheat)',
    'barley': 'Arpa (Barley)',
    'rye': 'Çavdar (Rye)',
    'barley malt': 'Arpa Maltı (Barley Malt)',
    'malt extract': 'Malt Özütü (Malt Extract)',
    'semolina': 'İrmik (Semolina)',
    'spelt': 'Kılçıksız Buğday (Spelt)',
    'durum': 'Durum Buğdayı (Durum)',
    'couscous': 'Kuskus (Couscous)',
    'oats': 'Yulaf (Oats)',

    // Almanca
    'weizen': 'Buğday (Weizen)',
    'weizenmehl': 'Buğday Unu (Weizenmehl)',
    'gerste': 'Arpa (Gerste)',
    'gerstenmalz': 'Arpa Maltı (Gerstenmalz)',
    'roggen': 'Çavdar (Roggen)',
    'dinkel': 'Kılçıksız Buğday (Dinkel)',
    'hafer': 'Yulaf (Hafer)',

    // Fransızca
    'blé': 'Buğday (Blé)',
    'farine de blé': 'Buğday Unu (Farine de blé)',
    'orge': 'Arpa (Orge)',
    'seigle': 'Çavdar (Seigle)',
    'avoine': 'Yulaf (Avoine)',

    // İtalyanca
    'frumento': 'Buğday (Frumento)',
    'grano': 'Buğday (Grano)',
    'orzo': 'Arpa (Orzo)',
    'segale': 'Çavdar (Segale)',
    'malto': 'Malt (Malto)',
  };

  // Çapraz bulaşma uyarı kalıpları
  static const List<String> _tracePatterns = [
    'eser miktarda',
    'iz miktarda',
    'aynı hatta',
    'gluten içerebilir',
    'buğday içerebilir',
    'may contain',
    'traces of',
    'kann spuren',
    'spuren von',
    'peut contenir',
    'tracce di',
  ];

  // Şüpheli / kaynağı belirsiz bileşenler
  static const Map<String, String> _suspiciousKeywords = {
    'modifiye nişasta': 'Modifiye Nişasta (Kaynağı kontrol edilmeli)',
    'modified starch': 'Modifiye Nişasta (Modified Starch)',
    'maya özütü': 'Maya Özütü (Bira mayası kaynaklı olabilir)',
    'yeast extract': 'Maya Özütü (Yeast Extract)',
    'soya sosu': 'Soya Sosu (Genellikle buğday içerir)',
    'soy sauce': 'Soya Sosu (Soy Sauce)',
  };

  // "Glutensiz" beyanı varsa yanlış alarmı önlemek için kontrol
  static const List<String> _glutenFreeClaims = [
    'glutensiz',
    'gluten içermez',
    'gluten-free',
    'gluten free',
    'glutenfrei',
    'sans gluten',
    'senza glutine',
  ];
  static String _normalize(String text) {
    return text
        .replaceAll('İ', 'i')
        .replaceAll('I', 'i')
        .replaceAll('ı', 'i')
        .replaceAll('\u0307', '') 
        .toLowerCase()
        .trim();
  }

  static AnalysisResult analyze({
    required String ingredientsText,
    String tracesText = '',
  }) {
    final normalizedIngredients = _normalize(ingredientsText);
    final normalizedTraces = _normalize(tracesText);

    if (normalizedIngredients.isEmpty) {
      return const AnalysisResult(
        status: SafetyStatus.warning,
        title: 'DİKKAT: İÇERİK BİLGİSİ EKSİK',
        summary: 'İçindekiler metni okunamadı veya veritabanında yok. Lütfen paketi kontrol edin.',
        detectedItems: [],
      );
    }

    final mainBuffer = StringBuffer();
    final traceBuffer = StringBuffer(normalizedTraces);

    for (final sentence in normalizedIngredients.split(RegExp(r'[.\n;]'))) {
      int earliestTraceIdx = -1;
      for (final pattern in _tracePatterns) {
        final normalizedPattern = _normalize(pattern);
        final idx = sentence.indexOf(normalizedPattern);
        if (idx != -1 && (earliestTraceIdx == -1 || idx < earliestTraceIdx)) {
          earliestTraceIdx = idx;
        }
      }

      if (earliestTraceIdx != -1) {
        mainBuffer.write(' ${sentence.substring(0, earliestTraceIdx)}');
        traceBuffer.write(' ${sentence.substring(earliestTraceIdx)}');
      } else {
        mainBuffer.write(' $sentence');
      }
    }

    final mainIngredients = mainBuffer.toString();
    final allTraces = traceBuffer.toString();

    final List<String> foundDangers = [];
    _dangerKeywords.forEach((key, turkishLabel) {
      final normalizedKey = _normalize(key);
      if (normalizedKey == 'gluten' &&
          _glutenFreeClaims.any((c) => mainIngredients.contains(_normalize(c)))) {
        return;
      }
      if (mainIngredients.contains(normalizedKey) && !foundDangers.contains(turkishLabel)) {
        foundDangers.add(turkishLabel);
      }
    });

    if (foundDangers.isNotEmpty) {
      return AnalysisResult(
        status: SafetyStatus.danger,
        title: 'GLUTEN İÇERİR (UYGUN DEĞİL)',
        summary: 'Üründe çölyak hastaları için riskli bileşenler tespit edildi.',
        detectedItems: foundDangers,
      );
    }

    final List<String> foundWarnings = [];

  for (final pattern in _tracePatterns) {
      if (allTraces.contains(_normalize(pattern))) {
        foundWarnings.add('Çapraz bulaşma / iz miktarda uyarısı ("$pattern")');
        break;
      }
    }

   _suspiciousKeywords.forEach((key, turkishLabel) {
      if (mainIngredients.contains(_normalize(key)) && !foundWarnings.contains(turkishLabel)) {
        foundWarnings.add(turkishLabel);
      }
    });

  if (foundWarnings.isNotEmpty) {
      return AnalysisResult(
        status: SafetyStatus.warning,
        title: 'DİKKAT: RİSKLİ / ŞÜPHELİ',
        summary: 'Doğrudan gluten görülmedi ancak çapraz bulaşma veya belirsiz bileşen var.',
        detectedItems: foundWarnings,
      );
    }

  return const AnalysisResult(
      status: SafetyStatus.safe,
      title: 'GLUTEN TESPİT EDİLMEDİ',
      summary: 'İncelenen içerikte gluten kaynağı bulunmadı. Son kontrolü ambalajdan yapınız.',
      detectedItems: [],
    );
  }
}