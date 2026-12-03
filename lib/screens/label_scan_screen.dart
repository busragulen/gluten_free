import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../services/gluten_analyzer.dart';
import '../services/ocr_service.dart';

class LabelCapture {
  final String imagePath;
  final OcrScan? scan;
  final bool fromCamera;

  const LabelCapture({
    required this.imagePath,
    this.scan,
    this.fromCamera = true,
  });
}

class LabelScanScreen extends StatefulWidget {
  final String title;
  final String hint;

  // true: sadece fotoğraf çeker, ocr ve otomatik çekim yok
  final bool captureOnly;
  final bool allowGallery;

  const LabelScanScreen({
    super.key,
    this.title = 'İçindekiler Tarama',
    this.hint = 'İçindekiler kısmını çerçeveye alın',
    this.captureOnly = false,
    this.allowGallery = true,
  });

  @override
  State<LabelScanScreen> createState() => _LabelScanScreenState();
}

class _LabelScanScreenState extends State<LabelScanScreen>
    with WidgetsBindingObserver {
  static const _frameInterval = Duration(milliseconds: 400);
  static const _readyFramesNeeded = 2;

  static const _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  CameraController? _controller;
  CameraDescription? _camera;
  final TextRecognizer _recognizer =
      TextRecognizer(script: TextRecognitionScript.latin);

  bool _initializing = false;
  bool _frameBusy = false;
  bool _capturing = false;
  bool _torchOn = false;
  bool _listDetected = false;
  int _readyStreak = 0;
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _recognizer.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (controller == null) return;
      _controller = null;
      if (mounted) setState(() {});
      controller.dispose();
    } else if (state == AppLifecycleState.resumed && controller == null) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    // izin penceresi lifecycle'ı tetikler, çift başlatmayı önle
    if (_initializing) return;
    _initializing = true;
    try {
      final cameras = await availableCameras();
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      try {
        await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } catch (_) {}
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _camera = camera;
      setState(() {
        _controller = controller;
        _error = null;
        _torchOn = false;
      });
      if (!widget.captureOnly) {
        await controller.startImageStream(_onFrame);
      }
    } on CameraException catch (e) {
      debugPrint('Kamera hatası: ${e.code} ${e.description}');
      if (!mounted) return;
      setState(() => _error = e.code.contains('AccessDenied')
          ? 'Kamera izni verilmedi. Ayarlardan kamera iznini açın.'
          : 'Kamera açılamadı.');
    } catch (e) {
      debugPrint('Kamera başlatılamadı: $e');
      if (mounted) setState(() => _error = 'Kamera açılamadı.');
    } finally {
      _initializing = false;
    }
  }

  Future<void> _onFrame(CameraImage image) async {
    if (_frameBusy || _capturing) return;
    final now = DateTime.now();
    if (now.difference(_lastFrame) < _frameInterval) return;
    _lastFrame = now;
    _frameBusy = true;
    try {
      final input = _toInputImage(image);
      if (input == null) return;
      final recognized = await _recognizer.processImage(input);
      if (!mounted || _capturing) return;
      final ready = GlutenAnalyzer.looksLikeIngredientList(recognized.text);
      _readyStreak = ready ? _readyStreak + 1 : 0;
      if (ready != _listDetected) setState(() => _listDetected = ready);
      if (_readyStreak >= _readyFramesNeeded) unawaited(_capture());
    } catch (e) {
      debugPrint('Kare işlenemedi: $e');
    } finally {
      _frameBusy = false;
    }
  }

  InputImage? _toInputImage(CameraImage image) {
    final controller = _controller;
    final camera = _camera;
    if (controller == null || camera == null) return null;

    final sensor = camera.sensorOrientation;
    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensor);
    } else if (Platform.isAndroid) {
      var compensation = _orientations[controller.value.deviceOrientation];
      if (compensation == null) return null;
      compensation = camera.lensDirection == CameraLensDirection.front
          ? (sensor + compensation) % 360
          : (sensor - compensation + 360) % 360;
      rotation = InputImageRotationValue.fromRawValue(compensation);
    }
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888)) {
      return null;
    }
    if (image.planes.length != 1) return null;
    final plane = image.planes.first;

    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _stopStream() async {
    final controller = _controller;
    if (controller != null && controller.value.isStreamingImages) {
      try {
        await controller.stopImageStream();
      } catch (_) {}
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (_capturing || controller == null || !controller.value.isInitialized) {
      return;
    }
    setState(() => _capturing = true);
    try {
      await _stopStream();
      final file = await controller.takePicture();
      if (_torchOn) {
        try {
          await controller.setFlashMode(FlashMode.off);
        } catch (_) {}
      }
      final scan =
          widget.captureOnly ? null : await OcrService.recognizeFile(file.path);
      if (!mounted) return;
      Navigator.pop(context, LabelCapture(imagePath: file.path, scan: scan));
    } catch (e) {
      debugPrint('Fotoğraf çekilemedi: $e');
      if (!mounted) return;
      setState(() {
        _capturing = false;
        _readyStreak = 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fotoğraf çekilemedi, tekrar deneyin.')),
      );
      if (!widget.captureOnly && controller.value.isInitialized) {
        try {
          await controller.startImageStream(_onFrame);
        } catch (_) {}
      }
    }
  }

  Future<void> _pickFromGallery() async {
    if (_capturing) return;
    setState(() => _capturing = true);
    try {
      await _stopStream();
      final path = await OcrService.pickFromGallery();
      if (path == null) {
        if (!mounted) return;
        setState(() => _capturing = false);
        if (!widget.captureOnly && _controller != null) {
          await _controller!.startImageStream(_onFrame);
        }
        return;
      }
      final scan = await OcrService.recognizeFile(path);
      if (!mounted) return;
      Navigator.pop(
        context,
        LabelCapture(imagePath: path, scan: scan, fromCamera: false),
      );
    } catch (e) {
      debugPrint('Galeri hatası: $e');
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.setFlashMode(_torchOn ? FlashMode.off : FlashMode.torch);
      setState(() => _torchOn = !_torchOn);
    } catch (e) {
      debugPrint('Flaş değiştirilemedi: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final statusText = _capturing
        ? 'Okunuyor…'
        : widget.captureOnly
            ? widget.hint
            : _listDetected
                ? 'İçindekiler bulundu, sabit tutun…'
                : widget.hint;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            )
          else if (controller == null || !controller.value.isInitialized)
            const Center(child: CircularProgressIndicator())
          else
            ClipRect(
              child: OverflowBox(
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: 100,
                    height: 100 * controller.value.aspectRatio,
                    child: CameraPreview(controller),
                  ),
                ),
              ),
            ),

          IgnorePointer(
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 0.88,
                heightFactor: 0.5,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: _listDetected ? Colors.greenAccent : Colors.white70,
                      width: 3,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ),

          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusText,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
            ),
          ),

          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (widget.allowGallery)
                      IconButton.filledTonal(
                        tooltip: 'Galeriden Seç',
                        icon: const Icon(Icons.photo_library),
                        onPressed: _capturing ? null : _pickFromGallery,
                      )
                    else
                      const SizedBox(width: 48),
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: _capturing ? null : _capture,
                        child: _capturing
                            ? const SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                    strokeWidth: 3, color: Colors.white),
                              )
                            : const Icon(Icons.camera_alt, size: 32),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Flaş',
                      icon: Icon(_torchOn ? Icons.flash_on : Icons.flash_off),
                      onPressed: _capturing ? null : _toggleTorch,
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
