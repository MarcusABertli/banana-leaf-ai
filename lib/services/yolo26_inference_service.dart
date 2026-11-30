import 'dart:math' as math;
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:onnxruntime/onnxruntime.dart';
import '../config/app_config.dart';
import '../config/disease_classes.dart';
import '../models/detection_result.dart';
import '../models/segmentation_result.dart';
import '../utils/coordinate_utils.dart';
import '../utils/image_utils.dart';
import 'inference_service.dart';
import 'model_service.dart';

/// Concrete implementation of InferenceService utilizing ONNX Runtime for YOLO26x segmentation.
/// Optimized with persistent singleton model loading, pre-allocated buffer reuse, and accelerated postprocessing.
class YOLO26InferenceService implements InferenceService {
  static YOLO26InferenceService? _instance;

  final ModelService _modelService;
  OrtSession? _session;
  bool _isReady = false;

  // Pre-allocated reusable Float32List buffer for 1x3x640x640 tensor (eliminates 50MB/s GC churn)
  final Float32List _sharedTensorBuffer = Float32List(
    AppConfig.modelChannels * AppConfig.modelInputWidth * AppConfig.modelInputHeight,
  );

  /// Access to the persistent shared tensor buffer
  Float32List get sharedTensorBuffer => _sharedTensorBuffer;

  /// Factory constructor providing persistent model singleton
  factory YOLO26InferenceService({ModelService? modelService}) {
    return _instance ??= YOLO26InferenceService._internal(modelService: modelService);
  }

  YOLO26InferenceService._internal({ModelService? modelService})
      : _modelService = modelService ?? ModelService();

  @override
  bool get isReady => _isReady;

  @override
  Future<bool> initialize() async {
    if (_isReady && _session != null) return true;

    try {
      // 1. Initialize Ort environment
      OrtEnv.instance.init();

      // 2. Load model bytes once
      final Uint8List? modelBytes = await _modelService.loadModelBytes();
      if (modelBytes == null || modelBytes.isEmpty) {
        _isReady = false;
        return false;
      }

      // 3. Configure session options with multi-threading
      final sessionOptions = OrtSessionOptions()
        ..setInterOpNumThreads(2)
        ..setIntraOpNumThreads(2);

      // 4. Create ONNX Runtime Session
      _session = OrtSession.fromBuffer(modelBytes, sessionOptions);
      sessionOptions.release();

      _isReady = true;
      return true;
    } catch (e) {
      _isReady = false;
      return false;
    }
  }

  @override
  Future<({List<SegmentationResult> results, LetterboxInfo letterbox, int inferenceTimeMs})>
      runCameraInference({
    required CameraImage cameraImage,
    required int sensorOrientation,
    double? confidenceThreshold,
  }) async {
    final threshold = confidenceThreshold ?? AppConfig.confidenceThreshold;
    if (!_isReady || _session == null) {
      final letterbox = LetterboxInfo.compute(
        sourceWidth: cameraImage.width,
        sourceHeight: cameraImage.height,
        targetWidth: AppConfig.modelInputWidth,
        targetHeight: AppConfig.modelInputHeight,
      );
      return (results: <SegmentationResult>[], letterbox: letterbox, inferenceTimeMs: 0);
    }

    final stopwatch = Stopwatch()..start();

    // 1. Preprocess camera frame directly into pre-allocated tensor buffer
    final prepResult = ImageUtils.cameraImageToNormalizedTensor(
      cameraImage: cameraImage,
      targetWidth: AppConfig.modelInputWidth,
      targetHeight: AppConfig.modelInputHeight,
      sensorOrientation: sensorOrientation,
      outTensor: _sharedTensorBuffer,
    );

    // 2. Run tensor inference
    final results = await runTensorInference(
      tensor: prepResult.tensor,
      confidenceThreshold: threshold,
    );

    stopwatch.stop();
    return (
      results: results,
      letterbox: prepResult.letterbox,
      inferenceTimeMs: stopwatch.elapsedMilliseconds,
    );
  }

