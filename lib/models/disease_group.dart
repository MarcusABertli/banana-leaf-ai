import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../config/disease_classes.dart';
import 'segmentation_result.dart';

/// Represents a single segmented disease instance with an assigned unique region identifier (e.g. R1, R2).
class DetectionRegion {
  /// Sequential 1-based region number within the image (1 -> "R1", 2 -> "R2")
  final int regionNumber;

  /// The underlying YOLO26x segmentation result
  final SegmentationResult segmentation;

  const DetectionRegion({
    required this.regionNumber,
    required this.segmentation,
  });

  /// Formatted compact region label, e.g. "R1", "R2", "R10"
  String get label => 'R$regionNumber';

  /// Class ID of the disease
  int get classId => segmentation.classId;

  /// Class name of the disease
  String get className => segmentation.className;

  /// Confidence of this specific detection instance [0.0, 1.0]
  double get confidence => segmentation.confidence;

  /// Class display color
  Color get color => segmentation.color;

  /// Detection bounding box in model coordinates
  Rect get box => segmentation.box;

  /// Binary / alpha segmentation mask bytes
  Uint8List get maskBytes => segmentation.maskBytes;

  /// Width of the segmentation mask
  int get maskWidth => segmentation.maskWidth;

  /// Height of the segmentation mask
  int get maskHeight => segmentation.maskHeight;

  @override
  String toString() => 'DetectionRegion($label, $className, ${(confidence * 100).toStringAsFixed(1)}%)';
}

/// Represents a disease class group containing all its detected regions,
/// a single representative confidence percentage, and the total region count.
class DiseaseGroup {
  /// Disease class ID
  final int classId;

  /// User-facing disease name (e.g. Pestalotiopsis, Cordana, Sigatoka)
  final String className;

  /// Representative class confidence: highest-confidence detection for this disease (never summed)
  final double representativeConfidence;

  /// Total count of segmented regions belonging to this disease
  final int regionCount;

  /// Distinct visual display color assigned to this disease
  final Color displayColor;

  /// Individual segmented regions belonging to this disease
  final List<DetectionRegion> regions;

  const DiseaseGroup({
    required this.classId,
    required this.className,
    required this.representativeConfidence,
    required this.regionCount,
    required this.displayColor,
    required this.regions,
  });

  /// Formatted representative confidence string, e.g. "76.8%"
  String get formattedConfidence => '${(representativeConfidence * 100).toStringAsFixed(1)}%';

  /// Formatted region count text, e.g. "8 regions" or "1 region"
  String get regionCountText => '$regionCount ${regionCount == 1 ? 'region' : 'regions'}';

  /// Compact summary line, e.g. "Pestalotiopsis — 76.8% • 8 regions"
  String get summaryText => '$className — $formattedConfidence • $regionCountText';

  /// Groups raw/confident YOLO segmentation results by disease class, calculates
  /// representative confidence per disease, and assigns contiguous unique R-labels (R1, R2, ...).
  ///
  /// Healthy tissue detections are excluded from disease grouping.
  static List<DiseaseGroup> fromDetections(List<SegmentationResult> detections) {
    // Filter out healthy detections; only diseases are grouped into DiseaseGroup
    final diseaseDets = detections.where((d) => !d.isHealthy).toList();
    if (diseaseDets.isEmpty) return const [];

    // 1. Group detections by class ID
    final Map<int, List<SegmentationResult>> groupsByClass = {};
    for (final det in diseaseDets) {
      groupsByClass.putIfAbsent(det.classId, () => []).add(det);
    }

    // 2. Sort detections within each class by confidence descending
    for (final list in groupsByClass.values) {
      list.sort((a, b) {
        final comp = b.confidence.compareTo(a.confidence);
        if (comp != 0) return comp;
        final topComp = a.box.top.compareTo(b.box.top);
        if (topComp != 0) return topComp;
        return a.box.left.compareTo(b.box.left);
      });
    }

    // 3. Sort disease classes by representative confidence descending
    final sortedClasses = groupsByClass.keys.toList()
      ..sort((a, b) {
        final maxA = groupsByClass[a]!.first.confidence;
        final maxB = groupsByClass[b]!.first.confidence;
        return maxB.compareTo(maxA);
      });

    // 4. Assign sequential 1-based region numbers (R1, R2, R3...) across groups
    int currentRegionNumber = 1;
    final List<DiseaseGroup> resultGroups = [];

    for (final classId in sortedClasses) {
      final classDets = groupsByClass[classId]!;
      // Representative confidence is the maximum confidence detection for this disease
      final double repConfidence = classDets.first.confidence;
      final List<DetectionRegion> regions = [];

      for (final det in classDets) {
        regions.add(DetectionRegion(
          regionNumber: currentRegionNumber++,
          segmentation: det,
        ));
      }

      resultGroups.add(DiseaseGroup(
        classId: classId,
        className: DiseaseClasses.getClassName(classId),
        representativeConfidence: repConfidence,
        regionCount: regions.length,
        displayColor: DiseaseClasses.getClassColor(classId),
        regions: regions,
      ));
    }

    return resultGroups;
  }
}
