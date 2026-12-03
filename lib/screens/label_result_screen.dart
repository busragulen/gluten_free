import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../services/gluten_analyzer.dart';
import '../services/ocr_service.dart';
import '../widgets/result_card.dart';

enum LabelResultAction { retake, report }

class LabelResultScreen extends StatefulWidget {
  final String imagePath;
  final OcrScan scan;
  final AnalysisResult result;
  final String productName;
  final bool canReport;

  const LabelResultScreen({
    super.key,
    required this.imagePath,
    required this.scan,
    required this.result,
    this.productName = 'Etiket Taraması (OCR)',
    this.canReport = false,
  });

  @override
  State<LabelResultScreen> createState() => _LabelResultScreenState();
}

class _LabelResultScreenState extends State<LabelResultScreen> {
  late final Future<Size> _imageSize = _readImageSize();

  Future<Size> _readImageSize() async {
    final bytes = await File(widget.imagePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final size =
        Size(frame.image.width.toDouble(), frame.image.height.toDouble());
    frame.image.dispose();
    codec.dispose();
    return size;
  }

  @override
  Widget build(BuildContext context) {
    final color = statusColor(widget.result.status);
    final highlights = _highlights();

    return Scaffold(
      backgroundColor: color,
      appBar: AppBar(
        backgroundColor: color,
        foregroundColor: Colors.white,
        title: const Text('Tarama Sonucu'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                color: Colors.black,
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                ),
                child: FutureBuilder<Size>(
                  future: _imageSize,
                  builder: (context, snap) {
                    if (!snap.hasData) {
                      return const SizedBox(
                        height: 200,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final size = snap.data!;
                    return InteractiveViewer(
                      maxScale: 5,
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: size.width / size.height,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.file(File(widget.imagePath),
                                  fit: BoxFit.fill),
                              CustomPaint(
                                painter: _HighlightPainter(highlights, size),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (highlights.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Riskli kelimeler fotoğrafta işaretlendi. Yakınlaştırmak için iki parmakla açın.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            const SizedBox(height: 16),
            ResultCard(
              result: widget.result,
              productName: widget.productName,
              actions: [
                ResultAction(
                  label: 'Yeni Ürün Tara',
                  icon: Icons.qr_code_scanner,
                  primary: true,
                  onPressed: () => Navigator.pop(context),
                ),
                ResultAction(
                  label: 'Tekrar Çek',
                  icon: Icons.refresh,
                  onPressed: () =>
                      Navigator.pop(context, LabelResultAction.retake),
                ),
                if (widget.canReport)
                  ResultAction(
                    label: 'Bu Etiketle Ürünü Bildir',
                    icon: Icons.outgoing_mail,
                    onPressed: () =>
                        Navigator.pop(context, LabelResultAction.report),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<_Highlight> _highlights() {
    final flagged = widget.result.flaggedWords;
    final traces = widget.result.traceWords;
    if (flagged.isEmpty && traces.isEmpty) return const [];
    final out = <_Highlight>[];
    for (final w in widget.scan.words) {
      final words = GlutenAnalyzer.wordsOf(w.text);
      if (words.any(flagged.contains)) {
        out.add(_Highlight(w.box, Colors.redAccent));
      } else if (words.any(traces.contains)) {
        out.add(_Highlight(w.box, Colors.amberAccent));
      }
    }
    return out;
  }
}

class _Highlight {
  final Rect box;
  final Color color;
  const _Highlight(this.box, this.color);
}

class _HighlightPainter extends CustomPainter {
  final List<_Highlight> highlights;
  final Size imageSize;

  _HighlightPainter(this.highlights, this.imageSize);

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / imageSize.width;
    final sy = size.height / imageSize.height;
    for (final h in highlights) {
      final r = Rect.fromLTRB(
        h.box.left * sx - 3,
        h.box.top * sy - 3,
        h.box.right * sx + 3,
        h.box.bottom * sy + 3,
      );
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(4));
      canvas.drawRRect(rr, Paint()..color = h.color.withValues(alpha: 0.25));
      canvas.drawRRect(
        rr,
        Paint()
          ..color = h.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_HighlightPainter old) =>
      old.highlights != highlights || old.imageSize != imageSize;
}
