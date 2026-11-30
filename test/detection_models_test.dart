import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:banana_leaf_disease_detector/models/detection_result.dart';
import 'package:banana_leaf_disease_detector/models/segmentation_result.dart';
import 'package:banana_leaf_disease_detector/config/disease_classes.dart';

void main() {
  group('Detection and Segmentation Model Tests', () {
    test('DetectionResult healthy detection logic', () {
      final healthyDet = DetectionResult(
        box: const Rect.fromLTWH(10, 10, 50, 50),
        classId: DiseaseClasses.healtyId,
        className: 'Healthy',
        confidence: 0.945,
        maskCoefficients: List.filled(32, 0.5),
      );

      expect(healthyDet.isHealthy, isTrue);
      expect(healthyDet.className, 'Healthy');
      expect(healthyDet.formattedConfidence, '94.5%');
      expect(healthyDet.color, DiseaseClasses.getClassColor(1));
    });

    test('DetectionResult disease detection logic', () {
      final diseaseDet = DetectionResult(
        box: const Rect.fromLTWH(20, 20, 100, 100),
        classId: DiseaseClasses.sigatokaId,
        className: 'Sigatoka',
        confidence: 0.882,
        maskCoefficients: List.filled(32, 0.1),
      );

      expect(diseaseDet.isHealthy, isFalse);
      expect(diseaseDet.className, 'Sigatoka');
      expect(diseaseDet.formattedConfidence, '88.2%');
      expect(diseaseDet.color, DiseaseClasses.getClassColor(3));
    });

    test('Confidence filtering logic filters out low confidence detections', () {
      final detections = [
        DetectionResult(
          box: Rect.zero,
          classId: 0,
          className: 'Cordana',
          confidence: 0.92,
          maskCoefficients: [],
        ),
        DetectionResult(
          box: Rect.zero,
          classId: 2,
          className: 'Pestalotiopsis',
          confidence: 0.42,
          maskCoefficients: [],
        ),
        DetectionResult(
          box: Rect.zero,
          classId: 3,
          className: 'Sigatoka',
          confidence: 0.77,
          maskCoefficients: [],
        ),
      ];

      const threshold = 0.50;
      final filtered = detections.where((d) => d.confidence >= threshold).toList();

      expect(filtered.length, 2);
      expect(filtered[0].className, 'Cordana');
      expect(filtered[1].className, 'Sigatoka');
    });

    test('Sorting multiple detections by confidence descending', () {
      final detections = [
        DetectionResult(box: Rect.zero, classId: 0, className: 'Cordana', confidence: 0.75, maskCoefficients: []),
        DetectionResult(box: Rect.zero, classId: 3, className: 'Sigatoka', confidence: 0.93, maskCoefficients: []),
        DetectionResult(box: Rect.zero, classId: 1, className: 'Healthy', confidence: 0.85, maskCoefficients: []),
      ];

      detections.sort((a, b) => b.confidence.compareTo(a.confidence));

      expect(detections[0].className, 'Sigatoka');
      expect(detections[1].className, 'Healthy');
      expect(detections[2].className, 'Cordana');
    });

    test('SegmentationResult mask bit sampling', () {
      const maskW = 160;
      const maskH = 160;
      final maskBytes = Uint8List(maskW * maskH);

      // Set pixel at (50, 50) as active
      maskBytes[50 * maskW + 50] = 255;

      final segResult = SegmentationResult(
        detection: DetectionResult(
          box: const Rect.fromLTWH(100, 100, 200, 200),
          classId: DiseaseClasses.cordanaId,
          className: 'Cordana',
          confidence: 0.91,
          maskCoefficients: List.filled(32, 0.0),
        ),
        maskBytes: maskBytes,
        maskWidth: maskW,
        maskHeight: maskH,
      );

      expect(segResult.isPointInMask(50, 50), isTrue);
      expect(segResult.isPointInMask(49, 50), isFalse);
      expect(segResult.isPointInMask(-1, 50), isFalse);
      expect(segResult.isPointInMask(200, 50), isFalse);
    });
  });
}
