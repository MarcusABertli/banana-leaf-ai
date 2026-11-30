import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../config/disease_classes.dart';
import '../services/model_service.dart';
import '../services/yolo26_inference_service.dart';
import 'camera_screen.dart';
import 'settings_screen.dart';
import 'upload_screen.dart';

/// Modern agricultural AI home dashboard
class HomeScreen extends StatefulWidget {
  final ModelService modelService;

  const HomeScreen({super.key, required this.modelService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isCheckingModel = true;
  bool _modelAvailable = false;
  int _targetFps = AppConfig.defaultTargetFps;

  @override
  void initState() {
    super.initState();
    _checkModelStatus();
    // Warm up the ONNX singleton inference session asynchronously in background
    YOLO26InferenceService().initialize().catchError((Object e) {
      debugPrint('Background model pre-init: $e');
      return false;
    });
  }

  Future<void> _checkModelStatus() async {
    setState(() => _isCheckingModel = true);
    final available = await widget.modelService.verifyModelStatus();
    if (mounted) {
      setState(() {
        _modelAvailable = available;
        _isCheckingModel = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF00E676);
    const darkBg = Color(0xFF0D130E);
    const cardBg = Color(0xFF161F18);

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          AppConfig.appName,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
            fontSize: 18.0,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: Colors.white70),
            onPressed: () async {
              final result = await Navigator.push<Map<String, dynamic>>(
                context,
                MaterialPageRoute(
                  builder: (context) => SettingsScreen(
                    modelService: widget.modelService,
                    currentConfidence: AppConfig.confidenceThreshold,
                    currentFps: _targetFps,
                  ),
                ),
              );
              if (mounted) {
                setState(() {
                  if (result != null) {
                    _targetFps = result['fps'] ?? _targetFps;
                  }
                });
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _checkModelStatus,
          color: primaryGreen,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Hero Banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24.0),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1B3825), Color(0xFF0F2317)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24.0),
                    border: Border.all(color: primaryGreen.withAlpha(80), width: 1.2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12.0),
                            decoration: BoxDecoration(
                              color: primaryGreen.withAlpha(40),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.eco_rounded, color: primaryGreen, size: 28.0),
                          ),
                          const SizedBox(width: 14.0),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'BANANA LEAF AI',
                                  style: TextStyle(
                                    color: primaryGreen,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.0,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                SizedBox(height: 4.0),
                                Text(
                                  'Live Leaf Segmentation',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 20.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16.0),
                      const Text(
                        'Use AI to detect banana leaf health and supported diseases in real-time or from gallery photos with 100% offline edge inference.',
                        style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.4),
                      ),
                      const SizedBox(height: 20.0),

                      // Model Status Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(90),
                          borderRadius: BorderRadius.circular(12.0),
                          border: Border.all(
                            color: _modelAvailable ? primaryGreen : Colors.redAccent,
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_isCheckingModel)
                              const SizedBox(
                                width: 14.0,
                                height: 14.0,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.0,
                                  color: Colors.white70,
                                ),
                              )
                            else
                              Icon(
                                _modelAvailable ? Icons.check_circle : Icons.error,
                                color: _modelAvailable ? primaryGreen : Colors.redAccent,
                                size: 16.0,
                              ),
                            const SizedBox(width: 8.0),
                            Text(
                              _isCheckingModel
                                  ? 'Verifying AI Model...'
                                  : _modelAvailable
                                      ? 'AI Model Ready (Offline ONNX)'
                                      : 'AI model not found',
                              style: TextStyle(
                                color: _modelAvailable ? Colors.white : Colors.redAccent,
                                fontSize: 12.0,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24.0),

                // Primary Action Button: Start Live Camera
                SizedBox(
                  width: double.infinity,
                  height: 54.0,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _modelAvailable ? primaryGreen : Colors.grey[800],
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16.0),
                      ),
                      elevation: _modelAvailable ? 4.0 : 0.0,
                    ),
                    icon: const Icon(Icons.camera_alt_rounded, size: 22.0),
                    label: Text(
                      _modelAvailable ? 'Start Live Detection' : 'Model Unavailable',
                      style: const TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                    onPressed: _modelAvailable
                        ? () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => CameraScreen(
                                  confidenceThreshold: AppConfig.confidenceThreshold,
                                  targetFps: _targetFps,
                                ),
                              ),
                            );
                          }
                        : () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('AI model asset not found! Please check assets/models/model.onnx'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                          },
                  ),
                ),

                const SizedBox(height: 12.0),

                // Secondary Action Button: Upload Image from Gallery
                SizedBox(
                  width: double.infinity,
                  height: 54.0,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryGreen,
                      side: BorderSide(
                        color: _modelAvailable ? primaryGreen : Colors.grey[800]!,
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16.0),
                      ),
                    ),
                    icon: const Icon(Icons.photo_library_rounded, size: 22.0),
                    label: const Text(
                      'Upload Image',
                      style: TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                    onPressed: _modelAvailable
                        ? () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => UploadScreen(
                                  confidenceThreshold: AppConfig.confidenceThreshold,
                                ),
                              ),
                            );
                          }
                        : null,
                  ),
                ),

                const SizedBox(height: 32.0),

                // Supported Classes Section
                const Text(
                  'Supported Classes (4)',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17.0,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12.0),

                ...DiseaseClasses.classes.values.map((info) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12.0),
                    padding: const EdgeInsets.all(16.0),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16.0),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 14.0,
                          height: 14.0,
                          margin: const EdgeInsets.only(top: 4.0),
                          decoration: BoxDecoration(
                            color: info.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 14.0),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    info.name,
                                    style: TextStyle(
                                      color: info.color,
                                      fontSize: 16.0,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(width: 8.0),
                                  if (info.isHealthy)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8.0,
                                        vertical: 2.0,
                                      ),
                                      decoration: BoxDecoration(
                                        color: primaryGreen.withAlpha(40),
                                        borderRadius: BorderRadius.circular(6.0),
                                      ),
                                      child: const Text(
                                        'Healthy Leaf',
                                        style: TextStyle(
                                          color: primaryGreen,
                                          fontSize: 10.0,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4.0),
                              Text(
                                info.description,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                const SizedBox(height: 20.0),

                // Privacy & Offline Notice
                Container(
                  padding: const EdgeInsets.all(14.0),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(8),
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.lock_outline, color: Colors.white54, size: 20.0),
                      SizedBox(width: 12.0),
                      Expanded(
                        child: Text(
                          '100% Offline AI: Camera video frames are processed on-device and never transmitted to the internet or external servers.',
                          style: TextStyle(color: Colors.white54, fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
