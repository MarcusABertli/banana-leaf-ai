import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:banana_leaf_disease_detector/models/detection_result.dart';
import 'package:banana_leaf_disease_detector/models/segmentation_result.dart';
import 'package:banana_leaf_disease_detector/utils/label_layout_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LabelLayoutManager Collision-Avoidance Tests', () {
    late LabelLayoutManager layoutManager;
    final Rect imageBounds = const Rect.fromLTWH(0, 0, 400, 600);
    final Size screenSize = const Size(400, 600);

    setUp(() {
      layoutManager = LabelLayoutManager();
    });

    SegmentationResult createDummyResult({
      required int classId,
      required String className,
      required double confidence,
      required Rect box,
    }) {
      return SegmentationResult(
        detection: DetectionResult(
          box: box,
          classId: classId,
          className: className,
          confidence: confidence,
          maskCoefficients: List.filled(32, 0.0),
        ),
        maskBytes: Uint8List(160 * 160),
        maskWidth: 160,
        maskHeight: 160,
      );
    }

    test('1. Single detection gets positioned at preferred Top-Center anchor', () {
      final res = createDummyResult(
        classId: 2,
        className: 'Pestalotiopsis',
        confidence: 0.73,
        box: const Rect.fromLTWH(100, 200, 150, 150),
      );

      final screenBoxes = [const Rect.fromLTWH(100, 200, 150, 150)];
      final placed = layoutManager.computeLayout(
        results: [res],
        screenBoxes: screenBoxes,
        imageBounds: imageBounds,
        screenSize: screenSize,
      );

      expect(placed.length, 1);
      final p = placed.first;
      expect(p.labelRect.bottom, lessThanOrEqualTo(200.0));
      expect(imageBounds.contains(p.labelRect.topLeft), isTrue);
      expect(imageBounds.contains(p.labelRect.bottomRight), isTrue);
    });

    test('2. Two close detections do NOT overlap their labels', () {
      final res1 = createDummyResult(
        classId: 2,
        className: 'Pestalotiopsis',
        confidence: 0.73,
        box: const Rect.fromLTWH(100, 200, 80, 80),
      );
      final res2 = createDummyResult(
        classId: 0,
        className: 'Cordana',
        confidence: 0.65,
        box: const Rect.fromLTWH(110, 205, 80, 80), // heavily overlapping box
      );

      final screenBoxes = [
        const Rect.fromLTWH(100, 200, 80, 80),
        const Rect.fromLTWH(110, 205, 80, 80),
      ];

      final placed = layoutManager.computeLayout(
        results: [res1, res2],
        screenBoxes: screenBoxes,
        imageBounds: imageBounds,
        screenSize: screenSize,
      );

      expect(placed.length, 2);
      // Verify NO overlap between label rectangles
      final bool overlaps = placed[0].labelRect.overlaps(placed[1].labelRect);
      expect(overlaps, isFalse, reason: 'Labels must never overlap each other');
    });

    test('3. Multiple detections with identical class names receive separate non-overlapping labels', () {
      final detections = [
        createDummyResult(classId: 2, className: 'Pestalotiopsis', confidence: 0.73, box: const Rect.fromLTWH(80, 150, 70, 70)),
        createDummyResult(classId: 2, className: 'Pestalotiopsis', confidence: 0.652, box: const Rect.fromLTWH(85, 155, 70, 70)),
        createDummyResult(classId: 2, className: 'Pestalotiopsis', confidence: 0.539, box: const Rect.fromLTWH(90, 160, 70, 70)),
      ];

      final screenBoxes = detections.map((d) => d.box).toList();

      final placed = layoutManager.computeLayout(
        results: detections,
        screenBoxes: screenBoxes,
        imageBounds: imageBounds,
        screenSize: screenSize,
      );

      expect(placed.length, 3);
      for (int i = 0; i < placed.length; i++) {
        for (int j = i + 1; j < placed.length; j++) {
          expect(
            placed[i].labelRect.overlaps(placed[j].labelRect),
            isFalse,
            reason: 'Label $i and $j with identical class name must not overlap',
          );
        }
      }
    });

    test('4. Screenshot scenario reproduction: 6 overlapping lesions near top', () {
      // Recreates the exact scenario from user's screenshot:
      // 6 detections (Pestalotiopsis 73.0%, 65.2%, 53.9% and Cordana 64.8%, 53.0%, 52.4%)
      // all with tall bounding boxes starting near the top of the leaf (y ~ 50-80)
      final detections = [
        createDummyResult(classId: 2, className: 'Pestalotiopsis', confidence: 0.730, box: const Rect.fromLTWH(120, 60, 60, 280)),
        createDummyResult(classId: 2, className: 'Pestalotiopsis', confidence: 0.652, box: const Rect.fromLTWH(150, 55, 70, 290)),
        createDummyResult(classId: 0, className: 'Cordana', confidence: 0.648, box: const Rect.fromLTWH(130, 65, 65, 270)),
        createDummyResult(classId: 2, className: 'Pestalotiopsis', confidence: 0.539, box: const Rect.fromLTWH(160, 70, 55, 260)),
        createDummyResult(classId: 0, className: 'Cordana', confidence: 0.530, box: const Rect.fromLTWH(125, 75, 60, 250)),
        createDummyResult(classId: 0, className: 'Cordana', confidence: 0.524, box: const Rect.fromLTWH(140, 58, 65, 285)),
      ];

      final screenBoxes = detections.map((d) => d.box).toList();

      final placed = layoutManager.computeLayout(
        results: detections,
        screenBoxes: screenBoxes,
        imageBounds: imageBounds,
        screenSize: screenSize,
      );

      // ALL 6 detections must have labels
      expect(placed.length, 6);

      // Pairwise verify ZERO overlap between any two labels
      for (int i = 0; i < placed.length; i++) {
        for (int j = i + 1; j < placed.length; j++) {
          final Rect r1 = placed[i].labelRect;
          final Rect r2 = placed[j].labelRect;
          expect(
            r1.overlaps(r2),
            isFalse,
            reason: 'Label ${placed[i].result.className} ${placed[i].result.confidence} overlaps with ${placed[j].result.className} ${placed[j].result.confidence}',
          );
        }

        // Verify label stays inside boundary
        final Rect lr = placed[i].labelRect;
        expect(lr.left, greaterThanOrEqualTo(imageBounds.left - 0.5));
        expect(lr.top, greaterThanOrEqualTo(imageBounds.top - 0.5));
        expect(lr.right, lessThanOrEqualTo(imageBounds.right + 0.5));
        expect(lr.bottom, lessThanOrEqualTo(imageBounds.bottom + 0.5));
      }

      // Verify higher confidence detection got priority placement
      expect(placed[0].result.confidence, 0.730);
    });

    test('5. Edge case: Detection touching top edge stays within imageBounds', () {
      final res = createDummyResult(
        classId: 0,
        className: 'Cordana',
        confidence: 0.85,
        box: const Rect.fromLTWH(50, 0, 100, 120), // Touching y=0
      );

      final placed = layoutManager.computeLayout(
        results: [res],
        screenBoxes: [const Rect.fromLTWH(50, 0, 100, 120)],
        imageBounds: imageBounds,
        screenSize: screenSize,
      );

      expect(placed.length, 1);
      final r = placed.first.labelRect;
      expect(r.top, greaterThanOrEqualTo(imageBounds.top));
      expect(r.bottom, lessThanOrEqualTo(imageBounds.bottom));
    });

    test('6. Edge case: Detection touching left & right edges stays within imageBounds', () {
      final resLeft = createDummyResult(
        classId: 2,
        className: 'Pestalotiopsis',
        confidence: 0.90,
        box: const Rect.fromLTWH(0, 200, 80, 80),
      );
      final resRight = createDummyResult(
        classId: 0,
        className: 'Cordana',
        confidence: 0.88,
        box: const Rect.fromLTWH(320, 200, 80, 80),
      );

      final placed = layoutManager.computeLayout(
        results: [resLeft, resRight],
        screenBoxes: [const Rect.fromLTWH(0, 200, 80, 80), const Rect.fromLTWH(320, 200, 80, 80)],
        imageBounds: imageBounds,
        screenSize: screenSize,
      );

      expect(placed.length, 2);
      expect(placed[0].labelRect.left, greaterThanOrEqualTo(imageBounds.left));
      expect(placed[1].labelRect.right, lessThanOrEqualTo(imageBounds.right + 0.5));
    });

    test('7. Connector lines: Displaced label computes valid connectorStart and connectorEnd', () {
      // Force label displacement by crowding 8 detections into the same area
      final detections = List.generate(
        8,
        (i) => createDummyResult(
          classId: i % 3,
          className: 'Disease$i',
          confidence: 0.90 - i * 0.05,
          box: const Rect.fromLTWH(150, 250, 80, 80),
        ),
      );

      final placed = layoutManager.computeLayout(
        results: detections,
        screenBoxes: detections.map((d) => d.box).toList(),
        imageBounds: imageBounds,
        screenSize: screenSize,
      );

      expect(placed.length, 8);
      // At least the heavily displaced labels should have needsConnector == true
      final displaced = placed.where((p) => p.needsConnector).toList();
      expect(displaced.isNotEmpty, isTrue);

      for (final p in displaced) {
        expect(p.connectorStart, isNotNull);
        expect(p.connectorEnd, isNotNull);
        expect((p.connectorStart! - p.connectorEnd!).distance, greaterThan(0));
      }
    });

    test('8. Temporal stability across consecutive frames with tracked detection', () {
      final resFrame1 = createDummyResult(
        classId: 2,
        className: 'Pestalotiopsis',
        confidence: 0.80,
        box: const Rect.fromLTWH(100, 200, 100, 100),
      );

      final placed1 = layoutManager.computeLayout(
        results: [resFrame1],
        screenBoxes: [const Rect.fromLTWH(100, 200, 100, 100)],
        imageBounds: imageBounds,
        screenSize: screenSize,
      );

      // Frame 2: slightly jittered box (e.g. 101, 201)
      final resFrame2 = createDummyResult(
        classId: 2,
        className: 'Pestalotiopsis',
        confidence: 0.79,
        box: const Rect.fromLTWH(101, 201, 100, 100),
      );

      final placed2 = layoutManager.computeLayout(
        results: [resFrame2],
        screenBoxes: [const Rect.fromLTWH(101, 201, 100, 100)],
        imageBounds: imageBounds,
        screenSize: screenSize,
      );

      expect(placed1.length, 1);
      expect(placed2.length, 1);

      // Verify relative displacement remains identical (no jumping between top and bottom)
      final rel1 = placed1.first.labelRect.center - placed1.first.screenBox.center;
      final rel2 = placed2.first.labelRect.center - placed2.first.screenBox.center;
      expect((rel1.dx - rel2.dx).abs(), lessThan(2.0));
      expect((rel1.dy - rel2.dy).abs(), lessThan(2.0));
    });
  });
}
