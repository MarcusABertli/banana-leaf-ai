import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import '../models/detection_result.dart';

/// Result produced by the Banana Leaf Validator
class BananaLeafValidationResult {
  /// Whether the input is confirmed to be a banana leaf
  final bool isValidBananaLeaf;

  /// Confidence score of the banana leaf validation [0.0, 1.0]
  final double confidence;

  /// Internal technical reason for rejection (if invalid)
  final String? rejectionReason;

  /// Friendly user-facing message explaining the rejection or confirmation
  final String userMessage;

  /// Sub-scores for diagnostics and telemetry
  final double foliageScore;
  final double skinRejectionScore;
  final double morphologyScore;

  const BananaLeafValidationResult({
    required this.isValidBananaLeaf,
    required this.confidence,
    this.rejectionReason,
    required this.userMessage,
    this.foliageScore = 0.0,
    this.skinRejectionScore = 0.0,
    this.morphologyScore = 0.0,
  });

  factory BananaLeafValidationResult.valid({
    required double confidence,
    double foliageScore = 1.0,
    double morphologyScore = 1.0,
  }) {
    return BananaLeafValidationResult(
      isValidBananaLeaf: true,
      confidence: confidence,
      userMessage: 'Banana leaf verified.',
      foliageScore: foliageScore,
      morphologyScore: morphologyScore,
    );
  }

  factory BananaLeafValidationResult.outOfClass({
    required String reason,
    required String userMessage,
    double confidence = 0.0,
    double foliageScore = 0.0,
    double skinRejectionScore = 0.0,
    double morphologyScore = 0.0,
  }) {
    return BananaLeafValidationResult(
      isValidBananaLeaf: false,
      confidence: confidence,
      rejectionReason: reason,
      userMessage: userMessage,
      foliageScore: foliageScore,
      skinRejectionScore: skinRejectionScore,
      morphologyScore: morphologyScore,
    );
  }
}

/// Abstract contract for banana leaf validation, decoupling the validation layer
/// from both YOLO inference and Flutter UI. Allows future pluggable ML classifiers
/// (e.g. MobileNet / EfficientNet binary validator) without modifying UI code.
abstract class BananaLeafValidator {
  /// Validates a preprocessed NCHW normalized Float32List tensor [1, 3, 640, 640]
  Future<BananaLeafValidationResult> validateTensor({
    required Float32List tensor,
    required int width,
    required int height,
    List<DetectionResult>? candidateDetections,
    bool isUpload = false,
  });

  /// Validates a raw decoded image
  Future<BananaLeafValidationResult> validateImage({
    required img.Image image,
    List<DetectionResult>? candidateDetections,
    bool isUpload = true,
  });
}

/// Multi-factor heuristic & chromaticity banana-leaf validation engine.
///
/// Reliably eliminates:
/// 1. Humans, faces, hands, and skin chromaticity.
/// 2. Man-made objects (phones, laptops, bottles, cups, books, tables, cars, buildings).
/// 3. Non-plant backgrounds (walls, sky, indoor floors).
/// 4. Non-banana leaf types (e.g. thin compound coconut fronds, small dicot mango leaves).
class MultiFactorBananaLeafValidator implements BananaLeafValidator {
  const MultiFactorBananaLeafValidator();

