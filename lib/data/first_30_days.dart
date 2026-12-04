enum GuideLink { chefCard, flourConverter, scanner, profile }

class GuideStep {
  final String id;
  final String title;
  final String body;
  final GuideLink? link;

  const GuideStep(this.id, this.title, this.body, {this.link});
}

class GuideWeek {
  final String title;
  final String subtitle;
  final List<GuideStep> steps;

  const GuideWeek(this.title, this.subtitle, this.steps);
}

// id'ler kaydedilen ilerlemenin anahtarıdır, değiştirilmemeli
const List<GuideWeek> first30Days = [
  GuideWeek('1. Hafta', 'Mutfağı hazırlayın', [
    GuideStep(
      'kitchen_sort',
      'Dolabı ayıklayın',
      'Un, makarna, bulgur, irmik, galeta unu, bisküvi ve hazır çorbaları '
          'ayrı bir rafa ya da kutuya alın. Glütensiz ürünleri üst rafa '
          'koyun ki üzerlerine kırıntı dökülmesin.',
    ),
    GuideStep(
      'kitchen_toaster',
      'Ayrı tost makinesi ve ekmek kutusu',
      'Tost makinesi, ekmek kızartma makinesi ve ekmek kutusu kırıntıyı '
          'temizlemek neredeyse imkansızdır. Glütensiz ekmek için ayrısını '
          'kullanın ya da tost poşeti alın.',
    ),
    GuideStep(
      'kitchen_tools',
      'Gözenekli ve çizik aletleri ayırın',
      'Ahşap kesme tahtası, ahşap kaşık, çizik teflon tava, elek, oklava ve '
          'kevgir glüteni tutabilir. Bunların glütensiz kullanıma özel '
          'olanlarını edinin. Paslanmaz çelik ve cam iyice yıkanınca '
          'ortak kullanılabilir.',
    ),
    GuideStep(
      'kitchen_spreads',
      'Ortak kavanozlara dikkat',
      'Tereyağı, reçel, bal, tahin ve çikolatalı krema kavanozlarına '
          'ekmekli bıçak girer. Size özel kavanoz ayırıp etiketleyin.',
    ),
    GuideStep(
      'kitchen_clean',
      'Tezgahı ve süngeri ayırın',
      'Yemek hazırlamadan önce tezgahı silin. Glütensiz bulaşık için ayrı '
          'bir sünger kullanmak bulaşma riskini azaltır.',
    ),
  ]),
  GuideWeek('2. Hafta', 'Alışveriş ve etiket okuma', [
    GuideStep(
      'shop_grains',
      'Glüten içeren tahılları öğrenin',
      'Buğday (spelt, irmik, bulgur, kuskus dahil), arpa, çavdar ve '
          'bunların melezleri glüten içerir. Yulaf ise yalnızca '
          '"glutensiz" sertifikalıysa güvenlidir.',
    ),
    GuideStep(
      'shop_hidden',
      'Gizli kaynakları bilin',
      'Malt, malt özütü, bira mayası, buğday nişastası (glütensiz '
          'belirtilmediyse), soya sosu, hazır çorba, bulyon, köfte harcı ve '
          'bazı baharat karışımları glüten içerebilir.',
    ),
    GuideStep(
      'shop_scan',
      'Ürünleri tarayarak deneyin',
      'Evdeki birkaç ürünün barkodunu ya da içindekiler kısmını tarayın. '
          'Güvenli çıkanları favorilere ekleyerek alışveriş listenizi '
          'oluşturun.',
      link: GuideLink.scanner,
    ),
    GuideStep(
      'shop_label',
      '"Glutensiz" ibaresini arayın',
      'Glutensiz ibaresi ürünün 20 ppm altında glüten içerdiğini gösterir. '
          '"Eser miktar içerebilir" yazan ürünler çölyak için risklidir.',
    ),
    GuideStep(
      'shop_naturally',
      'Doğal glütensiz temel ürünleri edinin',
      'Pirinç, patates, mısır, baklagiller, et, balık, yumurta, sebze, meyve '
          've sade süt ürünleri doğal olarak glütensizdir. Başlangıçta '
          'bunlara ağırlık vermek işi kolaylaştırır.',
    ),
  ]),
  GuideWeek('3. Hafta', 'Pişirme ve dışarıda yemek', [
    GuideStep(
      'cook_flour',
      'İlk glütensiz tarifinizi deneyin',
      'Sevdiğiniz bir kek veya kurabiye tarifini un dönüştürücüyle '
          'glütensiz karışıma çevirin.',
      link: GuideLink.flourConverter,
    ),
    GuideStep(
      'out_card',
      'Şef kartını hazırlayın',
      'Restoranda garsona gösterebileceğiniz şef kartınızı açın ve dilini '
          'seçin. İnternet olmadan da çalışır.',
      link: GuideLink.chefCard,
    ),
    GuideStep(
      'out_ask',
      'Restoranda sorulacaklar',
      'Ayrı tava kullanılıyor mu, kızartma yağı ortak mı, sos ve çorbalar '
          'unla mı koyulaştırılıyor, ızgarada ekmek ısıtılıyor mu? Emin '
          'olamazsanız sade ızgara ve salata gibi basit seçenekleri tercih '
          'edin.',
    ),
    GuideStep(
      'out_snack',
      'Yanınızda atıştırmalık taşıyın',
      'Yolculukta veya davette aç kalmamak için yanınızda glütensiz bir '
          'atıştırmalık bulundurun.',
    ),
  ]),
  GuideWeek('4. Hafta', 'Takip ve destek', [
    GuideStep(
      'care_dietitian',
      'Diyetisyenle görüşün',
      'Çölyak konusunda deneyimli bir diyetisyen, eksik kalabilecek lif, '
          'demir, B vitaminleri, kalsiyum ve D vitamini için size uygun bir '
          'plan yapabilir.',
    ),
    GuideStep(
      'care_followup',
      'Kontrol randevunuzu planlayın',
      'Doktorunuz genellikle birkaç ay sonra antikor testleriyle diyete '
          'uyumu kontrol eder. Randevu tarihini not edin.',
    ),
    GuideStep(
      'care_family',
      'Ailenizi bilgilendirin',
      'Çölyak ailesel olabilir. Anne, baba, kardeş ve çocuklarınızın '
          'tarama için doktorlarıyla konuşmasını önerin.',
    ),
    GuideStep(
      'care_home',
      'Evdekilerle kuralları konuşun',
      'Ortak mutfağı kullananlara kırıntı, ortak kavanoz ve ayrı aletler '
          'hakkında konuştuklarınızı anlatın.',
    ),
    GuideStep(
      'care_profile',
      'Hassasiyet profilinizi kontrol edin',
      'Uygulama varsayılan olarak Sıkı Çölyak profilindedir. Doktorunuz '
          'aksini söylemedikçe bu profilde kalın.',
      link: GuideLink.profile,
    ),
  ]),
];

int get first30DaysStepCount =>
    first30Days.fold(0, (sum, w) => sum + w.steps.length);
