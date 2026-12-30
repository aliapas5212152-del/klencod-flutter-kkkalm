import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'dart:io';

late List<CameraDescription> cameras;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  cameras = await availableCameras();
  runApp(const MaterialApp(home: PersonDetectorScreen(), debugShowCheckedModeBanner: false));
}

class PersonDetectorScreen extends StatefulWidget {
  const PersonDetectorScreen({super.key});

  @override
  State<PersonDetectorScreen> createState() => _PersonDetectorScreenState();
}

class _PersonDetectorScreenState extends State<PersonDetectorScreen> {
  CameraController? _controller;
  late ObjectDetector _objectDetector;
  final FlutterTts _flutterTts = FlutterTts();
  
  bool _isBusy = false;
  bool _personDetected = false;
  DateTime _lastSpoken = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _initTts();
    _initDetector();
    _initCamera();
  }

  Future<void> _initTts() async {
    await _flutterTts.setLanguage("ar-SA");
    await _flutterTts.setSpeechRate(0.5);
  }

  void _initDetector() {
    final options = ObjectDetectorOptions(
      mode: DetectionMode.stream,
      classifyObjects: true,
      multipleObjects: true,
    );
    _objectDetector = ObjectDetector(options: options);
  }

  Future<void> _initCamera() async {
    if (cameras.isEmpty) return;
    // استخدام الكاميرا الأمامية (غيرها إلى cameras[0] للكاميرا الخلفية)
    final camera = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _controller = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
    );

    await _controller!.initialize();
    if (!mounted) return;
    setState(() {});

    _controller!.startImageStream(_processCameraImage);
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isBusy) return;
    _isBusy = true;

    try {
      final inputImage = _inputImageFromCameraImage(image);
      if (inputImage == null) return;

      final objects = await _objectDetector.processImage(inputImage);
      bool foundPerson = false;

      for (final obj in objects) {
        for (final label in obj.labels) {
          // التحقق من وجود شخص (Person)
          if (label.text.toLowerCase().contains('person') || label.index == 0) {
            foundPerson = true;
            break;
          }
        }
      }

      if (mounted) {
        setState(() => _personDetected = foundPerson);
      }

      if (foundPerson) {
        _speakSalawat();
      }
    } catch (e) {
      debugPrint("Error: $e");
    } finally {
      _isBusy = false;
    }
  }

  Future<void> _speakSalawat() async {
    final now = DateTime.now();
    // الانتظار 6 ثوانٍ بين كل نطق وآخر
    if (now.difference(_lastSpoken).inSeconds >= 6) {
      _lastSpoken = now;
      await _flutterTts.speak("اللهم صلي على محمد وعلى آل محمد");
    }
  }

  InputImage? _inputImageFromCameraImage(CameraImage image) {
    if (_controller == null) return null;
    final sensorOrientation = _controller!.description.sensorOrientation;
    final rotation = InputImageRotationValue.fromRawValue(sensorOrientation) ?? InputImageRotation.rotation0deg;
    final format = InputImageFormatValue.fromRawValue(image.format.raw) ?? InputImageFormat.nv21;

    return InputImage.fromBytes(
      bytes: image.planes[0].bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes[0].bytesPerRow,
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    _objectDetector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.green)),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text("راصد الأشخاص الذكي"),
        backgroundColor: Colors.green[900],
        centerTitle: true,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          CameraPreview(_controller!),
          if (_personDetected)
            Positioned(
              bottom: 40,
              left: 20,
              right: 20,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Text(
                  "اللهم صلِّ على محمد وعلى آل محمد",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
