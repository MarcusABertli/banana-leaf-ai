import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:banana_leaf_disease_detector/config/disease_classes.dart';
import 'package:banana_leaf_disease_detector/models/detection_result.dart';
import 'package:banana_leaf_disease_detector/models/segmentation_result.dart';
import 'package:banana_leaf_disease_detector/services/banana_leaf_validator.dart';
import 'package:banana_leaf_disease_detector/services/result_decision_service.dart';
import 'package:banana_leaf_disease_detector/services/yolo26_inference_service.dart';

void main() {
  group('Comprehensive 23-Scenario Decision & Validation Test Suite', () {
    late ResultDecisionService decisionService;
    late MultiFactorBananaLeafValidator validator;
    late TemporalSmoother smoother;

    setUp(() {
      validator = const MultiFactorBananaLeafValidator();
      decisionService = ResultDecisionService(validator: validator, smoothingWindow: 3);
      smoother = TemporalSmoother(windowSize: 3);
    });

    // Helper to generate synthetic test images with specific RGB profiles
    img.Image createSyntheticImage(int width, int height, int r, int g, int b) {
      final image = img.Image(width: width, height: height);
      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          image.setPixelRgba(x, y, r, g, b, 255);
        }
      }
      return image;
    }

    // Helper to create synthetic segmentation result
    SegmentationResult createSegmentationResult({
      required int classId,
      required String className,
      required double confidence,
      double width = 300,
      double height = 200,
    }) {
      return SegmentationResult(
        detection: DetectionResult(
          box: Rect.fromLTWH(50, 50, width, height),
          classId: classId,
          className: className,
          confidence: confidence,
          maskCoefficients: List.filled(32, 0.1),
        ),
        maskBytes: Uint8List(160 * 160),
        maskWidth: 160,
        maskHeight: 160,
      );
    }

    // Scenario 1: Healthy banana leaf -> VALID_HEALTHY_BANANA_LEAF -> 'Healthy Banana Leaf' -> Mask shown
    test('Scenario 1: Healthy banana leaf -> VALID_HEALTHY_BANANA_LEAF -> Healthy Banana Leaf', () {
      final healthyResult = createSegmentationResult(
        classId: DiseaseClasses.healtyId,
        className: 'Healthy',
        confidence: 0.95,
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.95),
        rawDetections: [healthyResult],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.validHealthyBananaLeaf);
      expect(decision.statusText, 'Healthy Banana Leaf');
      expect(decision.isHealthy, isTrue);
      expect(decision.isOutOfClass, isFalse);
      expect(decision.validDetections.isNotEmpty, isTrue);
      expect(decision.statusText, isNot(contains('Healty')));
    });

    // Scenario 2: Banana leaf with Cordana -> VALID_DISEASE_CORDANA -> 'Disease Detected: Cordana' -> Mask shown
    test('Scenario 2: Banana leaf with Cordana -> VALID_DISEASE_CORDANA -> Disease Detected: Cordana', () {
      final cordanaResult = createSegmentationResult(
        classId: DiseaseClasses.cordanaId,
        className: 'Cordana',
        confidence: 0.92,
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.90),
        rawDetections: [cordanaResult],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.validDiseaseCordana);
      expect(decision.statusText, 'Disease Detected');
      expect(decision.diseaseName, 'Cordana');
      expect(decision.isHealthy, isFalse);
      expect(decision.isOutOfClass, isFalse);
      expect(decision.validDetections.isNotEmpty, isTrue);
    });

    // Scenario 3: Banana leaf with Pestalotiopsis -> VALID_DISEASE_PESTALOTIOPSIS -> 'Disease Detected: Pestalotiopsis' -> Mask shown
    test('Scenario 3: Banana leaf with Pestalotiopsis -> VALID_DISEASE_PESTALOTIOPSIS', () {
      final pestResult = createSegmentationResult(
        classId: DiseaseClasses.pestalotiopsisId,
        className: 'Pestalotiopsis',
        confidence: 0.89,
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.88),
        rawDetections: [pestResult],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.validDiseasePestalotiopsis);
      expect(decision.statusText, 'Disease Detected');
      expect(decision.diseaseName, 'Pestalotiopsis');
      expect(decision.isHealthy, isFalse);
      expect(decision.isOutOfClass, isFalse);
      expect(decision.validDetections.isNotEmpty, isTrue);
    });

    // Scenario 4: Banana leaf with Sigatoka -> VALID_DISEASE_SIGATOKA -> 'Disease Detected: Sigatoka' -> Mask shown
    test('Scenario 4: Banana leaf with Sigatoka -> VALID_DISEASE_SIGATOKA', () {
      final sigatokaResult = createSegmentationResult(
        classId: DiseaseClasses.sigatokaId,
        className: 'Sigatoka',
        confidence: 0.94,
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.92),
        rawDetections: [sigatokaResult],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.validDiseaseSigatoka);
      expect(decision.statusText, 'Disease Detected');
      expect(decision.diseaseName, 'Sigatoka');
      expect(decision.isHealthy, isFalse);
      expect(decision.isOutOfClass, isFalse);
      expect(decision.validDetections.isNotEmpty, isTrue);
    });

    // Scenario 5: Healthy mango leaf -> OUT_OF_CLASS -> Mask suppressed
    test('Scenario 5: Healthy mango leaf -> OUT_OF_CLASS -> Please show a banana leaf', () async {
      // Very narrow lanceolate leaf: low aspect ratio / incorrect banana morphology
      final mangoImage = createSyntheticImage(100, 400, 30, 80, 20);
      final mangoDet = createSegmentationResult(
        classId: DiseaseClasses.healtyId,
        className: 'Healthy',
        confidence: 0.70,
        width: 50,
        height: 350,
      );
      final validation = await validator.validateImage(
        image: mangoImage,
        candidateDetections: [mangoDet.detection],
        isUpload: false,
      );
      expect(validation.isValidBananaLeaf, isFalse);

      final decision = decisionService.evaluate(
        validation: validation,
        rawDetections: [mangoDet],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.statusText, 'OUT OF CLASS');
      expect(decision.message, contains('banana leaf'));
      expect(decision.isOutOfClass, isTrue);
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 6: Diseased mango leaf -> OUT_OF_CLASS -> Mask suppressed
    test('Scenario 6: Diseased mango leaf -> OUT_OF_CLASS -> Mask suppressed', () {
      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Morphology does not match banana leaf broad foliage.',
          userMessage: 'Please show a banana leaf.',
        ),
        rawDetections: [
          createSegmentationResult(
            classId: DiseaseClasses.cordanaId,
            className: 'Cordana',
            confidence: 0.65,
          ),
        ],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.isOutOfClass, isTrue);
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 7: Healthy coconut leaf -> OUT_OF_CLASS -> Mask suppressed
    test('Scenario 7: Healthy coconut leaf -> OUT_OF_CLASS -> Mask suppressed', () {
      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Pinnate frond leaflet aspect ratio rejected.',
          userMessage: 'Please show a banana leaf.',
        ),
        rawDetections: [
          createSegmentationResult(
            classId: DiseaseClasses.healtyId,
            className: 'Healthy',
            confidence: 0.72,
          ),
        ],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.statusText, 'OUT OF CLASS');
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 8: Diseased coconut leaf -> OUT_OF_CLASS -> Mask suppressed
    test('Scenario 8: Diseased coconut leaf -> OUT_OF_CLASS -> Mask suppressed', () {
      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Non-banana foliage rejected.',
          userMessage: 'Please show a banana leaf.',
        ),
        rawDetections: [
          createSegmentationResult(
            classId: DiseaseClasses.pestalotiopsisId,
            className: 'Pestalotiopsis',
            confidence: 0.68,
          ),
        ],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 9: Other non-banana plant leaf -> OUT_OF_CLASS -> Mask suppressed
    test('Scenario 9: Other non-banana plant leaf -> OUT_OF_CLASS -> Mask suppressed', () {
      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Foliage venation pattern rejected.',
          userMessage: 'Please show a banana leaf.',
        ),
        rawDetections: [
          createSegmentationResult(
            classId: DiseaseClasses.sigatokaId,
            className: 'Sigatoka',
            confidence: 0.60,
          ),
        ],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 10: Model label compatibility: internal 'Healty' -> UI 'Healthy'
    test('Scenario 10: Model label compatibility: internal Healty preserved, UI Healthy displayed', () {
      expect(DiseaseClasses.healtyId, 1);
      expect(DiseaseClasses.getRawModelName(1), 'Healty');
      expect(DiseaseClasses.getClassName(1), 'Healthy');
      expect(DiseaseClasses.classes[1]!.name, 'Healthy');
      expect(DiseaseClasses.classes[1]!.rawModelName, 'Healty');

      final healthyResult = createSegmentationResult(
        classId: DiseaseClasses.healtyId,
        className: DiseaseClasses.getClassName(DiseaseClasses.healtyId),
        confidence: 0.96,
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.96),
        rawDetections: [healthyResult],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.statusText, 'Healthy Banana Leaf');
      expect(decision.statusText.contains('Healty'), isFalse);
    });

    // Scenario 11: Human / hand / face -> OUT_OF_CLASS -> Mask suppressed
    test('Scenario 11: Human skin chromaticity rejected -> OUT_OF_CLASS', () async {
      // Caucasian / Asian / South Asian human skin RGB profile (R > G > B)
      final skinImage = createSyntheticImage(200, 200, 215, 160, 125);
      final validation = await validator.validateImage(image: skinImage, isUpload: false);
      expect(validation.isValidBananaLeaf, isFalse, reason: 'Skin chromaticity filter must reject human skin');

      final decision = decisionService.evaluate(
        validation: validation,
        rawDetections: const [],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 12: Smartphone / laptop / screen -> OUT_OF_CLASS -> Mask suppressed
    test('Scenario 12: Smartphone / screen rejected -> OUT_OF_CLASS', () async {
      // Typical blue-lit screen
      final screenImage = createSyntheticImage(300, 300, 30, 40, 180);
      final validation = await validator.validateImage(image: screenImage, isUpload: false);
      expect(validation.isValidBananaLeaf, isFalse, reason: 'Validator must reject electronic screen / blue tint');

      final decision = decisionService.evaluate(
        validation: validation,
        rawDetections: const [],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.statusText, 'OUT OF CLASS');
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 13: Water bottle / coffee mug -> OUT_OF_CLASS -> Mask suppressed
    test('Scenario 13: Water bottle / neutral synthetic object -> OUT_OF_CLASS', () async {
      // Neutral gray/white plastic or metal
      final bottleImage = createSyntheticImage(200, 200, 180, 180, 180);
      final validation = await validator.validateImage(image: bottleImage, isUpload: false);
      expect(validation.isValidBananaLeaf, isFalse, reason: 'Achromatic gray objects must be rejected');

      final decision = decisionService.evaluate(
        validation: validation,
        rawDetections: const [],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 14: Animal / cat / dog -> OUT_OF_CLASS -> Mask suppressed
    test('Scenario 14: Animal fur / warm brown -> OUT_OF_CLASS', () async {
      // Brown fur (high red/brown, low green)
      final furImage = createSyntheticImage(200, 200, 140, 90, 40);
      final validation = await validator.validateImage(image: furImage, isUpload: false);
      expect(validation.isValidBananaLeaf, isFalse, reason: 'Animal fur spectrum must be rejected');

      final decision = decisionService.evaluate(
        validation: validation,
        rawDetections: const [],
        confidenceThreshold: 0.50,
        isUpload: false,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 15: Uploaded healthy banana leaf -> VALID_HEALTHY_BANANA_LEAF -> Mask shown
    test('Scenario 15: Uploaded healthy banana leaf -> VALID_HEALTHY_BANANA_LEAF', () {
      final healthyResult = createSegmentationResult(
        classId: DiseaseClasses.healtyId,
        className: 'Healthy',
        confidence: 0.93,
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.94),
        rawDetections: [healthyResult],
        confidenceThreshold: 0.50,
        isUpload: true,
      );

      expect(decision.state, DecisionState.validHealthyBananaLeaf);
      expect(decision.statusText, 'Healthy Banana Leaf');
      expect(decision.validDetections.isNotEmpty, isTrue);
    });

    // Scenario 16: Uploaded diseased banana leaf -> VALID_DISEASE_* -> Mask shown
    test('Scenario 16: Uploaded diseased banana leaf -> VALID_DISEASE_CORDANA', () {
      final cordanaResult = createSegmentationResult(
        classId: DiseaseClasses.cordanaId,
        className: 'Cordana',
        confidence: 0.88,
      );

      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.valid(confidence: 0.90),
        rawDetections: [cordanaResult],
        confidenceThreshold: 0.50,
        isUpload: true,
      );

      expect(decision.state, DecisionState.validDiseaseCordana);
      expect(decision.statusText, 'Disease Detected');
      expect(decision.diseaseName, 'Cordana');
      expect(decision.validDetections.isNotEmpty, isTrue);
    });

    // Scenario 17: Uploaded non-banana leaf -> OUT_OF_CLASS -> 'Please upload a banana leaf image.'
    test('Scenario 17: Uploaded non-banana leaf -> OUT_OF_CLASS upload message', () {
      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Morphology rejected',
          userMessage: 'Please upload a banana leaf image.',
        ),
        rawDetections: [
          createSegmentationResult(
            classId: DiseaseClasses.healtyId,
            className: 'Healthy',
            confidence: 0.70,
          ),
        ],
        confidenceThreshold: 0.50,
        isUpload: true,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.statusText, 'OUT OF CLASS');
      expect(decision.message, 'Please upload a banana leaf image.');
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 18: Uploaded human photo -> OUT_OF_CLASS -> Please upload a banana leaf image
    test('Scenario 18: Uploaded human photo -> OUT_OF_CLASS', () {
      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Human skin detected',
          userMessage: 'Please upload a banana leaf image.',
        ),
        rawDetections: const [],
        confidenceThreshold: 0.50,
        isUpload: true,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.message, 'Please upload a banana leaf image.');
      expect(decision.validDetections.isEmpty, isTrue);
    });

    // Scenario 19: Uploaded random object -> OUT_OF_CLASS -> Please upload a banana leaf image
    test('Scenario 19: Uploaded random object -> OUT_OF_CLASS', () {
      final decision = decisionService.evaluate(
        validation: BananaLeafValidationResult.outOfClass(
          reason: 'Object is not vegetation',
          userMessage: 'Please upload a banana leaf image.',
        ),
        rawDetections: const [],
        confidenceThreshold: 0.50,
        isUpload: true,
      );

      expect(decision.state, DecisionState.outOfClass);
      expect(decision.statusText, 'OUT OF CLASS');
      expect(decision.message, 'Please upload a banana leaf image.');
    });

    // Scenario 20: Live camera continuous stream: pre-allocated tensor buffer reused without memory leak
    test('Scenario 20: Pre-allocated tensor buffer reuse verified', () {
      final service = YOLO26InferenceService();
      // Ensure shared tensor buffer is 1 x 3 x 640 x 640 = 1,228,800 elements
      expect(service.sharedTensorBuffer.length, 3 * 640 * 640);
      // Verify repeated accesses point to the identical backing Float32List instance
      final buffer1 = service.sharedTensorBuffer;
      final buffer2 = service.sharedTensorBuffer;
      expect(identical(buffer1, buffer2), isTrue);
    });

    // Scenario 21: Live camera FPS throttling logic
    test('Scenario 21: Live camera FPS interval throttling calculation', () {
      const targetFps = 10;
      final frameInterval = Duration(milliseconds: (1000 / targetFps).round());
      expect(frameInterval.inMilliseconds, 100);

      // Simulating throttled timestamps
      var lastInferenceTime = DateTime.now();
      var nextTime = lastInferenceTime.add(const Duration(milliseconds: 50));
      // Within 50ms, interval has not elapsed
      expect(nextTime.difference(lastInferenceTime) < frameInterval, isTrue);

      nextTime = lastInferenceTime.add(const Duration(milliseconds: 110));
      // Over 100ms, frame should be processed
      expect(nextTime.difference(lastInferenceTime) >= frameInterval, isTrue);
    });

    // Scenario 22: Live camera temporal smoothing: 2 consecutive frames required for state transition
    test('Scenario 22: Temporal smoothing requires consensus frames before state change', () {
      const healthyDecision = DecisionResult(
        state: DecisionState.validHealthyBananaLeaf,
        statusText: 'Healthy Banana Leaf',
        message: 'Healthy',
        validDetections: [],
        confidence: 0.95,
        statusColor: Color(0xFF00E676),
      );

      const sigatokaDecision = DecisionResult(
        state: DecisionState.validDiseaseSigatoka,
        statusText: 'Disease Detected',
        diseaseName: 'Sigatoka',
        message: 'Sigatoka',
        validDetections: [],
        confidence: 0.90,
        statusColor: Color(0xFFFF1744),
      );

      // Frame 1: Healthy
      var smoothed = smoother.smooth(healthyDecision);
      expect(smoothed.state, DecisionState.validHealthyBananaLeaf);

      // Frame 2: Transient glitch (Sigatoka for 1 frame)
      smoothed = smoother.smooth(sigatokaDecision);
      // State should remain healthy due to smoothing!
      expect(smoothed.state, DecisionState.validHealthyBananaLeaf);

      // Frame 3: Another Sigatoka frame (2 consecutive agreeing frames)
      smoothed = smoother.smooth(sigatokaDecision);
      // Now it cleanly transitions to Sigatoka!
      expect(smoothed.state, DecisionState.validDiseaseSigatoka);
    });

    // Scenario 23: Camera exit -> return to home -> re-enter camera: singleton reused
    test('Scenario 23: YOLO26InferenceService is a persistent singleton across screen navigations', () {
      final instance1 = YOLO26InferenceService();
      final instance2 = YOLO26InferenceService();
      expect(identical(instance1, instance2), isTrue, reason: 'YOLO26InferenceService must be a persistent singleton');
    });
  });
}
