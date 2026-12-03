import 'dart:ui';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

class OcrWord {
  final String text;
  final Rect box;
  const OcrWord(this.text, this.box);
}

class OcrScan {
  final String text;
  final double? confidence;
  final List<OcrWord> words;

  const OcrScan({required this.text, this.confidence, this.words = const []});

  factory OcrScan.fromRecognized(RecognizedText recognized) {
    final confidences = <double>[];
    final words = <OcrWord>[];
    for (final block in recognized.blocks) {
      for (final line in block.lines) {
        final c = _lineConfidence(line);
        if (c != null) confidences.add(c);
        for (final element in line.elements) {
          words.add(OcrWord(element.text, element.boundingBox));
        }
      }
    }
    return OcrScan(
      text: recognized.text,
      confidence: confidences.isEmpty
          ? null
          : confidences.reduce((a, b) => a + b) / confidences.length,
      words: words,
    );
  }

  // ios'ta confidence gelmeyebilir
  static double? _lineConfidence(TextLine line) {
    try {
      final dynamic value = (line as dynamic).confidence;
      return value is num ? value.toDouble() : null;
    } catch (_) {
      return null;
    }
  }
}

class OcrService {
  static final ImagePicker _picker = ImagePicker();

  static Future<OcrScan> recognizeFile(String path) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result =
          await recognizer.processImage(InputImage.fromFilePath(path));
      return OcrScan.fromRecognized(result);
    } finally {
      await recognizer.close();
    }
  }

  static Future<String?> pickFromGallery() async {
    final image = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
      requestFullMetadata: false,
    );
    return image?.path;
  }
}
