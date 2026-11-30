import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:banana_leaf_disease_detector/widgets/detection_card.dart';
import 'package:banana_leaf_disease_detector/widgets/confidence_indicator.dart';
import 'package:banana_leaf_disease_detector/models/detection_result.dart';
import 'package:banana_leaf_disease_detector/models/segmentation_result.dart';
import 'package:banana_leaf_disease_detector/services/result_decision_service.dart';
import 'dart:typed_data';

void main() {
  group('Widget Tests', () {
    testWidgets('DetectionCard displays "Searching for banana leaf..." when results are empty', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DetectionCard(results: []),
          ),
        ),
      );

      expect(find.text('Searching for banana leaf...'), findsOneWidget);
      expect(find.text('Point camera steadily at the banana leaf surface.'), findsOneWidget);
    });

    testWidgets('DetectionCard displays "Healthy Banana Leaf" when state is validHealthyBananaLeaf', (tester) async {
      final healthyResult = SegmentationResult(
        detection: DetectionResult(
          box: const Rect.fromLTWH(0, 0, 100, 100),
          classId: 1,
          className: 'Healthy',
          confidence: 0.952,
          maskCoefficients: [],
        ),
        maskBytes: Uint8List(160 * 160),
        maskWidth: 160,
        maskHeight: 160,
      );

      final decision = DecisionResult(
        state: DecisionState.validHealthyBananaLeaf,
        statusText: 'Healthy Banana Leaf',
        message: 'No foliar disease detected on banana leaf.',
        validDetections: [healthyResult],
        confidence: 0.952,
        statusColor: const Color(0xFF00E676),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetectionCard(
              results: [healthyResult],
              decision: decision,
            ),
          ),
        ),
      );

      expect(find.text('Healthy Banana Leaf'), findsOneWidget);
      expect(find.text('Confidence: 95.2%'), findsOneWidget);
    });

    testWidgets('DetectionCard displays "Disease Detected: Sigatoka" when fungal pathogen detected', (tester) async {
      final sigatokaResult = SegmentationResult(
        detection: DetectionResult(
          box: const Rect.fromLTWH(0, 0, 100, 100),
          classId: 3,
          className: 'Sigatoka',
          confidence: 0.934,
          maskCoefficients: [],
        ),
        maskBytes: Uint8List(160 * 160),
        maskWidth: 160,
        maskHeight: 160,
      );

      final decision = DecisionResult(
        state: DecisionState.validDiseaseSigatoka,
        statusText: 'Disease Detected',
        diseaseName: 'Sigatoka',
        message: 'Active Sigatoka lesion segmented.',
        validDetections: [sigatokaResult],
        confidence: 0.934,
        statusColor: const Color(0xFFFF1744),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetectionCard(
              results: [sigatokaResult],
              decision: decision,
            ),
          ),
        ),
      );

      expect(find.text('Disease Detected: Sigatoka'), findsOneWidget);
      expect(find.text('Confidence: 93.4%'), findsOneWidget);
    });

    testWidgets('DetectionCard displays "OUT OF CLASS" when image is not a banana leaf', (tester) async {
      const outOfClassDecision = DecisionResult(
        state: DecisionState.outOfClass,
        statusText: 'OUT OF CLASS',
        message: 'Please show a banana leaf.',
        confidence: 0.0,
        validDetections: [],
        statusColor: Color(0xFFFF5252),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DetectionCard(
              results: [],
              decision: outOfClassDecision,
            ),
          ),
        ),
      );

      expect(find.text('OUT OF CLASS'), findsOneWidget);
      expect(find.text('Please show a banana leaf.'), findsOneWidget);
    });

    testWidgets('ConfidenceIndicator displays latency, FPS, and detection count', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ConfidenceIndicator(
              latencyMs: 42,
              currentFps: 12.5,
              detectionCount: 2,
              isInferring: true,
            ),
          ),
        ),
      );

      expect(find.text('42ms'), findsOneWidget);
      expect(find.text('12.5 FPS'), findsOneWidget);
      expect(find.text('2 targets'), findsOneWidget);
    });
  });
}
