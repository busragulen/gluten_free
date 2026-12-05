enum RecipeType { cookie, cake, bread, pastry, sauce, coating }

enum FlourUnit { gram, cup, tablespoon }

// karışım hazırlamak, tek un kullanmak ya da hazır karışım almak
enum FlourSource { blend, single, readyMix }

enum SingleFlour { rice, buckwheat, corn, chickpea }

class FlourLine {
  final String name;
  final double grams;
  const FlourLine(this.name, this.grams);
}

class FlourConversion {
  final double wheatGrams;
  final List<FlourLine> flours;
  final List<FlourLine> additives;
  final List<String> tips;

  const FlourConversion({
    required this.wheatGrams,
    required this.flours,
    required this.additives,
    required this.tips,
  });

  double get totalFlour => flours.fold(0, (sum, f) => sum + f.grams);
}

// buğday ununu tarif türüne uygun glutensiz karışıma çevirir.
// oranlar ev mutfağı için yaygın başlangıç değerleridir, kesin reçete değildir
class FlourConverter {
  // türk mutfağı ölçüleri, un için yaklaşık
  static const double gramsPerCup = 110;
  static const double gramsPerTablespoon = 10;

  static const recipeLabels = {
    RecipeType.cookie: 'Kurabiye',
    RecipeType.cake: 'Kek / Pasta',
    RecipeType.bread: 'Ekmek / Pizza',
    RecipeType.pastry: 'Börek / Hamur işi',
    RecipeType.sauce: 'Sos / Çorba koyulaştırma',
    RecipeType.coating: 'Pane / Unlama',
  };

  static const unitLabels = {
    FlourUnit.gram: 'gram',
    FlourUnit.cup: 'su bardağı',
    FlourUnit.tablespoon: 'yemek kaşığı',
  };

  static const sourceLabels = {
    FlourSource.blend: 'Karışım hazırlıyorum',
    FlourSource.single: 'Tek çeşit un',
    FlourSource.readyMix: 'Hazır karışım',
  };

  static const singleLabels = {
    SingleFlour.rice: 'Pirinç unu',
    SingleFlour.buckwheat: 'Karabuğday unu',
    SingleFlour.corn: 'Mısır unu',
    SingleFlour.chickpea: 'Nohut unu',
  };

  // tek unla yapılınca zayıf kalan tarifler ve nedeni
  static const _singleWeak = <SingleFlour, Map<RecipeType, String>>{
    SingleFlour.buckwheat: {
      RecipeType.cake: 'tadı baskındır ve kek ağır, koyu renkli olur',
    },
    SingleFlour.corn: {
      RecipeType.pastry: 'hamur esnemez, açarken dağılır',
      RecipeType.cake: 'doku iri taneli ve ufalanır olur',
    },
    SingleFlour.chickpea: {
      RecipeType.cake: 'belirgin baklagil tadı tatlılarda öne çıkar',
      RecipeType.cookie: 'belirgin baklagil tadı tatlılarda öne çıkar',
    },
  };

  static const _singleTips = {
    SingleFlour.rice: 'Tek başına pirinç unu kumlu bir doku verebilir. İnce '
        'öğütülmüş olanı seçin ve hamuru 20-30 dakika dinlendirin.',
    SingleFlour.buckwheat: 'Karabuğday unu suyu çok çeker; hamur katı '
        'kalırsa birkaç kaşık su ekleyin. Adına rağmen buğday değildir.',
    SingleFlour.corn: 'Mısır ununun ince öğütülmüşünü kullanın; irmik '
        'kıvamındaki mısır unu hamuru tutmaz.',
    SingleFlour.chickpea: 'Nohut unu tuzlu tariflerde iyi sonuç verir. Çiğ '
        'tadı acımsı olabilir, iyice pişirin.',
  };

  static double toGrams(double amount, FlourUnit unit) => switch (unit) {
        FlourUnit.gram => amount,
        FlourUnit.cup => amount * gramsPerCup,
        FlourUnit.tablespoon => amount * gramsPerTablespoon,
      };

  // yüzde oranları (toplam 100)
  static const _blends = <RecipeType, Map<String, int>>{
    RecipeType.cookie: {
      'Pirinç unu': 50,
      'Mısır nişastası': 30,
      'Tapyoka nişastası': 20,
    },
    RecipeType.cake: {
      'Pirinç unu': 50,
      'Mısır nişastası': 30,
      'Tapyoka nişastası': 20,
    },
    RecipeType.bread: {
      'Pirinç unu': 40,
      'Karabuğday unu': 20,
      'Patates nişastası': 25,
      'Tapyoka nişastası': 15,
    },
    RecipeType.pastry: {
      'Pirinç unu': 60,
      'Mısır nişastası': 25,
      'Tapyoka nişastası': 15,
    },
    RecipeType.coating: {
      'Pirinç unu': 70,
      'Mısır unu': 30,
    },
  };

  // 100 g un başına ksantan sakızı (g)
  static const _xanthanPer100 = {
    RecipeType.cookie: 0.5,
    RecipeType.cake: 1.0,
    RecipeType.bread: 2.0,
    RecipeType.pastry: 1.5,
  };