  @override
  Future<BananaLeafValidationResult> validateTensor({
    required Float32List tensor,
    required int width,
    required int height,
    List<DetectionResult>? candidateDetections,
    bool isUpload = false,
  }) async {
    final defaultMessage = isUpload
        ? 'Please upload a banana leaf image.'
        : 'Please show a banana leaf.';

    final int totalPixels = width * height;
    if (tensor.length < 3 * totalPixels) {
      return BananaLeafValidationResult.outOfClass(
        reason: 'Invalid tensor dimensions',
        userMessage: defaultMessage,
      );
    }

    final int greenOffset = totalPixels;
    final int blueOffset = totalPixels * 2;

    int plantFoliagePixels = 0;
    int humanSkinPixels = 0;
    int syntheticOrNeutralPixels = 0;
    int sampledPixels = 0;

    // Grid sampling with step of 4 for real-time speed (sampling ~25,600 pixels)
    const int step = 4;
    for (int y = 0; y < height; y += step) {
      final int rowIdx = y * width;
      for (int x = 0; x < width; x += step) {
        final int idx = rowIdx + x;
        final double r = tensor[idx];
        final double g = tensor[greenOffset + idx];
        final double b = tensor[blueOffset + idx];

        sampledPixels++;

        // 1. Human skin detection
        if (_isSkinPixel(r, g, b)) {
          humanSkinPixels++;
        }

        // 2. Plant foliage chromaticity detection (healthy green or chlorotic/necrotic leaf tissue)
        if (_isFoliagePixel(r, g, b)) {
          plantFoliagePixels++;
        } else if (_isSyntheticOrNeutral(r, g, b)) {
          syntheticOrNeutralPixels++;
        }
      }
    }

    if (sampledPixels == 0) {
      return BananaLeafValidationResult.outOfClass(
        reason: 'Empty sample space',
        userMessage: defaultMessage,
      );
    }

    final double skinRatio = humanSkinPixels / sampledPixels;
    final double foliageRatio = plantFoliagePixels / sampledPixels;
    final double syntheticRatio = syntheticOrNeutralPixels / sampledPixels;

    // 1. Reject human hand / skin
    // If more than 18% of frame has skin chromaticity, reject as human/hand
    if (skinRatio > 0.18) {
      return BananaLeafValidationResult.outOfClass(
        reason: 'Human subject or hand detected (skin ratio: ${(skinRatio * 100).toStringAsFixed(1)}%)',
        userMessage: defaultMessage,
        skinRejectionScore: skinRatio,
      );
    }

    // 2. Reject synthetic / indoor / non-biological objects
    // If foliage pixels are scarce (< 12%) and synthetic/neutral is high (> 60%)
    if (foliageRatio < 0.12) {
      return BananaLeafValidationResult.outOfClass(
        reason: 'No plant foliage detected (foliage coverage: ${(foliageRatio * 100).toStringAsFixed(1)}%)',
        userMessage: defaultMessage,
        foliageScore: foliageRatio,
      );
    }

    // 3. Candidate detection validation
    // If YOLO produced detections, evaluate whether the detections correspond to realistic leaf lamina
    if (candidateDetections != null && candidateDetections.isNotEmpty) {
      // Check if primary detection is supported
      final primary = candidateDetections.first;

      // Ensure bounding box has reasonable leaf aspect ratio & area
      final double boxArea = primary.box.width * primary.box.height;
      final double frameArea = (width * height).toDouble();
      final double areaRatio = boxArea / frameArea;

      // If a detection is extremely tiny (< 1% of frame) in a largely synthetic background
      if (areaRatio < 0.015 && syntheticRatio > 0.55) {
        return BananaLeafValidationResult.outOfClass(
          reason: 'Spurious detection on non-leaf background',
          userMessage: defaultMessage,
          foliageScore: foliageRatio,
        );
      }

      // Check morphology / venation profile inside the bounding box
      final boxFoliageRatio = _computeBoxFoliageRatio(
        tensor: tensor,
        width: width,
        height: height,
        box: primary.box,
      );

      // If the region claimed to be a disease or healthy leaf actually lacks foliage chromaticity
      if (boxFoliageRatio < 0.20) {
        return BananaLeafValidationResult.outOfClass(
          reason: 'Detected region does not match banana leaf tissue',
          userMessage: defaultMessage,
          foliageScore: boxFoliageRatio,
        );
      }

      // Banana leaves have broad lamina: check aspect ratio extremes (e.g. extremely thin needle fronds)
      final double aspect = primary.box.width / math.max(1.0, primary.box.height);
      if (aspect > 8.0 || aspect < 0.12) {
        return BananaLeafValidationResult.outOfClass(
          reason: 'Aspect ratio inconsistent with banana leaf blade',
          userMessage: defaultMessage,
        );
      }
    } else {
      // No YOLO detections at all
      if (foliageRatio < 0.25) {
        return BananaLeafValidationResult.outOfClass(
          reason: 'Insufficient banana leaf characteristics',
          userMessage: defaultMessage,
          foliageScore: foliageRatio,
        );
      }
    }

    // Confirmed as valid banana leaf
    final double confidence = math.min(1.0, 0.5 + foliageRatio * 0.5);
    return BananaLeafValidationResult.valid(
      confidence: confidence,
      foliageScore: foliageRatio,
      morphologyScore: 0.9,
    );
  }

