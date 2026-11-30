import 'package:flutter/material.dart';
import '../config/disease_classes.dart';
import '../models/disease_group.dart';
import '../models/segmentation_result.dart';
import 'banana_leaf_validator.dart';

/// Supported discrete states of the centralized Decision Engine
enum DecisionState {
  searching,
  outOfClass,
  validHealthyBananaLeaf,
  validDiseaseCordana,
  validDiseasePestalotiopsis,
  validDiseaseSigatoka,
}

/// Unified result structure emitted by ResultDecisionService for UI consumption
class DecisionResult {
  final DecisionState state;
  final String statusText;
  final String? diseaseName;
  final double confidence;
  final String message;
  final List<SegmentationResult> validDetections;
  final Color statusColor;
  final List<DiseaseGroup> diseaseGroups;

  const DecisionResult({
    required this.state,
    required this.statusText,
    this.diseaseName,
    required this.confidence,
    required this.message,
    required this.validDetections,
    required this.statusColor,
    this.diseaseGroups = const [],
  });

  bool get isValidBananaLeaf =>
      state == DecisionState.validHealthyBananaLeaf ||
      state == DecisionState.validDiseaseCordana ||
      state == DecisionState.validDiseasePestalotiopsis ||
      state == DecisionState.validDiseaseSigatoka;

  bool get isHealthy => state == DecisionState.validHealthyBananaLeaf;

  bool get isDisease =>
      state == DecisionState.validDiseaseCordana ||
      state == DecisionState.validDiseasePestalotiopsis ||
      state == DecisionState.validDiseaseSigatoka;

  bool get isOutOfClass => state == DecisionState.outOfClass;

  bool get isSearching => state == DecisionState.searching;

  String get formattedConfidence => '${(confidence * 100).toStringAsFixed(1)}%';
}

/// Centralized decision engine unifying live camera and uploaded image prediction logic.
class ResultDecisionService {
  final BananaLeafValidator _validator;
  final TemporalSmoother _smoother;

  ResultDecisionService({
    BananaLeafValidator? validator,
    int smoothingWindow = 3,
  })  : _validator = validator ?? const MultiFactorBananaLeafValidator(),
        _smoother = TemporalSmoother(windowSize: smoothingWindow);

  BananaLeafValidator get validator => _validator;

  /// Resets the temporal smoothing buffer (e.g. when camera starts or resets)
  void resetSmoothing() {
    _smoother.reset();
  }

