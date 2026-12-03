import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'services/gluten_analyzer.dart';
import 'services/history_service.dart';
import 'services/ocr_service.dart';

void main() {
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xFF1B5E20),
      useMaterial3: true,
    ),
    home: const ScannerScreen(),
  ));
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final MobileScannerController _scannerController = MobileScannerController();
  bool _isProcessing = false;
  bool _isTorchOn = false;

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _checkBarcode(String barcode) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

    try {
      final url = Uri.parse('https://world.openfoodfacts.org/api/v0/product/$barcode.json');
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 1) {
          final product = data['product'];
          final String name = product['product_name'] ?? 'İsimsiz Ürün';
          final String ingredients = (product['ingredients_text_tr'] ??
                  product['ingredients_text'] ??
                  '')
              .toString();
          final String traces = (product['traces'] ?? '').toString();

          final result = GlutenAnalyzer.analyze(
            ingredientsText: ingredients,
            tracesText: traces,
          );

          await HistoryService.addRecord(ScanHistoryItem(
            productName: name,
            status: result.status,
            title: result.title,
            detectedItems: result.detectedItems,
            scannedAt: DateTime.now(),
          ));

          if (!mounted) return;
          _showAnalysisSheet(productName: name, result: result);
        } else {
          if (!mounted) return;
          _showNotFoundSheet(barcode);
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bağlantı hatası. İçindekiler (OCR) ile tarayabilirsiniz.')),
      );
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _scanWithOcr({ImageSource source = ImageSource.camera}) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

    try {
      final String? extractedText = await OcrService.scanIngredientsText(source: source);

      if (extractedText == null) {
        if (mounted) setState(() => _isProcessing = false);
        return;
      }

      final result = GlutenAnalyzer.analyze(ingredientsText: extractedText);

      await HistoryService.addRecord(ScanHistoryItem(
        productName: 'Etiket Taraması (OCR)',
        status: result.status,
        title: result.title,
        detectedItems: result.detectedItems,
        scannedAt: DateTime.now(),
      ));

      if (!mounted) return;
      _showAnalysisSheet(
        productName: 'Etiket Taraması (OCR)',
        result: result,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Etiket okunamadı: $e')),
      );
      setState(() => _isProcessing = false);
    }
  }

  void _showNotFoundSheet(String barcode) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.amber.shade800,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ürün Veritabanında Yok',
              style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Barkod ($barcode) kayıtlı değil. Ürünü çevirip içindekiler kısmını kamerayla tarayabilirsiniz.',
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.document_scanner),
                label: const Text('İçindekiler Kısmını Tara (OCR)'),
                onPressed: () {
                  Navigator.pop(context);
                  _scanWithOcr(source: ImageSource.camera);
                },
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      if (mounted) setState(() => _isProcessing = false);
    });
  }

  void _showAnalysisSheet({
    required String productName,
    required AnalysisResult result,
  }) {
    final Color bgColor = switch (result.status) {
      SafetyStatus.safe => Colors.green.shade700,
      SafetyStatus.warning => Colors.amber.shade800,
      SafetyStatus.danger => Colors.red.shade700,
    };

    showModalBottomSheet(
      context: context,
      backgroundColor: bgColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.title,
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              productName,
              style: const TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Text(result.summary, style: const TextStyle(color: Colors.white, fontSize: 15)),
            if (result.detectedItems.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'Tespit Edilenler:',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              ...result.detectedItems.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $item', style: const TextStyle(color: Colors.white, fontSize: 14)),
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Yeni Ürün Tara'),
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      if (mounted) setState(() => _isProcessing = false);
    });
  }

  void _openHistorySheet() async {
    final history = await HistoryService.getHistory();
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
                        await HistoryService.clearHistory();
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
                        final Color statusColor = switch (item.status) {
                          SafetyStatus.safe => Colors.green.shade700,
                          SafetyStatus.warning => Colors.amber.shade800,
                          SafetyStatus.danger => Colors.red.shade700,
                        };
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: statusColor,
                            child: Icon(
                              item.status == SafetyStatus.safe
                                  ? Icons.check
                                  : item.status == SafetyStatus.warning
                                      ? Icons.warning_amber
                                      : Icons.close,
                              color: Colors.white,
                            ),
                          ),
                          title: Text(item.productName, maxLines: 1, overflow: TextOverflow.ellipsis),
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
                _checkBarcode(barcodes.first.rawValue!);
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

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Tarama Geçmişi',
                    icon: const Icon(Icons.history),
                    onPressed: _openHistorySheet,
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Barkodu çerçeveye hizalayın',
                      style: TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Flaş',
                    icon: Icon(_isTorchOn ? Icons.flash_on : Icons.flash_off),
                    onPressed: () {
                      _scannerController.toggleTorch();
                      setState(() => _isTorchOn = !_isTorchOn);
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
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      ),
                      icon: const Icon(Icons.document_scanner),
                      label: const Text('İçindekiler Tara (OCR)'),
                      onPressed: () => _scanWithOcr(source: ImageSource.camera),
                    ),
                    const SizedBox(width: 12),
                    IconButton.filled(
                      tooltip: 'Galeriden Etiket Seç',
                      icon: const Icon(Icons.photo_library),
                      onPressed: () => _scanWithOcr(source: ImageSource.gallery),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}