  @override
  Future<({List<SegmentationResult> results, LetterboxInfo letterbox, int inferenceTimeMs})>
      runImageInference({
    required dynamic image,
    double? confidenceThreshold,
  }) async {
    final threshold = confidenceThreshold ?? AppConfig.confidenceThreshold;
    if (!_isReady || _session == null || image is! img.Image) {
      final letterbox = LetterboxInfo.compute(
        sourceWidth: 640,
        sourceHeight: 640,
        targetWidth: AppConfig.modelInputWidth,
        targetHeight: AppConfig.modelInputHeight,
      );
      return (results: <SegmentationResult>[], letterbox: letterbox, inferenceTimeMs: 0);
    }

    final stopwatch = Stopwatch()..start();

    // Preprocess uploaded Image into reusable tensor buffer
    final prepResult = ImageUtils.imageToNormalizedTensor(
      image: image,
      targetWidth: AppConfig.modelInputWidth,
      targetHeight: AppConfig.modelInputHeight,
      outTensor: _sharedTensorBuffer,
    );

    // Run tensor inference
    final results = await runTensorInference(
      tensor: prepResult.tensor,
      confidenceThreshold: threshold,
    );

    stopwatch.stop();
    return (
      results: results,
      letterbox: prepResult.letterbox,
      inferenceTimeMs: stopwatch.elapsedMilliseconds,
    );
  }

  @override
  Future<List<SegmentationResult>> runTensorInference({
    required Float32List tensor,
    double? confidenceThreshold,
  }) async {
    final threshold = confidenceThreshold ?? AppConfig.confidenceThreshold;
    if (!_isReady || _session == null) return [];

    OrtValueTensor? inputOrt;
    OrtRunOptions? runOptions;
    List<OrtValue?>? outputs;

    try {
      // Prepare input tensor: [1, 3, 640, 640]
      final shape = [1, 3, AppConfig.modelInputWidth, AppConfig.modelInputHeight];
      inputOrt = OrtValueTensor.createTensorWithDataList(tensor, shape);
      final inputs = {'images': inputOrt};

      runOptions = OrtRunOptions();
      outputs = await _session!.runAsync(runOptions, inputs);

      if (outputs == null || outputs.length < 2) {
        return [];
      }

      // Output 0: Detections tensor [1, 40, 8400]
      // Output 1: Prototype masks [1, 32, 160, 160]
      final rawOut0 = outputs[0]?.value;
      final rawOut1 = outputs[1]?.value;

      if (rawOut0 == null || rawOut1 == null) return [];

      return _postprocess(
        out0: rawOut0,
        out1: rawOut1,
        confidenceThreshold: threshold,
      );
    } catch (e) {
      return [];
    } finally {
      inputOrt?.release();
      runOptions?.release();
      if (outputs != null) {
        for (final element in outputs) {
          element?.release();
        }
      }
    }
  }

