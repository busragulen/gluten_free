import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/admin_screen.dart';
import 'screens/chef_card_screen.dart';
import 'screens/favorites_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/places_screen.dart';
import 'screens/recipe_converter_screen.dart';
import 'screens/flour_converter_screen.dart';
import 'screens/guide_screen.dart';
import 'screens/label_result_screen.dart';
import 'screens/label_scan_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/report_screen.dart';
import 'services/app_services.dart';
import 'services/gluten_analyzer.dart';
import 'services/favorites_service.dart';
import 'services/history_service.dart';
import 'services/product_repository.dart';
import 'services/submission_service.dart';
import 'widgets/result_card.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.hasSupabase) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabaseKey,
      );
    } catch (e) {
      debugPrint('Supabase başlatılamadı: $e');
    }
  }
  final services = AppServices.live();
  await services.load();
  runApp(GlutenFreeApp(services: services));
}

class GlutenFreeApp extends StatelessWidget {
  final AppServices services;
  const GlutenFreeApp({super.key, required this.services});

  @override
  Widget build(BuildContext context) => ServicesScope(
        services: services,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorSchemeSeed: const Color(0xFF1B5E20),
            useMaterial3: true,
          ),
          home: const ScannerScreen(),
        ),
      );
}

const Duration kSameBarcodeCooldown = Duration(seconds: 4);

enum _SheetAction { ocr, report }

enum _MenuItem {
  history,
  favorites,
  journal,
  places,
  guide,
  flour,
  recipe,
  chefCard,
  profile,
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final MobileScannerController _scannerController = MobileScannerController();
  bool _isProcessing = false;

