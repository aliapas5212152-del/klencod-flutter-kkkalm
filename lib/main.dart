import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() {
  runApp(const MaterialApp(home: WebDetectorApp(), debugShowCheckedModeBanner: false));
}

class WebDetectorApp extends StatefulWidget {
  const WebDetectorApp({super.key});

  @override
  State<WebDetectorApp> createState() => _WebDetectorAppState();
}

class _WebDetectorAppState extends State<WebDetectorApp> {
  late final WebViewController _controller;

  final String htmlContent = '''
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<script src="https://jsdelivr.net"></script>
<script src="https://jsdelivr.net"></script>
<style>
  body { background: #121212; color: #fff; font-family: sans-serif; text-align: center; margin: 0; padding: 15px; }
  video { width: 100%; border-radius: 12px; border: 2px solid #4caf50; }
  #msg { display: none; margin-top: 15px; padding: 15px; background: #1b5e20; border-radius: 10px; font-size: 20px; font-weight: bold; }
</style>
</head>
<body>
  <h3 id="status">جاري تشغيل الذكاء الاصطناعي والكاميرا...</h3>
  <video id="vid" autoplay playsinline muted></video>
  <div id="msg">اللهم صلِّ على محمد وعلى آل محمد</div>
  <script>
    const vid = document.getElementById('vid');
    const status = document.getElementById('status');
    const msg = document.getElementById('msg');
    let lastTime = 0;

    function speak() {
      if (Date.now() - lastTime > 6000) {
        lastTime = Date.now();
        msg.style.display = 'block';
        setTimeout(() => msg.style.display = 'none', 4000);
        window.speechSynthesis.cancel();
        const u = new SpeechSynthesisUtterance("اللهم صلي على محمد وعلى آل محمد");
        u.lang = 'ar-SA';
        window.speechSynthesis.speak(u);
      }
    }

    async function start() {
      const model = await cocoSsd.load();
      const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "user" } });
      vid.srcObject = stream;
      vid.onloadeddata = () => {
        status.innerText = "الراصد يعمل الآن...";
        setInterval(async () => {
          const preds = await model.detect(vid);
          if (preds.some(p => p.class === 'person' && p.score > 0.6)) speak();
        }, 500);
      };
    }
    start();
  </script>
</body>
</html>
''';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadHtmlString(htmlContent, baseUrl: 'https://localhost');

    if (_controller.platform is AndroidWebViewController) {
      (_controller.platform as AndroidWebViewController)
          .setOnPlatformPermissionRequest((request) => request.grant());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(child: WebViewWidget(controller: _controller)),
    );
  }
}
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