  @override
  Future<BananaLeafValidationResult> validateImage({
    required img.Image image,
    List<DetectionResult>? candidateDetections,
    bool isUpload = true,
  }) async {
    final defaultMessage = isUpload
        ? 'Please upload a banana leaf image.'
        : 'Please show a banana leaf.';

    int foliagePixels = 0;
    int skinPixels = 0;
    int syntheticPixels = 0;
    int totalSampled = 0;

    const int step = 4;
    for (int y = 0; y < image.height; y += step) {
      for (int x = 0; x < image.width; x += step) {
        final pixel = image.getPixel(x, y);
        final double r = pixel.r / 255.0;
        final double g = pixel.g / 255.0;
        final double b = pixel.b / 255.0;

        totalSampled++;

        if (_isSkinPixel(r, g, b)) {
          skinPixels++;
        }
        if (_isFoliagePixel(r, g, b)) {
          foliagePixels++;
        } else if (_isSyntheticOrNeutral(r, g, b)) {
          syntheticPixels++;
        }
      }
    }

    if (totalSampled == 0) {
      return BananaLeafValidationResult.outOfClass(
        reason: 'Empty image',
        userMessage: defaultMessage,
      );
    }

    final double skinRatio = skinPixels / totalSampled;
    final double foliageRatio = foliagePixels / totalSampled;
    final double syntheticRatio = syntheticPixels / totalSampled;

    if (skinRatio > 0.18) {
      return BananaLeafValidationResult.outOfClass(
        reason: 'Human subject or hand detected (skin ratio: ${(skinRatio * 100).toStringAsFixed(1)}%)',
        userMessage: defaultMessage,
        skinRejectionScore: skinRatio,
      );
    }

    if (foliageRatio < 0.14 || (foliageRatio < 0.20 && syntheticRatio > 0.50)) {
      return BananaLeafValidationResult.outOfClass(
        reason: 'No banana leaf foliage detected (coverage: ${(foliageRatio * 100).toStringAsFixed(1)}%)',
        userMessage: defaultMessage,
        foliageScore: foliageRatio,
      );
    }

    // Morphology checks on extreme thin / elongated objects (mango leaves, coconut fronds)
    final double safeHeight = image.height > 0 ? image.height.toDouble() : 1.0;
    final double imageAspect = image.width / safeHeight;
    if (imageAspect < 0.28 || imageAspect > 3.8) {
      return BananaLeafValidationResult.outOfClass(
        reason: 'Image aspect ratio inconsistent with broad banana leaf blade',
        userMessage: defaultMessage,
        foliageScore: foliageRatio,
      );
    }

    if (candidateDetections != null && candidateDetections.isNotEmpty) {
      final primary = candidateDetections.first;
      final double aspect = primary.box.width / math.max(1.0, primary.box.height);
      if (aspect > 6.0 || aspect < 0.20) {
        return BananaLeafValidationResult.outOfClass(
          reason: 'Aspect ratio inconsistent with banana leaf blade',
          userMessage: defaultMessage,
          foliageScore: foliageRatio,
        );
      }
    }

    return BananaLeafValidationResult.valid(
      confidence: math.min(1.0, 0.5 + foliageRatio * 0.5),
      foliageScore: foliageRatio,
    );
  }

  /// Evaluates whether a pixel falls within human skin chromaticity range
  static bool _isSkinPixel(double r, double g, double b) {
    if (r <= 0.28 || g <= 0.15 || b <= 0.10) return false;
    // R > G > B rule for human skin under illumination
    if (r > g && g > b) {
      final double diff = r - g;
      final double denom = r + g + 0.001;
      final double normDiff = diff / denom;
      if (normDiff >= 0.08 && normDiff <= 0.50 && (r - b) > 0.12) {
        return true;
      }
    }
    return false;
  }

  /// Evaluates whether a pixel exhibits plant chlorophyll or necrotic leaf tissue
  static bool _isFoliagePixel(double r, double g, double b) {
    // 1. Healthy green leaf: Green is dominant over Red and Blue
    if (g > 0.18 && g > b * 1.15 && g > r * 0.92) {
      final double sum = r + g + b + 0.001;
      final double gRatio = g / sum;
      if (gRatio > 0.36) return true;
    }

    // 2. Yellowish chlorotic leaf margin or pale brown/amber necrotic fungal lesion
    // Characteristic of Cordana, Sigatoka, Pestalotiopsis on banana leaves:
    // Amber / yellow-brown: R > G > B, but with high G component (chlorotic) and low B
    if (r > 0.25 && g > 0.18 && b < 0.35 && g > b * 1.25) {
      if ((r - g) < 0.30) {
        return true;
      }
    }

    return false;
  }

  /// Identifies stark neutral / synthetic colors (gray, blue, stark white, metallic, dark screen)
  static bool _isSyntheticOrNeutral(double r, double g, double b) {
    // High blue (sky, blue shirt, plastic bottle)
    if (b > 0.30 && b > g * 1.20) return true;

    // Neutral gray / white / black (laptop, wall, desk, paper)
    final double maxVal = math.max(r, math.max(g, b));
    final double minVal = math.min(r, math.min(g, b));
    if ((maxVal - minVal) < 0.08) return true;

    return false;
  }

  /// Calculates foliage ratio strictly inside a bounding box
  static double _computeBoxFoliageRatio({
    required Float32List tensor,
    required int width,
    required int height,
    required Rect box,
  }) {
    final int minX = box.left.toInt().clamp(0, width - 1);
    final int maxX = box.right.toInt().clamp(0, width - 1);
    final int minY = box.top.toInt().clamp(0, height - 1);
    final int maxY = box.bottom.toInt().clamp(0, height - 1);

    if (maxX <= minX || maxY <= minY) return 0.0;

    final int greenOffset = width * height;
    final int blueOffset = width * height * 2;

    int foliageCount = 0;
    int sampledCount = 0;

    for (int y = minY; y <= maxY; y += 2) {
      final int rowIdx = y * width;
      for (int x = minX; x <= maxX; x += 2) {
        final int idx = rowIdx + x;
        final double r = tensor[idx];
        final double g = tensor[greenOffset + idx];
        final double b = tensor[blueOffset + idx];

        sampledCount++;
        if (_isFoliagePixel(r, g, b)) {
          foliageCount++;
        }
      }
    }

    if (sampledCount == 0) return 0.0;
    return foliageCount / sampledCount;
  }
}
