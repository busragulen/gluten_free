import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'services/gluten_analyzer.dart';
import 'services/ocr_service.dart';

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: ScannerScreen(),
  ));
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  bool _isProcessing = false;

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
          _showAnalysisSheet(productName: name, result: result);
        } else {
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
        setState(() => _isProcessing = false);
        return;
      }

      final result = GlutenAnalyzer.analyze(ingredientsText: extractedText);
      _showAnalysisSheet(
        productName: 'Etiket Taraması (OCR)',
        result: result,
        rawText: extractedText,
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
    String? rawText,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          MobileScanner(
            onDetect: (capture) {
              final barcodes = capture.barcodes;
              if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
                _checkBarcode(barcodes.first.rawValue!);
              }
            },
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Barkodu okutun veya alttan etiket tarayın',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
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