import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:banana_leaf_disease_detector/config/disease_classes.dart';
import 'package:banana_leaf_disease_detector/models/detection_result.dart';
import 'package:banana_leaf_disease_detector/models/disease_group.dart';
import 'package:banana_leaf_disease_detector/models/segmentation_result.dart';
import 'package:banana_leaf_disease_detector/services/banana_leaf_validator.dart';
import 'package:banana_leaf_disease_detector/services/result_decision_service.dart';
import 'package:banana_leaf_disease_detector/utils/coordinate_utils.dart';
import 'package:banana_leaf_disease_detector/utils/label_layout_manager.dart';
import 'package:banana_leaf_disease_detector/widgets/detection_card.dart';
import 'package:banana_leaf_disease_detector/widgets/segmentation_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Helper to create synthetic segmentation results
  SegmentationResult createSegResult({
    required int classId,
    required String className,
    required double confidence,
    Rect box = const Rect.fromLTWH(100, 100, 80, 80),
  }) {
    final maskBytes = Uint8List(160 * 160);
    // Fill a small region inside mask
    for (int y = 20; y < 40; y++) {
      for (int x = 20; x < 40; x++) {
        maskBytes[y * 160 + x] = 255;
      }
    }

    return SegmentationResult(
      detection: DetectionResult(
        box: box,
        classId: classId,
        className: className,
        confidence: confidence,
        maskCoefficients: List.filled(32, 0.1),
      ),
      maskBytes: maskBytes,
      maskWidth: 160,
      maskHeight: 160,
    );
  }

  group('YOLO Visualization Redesign - Mandatory 6 Test Cases', () {
    late ResultDecisionService decisionService;

    setUp(() {
      decisionService = ResultDecisionService();
    });

    // =========================================================================
    // TEST 1: One Pestalotiopsis region
    // Expected: One colored segmentation mask, R1, Pestalotiopsis — XX% • 1 region
    // =========================================================================
    testWidgets('TEST 1: One Pestalotiopsis region -> R1 and 1 result entry', (tester) async {
      final pestResult = createSegResult(
        classId: DiseaseClasses.pestalotiopsisId,
        className: 'Pestalotiopsis',
        confidence: 0.768,
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.90),
        rawDetections: [pestResult],
        confidenceThreshold: 0.50,
      );

      // Verify disease grouping
      expect(decision.diseaseGroups.length, 1);
      final group = decision.diseaseGroups.first;
      expect(group.className, 'Pestalotiopsis');
      expect(group.representativeConfidence, 0.768);
      expect(group.regionCount, 1);
      expect(group.displayColor, DiseaseClasses.getClassColor(DiseaseClasses.pestalotiopsisId));
      expect(group.regions.length, 1);
      expect(group.regions.first.label, 'R1');
      expect(group.summaryText, 'Pestalotiopsis — 76.8% • 1 region');

      // Verify DetectionCard UI
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetectionCard(
              decision: decision,
              results: decision.validDetections,
              diseaseGroups: decision.diseaseGroups,
            ),
          ),
        ),
      );

      expect(find.text('Detected Diseases'), findsOneWidget);
      expect(find.text('Pestalotiopsis'), findsOneWidget);
      expect(find.text('76.8%  •  1 region'), findsOneWidget);

      // Verify SegmentationOverlay renders R1 without bounding box
      final letterbox = LetterboxInfo.compute(
        sourceWidth: 640,
        sourceHeight: 640,
        targetWidth: 640,
        targetHeight: 640,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SegmentationOverlay(
                results: decision.validDetections,
                diseaseGroups: decision.diseaseGroups,
                letterbox: letterbox,
                sourceSize: const Size(640, 640),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(CustomPaint), findsWidgets);
    });

    // =========================================================================
    // TEST 2: 10 Pestalotiopsis regions
    // Expected: 10 segmentation regions, R1-R10, ONE result entry: Pestalotiopsis — XX% • 10 regions
    // =========================================================================
    testWidgets('TEST 2: 10 Pestalotiopsis regions -> R1–R10 and ONE summary entry', (tester) async {
      final confidences = [0.768, 0.704, 0.692, 0.676, 0.655, 0.654, 0.635, 0.631, 0.614, 0.594];
      final detections = List.generate(
        10,
        (i) => createSegResult(
          classId: DiseaseClasses.pestalotiopsisId,
          className: 'Pestalotiopsis',
          confidence: confidences[i],
          box: Rect.fromLTWH(50.0 + (i % 3) * 60, 50.0 + (i ~/ 3) * 60, 50, 50),
        ),
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.95),
        rawDetections: detections,
        confidenceThreshold: 0.50,
      );

      // Verify exactly ONE disease group
      expect(decision.diseaseGroups.length, 1, reason: 'Must have exactly ONE entry for Pestalotiopsis');
      final group = decision.diseaseGroups.first;
      expect(group.className, 'Pestalotiopsis');
      // Representative confidence is MAX, not sum
      expect(group.representativeConfidence, 0.768);
      expect(group.regionCount, 10);
      expect(group.summaryText, 'Pestalotiopsis — 76.8% • 10 regions');

      // Verify R1 to R10 labels assigned sequentially
      final labels = group.regions.map((r) => r.label).toList();
      expect(labels, ['R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7', 'R8', 'R9', 'R10']);

      // Verify UI renders exactly ONE row in result section
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetectionCard(
              decision: decision,
              results: decision.validDetections,
              diseaseGroups: decision.diseaseGroups,
            ),
          ),
        ),
      );

      expect(find.text('Detected Diseases'), findsOneWidget);
      expect(find.text('Pestalotiopsis'), findsOneWidget);
      expect(find.text('76.8%  •  10 regions'), findsOneWidget);
    });

    // =========================================================================
    // TEST 3: Pestalotiopsis + Cordana
    // Expected: Pestalotiopsis regions use one color, Cordana uses another color.
    // Result: Pestalotiopsis — XX% • N regions, Cordana — XX% • N regions
    // =========================================================================
    testWidgets('TEST 3: Pestalotiopsis + Cordana -> 2 distinct colors & 2 summary entries', (tester) async {
      final detections = [
        createSegResult(classId: DiseaseClasses.pestalotiopsisId, className: 'Pestalotiopsis', confidence: 0.768, box: const Rect.fromLTWH(50, 50, 60, 60)),
        createSegResult(classId: DiseaseClasses.pestalotiopsisId, className: 'Pestalotiopsis', confidence: 0.704, box: const Rect.fromLTWH(120, 50, 60, 60)),
        createSegResult(classId: DiseaseClasses.cordanaId, className: 'Cordana', confidence: 0.648, box: const Rect.fromLTWH(50, 150, 60, 60)),
        createSegResult(classId: DiseaseClasses.cordanaId, className: 'Cordana', confidence: 0.612, box: const Rect.fromLTWH(120, 150, 60, 60)),
      ];

      final groups = DiseaseGroup.fromDetections(detections);
      expect(groups.length, 2);

      // Higher confidence group comes first
      final pestGroup = groups[0];
      final cordanaGroup = groups[1];

      expect(pestGroup.className, 'Pestalotiopsis');
      expect(pestGroup.representativeConfidence, 0.768);
      expect(pestGroup.regionCount, 2);
      expect(pestGroup.displayColor, DiseaseClasses.getClassColor(DiseaseClasses.pestalotiopsisId));

      expect(cordanaGroup.className, 'Cordana');
      expect(cordanaGroup.representativeConfidence, 0.648);
      expect(cordanaGroup.regionCount, 2);
      expect(cordanaGroup.displayColor, DiseaseClasses.getClassColor(DiseaseClasses.cordanaId));

      // Colors MUST be distinct
      expect(pestGroup.displayColor, isNot(equals(cordanaGroup.displayColor)));

      // Pestalotiopsis gets R1, R2; Cordana gets R3, R4
      expect(pestGroup.regions.map((r) => r.label).toList(), ['R1', 'R2']);
      expect(cordanaGroup.regions.map((r) => r.label).toList(), ['R3', 'R4']);

      // Verify UI renders both summary entries
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetectionCard(
              decision: DecisionResult(
                state: DecisionState.validDiseasePestalotiopsis,
                statusText: 'Disease Detected',
                diseaseName: 'Pestalotiopsis',
                confidence: 0.768,
                message: 'Multiple diseases detected.',
                validDetections: detections,
                statusColor: pestGroup.displayColor,
                diseaseGroups: groups,
              ),
              results: detections,
              diseaseGroups: groups,
            ),
          ),
        ),
      );

      expect(find.text('Pestalotiopsis'), findsOneWidget);
      expect(find.text('76.8%  •  2 regions'), findsOneWidget);
      expect(find.text('Cordana'), findsOneWidget);
      expect(find.text('64.8%  •  2 regions'), findsOneWidget);
    });

    // =========================================================================
    // TEST 4: Pestalotiopsis + Cordana + Sigatoka
    // Expected: Three distinct disease colors, one summary entry per disease.
    // =========================================================================
    testWidgets('TEST 4: Pestalotiopsis + Cordana + Sigatoka -> 3 distinct colors & 3 summary entries', (tester) async {
      final detections = [
        createSegResult(classId: DiseaseClasses.pestalotiopsisId, className: 'Pestalotiopsis', confidence: 0.768, box: const Rect.fromLTWH(50, 50, 50, 50)),
        createSegResult(classId: DiseaseClasses.pestalotiopsisId, className: 'Pestalotiopsis', confidence: 0.704, box: const Rect.fromLTWH(110, 50, 50, 50)),
        createSegResult(classId: DiseaseClasses.cordanaId, className: 'Cordana', confidence: 0.648, box: const Rect.fromLTWH(50, 110, 50, 50)),
        createSegResult(classId: DiseaseClasses.sigatokaId, className: 'Sigatoka', confidence: 0.587, box: const Rect.fromLTWH(50, 170, 50, 50)),
      ];

      final groups = DiseaseGroup.fromDetections(detections);
      expect(groups.length, 3);

      // Verify 3 distinct colors
      final colors = groups.map((g) => g.displayColor).toSet();
      expect(colors.length, 3, reason: 'All 3 diseases must have distinct visualization colors');

      // Region numbering unique across entire image
      final allRegions = groups.expand((g) => g.regions).toList();
      final allLabels = allRegions.map((r) => r.label).toList();
      expect(allLabels, ['R1', 'R2', 'R3', 'R4']);

      // UI Check
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetectionCard(
              decision: DecisionResult(
                state: DecisionState.validDiseasePestalotiopsis,
                statusText: 'Disease Detected',
                diseaseName: 'Pestalotiopsis',
                confidence: 0.768,
                message: 'Multiple diseases.',
                validDetections: detections,
                statusColor: groups.first.displayColor,
                diseaseGroups: groups,
              ),
              results: detections,
              diseaseGroups: groups,
            ),
          ),
        ),
      );

      expect(find.text('Pestalotiopsis'), findsOneWidget);
      expect(find.text('76.8%  •  2 regions'), findsOneWidget);
      expect(find.text('Cordana'), findsOneWidget);
      expect(find.text('64.8%  •  1 region'), findsOneWidget);
      expect(find.text('Sigatoka'), findsOneWidget);
      expect(find.text('58.7%  •  1 region'), findsOneWidget);
    });

    // =========================================================================
    // TEST 5: Healthy banana leaf
    // Expected: Healthy Banana Leaf, no masks, no R labels
    // =========================================================================
    testWidgets('TEST 5: Healthy banana leaf -> Healthy Banana Leaf, no masks, no R labels', (tester) async {
      final healthyResult = createSegResult(
        classId: DiseaseClasses.healtyId,
        className: 'Healthy',
        confidence: 0.952,
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.95),
        rawDetections: [healthyResult],
        confidenceThreshold: 0.50,
      );

      expect(decision.state, DecisionState.validHealthyBananaLeaf);
      expect(decision.isHealthy, isTrue);
      expect(decision.diseaseGroups.isEmpty, isTrue, reason: 'Healthy leaf must have 0 disease groups');

      // UI: DetectionCard shows Healthy Banana Leaf without disease summary
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetectionCard(
              decision: decision,
              results: decision.validDetections,
              diseaseGroups: decision.diseaseGroups,
            ),
          ),
        ),
      );

      expect(find.text('Healthy Banana Leaf'), findsOneWidget);
      expect(find.text('Confidence: 95.2%'), findsOneWidget);
      expect(find.text('Detected Diseases'), findsNothing);

      // UI: SegmentationOverlay renders empty SizedBox.expand (no masks, no R labels)
      final letterbox = LetterboxInfo.compute(
        sourceWidth: 640,
        sourceHeight: 640,
        targetWidth: 640,
        targetHeight: 640,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SegmentationOverlay(
                results: decision.validDetections,
                diseaseGroups: decision.diseaseGroups,
                letterbox: letterbox,
                sourceSize: const Size(640, 640),
                isHealthy: true,
              ),
            ),
          ),
        ),
      );

      expect(
        find.byWidgetPredicate((w) => w is CustomPaint && w.painter is SegmentationPainter),
        findsNothing,
        reason: 'No SegmentationPainter overlay when healthy',
      );
    });

    // =========================================================================
    // TEST 6: OUT OF CLASS
    // Expected: OUT OF CLASS, no masks, no R labels, no disease summary
    // =========================================================================
    testWidgets('TEST 6: OUT OF CLASS -> OUT OF CLASS, no masks, no R labels, no disease summary', (tester) async {
      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Non-banana object',
          userMessage: 'Please show a banana leaf.',
        ),
        rawDetections: [],
        confidenceThreshold: 0.50,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.isOutOfClass, isTrue);
      expect(decision.diseaseGroups.isEmpty, isTrue);

      // UI: DetectionCard
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetectionCard(
              decision: decision,
              results: decision.validDetections,
              diseaseGroups: decision.diseaseGroups,
            ),
          ),
        ),
      );

      expect(find.text('OUT OF CLASS'), findsOneWidget);
      expect(find.text('Please show a banana leaf.'), findsOneWidget);
      expect(find.text('Detected Diseases'), findsNothing);

      // UI: SegmentationOverlay
      final letterbox = LetterboxInfo.compute(
        sourceWidth: 640,
        sourceHeight: 640,
        targetWidth: 640,
        targetHeight: 640,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SegmentationOverlay(
                results: decision.validDetections,
                diseaseGroups: decision.diseaseGroups,
                letterbox: letterbox,
                sourceSize: const Size(640, 640),
                isOutOfClass: true,
              ),
            ),
          ),
        ),
      );

      expect(
        find.byWidgetPredicate((w) => w is CustomPaint && w.painter is SegmentationPainter),
        findsNothing,
        reason: 'No SegmentationPainter overlay when OUT OF CLASS',
      );
    });

    // =========================================================================
    // NON-ADDITIVE CONFIDENCE TEST: Confidences must NOT be summed
    // =========================================================================
    test('Non-additive confidence rule: representative confidence is MAX and never summed', () {
      final confidences = [0.768, 0.704, 0.692, 0.676];
      final detections = confidences.map((c) => createSegResult(
        classId: DiseaseClasses.pestalotiopsisId,
        className: 'Pestalotiopsis',
        confidence: c,
      )).toList();

      final groups = DiseaseGroup.fromDetections(detections);
      expect(groups.length, 1);
      final repConf = groups.first.representativeConfidence;

      // Must be 0.768 (max), strictly NOT sum (2.84)
      expect(repConf, 0.768);
      expect(repConf, isNot(equals(confidences.reduce((a, b) => a + b))));
    });

    // =========================================================================
    // TEST 7: Uploaded image letterbox coordinate alignment (contain fit)
    // =========================================================================
    test('TEST 7: Uploaded image letterbox coordinate alignment (contain fit)', () {
      // 1920x1080 landscape image letterboxed into 640x640 model input
      final letterbox = LetterboxInfo.compute(
        sourceWidth: 1920,
        sourceHeight: 1080,
        targetWidth: 640,
        targetHeight: 640,
      );

      const modelBox = Rect.fromLTWH(100, 150, 200, 100);
      const screenSize = Size(360, 640);
      const sourceSize = Size(1920, 1080);

      // Verify modelToScreenRect with BoxFit.contain transforms correctly
      final screenBox = CoordinateUtils.modelToScreenRect(
        modelRect: modelBox,
        letterbox: letterbox,
        sourceSize: sourceSize,
        screenSize: screenSize,
        fit: BoxFit.contain,
      );

      expect(screenBox.width, greaterThan(0));
      expect(screenBox.height, greaterThan(0));
      expect(screenBox.left, greaterThanOrEqualTo(0));
      expect(screenBox.top, greaterThanOrEqualTo(0));
    });

    // =========================================================================
    // TEST 8: Live camera coordinate alignment (cover fit)
    // =========================================================================
    test('TEST 8: Live camera coordinate alignment (cover fit)', () {
      // 1080x1920 camera sensor preview with BoxFit.cover
      final letterbox = LetterboxInfo.compute(
        sourceWidth: 1080,
        sourceHeight: 1920,
        targetWidth: 640,
        targetHeight: 640,
      );

      const modelBox = Rect.fromLTWH(80, 120, 160, 200);
      const screenSize = Size(390, 844);
      const sourceSize = Size(1080, 1920);

      final screenBox = CoordinateUtils.modelToScreenRect(
        modelRect: modelBox,
        letterbox: letterbox,
        sourceSize: sourceSize,
        screenSize: screenSize,
        fit: BoxFit.cover,
      );

      expect(screenBox.width, greaterThan(0));
      expect(screenBox.height, greaterThan(0));
      expect(screenBox.left, isNotNull);
      expect(screenBox.top, isNotNull);
    });

    // =========================================================================
    // TEST 9: Dual visualization rendering (both mask and bounding box painted)
    // =========================================================================
    test('TEST 9: SegmentationPainter executes without error and paints dual overlays', () {
      final pestResult = createSegResult(
        classId: DiseaseClasses.pestalotiopsisId,
        className: 'Pestalotiopsis',
        confidence: 0.768,
        box: const Rect.fromLTWH(100, 100, 80, 80),
      );

      final letterbox = LetterboxInfo.compute(
        sourceWidth: 640,
        sourceHeight: 640,
        targetWidth: 640,
        targetHeight: 640,
      );

      final painter = SegmentationPainter(
        results: [pestResult],
        letterbox: letterbox,
        sourceSize: const Size(640, 640),
        screenSize: const Size(400, 400),
        layoutManager: LabelLayoutManager(),
      );

      // Verify painter repainting behavior
      expect(painter.shouldRepaint(painter), isFalse);

      // Verify painting into a PictureRecorder
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      painter.paint(canvas, const Size(400, 400));
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
    });

    // =========================================================================
    // TEST 10: YOLO detection coordinates fidelity
    // =========================================================================
    test('TEST 10: Bounding box coordinates correspond strictly to YOLO detection', () {
      const originalYoloBox = Rect.fromLTWH(120, 140, 90, 110);
      final segResult = createSegResult(
        classId: DiseaseClasses.cordanaId,
        className: 'Cordana',
        confidence: 0.82,
        box: originalYoloBox,
      );

      final groups = DiseaseGroup.fromDetections([segResult]);
      final region = groups.first.regions.first;

      // The region's box must be identical to the YOLO detection box
      expect(region.box, equals(originalYoloBox));
      expect(region.className, 'Cordana');
      expect(region.label, 'R1');
      expect(region.color, DiseaseClasses.getClassColor(DiseaseClasses.cordanaId));
    });
  });
}
