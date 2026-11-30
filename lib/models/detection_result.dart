import 'package:flutter/material.dart';
import '../config/disease_classes.dart';

/// Represents a single bounding box detection before or with segmentation.
class DetectionResult {
  /// Bounding box in model coordinate space [0, 640]
  final Rect box;

  /// Class ID (0: Cordana, 1: Healty, 2: Pestalotiopsis, 3: Sigatoka)
  final int classId;

  /// Exact class name
  final String className;

  /// Detection confidence [0.0, 1.0]
  final double confidence;

  /// Mask coefficients for linear combination with prototypes (length 32)
  final List<double> maskCoefficients;

  const DetectionResult({
    required this.box,
    required this.classId,
    required this.className,
    required this.confidence,
    required this.maskCoefficients,
  });

  /// Convenience getter indicating whether this detection is healthy leaf tissue
  bool get isHealthy => DiseaseClasses.isHealthy(classId);

  /// Convenience getter for the accent color of this class
  Color get color => DiseaseClasses.getClassColor(classId);

  /// Formatted confidence string (e.g., "93.4%")
  String get formattedConfidence => '${(confidence * 100).toStringAsFixed(1)}%';

  @override
  String toString() {
    return 'DetectionResult(class: $className, conf: $formattedConfidence, box: $box)';
  }
}
