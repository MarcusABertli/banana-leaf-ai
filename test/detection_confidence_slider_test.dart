import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:banana_leaf_disease_detector/config/app_config.dart';
import 'package:banana_leaf_disease_detector/config/disease_classes.dart';
import 'package:banana_leaf_disease_detector/models/detection_result.dart';
import 'package:banana_leaf_disease_detector/models/segmentation_result.dart';
import 'package:banana_leaf_disease_detector/screens/settings_screen.dart';
import 'package:banana_leaf_disease_detector/services/banana_leaf_validator.dart';
import 'package:banana_leaf_disease_detector/services/model_service.dart';
import 'package:banana_leaf_disease_detector/services/result_decision_service.dart';
import 'dart:typed_data';

class MockModelService extends ModelService {
  @override
  Map<String, dynamic> getModelMetadata() {
    return {
      'modelName': 'YOLO26x Segmentation (Mock)',
      'assetPath': AppConfig.modelAssetPath,
      'fileSizeMb': '135.00',
      'numClasses': DiseaseClasses.classes.length,
      'classes': DiseaseClasses.allNames,
      'inputResolution': '640x640',
      'format': 'ONNX (opset 17)',
      'isAvailable': true,
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Detection Confidence Slider - Core Configuration & Persistence Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppConfig.resetToDefault();
    });

    test('Initial default value is strictly 50% (0.50)', () {
      expect(AppConfig.defaultConfidenceThreshold, equals(0.50));
      expect(AppConfig.confidenceThreshold, equals(0.50));
    });

    test('Threshold boundaries: Minimum is 0.25 (25%) and Maximum is 0.80 (80%)', () {
      expect(AppConfig.minConfidenceThreshold, equals(0.25));
      expect(AppConfig.maxConfidenceThreshold, equals(0.80));
      expect(AppConfig.confidenceStep, equals(0.05));
    });

    test('Values clamp strictly to [0.25, 0.80] range', () {
      expect(AppConfig.clampAndRoundConfidence(0.10), equals(0.25));
      expect(AppConfig.clampAndRoundConfidence(0.20), equals(0.25));
      expect(AppConfig.clampAndRoundConfidence(0.85), equals(0.80));
      expect(AppConfig.clampAndRoundConfidence(0.99), equals(0.80));
    });

    test('Step discretization snaps values to 0.05 increments', () {
      expect(AppConfig.clampAndRoundConfidence(0.25), equals(0.25));
      expect(AppConfig.clampAndRoundConfidence(0.29), equals(0.30));
      expect(AppConfig.clampAndRoundConfidence(0.32), equals(0.30));
      expect(AppConfig.clampAndRoundConfidence(0.34), equals(0.35));
      expect(AppConfig.clampAndRoundConfidence(0.51), equals(0.50));
      expect(AppConfig.clampAndRoundConfidence(0.78), equals(0.80));
    });

    test('Restoring from empty preferences falls back to default 50% (0.50)', () async {
      SharedPreferences.setMockInitialValues({});
      final restored = await AppConfig.loadSettings();
      expect(restored, equals(0.50));
      expect(AppConfig.confidenceThreshold, equals(0.50));
    });

    test('Saving 25% persists and survives app restart simulation', () async {
      SharedPreferences.setMockInitialValues({});
      await AppConfig.setConfidence(0.25);
      expect(AppConfig.confidenceThreshold, equals(0.25));

      // Simulate app kill & restart: reset in-memory variable
      AppConfig.resetToDefault();
      expect(AppConfig.confidenceThreshold, equals(0.50));

      // Rerun app startup routine
      final restored = await AppConfig.loadSettings();
      expect(restored, equals(0.25));
      expect(AppConfig.confidenceThreshold, equals(0.25));
    });

    test('Saving 80% persists and survives app restart simulation', () async {
      SharedPreferences.setMockInitialValues({});
      await AppConfig.setConfidence(0.80);
      expect(AppConfig.confidenceThreshold, equals(0.80));

      // Simulate app restart
      AppConfig.resetToDefault();
      final restored = await AppConfig.loadSettings();
      expect(restored, equals(0.80));
      expect(AppConfig.confidenceThreshold, equals(0.80));
    });

