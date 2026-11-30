import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:banana_leaf_disease_detector/utils/coordinate_utils.dart';

void main() {
  group('CoordinateUtils & Letterboxing Tests', () {
    test('LetterboxInfo computes correct scale and symmetric padding for 1280x720 -> 640x640', () {
      final info = LetterboxInfo.compute(
        sourceWidth: 1280,
        sourceHeight: 720,
        targetWidth: 640,
        targetHeight: 640,
      );

      // Scale should be 640 / 1280 = 0.5
      expect(info.scale, 0.5);
      // Scaled dimensions: 1280 * 0.5 = 640, 720 * 0.5 = 360
      // PadX = (640 - 640) / 2 = 0
      expect(info.padX, 0.0);
      // PadY = (640 - 360) / 2 = 140
      expect(info.padY, 140.0);
    });

    test('LetterboxInfo computes correct padding for portrait 720x1280 -> 640x640', () {
      final info = LetterboxInfo.compute(
        sourceWidth: 720,
        sourceHeight: 1280,
        targetWidth: 640,
        targetHeight: 640,
      );

      // Scale should be 640 / 1280 = 0.5
      expect(info.scale, 0.5);
      // Scaled dimensions: 720 * 0.5 = 360, 1280 * 0.5 = 640
      // PadX = (640 - 360) / 2 = 140
      expect(info.padX, 140.0);
      expect(info.padY, 0.0);
    });

    test('modelToSourcePoint correctly inverts letterboxed point', () {
      final letterbox = LetterboxInfo.compute(
        sourceWidth: 1280,
        sourceHeight: 720,
        targetWidth: 640,
        targetHeight: 640,
      );

      // Center in model space is (320, 320)
      final modelPt = const Offset(320, 320);
      final srcPt = CoordinateUtils.modelToSourcePoint(modelPt, letterbox);

      // Expected x: (320 - 0) / 0.5 = 640
      // Expected y: (320 - 140) / 0.5 = 360 (center of 720)
      expect(srcPt.dx, closeTo(640.0, 0.01));
      expect(srcPt.dy, closeTo(360.0, 0.01));
    });

    test('modelToSourceRect transforms rectangle correctly', () {
      final letterbox = LetterboxInfo.compute(
        sourceWidth: 1000,
        sourceHeight: 1000,
        targetWidth: 640,
        targetHeight: 640,
      );

      // Square: scale = 0.64, padX = 0, padY = 0
      const modelBox = Rect.fromLTWH(64, 64, 320, 320);
      final srcBox = CoordinateUtils.modelToSourceRect(modelBox, letterbox);

      expect(srcBox.left, closeTo(100.0, 0.01));
      expect(srcBox.top, closeTo(100.0, 0.01));
      expect(srcBox.width, closeTo(500.0, 0.01));
      expect(srcBox.height, closeTo(500.0, 0.01));
    });

    test('sourceToScreenRect with BoxFit.cover', () {
      const srcBox = Rect.fromLTWH(100, 100, 200, 200);
      const srcSize = Size(1000, 1000);
      const screenSize = Size(500, 500);

      final screenBox = CoordinateUtils.sourceToScreenRect(
        sourceRect: srcBox,
        sourceSize: srcSize,
        screenSize: screenSize,
        fit: BoxFit.cover,
      );

      expect(screenBox.left, closeTo(50.0, 0.01));
      expect(screenBox.top, closeTo(50.0, 0.01));
      expect(screenBox.width, closeTo(100.0, 0.01));
      expect(screenBox.height, closeTo(100.0, 0.01));
    });
  });
}
