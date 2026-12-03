import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../services/app_services.dart';
import '../services/submission_service.dart';
import 'label_scan_screen.dart';

class ReportScreen extends StatefulWidget {
  final String barcode;
  final SubmissionKind kind;
  final String? productName;
  final String? ingredientsPhotoPath;
  final String? ocrText;

  const ReportScreen({
    super.key,
    required this.barcode,
    required this.kind,
    this.productName,
    this.ingredientsPhotoPath,
    this.ocrText,
  });

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late final TextEditingController _name =
      TextEditingController(text: widget.productName ?? '');
  final TextEditingController _note = TextEditingController();

  String? _frontPhoto;
  late String? _ingredientsPhoto = widget.ingredientsPhotoPath;
  late String? _ocrText = widget.ocrText;
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _takeFront() async {
    final capture = await Navigator.push<LabelCapture>(
      context,
      MaterialPageRoute(
        builder: (_) => const LabelScanScreen(
          title: 'Ön Yüz Fotoğrafı',
          hint: 'Ürünün ön yüzünü çerçeveye alın',
          captureOnly: true,
          allowGallery: false,
        ),
      ),
    );
    if (capture != null && mounted) {
      setState(() => _frontPhoto = capture.imagePath);
    }
  }

  Future<void> _takeIngredients() async {
    final capture = await Navigator.push<LabelCapture>(
      context,
      MaterialPageRoute(
        builder: (_) => const LabelScanScreen(
          title: 'İçindekiler Fotoğrafı',
          allowGallery: false,
        ),
      ),
    );
    if (capture != null && mounted) {
      setState(() {
        _ingredientsPhoto = capture.imagePath;
        _ocrText = capture.scan?.text;
      });
    }
  }

  Future<void> _send() async {
    final ingredients = _ingredientsPhoto;
    if (ingredients == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('İçindekiler fotoğrafı gerekli.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await ServicesScope.of(context).submissions.submit(
        barcode: widget.barcode,
        kind: widget.kind,
        ingredientsPhotoPath: ingredients,
        frontPhotoPath: _frontPhoto,
        productName: _name.text,
        note: _note.text,
        ocrText: _ocrText,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on SubmissionException catch (e) {
      debugPrint('Bildirim gönderilemedi: $e');
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.userMessage)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCorrection = widget.kind == SubmissionKind.correction;
    return Scaffold(
      appBar: AppBar(
        title: Text(isCorrection ? 'Hata Bildir' : 'Ürünü Bildir'),
      ),
      body: !AppConfig.hasSupabase
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Bildirim servisi henüz yapılandırılmadı.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  isCorrection
                      ? 'Ürünün içeriği değişmiş veya sonuç hatalıysa güncel '
                          'etiketin fotoğrafını gönderin. İncelendikten sonra '
                          'kayıt güncellenir.'
                      : 'Bu ürün henüz veritabanında yok. Fotoğrafları '
                          'gönderin, doğrulandıktan sonra herkes için '
                          'eklenecek.',
                ),
                const SizedBox(height: 12),
                Text('Barkod: ${widget.barcode}',
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 16),
                TextField(
                  controller: _name,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Ürün adı (isteğe bağlı)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _PhotoTile(
                        label: 'İçindekiler *',
                        path: _ingredientsPhoto,
                        onTap: _sending ? null : _takeIngredients,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _PhotoTile(
                        label: 'Ön yüz',
                        path: _frontPhoto,
                        onTap: _sending ? null : _takeFront,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _note,
                  maxLength: 1000,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Not (isteğe bağlı)',
                    hintText: 'Örn: içerik değişmiş, eski etikette buğday yoktu',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Fotoğraflar yalnızca ürün kaydını doğrulamak için kullanılır. '
                  'Fotoğraflarda kişisel bilgi bulunmamasına dikkat edin.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                  label: Text(_sending ? 'Gönderiliyor…' : 'Gönder'),
                  onPressed: _sending ? null : _send,
                ),
              ],
            ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  final String label;
  final String? path;
  final VoidCallback? onTap;

  const _PhotoTile({required this.label, required this.path, this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 150,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: path == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.add_a_photo, size: 32),
                  const SizedBox(height: 8),
                  Text(label),
                ],
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(File(path!), fit: BoxFit.cover),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: double.infinity,
                      color: Colors.black54,
                      padding: const EdgeInsets.all(4),
                      child: Text(
                        '$label · değiştir',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
