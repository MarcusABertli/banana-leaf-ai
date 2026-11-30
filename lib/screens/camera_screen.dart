import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../config/disease_classes.dart';
import '../models/segmentation_result.dart';
import '../services/camera_service.dart';
import '../services/inference_service.dart';
import '../services/model_service.dart';
import '../services/result_decision_service.dart';
import '../services/yolo26_inference_service.dart';
import '../utils/coordinate_utils.dart';
import '../utils/image_utils.dart';
import '../widgets/confidence_indicator.dart';
import '../widgets/detection_card.dart';
import '../widgets/live_camera_view.dart';
import 'settings_screen.dart';

/// Full-screen live camera screen performing continuous YOLO26x segmentation
/// with banana leaf validation, temporal smoothing, and centralized decision logic.
class CameraScreen extends StatefulWidget {
  final double? confidenceThreshold;
  final int targetFps;

  const CameraScreen({
    super.key,
    this.confidenceThreshold,
    this.targetFps = AppConfig.defaultTargetFps,
  });

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with WidgetsBindingObserver {
  final CameraService _cameraService = CameraService();
  late final InferenceService _inferenceService;
  late final ResultDecisionService _decisionService;

  bool _isInitializing = true;
  bool _isInferring = true;
  bool _isProcessingFrame = false;

  DecisionResult? _latestDecision;
  List<SegmentationResult> _latestResults = [];
  LetterboxInfo? _latestLetterbox;
  Size _sourceSize = const Size(1280, 720);

  int _latencyMs = 0;
  double _currentFps = 0.0;
  int _frameCount = 0;
  DateTime _lastFpsUpdateTime = DateTime.now();
  int _lastInferenceTimeMs = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Persistent model singleton
    _inferenceService = YOLO26InferenceService();
    _decisionService = ResultDecisionService();
    _startSystem();
  }

  Future<void> _startSystem() async {
    setState(() => _isInitializing = true);

    // 1. Initialize ML inference engine
    final modelReady = await _inferenceService.initialize();
    if (!modelReady) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to load YOLO26x ONNX model.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }

    // 2. Initialize camera
    final cameraReady = await _cameraService.initialize();
    if (cameraReady && mounted) {
      await _cameraService.startImageStream(_handleCameraFrame);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_cameraService.errorMessage ?? 'Failed to initialize camera.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }

    if (mounted) {
      setState(() => _isInitializing = false);
    }
  }

  /// Real-time frame callback from camera stream
  void _handleCameraFrame(CameraImage image, int sensorOrientation) async {
    if (!_isInferring || _isProcessingFrame || !_inferenceService.isReady) {
      return;
    }

    // Frame skipping throttle based on targetFps
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final minIntervalMs = 1000 ~/ widget.targetFps;
    if (nowMs - _lastInferenceTimeMs < minIntervalMs) {
      return;
    }

    _isProcessingFrame = true;
    _lastInferenceTimeMs = nowMs;

    final stopwatch = Stopwatch()..start();

    try {
      // 1. Preprocess camera frame to normalized tensor with letterboxing
      final prepResult = ImageUtils.cameraImageToNormalizedTensor(
        cameraImage: image,
        targetWidth: AppConfig.modelInputWidth,
        targetHeight: AppConfig.modelInputHeight,
        sensorOrientation: sensorOrientation,
      );

      // 2. Banana Leaf Validation Layer (Filters out non-banana leaves & unrelated objects)
      final validation = await _decisionService.validator.validateTensor(
        tensor: prepResult.tensor,
        width: AppConfig.modelInputWidth,
        height: AppConfig.modelInputHeight,
        isUpload: false,
      );

      List<SegmentationResult> rawDetections = [];

      // 3. Only run heavy YOLO26x segmentation if validated as plant leaf or in live scanning
      final effectiveThreshold = widget.confidenceThreshold ?? AppConfig.confidenceThreshold;

      if (validation.isValidBananaLeaf) {
        rawDetections = await _inferenceService.runTensorInference(
          tensor: prepResult.tensor,
          confidenceThreshold: effectiveThreshold,
        );
      }

      // 4. Centralized Result Decision with Temporal Smoothing
      final decision = _decisionService.evaluate(
        validation: validation,
        rawDetections: rawDetections,
        confidenceThreshold: effectiveThreshold,
        isUpload: false,
        applyTemporalSmoothing: true,
      );

      stopwatch.stop();

      _frameCount++;
      final elapsedSinceFps = DateTime.now().difference(_lastFpsUpdateTime).inMilliseconds;
      if (elapsedSinceFps >= 1000) {
        _currentFps = (_frameCount * 1000.0) / elapsedSinceFps;
        _frameCount = 0;
        _lastFpsUpdateTime = DateTime.now();
      }

      if (mounted) {
        setState(() {
          _latestDecision = decision;
          _latestResults = decision.validDetections;
          _latestLetterbox = prepResult.letterbox;
          _latencyMs = stopwatch.elapsedMilliseconds;

          // Compute effective source size accounting for rotation
          final bool isRotated = (sensorOrientation == 90 || sensorOrientation == 270);
          _sourceSize = Size(
            isRotated ? image.height.toDouble() : image.width.toDouble(),
            isRotated ? image.width.toDouble() : image.height.toDouble(),
          );
        });
      }
    } catch (_) {
      // Gracefully continue stream on single frame error
    } finally {
      _isProcessingFrame = false;
    }
  }

