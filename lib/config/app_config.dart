import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Global Application Configuration and runtime inference settings
class AppConfig {
  static const String appName = 'Banana Leaf AI';
  static const String modelAssetPath = 'assets/models/model.onnx';

  // Model Specifications
  static const int modelInputWidth = 640;
  static const int modelInputHeight = 640;
  static const int modelChannels = 3;
  static const int maskProtoWidth = 160;
  static const int maskProtoHeight = 160;
  static const int maskProtoChannels = 32;
  static const int numClasses = 4;
  static const int numAnchors = 8400;

  // Inference & Postprocessing thresholds
  static const double defaultConfidenceThreshold = 0.50;
  static const double minConfidenceThreshold = 0.25;
  static const double maxConfidenceThreshold = 0.80;
  static const double confidenceStep = 0.05;
  static const double defaultIouThreshold = 0.45;
  static const double maskThreshold = 0.50;

  // Inference Throttling
  static const int defaultTargetFps = 10;
  static const List<int> supportedFpsOptions = [5, 10, 15];
  static const List<double> supportedConfidenceOptions = [0.25, 0.40, 0.50, 0.65, 0.80];

  // SharedPreferences persistence key
  static const String prefKeyConfidence = 'detection_confidence_threshold';

  // Shared Runtime State
  static double _confidenceThreshold = defaultConfidenceThreshold;

  /// Gets the currently active detection confidence threshold.
  static double get confidenceThreshold => _confidenceThreshold;

  /// Sets the active detection confidence threshold in memory.
  static set confidenceThreshold(double value) {
    _confidenceThreshold = clampAndRoundConfidence(value);
  }

  /// Clamps and rounds a confidence value to [minConfidenceThreshold, maxConfidenceThreshold]
  /// in increments of [confidenceStep] (0.05).
  static double clampAndRoundConfidence(double value) {
    final clamped = value.clamp(minConfidenceThreshold, maxConfidenceThreshold);
    return double.parse(((clamped * 20).round() / 20.0).toStringAsFixed(2));
  }

  /// Loads persisted settings from SharedPreferences.
  /// If no saved preference exists, restores defaultConfidenceThreshold (0.50).
  static Future<double> loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(prefKeyConfidence);
      if (saved != null) {
        _confidenceThreshold = clampAndRoundConfidence(saved);
      } else {
        _confidenceThreshold = defaultConfidenceThreshold;
      }
    } catch (e) {
      debugPrint('Error loading saved confidence threshold: $e');
      _confidenceThreshold = defaultConfidenceThreshold;
    }
    return _confidenceThreshold;
  }

  /// Persists and updates the detection confidence threshold.
  static Future<void> setConfidence(double value) async {
    final rounded = clampAndRoundConfidence(value);
    _confidenceThreshold = rounded;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(prefKeyConfidence, rounded);
    } catch (e) {
      debugPrint('Error saving confidence threshold: $e');
    }
  }

  /// Resets runtime confidence threshold to the default constant (useful for tests).
  static void resetToDefault() {
    _confidenceThreshold = defaultConfidenceThreshold;
  }
}
