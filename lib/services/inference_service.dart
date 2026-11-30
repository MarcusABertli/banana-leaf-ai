import 'dart:typed_data';
import 'package:camera/camera.dart';
import '../models/segmentation_result.dart';
import '../utils/coordinate_utils.dart';

/// Abstract inference service decoupling the UI from the ML engine.
abstract class InferenceService {
  /// Initializes the ML session and environment
  Future<bool> initialize();

  /// Runs inference on a raw camera image stream
  Future<({List<SegmentationResult> results, LetterboxInfo letterbox, int inferenceTimeMs})>
      runCameraInference({
    required CameraImage cameraImage,
    required int sensorOrientation,
    double? confidenceThreshold,
  });

  /// Runs inference on an in-memory decoded Image (e.g. from gallery upload)
  Future<({List<SegmentationResult> results, LetterboxInfo letterbox, int inferenceTimeMs})>
      runImageInference({
    required dynamic image,
    double? confidenceThreshold,
  });

  /// Runs inference on a pre-prepared NCHW Float32 tensor [1, 3, 640, 640]
  Future<List<SegmentationResult>> runTensorInference({
    required Float32List tensor,
    double? confidenceThreshold,
  });

  /// Releases resources allocated by the inference engine
  Future<void> dispose();

  /// Whether the inference service is fully initialized and ready
  bool get isReady;
}