  /// Processes raw inference outputs and produces a final decision.
  /// If [applyTemporalSmoothing] is true (live camera), debounces across consecutive frames.
  /// If false (uploaded image), evaluates deterministically on the single frame.
  DecisionResult evaluate({
    required BananaLeafValidationResult validation,
    required List<SegmentationResult> rawDetections,
    required double confidenceThreshold,
    bool isUpload = false,
    bool applyTemporalSmoothing = false,
  }) {
    // 1. STEP 1: Banana Leaf Validation
    if (!validation.isValidBananaLeaf) {
      final outOfClassResult = DecisionResult(
        state: DecisionState.outOfClass,
        statusText: 'OUT OF CLASS',
        confidence: validation.confidence,
        message: validation.userMessage,
        validDetections: const [],
        statusColor: const Color(0xFFFF5252), // Warning Red
      );

      if (applyTemporalSmoothing) {
        return _smoother.smooth(outOfClassResult);
      }
      return outOfClassResult;
    }

    // 2. STEP 2: Filter detections by confidence threshold
    final confidentDetections = rawDetections
        .where((d) => d.confidence >= confidenceThreshold)
        .toList();

    // If leaf was verified but YOLO produced no confident detections
    if (confidentDetections.isEmpty) {
      // In live camera, this can be temporary searching / scanning state
      if (!isUpload && rawDetections.isEmpty) {
        final searchingResult = const DecisionResult(
          state: DecisionState.searching,
          statusText: 'Searching for banana leaf...',
          confidence: 0.0,
          message: 'Align banana leaf within camera frame.',
          validDetections: [],
          statusColor: Color(0xFF78909C), // Slate Gray
        );

        if (applyTemporalSmoothing) {
          return _smoother.smooth(searchingResult);
        }
        return searchingResult;
      }

      // If uploaded image has no detections or only sub-threshold noise
      final outOfClassResult = DecisionResult(
        state: DecisionState.outOfClass,
        statusText: 'OUT OF CLASS',
        confidence: 0.0,
        message: isUpload
            ? 'Please upload a banana leaf image.'
            : 'Please show a banana leaf.',
        validDetections: const [],
        statusColor: const Color(0xFFFF5252),
      );

      if (applyTemporalSmoothing) {
        return _smoother.smooth(outOfClassResult);
      }
      return outOfClassResult;
    }

    // 3. STEP 3: Classify valid banana leaf
    final diseaseGroups = DiseaseGroup.fromDetections(confidentDetections);
    final primary = confidentDetections.first;
    final bool isAllHealthy = confidentDetections.every((d) => d.isHealthy);

    DecisionResult rawResult;

    if (isAllHealthy || (primary.isHealthy && diseaseGroups.isEmpty)) {
      // VALID HEALTHY BANANA LEAF
      rawResult = DecisionResult(
        state: DecisionState.validHealthyBananaLeaf,
        statusText: 'Healthy Banana Leaf',
        diseaseName: null,
        confidence: primary.confidence,
        message: 'No fungal pathogen detected. Leaf foliage is healthy.',
        validDetections: confidentDetections,
        statusColor: const Color(0xFF00E676), // Vibrant Green
        diseaseGroups: const [],
      );
    } else {
      // VALID DISEASED BANANA LEAF
      final primaryGroup = diseaseGroups.isNotEmpty ? diseaseGroups.first : null;
      final int diseaseId = primaryGroup?.classId ?? primary.classId;
      DecisionState diseaseState;
      String diseaseName;

      switch (diseaseId) {
        case DiseaseClasses.cordanaId:
          diseaseState = DecisionState.validDiseaseCordana;
          diseaseName = 'Cordana';
          break;
        case DiseaseClasses.pestalotiopsisId:
          diseaseState = DecisionState.validDiseasePestalotiopsis;
          diseaseName = 'Pestalotiopsis';
          break;
        case DiseaseClasses.sigatokaId:
          diseaseState = DecisionState.validDiseaseSigatoka;
          diseaseName = 'Sigatoka';
          break;
        default:
          diseaseState = DecisionState.outOfClass;
          diseaseName = 'Unknown';
      }

      if (diseaseState == DecisionState.outOfClass) {
        rawResult = DecisionResult(
          state: DecisionState.outOfClass,
          statusText: 'OUT OF CLASS',
          confidence: primary.confidence,
          message: isUpload
              ? 'Please upload a banana leaf image.'
              : 'Please show a banana leaf.',
          validDetections: const [],
          statusColor: const Color(0xFFFF5252),
          diseaseGroups: const [],
        );
      } else {
        rawResult = DecisionResult(
          state: diseaseState,
          statusText: 'Disease Detected',
          diseaseName: diseaseName,
          confidence: primaryGroup?.representativeConfidence ?? primary.confidence,
          message: 'Pathogenic lesions detected on banana foliage.',
          validDetections: confidentDetections,
          statusColor: primaryGroup?.displayColor ?? primary.color,
          diseaseGroups: diseaseGroups,
        );
      }
    }

    if (applyTemporalSmoothing) {
      return _smoother.smooth(rawResult);
    }
    return rawResult;
  }
}

/// Temporal smoothing / debouncing mechanism to stabilize live camera predictions
/// and avoid rapid frame-by-frame flickering.
class TemporalSmoother {
  final int windowSize;
  final List<DecisionResult> _history = [];
  DecisionResult? _lastConfirmedResult;
  int _consecutiveHits = 0;

  TemporalSmoother({this.windowSize = 3});

  int get consecutiveHits => _consecutiveHits;

  void reset() {
    _history.clear();
    _lastConfirmedResult = null;
    _consecutiveHits = 0;
  }

  DecisionResult smooth(DecisionResult newResult) {
    _history.add(newResult);
    if (_history.length > windowSize) {
      _history.removeAt(0);
    }

    // If first frame
    if (_lastConfirmedResult == null) {
      _lastConfirmedResult = newResult;
      _consecutiveHits = 1;
      return newResult;
    }

    // Check if new result matches confirmed state
    if (newResult.state == _lastConfirmedResult!.state) {
      _consecutiveHits++;
      // Update with freshest confidence and bounding boxes of the same state
      _lastConfirmedResult = newResult;
      return newResult;
    }

    // State change candidate: require at least 2 consecutive agreeing frames
    // to transition to prevent single-frame flickering
    final recentStates = _history.map((r) => r.state).toList();
    final bool hasConsensus = recentStates.length >= 2 &&
        recentStates[recentStates.length - 1] == newResult.state &&
        recentStates[recentStates.length - 2] == newResult.state;

    if (hasConsensus) {
      _lastConfirmedResult = newResult;
      _consecutiveHits = 2;
      return newResult;
    }

    // If consensus not yet reached, retain previous confirmed state with its label
    return _lastConfirmedResult!;
  }
}
