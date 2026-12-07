import 'dart:io';
import 'dart:async'; // Timer ke liye
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:crypto/crypto.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:gal/gal.dart';

List<CameraDescription> cameras = [];

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  cameras = await availableCameras();
  runApp(const NoxCameraApp());
}

class NoxCameraApp extends StatelessWidget {
  const NoxCameraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nox Camera',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
        appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0),
      ),
      home: CameraScreen(),
    );
  }
}

class CameraScreen extends StatefulWidget {
  @override
  _CameraScreenState createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  int _selectedCameraIndex = 0;
  FlashMode _flashMode = FlashMode.off;
  bool _isUploading = false;
  File? _lastCapturedMedia;
  
  // Video Recording Variables
  bool _isVideoMode = false; 
  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _timer;

  double _scale = 1.0; 

  @override
  void initState() {
    super.initState();
    _requestPermissions();
    _initializeCamera(_selectedCameraIndex);
  }

  Future<void> _requestPermissions() async {
    await [Permission.camera, Permission.storage, Permission.photos, Permission.microphone].request();
  }

  Future<void> _initializeCamera(int index) async {
    if (_controller != null) await _controller!.dispose();
    
    // Audio enabled for Video Recording
    _controller = CameraController(cameras[index], ResolutionPreset.high, enableAudio: true);
    await _controller!.initialize();
    await _controller!.setFlashMode(_flashMode);
    if (mounted) setState(() {});
  }

  void _switchCamera() {
    if (cameras.length > 1 && !_isRecording) {
      _selectedCameraIndex = (_selectedCameraIndex + 1) % cameras.length;
      _initializeCamera(_selectedCameraIndex);
    }
  }

  void _toggleFlash() {
    if (_isRecording) return;
    setState(() {
      if (_flashMode == FlashMode.off) {
        _flashMode = FlashMode.always;
      } else if (_flashMode == FlashMode.always) {
        _flashMode = FlashMode.auto;
      } else {
        _flashMode = FlashMode.off;
      }
      _controller?.setFlashMode(_flashMode);
    });
  }

  // --- PHOTO CAPTURE ---
  Future<void> _takePicture() async {
    if (!_controller!.value.isInitialized || _isUploading) return;
    
    setState(() { _scale = 0.8; });
    await Future.delayed(const Duration(milliseconds: 100));
    setState(() { _scale = 1.0; });

    try {
      final XFile file = await _controller!.takePicture();
      await Gal.putImage(file.path); // Gallery me save

      setState(() { _lastCapturedMedia = File(file.path); });
      _uploadFile(File(file.path));
    } catch (e) {
      print(e);
    }
  }

