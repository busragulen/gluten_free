import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

class OcrService {
  static final ImagePicker _picker = ImagePicker();

  static Future<String?> scanIngredientsText({
    ImageSource source = ImageSource.camera,
  }) async {
    final XFile? image = await _picker.pickImage(
      source: source,
      imageQuality: 85, 
    );

    if (image == null) return null; 

    final inputImage = InputImage.fromFilePath(image.path);
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final RecognizedText recognizedText = await textRecognizer.processImage(inputImage);
      return recognizedText.text;
    } finally {
      await textRecognizer.close();
    }
  }
}