  void _toggleInference() {
    setState(() {
      _isInferring = !_isInferring;
      if (!_isInferring) {
        _latestResults = [];
      }
    });
  }

  Future<void> _switchCamera() async {
    setState(() => _isInitializing = true);
    await _cameraService.switchCamera(_handleCameraFrame);
    if (mounted) {
      setState(() => _isInitializing = false);
    }
  }

  void _showDiseaseDetails(DiseaseInfo info) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161F18),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.0)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 14.0,
                    height: 14.0,
                    decoration: BoxDecoration(
                      color: info.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 12.0),
                  Text(
                    info.name,
                    style: TextStyle(
                      color: info.color,
                      fontSize: 22.0,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16.0),
              const Text(
                'Symptoms & Appearance',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14.0,
                ),
              ),
              const SizedBox(height: 6.0),
              Text(
                info.description,
                style: const TextStyle(color: Colors.white70, fontSize: 13.0, height: 1.4),
              ),
              const SizedBox(height: 18.0),
              const Text(
                'Agricultural Treatment & Management',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14.0,
                ),
              ),
              const SizedBox(height: 6.0),
              Text(
                info.treatment,
                style: const TextStyle(color: Colors.white70, fontSize: 13.0, height: 1.4),
              ),
              const SizedBox(height: 20.0),
            ],
          ),
        );
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_cameraService.isInitialized) return;

    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _cameraService.stopImageStream();
    } else if (state == AppLifecycleState.resumed) {
      if (_isInferring) {
        _cameraService.startImageStream(_handleCameraFrame);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraService.dispose();
    // Keep model in memory as persistent singleton per Requirement 14
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Live Camera Feed with Live Segmentation Overlay
          if (!_isInitializing && _cameraService.isInitialized && _cameraService.controller != null)
            LiveCameraView(
              controller: _cameraService.controller!,
              results: _latestResults,
              diseaseGroups: _latestDecision?.diseaseGroups,
              letterbox: _latestLetterbox,
              sourceSize: _sourceSize,
              isOutOfClass: _latestDecision?.isOutOfClass ?? false,
              isHealthy: _latestDecision?.isHealthy ?? false,
            )
          else
            const Center(
              child: CircularProgressIndicator(color: Color(0xFF00E676)),
            ),

          // 2. Top Header & Control Bar
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Back Button
                    CircleAvatar(
                      backgroundColor: Colors.black.withAlpha(150),
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),

                    // Metrics Indicator
                    ConfidenceIndicator(
                      latencyMs: _latencyMs,
                      currentFps: _currentFps,
                      detectionCount: _latestResults.length,
                      isInferring: _isInferring,
                    ),

                    // Switch Camera and Settings controls
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          backgroundColor: Colors.black.withAlpha(150),
                          child: IconButton(
                            icon: const Icon(Icons.tune_rounded, color: Colors.white, size: 20.0),
                            tooltip: 'Detection Settings',
                            onPressed: () async {
                              _cameraService.stopImageStream();
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => SettingsScreen(
                                    modelService: ModelService(),
                                    currentConfidence: AppConfig.confidenceThreshold,
                                    currentFps: widget.targetFps,
                                  ),
                                ),
                              );
                              if (mounted) {
                                setState(() {});
                                if (_isInferring) {
                                  _cameraService.startImageStream(_handleCameraFrame);
                                }
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8.0),
                        CircleAvatar(
                          backgroundColor: Colors.black.withAlpha(150),
                          child: IconButton(
                            icon: const Icon(Icons.flip_camera_ios, color: Colors.white, size: 20.0),
                            onPressed: _switchCamera,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 3. Floating Bottom Controls & Detection Card
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Floating Toggle Inference Button
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16.0, bottom: 8.0),
                      child: FloatingActionButton.small(
                        backgroundColor: _isInferring ? const Color(0xFF00E676) : Colors.grey[700],
                        foregroundColor: Colors.black,
                        onPressed: _toggleInference,
                        tooltip: _isInferring ? 'Pause Inference' : 'Resume Inference',
                        child: Icon(_isInferring ? Icons.pause : Icons.play_arrow),
                      ),
                    ),
                  ),

                  // Bottom Detection Summary Card
                  DetectionCard(
                    decision: _latestDecision,
                    results: _latestResults,
                    diseaseGroups: _latestDecision?.diseaseGroups,
                    onDiseaseTap: _showDiseaseDetails,
                    onInfoTap: (_latestDecision != null && _latestDecision!.isValidBananaLeaf)
                        ? () {
                            final int classId = _latestResults.isNotEmpty
                                ? _latestResults.first.classId
                                : (_latestDecision!.isHealthy ? DiseaseClasses.healtyId : DiseaseClasses.sigatokaId);
                            final info = DiseaseClasses.getInfo(classId);
                            if (info != null) _showDiseaseDetails(info);
                          }
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
