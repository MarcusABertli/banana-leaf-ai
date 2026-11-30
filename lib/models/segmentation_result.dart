import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'detection_result.dart';

/// Represents a segmented object instance containing both detection metadata
/// and a 2D raster segmentation mask.
class SegmentationResult {
  /// The underlying detection result (box, class, confidence)
  final DetectionResult detection;

  /// Binary/Alpha mask bytes (1 byte per pixel, 0 = background, 255 = mask)
  /// Dimension: [maskWidth * maskHeight] (typically 160x160 in YOLO26 proto space)
  final Uint8List maskBytes;

  /// Width of the segmentation mask grid (160)
  final int maskWidth;

  /// Height of the segmentation mask grid (160)
  final int maskHeight;

  const SegmentationResult({
    required this.detection,
    required this.maskBytes,
    required this.maskWidth,
    required this.maskHeight,
  });

  /// Shortcut to detection class ID
  int get classId => detection.classId;

  /// Shortcut to detection class name
  String get className => detection.className;

  /// Shortcut to detection confidence
  double get confidence => detection.confidence;

  /// Shortcut to detection bounding box
  Rect get box => detection.box;

  /// Shortcut to isHealthy
  bool get isHealthy => detection.isHealthy;

  /// Shortcut to class color
  Color get color => detection.color;

  /// Tests if a point (x, y) in the [0..maskWidth-1, 0..maskHeight-1] space is inside the mask
  bool isPointInMask(int x, int y) {
    if (x < 0 || x >= maskWidth || y < 0 || y >= maskHeight) return false;
    return maskBytes[y * maskWidth + x] > 0;
  }
}
