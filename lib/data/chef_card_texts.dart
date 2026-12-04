// şef kartı metinleri uygulamanın içinde gelir, internet gerekmez
class ChefCardText {
  final String code;
  final String language;
  final String title;
  final String intro;
  final String cannotEatTitle;
  final List<String> cannotEat;
  final String crossTitle;
  final List<String> cross;
  final String canEatTitle;
  final String canEat;
  final String askMe;
  final String thanks;

  const ChefCardText({
    required this.code,
    required this.language,
    required this.title,
    required this.intro,
    required this.cannotEatTitle,
    required this.cannotEat,
    required this.crossTitle,
    required this.cross,
    required this.canEatTitle,
    required this.canEat,
    required this.askMe,
    required this.thanks,
  });

  static ChefCardText byCode(String? code) => chefCardTexts.firstWhere(
        (t) => t.code == code,
        orElse: () => chefCardTexts.first,
      );
}

const List<ChefCardText> chefCardTexts = [
  ChefCardText(
    code: 'tr',
    language: 'Türkçe',
    title: 'Çölyak hastasıyım',
    intro: 'Ömür boyu sıkı glütensiz diyet uygulamak zorundayım. Bir ekmek '
        'kırıntısı kadar glüten bile beni hasta eder.',
    cannotEatTitle: 'Yiyemediklerim',
    cannotEat: [
      'Buğday, arpa, çavdar ve (glutensiz sertifikası yoksa) yulaf',
      'Un, ekmek, galeta unu, makarna, bulgur, kuskus, irmik',
      'Malt, bira, buğday içeren soya sosu',
      'Unlanmış veya pane edilmiş yiyecekler, unla koyulaştırılmış sos ve '
          'çorbalar',
    ],
    crossTitle: 'Lütfen bulaşmaya dikkat edin',
    cross: [
      'Temiz tezgah, temiz tava ve temiz mutfak aletleri kullanın',
      'Pane ürünlerin kızartıldığı yağı kullanmayın',
      'Makarna suyu, ortak ızgara veya ortak tost makinesi kullanmayın',
    ],
    canEatTitle: 'Yiyebildiklerim (glütensiz hazırlanırsa)',
    canEat: 'Pirinç, mısır, patates, et, tavuk, balık, yumurta, sebze, '
        'meyve, baklagiller, süt ürünleri',
    askMe: 'Emin olmadığınız bir şey varsa lütfen bana söyleyin.',
    thanks: 'Anlayışınız ve yardımınız için teşekkür ederim!',
  ),
  ChefCardText(
    code: 'en',
    language: 'English',
    title: 'I have coeliac disease',
    intro: 'I must follow a strict, lifelong gluten-free diet. Even a crumb '
        'of gluten makes me ill.',
    cannotEatTitle: 'I cannot eat',
    cannotEat: [
      'Wheat, barley, rye and oats (unless certified gluten-free)',
      'Flour, bread, breadcrumbs, pasta, bulgur, couscous, semolina',
      'Malt, beer, soy sauce that contains wheat',
      'Floured or breaded food, sauces and soups thickened with flour',
    ],
    crossTitle: 'Please avoid cross-contamination',
    cross: [
      'Use clean surfaces, a clean pan and clean utensils',
      'Do not use oil that has been used to fry breaded food',
      'No pasta water, shared grill or shared toaster',
    ],
    canEatTitle: 'I can eat (if prepared without gluten)',
    canEat: 'Rice, corn, potatoes, meat, chicken, fish, eggs, vegetables, '
        'fruit, pulses, dairy products',
    askMe: 'If you are not sure about something, please tell me.',
    thanks: 'Thank you for your understanding and help!',
  ),
  ChefCardText(
    code: 'de',
    language: 'Deutsch',
    title: 'Ich habe Zöliakie',
    intro: 'Ich muss mich lebenslang streng glutenfrei ernähren. Schon ein '
        'Krümel Gluten macht mich krank.',
    cannotEatTitle: 'Ich darf nicht essen',
    cannotEat: [
      'Weizen, Gerste, Roggen und Hafer (außer zertifiziert glutenfrei)',
      'Mehl, Brot, Paniermehl, Nudeln, Bulgur, Couscous, Grieß',
      'Malz, Bier, Sojasoße mit Weizen',
      'Mehlierte oder panierte Speisen, mit Mehl gebundene Soßen und Suppen',
    ],
    crossTitle: 'Bitte vermeiden Sie Kreuzkontamination',
    cross: [
      'Saubere Arbeitsflächen, eine saubere Pfanne und sauberes Besteck '
          'verwenden',
      'Kein Öl verwenden, in dem Paniertes frittiert wurde',
      'Kein Nudelwasser, kein gemeinsamer Grill oder Toaster',
    ],
    canEatTitle: 'Ich darf essen (wenn glutenfrei zubereitet)',
    canEat: 'Reis, Mais, Kartoffeln, Fleisch, Hähnchen, Fisch, Eier, Gemüse, '
        'Obst, Hülsenfrüchte, Milchprodukte',
    askMe: 'Wenn Sie sich nicht sicher sind, sagen Sie es mir bitte.',
    thanks: 'Vielen Dank für Ihr Verständnis und Ihre Hilfe!',
  ),
  ChefCardText(
    code: 'fr',
    language: 'Français',
    title: 'Je suis atteint(e) de la maladie cœliaque',
    intro: 'Je dois suivre à vie un régime strict sans gluten. Même une '
        'miette de gluten me rend malade.',
    cannotEatTitle: 'Je ne peux pas manger',
    cannotEat: [
      'Blé, orge, seigle et avoine (sauf si certifiée sans gluten)',
      'Farine, pain, chapelure, pâtes, boulgour, couscous, semoule',
      'Malt, bière, sauce soja contenant du blé',
      'Aliments farinés ou panés, sauces et soupes épaissies à la farine',
    ],
    crossTitle: 'Merci d\'éviter toute contamination croisée',
    cross: [
      'Utilisez un plan de travail, une poêle et des ustensiles propres',
      'N\'utilisez pas l\'huile de friture des produits panés',
      'Pas d\'eau de cuisson des pâtes, ni de gril ou grille-pain partagé',
    ],
    canEatTitle: 'Je peux manger (si préparé sans gluten)',
    canEat: 'Riz, maïs, pommes de terre, viande, poulet, poisson, œufs, '
        'légumes, fruits, légumineuses, produits laitiers',
    askMe: 'En cas de doute, dites-le-moi s\'il vous plaît.',
    thanks: 'Merci pour votre compréhension et votre aide !',
  ),
  ChefCardText(
    code: 'it',
    language: 'Italiano',
    title: 'Sono celiaco/a',
    intro: 'Devo seguire per tutta la vita una dieta rigorosamente senza '
        'glutine. Anche una briciola di glutine mi fa stare male.',
    cannotEatTitle: 'Non posso mangiare',
    cannotEat: [
      'Frumento (grano), orzo, segale e avena (se non certificata senza '
          'glutine)',
      'Farina, pane, pangrattato, pasta, bulgur, cuscus, semola',
      'Malto, birra, salsa di soia con frumento',
      'Cibi infarinati o impanati, salse e zuppe addensate con farina',
    ],
    crossTitle: 'Per favore evitate la contaminazione',
    cross: [
      'Usate piani di lavoro, padella e utensili puliti',
      'Non usate l\'olio in cui sono stati fritti cibi impanati',
      'Niente acqua di cottura della pasta, griglia o tostapane in comune',
    ],
    canEatTitle: 'Posso mangiare (se preparato senza glutine)',
    canEat: 'Riso, mais, patate, carne, pollo, pesce, uova, verdura, frutta, '
        'legumi, latticini',
    askMe: 'Se non siete sicuri, per favore ditemelo.',
    thanks: 'Grazie per la comprensione e l\'aiuto!',
  ),
  ChefCardText(
    code: 'es',
    language: 'Español',
    title: 'Soy celíaco/a',
    intro: 'Debo seguir de por vida una dieta estricta sin gluten. Incluso '
        'una miga de gluten me hace daño.',
    cannotEatTitle: 'No puedo comer',
    cannotEat: [
      'Trigo, cebada, centeno y avena (salvo certificada sin gluten)',
      'Harina, pan, pan rallado, pasta, bulgur, cuscús, sémola',
      'Malta, cerveza, salsa de soja con trigo',
      'Alimentos enharinados o empanados, salsas y sopas espesadas con '
          'harina',
    ],
    crossTitle: 'Por favor, eviten la contaminación cruzada',
    cross: [
      'Usen superficies, sartén y utensilios limpios',
      'No usen el aceite en el que se han frito empanados',
      'Nada de agua de cocer pasta, ni plancha o tostadora compartida',
    ],
    canEatTitle: 'Puedo comer (si se prepara sin gluten)',
    canEat: 'Arroz, maíz, patatas, carne, pollo, pescado, huevos, verduras, '
        'fruta, legumbres, lácteos',
    askMe: 'Si no están seguros, por favor díganmelo.',
    thanks: '¡Gracias por su comprensión y ayuda!',
  ),
  ChefCardText(
    code: 'nl',
    language: 'Nederlands',
    title: 'Ik heb coeliakie',
    intro: 'Ik moet levenslang een strikt glutenvrij dieet volgen. Zelfs een '
        'kruimel gluten maakt mij ziek.',
    cannotEatTitle: 'Ik mag niet eten',
    cannotEat: [
      'Tarwe, gerst, rogge en haver (tenzij gecertificeerd glutenvrij)',
      'Bloem, brood, paneermeel, pasta, bulgur, couscous, griesmeel',
      'Mout, bier, sojasaus met tarwe',
      'Bebloemd of gepaneerd eten, sauzen en soepen gebonden met bloem',
    ],
    crossTitle: 'Voorkom alstublieft kruisbesmetting',
    cross: [
      'Gebruik een schoon werkblad, een schone pan en schoon keukengerei',
      'Gebruik geen frituurolie waarin gepaneerde producten zijn gebakken',
      'Geen pastawater, gedeelde grill of gedeelde broodrooster',
    ],
    canEatTitle: 'Ik mag wel eten (als het glutenvrij is bereid)',
    canEat: 'Rijst, maïs, aardappelen, vlees, kip, vis, eieren, groenten, '
        'fruit, peulvruchten, zuivel',
    askMe: 'Als u twijfelt, zeg het mij alstublieft.',
    thanks: 'Hartelijk dank voor uw begrip en hulp!',
  ),
];