  // --- VIDEO RECORDING ---
  Future<void> _startRecording() async {
    if (!_controller!.value.isInitialized || _isRecording) return;

    await _controller!.startVideoRecording();
    setState(() {
      _isRecording = true;
      _recordSeconds = 0;
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() { _recordSeconds++; });
    });
  }

  Future<void> _stopRecording() async {
    if (!_controller!.value.isRecordingVideo) return;

    _timer?.cancel();
    final XFile file = await _controller!.stopVideoRecording();
    
    setState(() {
      _isRecording = false;
      _lastCapturedMedia = File(file.path);
    });

    await Gal.putVideo(file.path); // Video Gallery me save
    _uploadFile(File(file.path));
  }

  Future<void> _pickFromGallery() async {
    final ImagePicker picker = ImagePicker();
    final XFile? media = await picker.pickMedia(); // Image ya Video dono select kar sakte hain
    if (media != null) {
      setState(() { _lastCapturedMedia = File(media.path); });
      _uploadFile(File(media.path));
    }
  }

  Future<void> _uploadFile(File file) async {
    setState(() { _isUploading = true; });
    try {
      final bytes = await file.readAsBytes();
      final hash = md5.convert(bytes).toString();

      var request = http.MultipartRequest(
        'POST',
        // 👇 YAHAN APNA RENDER URL DAALEIN 👇
        Uri.parse('https://nox-camera-backend.onrender.com/upload'), 
      );

      request.fields['hash'] = hash;
      request.files.add(await http.MultipartFile.fromPath('media', file.path));

      var response = await request.send();
      if (response.statusCode == 200) {
        _showSnack('Backup Successful! ✅', Colors.green);
      } else {
        throw Exception('Server Error');
      }
    } catch (e) {
      _showSnack('Upload Failed. Check Internet! ❌', Colors.red);
    } finally {
      setState(() { _isUploading = false; });
    }
  }

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg, style: const TextStyle(color: Colors.white)), backgroundColor: color),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: Colors.cyanAccent)));
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // 1. Camera Preview
            Positioned.fill(child: CameraPreview(_controller!)),

            // 2. Recording Timer (Sirf tab dikhega jab recording on ho)
            if (_isRecording)
              Positioned(
                top: 50, left: 0, right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(color: Colors.red.withOpacity(0.8), borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      '🔴 ${_recordSeconds ~/ 60}:${(_recordSeconds % 60).toString().padLeft(2, '0')}',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),

            // 3. Top Bar (Flash & Settings)
            Positioned(
              top: 20, left: 20, right: 20,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildTopIcon(
                    icon: _flashMode == FlashMode.off ? Icons.flash_off : (_flashMode == FlashMode.always ? Icons.flash_on : Icons.flash_auto),
                    onTap: _toggleFlash,
                  ),
                  _buildTopIcon(icon: Icons.settings, onTap: () {}),
                ],
              ),
            ),

            // 4. Uploading Indicator
            if (_isUploading)
              Container(
                color: Colors.black54,
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: Colors.cyanAccent),
                      SizedBox(height: 10),
                      Text("Uploading to Telegram...", style: TextStyle(color: Colors.white))
                    ],
                  ),
                ),
              ),

            // 5. Bottom Controls
            Positioned(
              bottom: 30, left: 0, right: 0,
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Gallery Thumbnail
                      GestureDetector(
                        onTap: _isRecording ? null : _pickFromGallery,
                        child: Container(
                          width: 50, height: 50,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white, width: 2),
                            image: _lastCapturedMedia != null 
                                ? DecorationImage(image: FileImage(_lastCapturedMedia!), fit: BoxFit.cover)
                                : null,
                          ),
                          child: _lastCapturedMedia == null ? const Icon(Icons.photo_library, color: Colors.white) : null,
                        ),
                      ),
                      
                      // Shutter Button (Photo / Video)
                      GestureDetector(
                        onTap: () {
                          if (_isVideoMode) {
                            _isRecording ? _stopRecording() : _startRecording();
                          } else {
                            _takePicture();
                          }
                        },
                        child: AnimatedScale(
                          scale: _scale,
                          duration: const Duration(milliseconds: 100),
                          child: Container(
                            width: 80, height: 80,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                            ),
                            child: Container(
                              margin: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                shape: _isRecording ? BoxShape.rectangle : BoxShape.circle,
                                borderRadius: _isRecording ? BorderRadius.circular(8) : null,
                                color: _isVideoMode ? Colors.red : Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Switch Camera Button
                      _buildTopIcon(icon: Icons.cameraswitch, onTap: _switchCamera),
                    ],
                  ),
                  const SizedBox(height: 25),
                  
                  // Mode Selector (Photo / Video)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (!_isRecording) setState(() { _isVideoMode = false; });
                        },
                        child: Text("PHOTO", style: TextStyle(color: !_isVideoMode ? Colors.amber : Colors.grey, fontSize: 14, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 30),
                      GestureDetector(
                        onTap: () {
                          if (!_isRecording) setState(() { _isVideoMode = true; });
                        },
                        child: Text("VIDEO", style: TextStyle(color: _isVideoMode ? Colors.redAccent : Colors.grey, fontSize: 14, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  )
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopIcon({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Colors.black38, shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 24),
      ),
    );
  }
}