  /// Post-processes raw ONNX outputs into structured SegmentationResult objects
  List<SegmentationResult> _postprocess({
    required dynamic out0,
    required dynamic out1,
    required double confidenceThreshold,
  }) {
    // 1. Flatten / extract detections [1, 40, 8400]
    if (out0 is! List || out0.isEmpty || out0[0] is! List) {
      return [];
    }

    final list0 = out0[0] as List;
    if (list0.length < 40) return [];

    // Cache row pointers for instant O(1) indexed lookup without closure overhead
    final List<List> rows = List.generate(40, (r) => list0[r] as List);
    final row0 = rows[0]; // cx
    final row1 = rows[1]; // cy
    final row2 = rows[2]; // w
    final row3 = rows[3]; // h
    final row4 = rows[4]; // Cordana score
    final row5 = rows[5]; // Healty (Healthy) score
    final row6 = rows[6]; // Pestalotiopsis score
    final row7 = rows[7]; // Sigatoka score

    // Parse candidates above confidence threshold
    final List<DetectionResult> candidates = [];
    const int numAnchors = AppConfig.numAnchors; // 8400

    for (int col = 0; col < numAnchors; col++) {
      final double s0 = (row4[col] as num).toDouble();
      final double s1 = (row5[col] as num).toDouble();
      final double s2 = (row6[col] as num).toDouble();
      final double s3 = (row7[col] as num).toDouble();

      double maxScore = s0;
      int bestClassId = 0;

      if (s1 > maxScore) {
        maxScore = s1;
        bestClassId = 1;
      }
      if (s2 > maxScore) {
        maxScore = s2;
        bestClassId = 2;
      }
      if (s3 > maxScore) {
        maxScore = s3;
        bestClassId = 3;
      }

      if (maxScore >= confidenceThreshold) {
        final double cx = (row0[col] as num).toDouble();
        final double cy = (row1[col] as num).toDouble();
        final double w = (row2[col] as num).toDouble();
        final double h = (row3[col] as num).toDouble();

        final Rect box = Rect.fromLTWH(cx - w / 2.0, cy - h / 2.0, w, h);

        // 32 mask coefficients at rows 8 to 39
        final List<double> maskCoeffs = List<double>.generate(
          AppConfig.maskProtoChannels,
          (idx) => (rows[8 + idx][col] as num).toDouble(),
        );

        candidates.add(DetectionResult(
          box: box,
          classId: bestClassId,
          className: DiseaseClasses.getClassName(bestClassId), // Always 'Healthy' for class 1
          confidence: maxScore,
          maskCoefficients: maskCoeffs,
        ));
      }
    }

    if (candidates.isEmpty) return [];

    // 2. Apply Non-Maximum Suppression (NMS)
    final List<DetectionResult> nmsDetections = _applyNms(
      candidates,
      iouThreshold: AppConfig.defaultIouThreshold,
    );

    // 3. Extract prototype masks from out1 [1, 32, 160, 160]
    if (out1 is! List || out1.isEmpty || out1[0] is! List) {
      return [];
    }
    final list1 = out1[0] as List;
    if (list1.length < AppConfig.maskProtoChannels) return [];

    // 4. Generate raster segmentation masks for surviving detections
    final List<SegmentationResult> segmentationResults = [];
    const int protoW = AppConfig.maskProtoWidth; // 160
    const int protoH = AppConfig.maskProtoHeight; // 160
    const int protoArea = protoW * protoH;

    for (final det in nmsDetections) {
      final Uint8List maskBytes = Uint8List(protoArea);

      // Bounding box in 160x160 prototype coordinate space (640 / 160 = 4)
      final int minX = (det.box.left / 4.0).floor().clamp(0, protoW - 1);
      final int maxX = (det.box.right / 4.0).ceil().clamp(0, protoW - 1);
      final int minY = (det.box.top / 4.0).floor().clamp(0, protoH - 1);
      final int maxY = (det.box.bottom / 4.0).ceil().clamp(0, protoH - 1);

      final List<double> coeffs = det.maskCoefficients;

      // Calculate mask pixels inside the detection bounding box
      // Optimization: pre-extract the 32 channel row slices per scanline
      for (int py = minY; py <= maxY; py++) {
        final int rowOffset = py * protoW;
        final List<List> channelRows = List.generate(
          AppConfig.maskProtoChannels,
          (c) => (list1[c] as List)[py] as List,
        );

        for (int px = minX; px <= maxX; px++) {
          double sum = 0.0;
          for (int c = 0; c < AppConfig.maskProtoChannels; c++) {
            sum += coeffs[c] * (channelRows[c][px] as num).toDouble();
          }

          // Fast Sigmoid: 1.0 / (1.0 + exp(-sum))
          final double sigmoid = 1.0 / (1.0 + math.exp(-sum));

          if (sigmoid > AppConfig.maskThreshold) {
            maskBytes[rowOffset + px] = 255;
          }
        }
      }

      segmentationResults.add(SegmentationResult(
        detection: det,
        maskBytes: maskBytes,
        maskWidth: protoW,
        maskHeight: protoH,
      ));
    }

    // Sort by confidence descending
    segmentationResults.sort((a, b) => b.confidence.compareTo(a.confidence));
    return segmentationResults;
  }

  /// Greedy Non-Maximum Suppression
  List<DetectionResult> _applyNms(
    List<DetectionResult> detections, {
    required double iouThreshold,
  }) {
    // Sort descending by confidence
    detections.sort((a, b) => b.confidence.compareTo(a.confidence));

    final List<DetectionResult> selected = [];
    final List<bool> suppressed = List<bool>.filled(detections.length, false);

    for (int i = 0; i < detections.length; i++) {
      if (suppressed[i]) continue;

      final current = detections[i];
      selected.add(current);

      for (int j = i + 1; j < detections.length; j++) {
        if (suppressed[j]) continue;

        // Optionally apply per-class NMS or cross-class NMS
        if (current.classId == detections[j].classId) {
          final double iou = _calculateIou(current.box, detections[j].box);
          if (iou > iouThreshold) {
            suppressed[j] = true;
          }
        }
      }
    }

    return selected;
  }

  /// Calculates Intersection-over-Union (IoU) between two bounding boxes
  double _calculateIou(Rect a, Rect b) {
    final double intersectLeft = math.max(a.left, b.left);
    final double intersectTop = math.max(a.top, b.top);
    final double intersectRight = math.min(a.right, b.right);
    final double intersectBottom = math.min(a.bottom, b.bottom);

    final double intersectW = math.max(0.0, intersectRight - intersectLeft);
    final double intersectH = math.max(0.0, intersectBottom - intersectTop);
    final double intersectArea = intersectW * intersectH;

    final double unionArea = a.width * a.height + b.width * b.height - intersectArea;
    if (unionArea <= 0.0) return 0.0;

    return intersectArea / unionArea;
  }

  @override
  Future<void> dispose() async {
    _isReady = false;
    _session?.release();
    _session = null;
    OrtEnv.instance.release();
  }
}