  String? _lastBarcode;
  DateTime _ignoreSameBarcodeUntil = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _showDisclaimerIfNeeded());
  }

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  AppServices get _services => ServicesScope.of(context);

  void _finishProcessing() {
    _ignoreSameBarcodeUntil = DateTime.now().add(kSameBarcodeCooldown);
    if (mounted) setState(() => _isProcessing = false);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showDisclaimerIfNeeded() async {
    const key = 'disclaimer_accepted_v1';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(key) == true || !mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Önemli Bilgilendirme'),
        content: const Text(
          '$kDisclaimer\n\n'
          'Sonuçlar ambalaj metnine ve veritabanı kayıtlarına dayanır; '
          'okuma hataları veya güncel olmayan veriler olabilir. Emin '
          'olunamayan durumlarda uygulama sarı uyarı gösterir.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Anladım'),
          ),
        ],
      ),
    );
    await prefs.setBool(key, true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 8),
      content: const Text('Yeni mi tanı aldınız? İlk 30 gün rehberi size '
          'adım adım yol gösterir.'),
      action: SnackBarAction(label: 'Rehberi aç', onPressed: _openGuide),
    ));
  }

  // barkod kamerası açıkken ikinci kamera oturumu açılmasın
  Future<T?> _pushPausingScanner<T>(Route<T> route) async {
    try {
      await _scannerController.stop();
    } catch (e) {
      debugPrint('Tarayıcı durdurulamadı: $e');
    }
    if (!mounted) return null;
    final result = await Navigator.push<T>(context, route);
    if (mounted) {
      try {
        await _scannerController.start();
      } catch (e) {
        debugPrint('Tarayıcı başlatılamadı: $e');
      }
    }
    return result;
  }

  Future<void> _saveToHistory(String name, AnalysisResult result) async {
    try {
      await _services.history.addRecord(ScanHistoryItem(
        productName: name,
        status: result.status,
        title: result.title,
        detectedItems: result.detectedItems,
        scannedAt: DateTime.now(),
      ));
    } catch (e) {
      debugPrint('Geçmiş kaydedilemedi: $e');
    }
  }

  // barkod

  void _onBarcodeDetected(String barcode) {
    if (_isProcessing) return;
    if (barcode == _lastBarcode &&
        DateTime.now().isBefore(_ignoreSameBarcodeUntil)) {
      return;
    }
    _lastBarcode = barcode;
    _checkBarcode(barcode);
  }

  Future<void> _checkBarcode(String barcode) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

    final lookup = await _services.products.lookup(barcode);
    switch (lookup) {
      case LookupFailed(:final timedOut):
        // favoride kayıtlıysa internetsiz de gösterilir
        final favorite = _services.favorites.find(barcode);
        if (favorite != null) {
          final result =
              favorite.product.analyze(profile: _services.profile.current);
          await _showProductSheet(favorite.product, result,
              offlineCachedAt: favorite.checkedAt);
          return;
        }
        _finishProcessing();
        _showMessage(timedOut
            ? 'İnternet bağlantısı yavaş. İçindekiler (OCR) ile tarayabilirsiniz.'
            : 'Ürün veritabanına ulaşılamıyor. İçindekiler (OCR) ile tarayabilirsiniz.');
      case LookupNotFound():
        await _showNotFoundSheet(barcode);
      case LookupFound(:final product, :final offlineCachedAt):
        final result =
            product.analyze(profile: _services.profile.current);
        if (offlineCachedAt == null) {
          final change = await _services.favorites.refresh(product,
              profile: _services.profile.current);
          if (change != null) await _showFavoriteChange(change);
        }
        await _saveToHistory(product.name, result);
        await _showProductSheet(product, result,
            offlineCachedAt: offlineCachedAt);
    }
  }

  // favori ürünün içeriği değiştiyse ürün sonucundan önce uyarı
  Future<void> _showFavoriteChange(FavoriteChange change) async {
    if (!mounted) return;
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          change.worsened ? Icons.warning_amber : Icons.info_outline,
          color: change.worsened ? Colors.red.shade700 : null,
        ),
        title: const Text('Favori ürününüzün içeriği değişmiş'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(change.after.name,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(change.summary),
            const SizedBox(height: 12),
            Text(change.worsened
                ? 'Bu ürün artık sizin için güvenli olmayabilir. Ambalajdaki '
                    'içindekiler listesini mutlaka okuyun.'
                : 'Üretici tarifi güncellemiş. Ambalajı yine de kontrol edin.'),
          ],
        ),
        actions: [
          if (change.worsened)
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Favorilerden Çıkar'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
    if (remove == true) await _services.favorites.remove(change.after.barcode);
  }

  Future<void> _showNotFoundSheet(String barcode) async {
    if (!mounted) {
      _finishProcessing();
      return;
    }
    final action = await showModalBottomSheet<_SheetAction>(
      context: context,
      backgroundColor: Colors.amber.shade800,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Ürün Veritabanında Yok',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Barkod ($barcode) kayıtlı değil. Ürünü çevirip içindekiler '
                'kısmını kamerayla tarayabilirsiniz.',
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.document_scanner),
                  label: const Text('İçindekiler Kısmını Tara (OCR)'),
                  onPressed: () => Navigator.pop(context, _SheetAction.ocr),
                ),
              ),
              if (AppConfig.hasSupabase) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white),
                    ),
                    icon: const Icon(Icons.add_box_outlined),
                    label: const Text('Ürünü Veritabanına Bildir'),
                    onPressed: () =>
                        Navigator.pop(context, _SheetAction.report),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    _finishProcessing();
    switch (action) {
      case _SheetAction.ocr:
        await _scanLabel(barcode: barcode);
      case _SheetAction.report:
        await _openReport(barcode: barcode, kind: SubmissionKind.missing);
      case null:
        break;
    }
  }

  Future<void> _showProductSheet(
    ProductInfo product,
    AnalysisResult result, {
    DateTime? offlineCachedAt,
  }) async {
    if (!mounted) {
      _finishProcessing();
      return;
    }
    final sourceLine = switch (product.source) {
      ProductSource.verified => product.verifiedAt == null
          ? 'Doğrulanmış kayıt'
          : 'Doğrulanmış kayıt · Son doğrulama: ${formatDate(product.verifiedAt!)}',
      ProductSource.openFoodFacts =>
        'Kaynak: Open Food Facts (doğrulanmamış)',
    };
    final sourceText = offlineCachedAt == null
        ? sourceLine
        : '$sourceLine\nÇevrimdışı: ${formatDate(offlineCachedAt)} tarihli '
            'kayıt gösteriliyor, güncel olmayabilir.';
    final title = product.brand == null
        ? product.name
        : '${product.name} · ${product.brand}';

    final action = await showModalBottomSheet<_SheetAction>(
      context: context,
      backgroundColor: statusColor(result.status),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: ValueListenableBuilder(
            valueListenable: _services.favorites.items,
            builder: (context, _, _) => ResultCard(
              result: result,
              productName: title,
              sourceLine: sourceText,
              actions: [
                ResultAction(
                  label: 'Yeni Ürün Tara',
                  icon: Icons.qr_code_scanner,
                  primary: true,
                  onPressed: () => Navigator.pop(context),
                ),
                // yalnızca güvenli görünen ürünler favoriye eklenir
                if (_services.favorites.contains(product.barcode))
                  ResultAction(
                    label: 'Favorilerden Çıkar',
                    icon: Icons.star,
                    onPressed: () =>
                        _services.favorites.remove(product.barcode),
                  )
                else if (result.status == SafetyStatus.safe ||
                    result.status == SafetyStatus.likelySafe)
                  ResultAction(
                    label: 'Favorilere Ekle',
                    icon: Icons.star_border,
                    onPressed: () => _services.favorites.add(product),
                  ),
                ResultAction(
                  label: 'Ambalajdan Doğrula (OCR)',
                  icon: Icons.document_scanner,
                  onPressed: () => Navigator.pop(context, _SheetAction.ocr),
                ),
                if (AppConfig.hasSupabase)
                  ResultAction(
                    label: 'Hata Bildir / İçerik Değişmiş',
                    icon: Icons.report_problem_outlined,
                    onPressed: () =>
                        Navigator.pop(context, _SheetAction.report),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    _finishProcessing();
    switch (action) {
      case _SheetAction.ocr:
        await _scanLabel(barcode: product.barcode, productName: product.name);
      case _SheetAction.report:
        await _openReport(
          barcode: product.barcode,
          kind: SubmissionKind.correction,
          productName: product.name,
        );
      case null:
        break;
    }
  }

  // içindekiler (canlı ocr)

  Future<void> _scanLabel({String? barcode, String? productName}) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    try {
      while (mounted) {
        final capture = await _pushPausingScanner<LabelCapture>(
          MaterialPageRoute(builder: (_) => const LabelScanScreen()),
        );
        final scan = capture?.scan;
        if (capture == null || scan == null) return;

        final result = GlutenAnalyzer.analyze(
          ingredientsText: scan.text,
          source: AnalysisSource.ocr,
          ocrConfidence: scan.confidence,
          profile: _services.profile.current,
        );
        final name = productName ?? 'Etiket Taraması (OCR)';
        await _saveToHistory(name, result);

        final action = await _pushPausingScanner<LabelResultAction>(
          MaterialPageRoute(
            builder: (_) => LabelResultScreen(
              imagePath: capture.imagePath,
              scan: scan,
              result: result,
              productName: name,
              canReport: barcode != null &&
                  capture.fromCamera &&
                  AppConfig.hasSupabase,
            ),
          ),
        );
        if (action == LabelResultAction.retake) continue;
        if (action == LabelResultAction.report && barcode != null) {
          await _openReport(
            barcode: barcode,
            kind: SubmissionKind.missing,
            productName: productName,
            ingredientsPhotoPath: capture.imagePath,
            ocrText: scan.text,
          );
        }
        return;
      }
    } finally {
      _finishProcessing();
    }
  }

  Future<void> _openReport({
    required String barcode,
    required SubmissionKind kind,
    String? productName,
    String? ingredientsPhotoPath,
    String? ocrText,
  }) async {
    final sent = await _pushPausingScanner<bool>(
      MaterialPageRoute(
        builder: (_) => ReportScreen(
          barcode: barcode,
          kind: kind,
          productName: productName,
          ingredientsPhotoPath: ingredientsPhotoPath,
          ocrText: ocrText,
        ),
      ),
    );
    if (sent == true) {
      _showMessage('Teşekkürler! Bildiriminiz incelemeye alındı.');
    }
  }

  void _openChefCard() {
    _pushPausingScanner<void>(
      MaterialPageRoute(builder: (_) => const ChefCardScreen()),
    );
  }

  Future<void> _openFavorites() async {
    final barcode = await _pushPausingScanner<String>(
      MaterialPageRoute(builder: (_) => const FavoritesScreen()),
    );
    if (barcode != null && mounted) await _checkBarcode(barcode);
  }

  void _openGuide() {
    _pushPausingScanner<void>(
      MaterialPageRoute(builder: (_) => const GuideScreen()),
    );
  }

  void _openFlourConverter() {
    _pushPausingScanner<void>(
      MaterialPageRoute(builder: (_) => const FlourConverterScreen()),
    );
  }

  Future<void> _openMenu() async {
    final guide = _services.guide;
    final flexible =
        _services.profile.current == SensitivityProfile.flexible;
    final item = await showModalBottomSheet<_MenuItem>(
      context: context,
      showDragHandle: true,
      // menü uzadı; içerik kadar açılsın, gerekirse kaydırılsın
      isScrollControlled: true,
      builder: (context) {
        Widget tile(_MenuItem item, IconData icon, String title,
                [String? subtitle]) =>
            ListTile(
              leading: Icon(icon),
              title: Text(title),
              subtitle: subtitle == null ? null : Text(subtitle),
              onTap: () => Navigator.pop(context, item),
            );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                tile(_MenuItem.history, Icons.history, 'Tarama Geçmişi'),
                tile(_MenuItem.favorites, Icons.star,
                    'Favoriler & Güvenli Ürünler',
                    '${_services.favorites.items.value.length} ürün'),
                tile(_MenuItem.journal, Icons.monitor_heart, 'Belirti Günlüğü',
                    'Kazara maruz kalmayı takip edin'),
                tile(_MenuItem.places, Icons.map, 'Glutensiz Mekânlar',
                    'Ayrı fritöz ve tezgahı olan yerler'),
                tile(_MenuItem.guide, Icons.flag, 'İlk 30 Gün Rehberi',
                    '${guide.done.value.length} / ${guide.total} adım'),
                tile(_MenuItem.flour, Icons.bakery_dining,
                    'Glutensiz Un Dönüştürücü'),
                tile(_MenuItem.recipe, Icons.receipt_long, 'Tarif Dönüştürücü',
                    'Tarifteki glütenli malzemeleri bulun'),
                tile(_MenuItem.chefCard, Icons.restaurant_menu, 'Şef Kartı'),
                tile(_MenuItem.profile, flexible ? Icons.tune : Icons.shield,
                    'Hassasiyet Profili', flexible ? 'Esnek' : 'Sıkı Çölyak'),
              ],
            ),
          ),
        );
      },
    );
    switch (item) {
      case _MenuItem.history:
        _openHistorySheet();
      case _MenuItem.favorites:
        await _openFavorites();
      case _MenuItem.journal:
        _openScreen(const JournalScreen());
      case _MenuItem.places:
        _openScreen(const PlacesScreen());
      case _MenuItem.recipe:
        _openScreen(const RecipeConverterScreen());
      case _MenuItem.guide:
        _openGuide();
      case _MenuItem.flour:
        _openFlourConverter();
      case _MenuItem.chefCard:
        _openChefCard();
      case _MenuItem.profile:
        _openProfile();
      case null:
        break;
    }
  }

  void _openScreen(Widget screen) {
    _pushPausingScanner<void>(MaterialPageRoute(builder: (_) => screen));
  }

  void _openProfile() {
    _pushPausingScanner<void>(
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  void _openAdmin() {
    if (!AppConfig.hasSupabase) return;
    _pushPausingScanner<void>(
      MaterialPageRoute(builder: (_) => const AdminScreen()),
    );
  }

  Future<void> _toggleTorch() async {
    try {
      await _scannerController.toggleTorch();
    } catch (e) {
      debugPrint('Flaş değiştirilemedi: $e');
    }
  }

  // geçmiş

  void _openHistorySheet() async {
    final history = await _services.history.getHistory();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (context, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Tarama Geçmişi',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  if (history.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        await _services.history.clearHistory();
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Temizle'),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: history.isEmpty
                  ? const Center(child: Text('Henüz taranmış ürün yok.'))
                  : ListView.separated(
                      controller: scrollController,
                      itemCount: history.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = history[index];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: statusColor(item.status),
                            child: Icon(statusIcon(item.status),
                                color: Colors.white),
                          ),
                          title: Text(item.productName,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            item.detectedItems.isNotEmpty
                                ? item.detectedItems.join(', ')
                                : item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          MobileScanner(
            controller: _scannerController,
            onDetect: (capture) {
              final barcodes = capture.barcodes;
              if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
                _onBarcodeDetected(barcodes.first.rawValue!);
              }
            },
          ),
          Center(
            child: Container(
              width: 260,
              height: 170,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.greenAccent, width: 3),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          if (_isProcessing) const Center(child: CircularProgressIndicator()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Menü',
                    icon: const Icon(Icons.menu),
                    onPressed: _openMenu,
                  ),
                  // uzun basınca yönetim ekranı
                  GestureDetector(
                    onLongPress: _openAdmin,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Barkodu çerçeveye hizalayın',
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                  ),
                  // flaş göstergesi kameranın gerçek durumunu izler
                  ValueListenableBuilder<MobileScannerState>(
                    valueListenable: _scannerController,
                    builder: (context, state, _) {
                      final torch = state.torchState;
                      return IconButton.filledTonal(
                        tooltip: 'Flaş',
                        icon: Icon(switch (torch) {
                          TorchState.on => Icons.flash_on,
                          TorchState.auto => Icons.flash_auto,
                          _ => Icons.flash_off,
                        }),
                        onPressed: torch == TorchState.unavailable
                            ? null
                            : _toggleTorch,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: ValueListenableBuilder<SensitivityProfile>(
                  valueListenable: _services.profile.profile,
                  builder: (context, profile, _) {
                    final flexible = profile == SensitivityProfile.flexible;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // esnek profil açıkken kullanıcı her an görebilsin
                        if (flexible)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ActionChip(
                              avatar: const Icon(Icons.tune, size: 18),
                              label: const Text(
                                  'Esnek profil: eser miktar uyarıları kapalı'),
                              onPressed: _openProfile,
                            ),
                          ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton.filledTonal(
                              tooltip: 'Favoriler',
                              icon: const Icon(Icons.star),
                              onPressed: _openFavorites,
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 20, vertical: 14),
                                ),
                                icon: const Icon(Icons.document_scanner),
                                label: const Text('İçindekiler Tara (OCR)'),
                                onPressed: () => _scanLabel(),
                              ),
                            ),
                            const SizedBox(width: 12),
                            IconButton.filledTonal(
                              tooltip: 'Şef Kartı',
                              icon: const Icon(Icons.restaurant_menu),
                              onPressed: _openChefCard,
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