  static FlourConversion convert(
    double wheatGrams,
    RecipeType type, {
    FlourSource source = FlourSource.blend,
    SingleFlour single = SingleFlour.rice,
    bool readyMixHasXanthan = true,
  }) {
    if (wheatGrams <= 0 || wheatGrams.isNaN || wheatGrams.isInfinite) {
      throw ArgumentError.value(wheatGrams, 'wheatGrams', 'pozitif olmalı');
    }

    final tips = <String>[
      'Tüm unların ve nişastaların ambalajında "glutensiz" ibaresi olmalı. '
          'Pirinç, mısır ve karabuğday unu fabrikada buğdayla bulaşabilir.',
    ];

    if (type == RecipeType.sauce) {
      // nişasta undan yaklaşık iki kat koyulaştırır
      return FlourConversion(
        wheatGrams: wheatGrams,
        flours: [FlourLine('Mısır nişastası', wheatGrams / 2)],
        additives: const [],
        tips: [
          ...tips,
          'Nişastayı önce az soğuk suyla açın, sonra kaynayan sosa ekleyin.',
          'Pirinç unu da kullanılabilir; o zaman buğday unuyla aynı miktar '
              'yeterlidir.',
        ],
      );
    }

    final readyMix = source == FlourSource.readyMix;
    final flours = switch (source) {
      FlourSource.readyMix => [
          FlourLine('Hazır glutensiz un karışımı', wheatGrams)
        ],
      FlourSource.single => [FlourLine(singleLabels[single]!, wheatGrams)],
      FlourSource.blend => _split(wheatGrams, _blends[type]!),
    };

    if (source == FlourSource.single) {
      final weak = _singleWeak[single]?[type];
      if (weak != null) {
        tips.add('${singleLabels[single]} tek başına '
            '${recipeLabels[type]!.toLowerCase()} için en iyi seçim değil: '
            '$weak. Mümkünse yarısını pirinç unuyla değiştirin.');
      }
      tips.add(_singleTips[single]!);
    }

    final additives = <FlourLine>[];
    final xanthan = _xanthanPer100[type];
    final needsXanthan = !readyMix || !readyMixHasXanthan;
    if (xanthan != null && needsXanthan) {
      additives.add(FlourLine('Ksantan sakızı', wheatGrams * xanthan / 100));
    }
    if (type == RecipeType.bread) {
      additives.add(FlourLine('Psyllium kabuğu tozu', wheatGrams * 5 / 100));
    }

    switch (type) {
      case RecipeType.bread:
        tips.add('Ekmek hamuru daha fazla su ister: tarifteki sıvıyı %10-15 '
            'artırın. Hamur yoğrulmaz, koyu bir çamur kıvamında olur.');
        tips.add('Psyllium hamura esneklik verir; suyla 5 dakika bekletip '
            'jel olunca ekleyin.');
      case RecipeType.cake:
        tips.add('Hamuru fırına vermeden 20-30 dakika dinlendirmek un '
            'tanelerinin nemi çekmesini sağlar, kum gibi doku azalır.');
      case RecipeType.cookie:
        tips.add('Kurabiye hamurunu 30 dakika buzdolabında dinlendirin; '
            'fırında daha az yayılır.');
      case RecipeType.pastry:
        tips.add('Hamur kolay yırtılırsa iki yağlı kağıt arasında açın. '
            'Yufka gibi ince açılmaz; daha kalın açın.');
      case RecipeType.coating:
        tips.add('Hazır galeta unu yerine glutensiz galeta unu, mısır gevreği '
            'kırığı (glutensiz) veya mısır unu kullanabilirsiniz.');
        tips.add('Pane ürünleri, buğdaylı ürünlerin kızartıldığı yağda '
            'kızartmayın.');
      case RecipeType.sauce:
        break;
    }

    if (readyMix && readyMixHasXanthan && xanthan != null) {
      tips.add('Karışımınızda ksantan zaten var; ayrıca eklemeyin.');
    }

    return FlourConversion(
      wheatGrams: wheatGrams,
      flours: flours,
      additives: additives,
      tips: tips,
    );
  }

  // gösterilen tam gramların toplamı buğday ununa eşit olsun diye
  // kalan küsuratlar en büyükten başlayarak dağıtılır
  static List<FlourLine> _split(double total, Map<String, int> percents) {
    final exact = [for (final p in percents.values) total * p / 100];
    if (total < 20) {
      return [
        for (final (i, name) in percents.keys.indexed) FlourLine(name, exact[i])
      ];
    }
    final whole = [for (final e in exact) e.floorToDouble()];
    var left = total.round() - whole.fold<double>(0, (a, b) => a + b);
    final order = List.generate(exact.length, (i) => i)
      ..sort((a, b) => (exact[b] - whole[b]).compareTo(exact[a] - whole[a]));
    for (final i in order) {
      if (left <= 0) break;
      whole[i] += 1;
      left -= 1;
    }
    return [
      for (final (i, name) in percents.keys.indexed) FlourLine(name, whole[i])
    ];
  }

  static String formatGrams(double g) {
    if (g < 1) {
      final tenth = (g * 10).round().clamp(1, 9) / 10;
      return '${tenth.toStringAsFixed(1).replaceAll('.', ',')} g';
    }
    if (g < 10) {
      final rounded = (g * 2).round() / 2; // yarım grama yuvarla
      final text = rounded == rounded.roundToDouble()
          ? rounded.toStringAsFixed(0)
          : rounded.toStringAsFixed(1).replaceAll('.', ',');
      return '$text g';
    }
    return '${g.round()} g';
  }
}