    test('Intermediate values (0.35, 0.65) persist and restore correctly', () async {
      SharedPreferences.setMockInitialValues({});
      await AppConfig.setConfidence(0.65);
      expect(AppConfig.confidenceThreshold, equals(0.65));

      AppConfig.resetToDefault();
      await AppConfig.loadSettings();
      expect(AppConfig.confidenceThreshold, equals(0.65));
    });

    test('Separate thresholds: Detection confidence does not affect NMS IoU or mask thresholds', () {
      AppConfig.confidenceThreshold = 0.25;
      expect(AppConfig.defaultIouThreshold, equals(0.45));
      expect(AppConfig.maskThreshold, equals(0.50));

      AppConfig.confidenceThreshold = 0.80;
      expect(AppConfig.defaultIouThreshold, equals(0.45));
      expect(AppConfig.maskThreshold, equals(0.50));
    });
  });

  group('Detection Confidence Slider - UI & Interaction Widget Tests', () {
    late MockModelService mockModelService;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppConfig.resetToDefault();
      mockModelService = MockModelService();
    });

    testWidgets('Slider UI contains label, percentage badge, boundary marks, and explanation text', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            modelService: mockModelService,
            currentConfidence: 0.50,
            currentFps: 10,
          ),
        ),
      );

      // Verify Label
      expect(find.text('Detection Confidence'), findsOneWidget);

      // Verify initial selected percentage
      expect(find.byKey(const Key('detection_confidence_display')), findsOneWidget);
      expect(find.text('50%'), findsWidgets); // badge and chip

      // Verify boundary labels
      expect(find.text('25%'), findsWidgets);
      expect(find.text('80%'), findsWidgets);

      // Verify explanation text
      expect(
        find.text(
          'Higher confidence filters more detections, while lower confidence may accept weaker detections.',
        ),
        findsOneWidget,
      );

      // Verify slider presence
      final sliderFinder = find.byKey(const Key('detection_confidence_slider'));
      expect(sliderFinder, findsOneWidget);

      final slider = tester.widget<Slider>(sliderFinder);
      expect(slider.min, equals(0.25));
      expect(slider.max, equals(0.80));
      expect(slider.divisions, equals(11));
      expect(slider.value, equals(0.50));
    });

    testWidgets('Tapping 25% preset chip updates display, slider, and shared setting immediately', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            modelService: mockModelService,
            currentConfidence: 0.50,
            currentFps: 10,
          ),
        ),
      );

      // Tap 25% chip
      final chip25Finder = find.widgetWithText(ChoiceChip, '25%');
      expect(chip25Finder, findsOneWidget);
      await tester.tap(chip25Finder);
      await tester.pumpAndSettle();

      expect(AppConfig.confidenceThreshold, equals(0.25));

      final slider = tester.widget<Slider>(find.byKey(const Key('detection_confidence_slider')));
      expect(slider.value, equals(0.25));

      final display = tester.widget<Text>(find.byKey(const Key('detection_confidence_display')));
      expect(display.data, equals('25%'));
    });

    testWidgets('Tapping 80% preset chip updates display, slider, and shared setting immediately', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            modelService: mockModelService,
            currentConfidence: 0.50,
            currentFps: 10,
          ),
        ),
      );

      // Tap 80% chip
      final chip80Finder = find.widgetWithText(ChoiceChip, '80%');
      expect(chip80Finder, findsOneWidget);
      await tester.tap(chip80Finder);
      await tester.pumpAndSettle();

      expect(AppConfig.confidenceThreshold, equals(0.80));

      final slider = tester.widget<Slider>(find.byKey(const Key('detection_confidence_slider')));
      expect(slider.value, equals(0.80));

      final display = tester.widget<Text>(find.byKey(const Key('detection_confidence_display')));
      expect(display.data, equals('80%'));
    });

    testWidgets('Interacting with slider updates value, persists to disk, and returns on exit', (tester) async {
      Map<String, dynamic>? returnedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () async {
                  returnedResult = await Navigator.push<Map<String, dynamic>>(
                    context,
                    MaterialPageRoute(
                      builder: (context) => SettingsScreen(
                        modelService: mockModelService,
                        currentConfidence: 0.50,
                        currentFps: 10,
                      ),
                    ),
                  );
                },
                child: const Text('Open Settings'),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open Settings'));
      await tester.pumpAndSettle();

      // Drag slider to the left (towards 25%)
      final sliderFinder = find.byKey(const Key('detection_confidence_slider'));
      await tester.drag(sliderFinder, const Offset(-150, 0));
      await tester.pumpAndSettle();

      final updatedSlider = tester.widget<Slider>(sliderFinder);
      expect(updatedSlider.value, lessThan(0.50));
      expect(AppConfig.confidenceThreshold, equals(updatedSlider.value));

      // Tap Back button to exit
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(returnedResult, isNotNull);
      expect(returnedResult!['confidence'], equals(updatedSlider.value));
    });
  });

  group('Detection Confidence Slider - Real Inference & Postprocessing Filtering Tests', () {
    late ResultDecisionService decisionService;

    setUp(() {
      decisionService = ResultDecisionService(
        validator: const MultiFactorBananaLeafValidator(),
        smoothingWindow: 1, // Deterministic single-frame evaluation
      );
    });

    SegmentationResult makeDetection(double conf, int classId, String className) {
      return SegmentationResult(
        detection: DetectionResult(
          box: const Rect.fromLTWH(100, 100, 200, 200),
          classId: classId,
          className: className,
          confidence: conf,
          maskCoefficients: List.filled(32, 0.1),
        ),
        maskBytes: Uint8List(160 * 160),
        maskWidth: 160,
        maskHeight: 160,
      );
    }

    test('At 0.80 threshold: weaker detection (0.65) is strictly filtered out', () {
      final detection65 = makeDetection(0.65, DiseaseClasses.cordanaId, 'Cordana');

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.90),
        rawDetections: [detection65],
        confidenceThreshold: 0.80, // User selected 80%
        isUpload: true,
      );

      // Detection filtered out -> OUT OF CLASS
      expect(decision.validDetections, isEmpty);
      expect(decision.state, equals(DecisionState.outOfClass));
    });

    test('At 0.25 threshold: weaker detection (0.35) is accepted and displayed', () {
      final detection35 = makeDetection(0.35, DiseaseClasses.sigatokaId, 'Sigatoka');

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.90),
        rawDetections: [detection35],
        confidenceThreshold: 0.25, // User selected 25%
        isUpload: true,
      );

      // Detection preserved and accepted
      expect(decision.validDetections.length, equals(1));
      expect(decision.state, equals(DecisionState.validDiseaseSigatoka));
      expect(decision.diseaseName, equals('Sigatoka'));
    });

    test('At default 0.50 threshold: 0.45 is filtered out, 0.55 is accepted', () {
      final detLow = makeDetection(0.45, DiseaseClasses.pestalotiopsisId, 'Pestalotiopsis');
      final detHigh = makeDetection(0.55, DiseaseClasses.pestalotiopsisId, 'Pestalotiopsis');

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.90),
        rawDetections: [detLow, detHigh],
        confidenceThreshold: 0.50,
        isUpload: true,
      );

      expect(decision.validDetections.length, equals(1));
      expect(decision.validDetections.first.confidence, equals(0.55));
    });

    test('Out-of-class behavior: Non-banana leaf rejected regardless of high/low confidence threshold', () {
      final dummyDet = makeDetection(0.99, DiseaseClasses.healtyId, 'Healthy');

      // 1. Test at 0.25 threshold
      final decisionAt25 = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Skin detected',
          userMessage: 'Human skin detected. Please scan a banana leaf.',
        ),
        rawDetections: [dummyDet],
        confidenceThreshold: 0.25,
        isUpload: true,
      );
      expect(decisionAt25.state, equals(DecisionState.outOfClass));
      expect(decisionAt25.validDetections, isEmpty);

      // 2. Test at 0.80 threshold
      final decisionAt80 = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Background noise',
          userMessage: 'Non-leaf background. Please scan a banana leaf.',
        ),
        rawDetections: [dummyDet],
        confidenceThreshold: 0.80,
        isUpload: true,
      );
      expect(decisionAt80.state, equals(DecisionState.outOfClass));
      expect(decisionAt80.validDetections, isEmpty);
    });
  });
}
