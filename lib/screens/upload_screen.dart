import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import '../config/app_config.dart';
import '../config/disease_classes.dart';
import '../models/segmentation_result.dart';
import '../services/inference_service.dart';
import '../services/model_service.dart';
import '../services/result_decision_service.dart';
import '../services/yolo26_inference_service.dart';
import '../utils/coordinate_utils.dart';
import '../widgets/detection_card.dart';
import '../widgets/segmentation_overlay.dart';
import 'settings_screen.dart';

/// Screen enabling users to upload an image from the gallery,
/// run banana-leaf validation, YOLO26x segmentation, and view diagnosis.
class UploadScreen extends StatefulWidget {
  final double? confidenceThreshold;

  const UploadScreen({
    super.key,
    this.confidenceThreshold,
  });

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  final ImagePicker _picker = ImagePicker();
  late final InferenceService _inferenceService;
  late final ResultDecisionService _decisionService;

  File? _imageFile;
  bool _isProcessing = false;
  bool _isPickingImage = false;
  String? _errorMessage;

  DecisionResult? _decision;
  List<SegmentationResult> _detections = [];
  LetterboxInfo? _letterbox;
  Size _imageSize = const Size(640, 640);
  int _latencyMs = 0;

  @override
  void initState() {
    super.initState();
    _inferenceService = YOLO26InferenceService();
    _decisionService = ResultDecisionService();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pickImage();
    });
  }

  /// Launches phone gallery image picker with re-entrancy protection
  Future<void> _pickImage() async {
    if (_isPickingImage || _isProcessing) return;
    _isPickingImage = true;

    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 95,
      );

      if (picked != null) {
        final file = File(picked.path);
        if (mounted) {
          setState(() {
            _imageFile = file;
            _isProcessing = true;
            _errorMessage = null;
            _decision = null;
            _detections = [];
          });
        }

        await _processImage(file);
      }
    } on PlatformException catch (e) {
      if (e.code == 'already_active') {
        // Picker intent is already active or in transition; suppress gracefully
        return;
      }
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to pick image: ${e.message ?? e.toString()}';
          _isProcessing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to pick image: $e';
          _isProcessing = false;
        });
      }
    } finally {
      _isPickingImage = false;
    }
  }

  /// Complete upload analysis pipeline:
  /// Preprocessing -> Banana Leaf Validation -> YOLO26x -> Decision Engine
  Future<void> _processImage(File file) async {
    final stopwatch = Stopwatch()..start();

    try {
      // 1. Ensure inference model is ready
      if (!_inferenceService.isReady) {
        await _inferenceService.initialize();
      }

      // 2. Decode image file bytes
      final Uint8List bytes = await file.readAsBytes();
      final img.Image? decoded = img.decodeImage(bytes);

      if (decoded == null) {
        if (mounted) {
          setState(() {
            _errorMessage = 'Unsupported or corrupted image file.';
            _isProcessing = false;
          });
        }
        return;
      }

      _imageSize = Size(decoded.width.toDouble(), decoded.height.toDouble());

      // 3. Banana Leaf Validation Layer (rejection of non-banana leaves and unrelated objects)
      final validation = await _decisionService.validator.validateImage(
        image: decoded,
        isUpload: true,
      );

      List<SegmentationResult> rawDetections = [];
      LetterboxInfo? letterbox;

      final effectiveThreshold = widget.confidenceThreshold ?? AppConfig.confidenceThreshold;

      // 4. Run YOLO26x Segmentation only if image contains foliage characteristics
      if (validation.isValidBananaLeaf) {
        final inferenceOutput = await _inferenceService.runImageInference(
          image: decoded,
          confidenceThreshold: effectiveThreshold,
        );
        rawDetections = inferenceOutput.results;
        letterbox = inferenceOutput.letterbox;
      } else {
        letterbox = LetterboxInfo.compute(
          sourceWidth: decoded.width,
          sourceHeight: decoded.height,
          targetWidth: AppConfig.modelInputWidth,
          targetHeight: AppConfig.modelInputHeight,
        );
      }

      // 5. Centralized Decision Engine evaluation (deterministic without temporal delay)
      final decision = _decisionService.evaluate(
        validation: validation,
        rawDetections: rawDetections,
        confidenceThreshold: effectiveThreshold,
        isUpload: true,
        applyTemporalSmoothing: false,
      );

      stopwatch.stop();

      if (mounted) {
        setState(() {
          _decision = decision;
          _detections = decision.validDetections;
          _letterbox = letterbox;
          _latencyMs = stopwatch.elapsedMilliseconds;
          _isProcessing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Analysis error: $e';
          _isProcessing = false;
        });
      }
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
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF00E676);
    const darkBg = Color(0xFF0D130E);

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Upload Leaf Diagnosis',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18.0),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded, color: Colors.white70),
            tooltip: 'Detection Settings',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => SettingsScreen(
                    modelService: ModelService(),
                    currentConfidence: AppConfig.confidenceThreshold,
                    currentFps: AppConfig.defaultTargetFps,
                  ),
                ),
              );
              if (mounted) {
                setState(() {});
                if (_imageFile != null && !_isProcessing) {
                  _processImage(_imageFile!);
                }
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.add_photo_alternate_outlined, color: primaryGreen),
            onPressed: (_isProcessing || _isPickingImage) ? null : _pickImage,
            tooltip: 'Pick another image',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // 1. Image Preview with Segmentation Overlay Stack
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(20.0),
                  border: Border.all(color: Colors.white12),
                ),
                clipBehavior: Clip.antiAlias,
                child: _imageFile != null
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          // Base uploaded image with contain fit
                          Image.file(
                            _imageFile!,
                            fit: BoxFit.contain,
                          ),

                          // Aligned segmentation mask overlay (mask only + R1..Rn labels)
                          if (_letterbox != null && !_isProcessing)
                            SegmentationOverlay(
                              results: _detections,
                              diseaseGroups: _decision?.diseaseGroups,
                              letterbox: _letterbox,
                              sourceSize: _imageSize,
                              fit: BoxFit.contain,
                              isOutOfClass: _decision?.isOutOfClass ?? false,
                              isHealthy: _decision?.isHealthy ?? false,
                            ),

                          // Processing spinner overlay
                          if (_isProcessing)
                            Container(
                              color: Colors.black.withAlpha(160),
                              child: const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircularProgressIndicator(color: primaryGreen),
                                    SizedBox(height: 16.0),
                                    Text(
                                      'Validating Banana Leaf & Segmenting...',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14.0,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      )
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.photo_library_outlined, color: Colors.white38, size: 64.0),
                            const SizedBox(height: 16.0),
                            const Text(
                              'No image selected',
                              style: TextStyle(color: Colors.white70, fontSize: 16.0),
                            ),
                            const SizedBox(height: 16.0),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryGreen,
                                foregroundColor: Colors.black,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12.0),
                                ),
                              ),
                              icon: const Icon(Icons.add_photo_alternate),
                              label: const Text('Select from Gallery', style: TextStyle(fontWeight: FontWeight.bold)),
                              onPressed: (_isProcessing || _isPickingImage) ? null : _pickImage,
                            ),
                          ],
                        ),
                      ),
              ),
            ),

            // Latency indicator badge if analyzed
            if (_latencyMs > 0 && !_isProcessing)
              Padding(
                padding: const EdgeInsets.only(bottom: 4.0),
                child: Text(
                  'Inference Time: ${_latencyMs}ms',
                  style: const TextStyle(color: Colors.white38, fontSize: 11.5),
                ),
              ),

            // 2. Detection Result Card
            if (_decision != null && !_isProcessing)
              DetectionCard(
                decision: _decision,
                results: _detections,
                diseaseGroups: _decision?.diseaseGroups,
                isUpload: true,
                onDiseaseTap: _showDiseaseDetails,
                onInfoTap: (_decision!.isValidBananaLeaf)
                    ? () {
                        final int classId = _detections.isNotEmpty
                            ? _detections.first.classId
                            : (_decision!.isHealthy ? DiseaseClasses.healtyId : DiseaseClasses.sigatokaId);
                        final info = DiseaseClasses.getInfo(classId);
                        if (info != null) _showDiseaseDetails(info);
                      }
                    : null,
              )
            else if (_errorMessage != null)
              Container(
                margin: const EdgeInsets.all(16.0),
                padding: const EdgeInsets.all(16.0),
                decoration: BoxDecoration(
                  color: Colors.red.withAlpha(40),
                  borderRadius: BorderRadius.circular(16.0),
                  border: Border.all(color: Colors.redAccent),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.redAccent),
                    const SizedBox(width: 12.0),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Colors.white, fontSize: 13.0),
                      ),
                    ),
                  ],
                ),
              ),

            // 3. Bottom Button Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: SizedBox(
                width: double.infinity,
                height: 50.0,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14.0),
                    ),
                  ),
                  icon: const Icon(Icons.photo_library),
                  label: const Text(
                    'Upload Another Image',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.0),
                  ),
                  onPressed: (_isProcessing || _isPickingImage) ? null : _pickImage,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
