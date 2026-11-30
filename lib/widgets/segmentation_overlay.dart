import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/disease_group.dart';
import '../models/segmentation_result.dart';
import '../utils/coordinate_utils.dart';
import '../utils/label_layout_manager.dart';

/// Overlay widget rendering BOTH YOLO26x disease segmentation masks, bounding boxes,
/// and compact R1/R2/R3 labels directly aligned over the camera preview or uploaded image.
///
/// Healthy foliage and out-of-class states suppress all masks, boxes, and labels.
class SegmentationOverlay extends StatefulWidget {
  final List<SegmentationResult> results;
  final List<DiseaseGroup>? diseaseGroups;
  final LetterboxInfo? letterbox;
  final Size sourceSize;
  final BoxFit fit;
  final bool isOutOfClass;
  final bool isHealthy;

  const SegmentationOverlay({
    super.key,
    required this.results,
    this.diseaseGroups,
    required this.letterbox,
    required this.sourceSize,
    this.fit = BoxFit.cover,
    this.isOutOfClass = false,
    this.isHealthy = false,
  });

  @override
  State<SegmentationOverlay> createState() => _SegmentationOverlayState();
}

class _SegmentationOverlayState extends State<SegmentationOverlay> {
  final LabelLayoutManager _layoutManager = LabelLayoutManager();

  @override
  Widget build(BuildContext context) {
    // Suppress masks, boxes, and R labels if out of class, healthy, empty results, or missing letterbox
    if (widget.results.isEmpty ||
        widget.letterbox == null ||
        widget.isOutOfClass ||
        widget.isHealthy ||
        widget.results.every((r) => r.isHealthy)) {
      return const SizedBox.expand();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenSize = Size(constraints.maxWidth, constraints.maxHeight);
        return CustomPaint(
          size: screenSize,
          painter: SegmentationPainter(
            results: widget.results,
            diseaseGroups: widget.diseaseGroups,
            letterbox: widget.letterbox!,
            sourceSize: widget.sourceSize,
            screenSize: screenSize,
            fit: widget.fit,
            layoutManager: _layoutManager,
          ),
        );
      },
    );
  }
}

class SegmentationPainter extends CustomPainter {
  final List<SegmentationResult> results;
  final List<DiseaseGroup>? diseaseGroups;
  final LetterboxInfo letterbox;
  final Size sourceSize;
  final Size screenSize;
  final BoxFit fit;
  final LabelLayoutManager layoutManager;

  SegmentationPainter({
    required this.results,
    this.diseaseGroups,
    required this.letterbox,
    required this.sourceSize,
    required this.screenSize,
    required this.layoutManager,
    this.fit = BoxFit.cover,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Resolve discrete disease regions with assigned R numbers (R1, R2, ...)
    final List<DetectionRegion> regions;
    if (diseaseGroups != null && diseaseGroups!.isNotEmpty) {
      regions = diseaseGroups!.expand((g) => g.regions).toList();
    } else {
      final groups = DiseaseGroup.fromDetections(results);
      regions = groups.expand((g) => g.regions).toList();
    }

    // If no disease regions exist (e.g. only healthy or empty), do not render
    if (regions.isEmpty) return;

    // 2. Calculate linear transformation constants based on BoxFit
    final double screenScaleX = screenSize.width / sourceSize.width;
    final double screenScaleY = screenSize.height / sourceSize.height;
    final double screenScale = (fit == BoxFit.contain)
        ? math.min(screenScaleX, screenScaleY)
        : math.max(screenScaleX, screenScaleY);

    final double screenOffsetX = (screenSize.width - sourceSize.width * screenScale) / 2.0;
    final double screenOffsetY = (screenSize.height - sourceSize.height * screenScale) / 2.0;

    final double factorX = (4.0 * screenScale) / letterbox.scale;
    final double factorY = (4.0 * screenScale) / letterbox.scale;
    final double baseOffsetX = screenOffsetX - (letterbox.padX * screenScale) / letterbox.scale;
    final double baseOffsetY = screenOffsetY - (letterbox.padY * screenScale) / letterbox.scale;

    // Determine actual displayed image boundaries
    final Rect imageBounds = (fit == BoxFit.contain)
        ? Rect.fromLTWH(
            screenOffsetX,
            screenOffsetY,
            sourceSize.width * screenScale,
            sourceSize.height * screenScale,
          )
        : Rect.fromLTWH(0, 0, screenSize.width, screenSize.height);

    final List<Rect> screenBoxes = [];

    // Pass 1: Render Segmentation Masks
    for (final region in regions) {
      final Color classColor = region.color;

      // Render Segmentation Mask using merged horizontal spans preserving actual polygon shape
      final Path maskPath = Path();
      final maskBytes = region.maskBytes;
      final int maskW = region.maskWidth;
      final int maskH = region.maskHeight;

      for (int py = 0; py < maskH; py++) {
        int spanStart = -1;
        final int rowOffset = py * maskW;

        for (int px = 0; px < maskW; px++) {
          final bool inMask = maskBytes[rowOffset + px] > 0;

          if (inMask && spanStart == -1) {
            spanStart = px;
          } else if (!inMask && spanStart != -1) {
            final double left = spanStart * factorX + baseOffsetX;
            final double top = py * factorY + baseOffsetY;
            final double width = (px - spanStart) * factorX;
            final double height = factorY;

            maskPath.addRect(Rect.fromLTWH(left, top, width, height));
            spanStart = -1;
          }
        }

        if (spanStart != -1) {
          final double left = spanStart * factorX + baseOffsetX;
          final double top = py * factorY + baseOffsetY;
          final double width = (maskW - spanStart) * factorX;
          final double height = factorY;

          maskPath.addRect(Rect.fromLTWH(left, top, width, height));
        }
      }

      // Fill disease mask directly with semi-transparent accent color
      final Paint maskPaint = Paint()
        ..color = classColor.withAlpha(115) // ~45% semi-transparent overlay
        ..style = PaintingStyle.fill;
      canvas.drawPath(maskPath, maskPaint);

      // Convert model box to screen coordinates using the exact same coordinate transformation
      final Rect screenBox = CoordinateUtils.modelToScreenRect(
        modelRect: region.box,
        letterbox: letterbox,
        sourceSize: sourceSize,
        screenSize: screenSize,
        fit: fit,
      );
      screenBoxes.add(screenBox);
    }

    // Pass 2: Render Bounding Boxes around each detected disease region
    for (int i = 0; i < regions.length; i++) {
      final region = regions[i];
      final screenBox = screenBoxes[i];
      final Color classColor = region.color;

      final RRect rrect = RRect.fromRectAndRadius(
        screenBox,
        const Radius.circular(6.0),
      );

      // Subtle dark backing outline for crisp contrast against any leaf background
      final Paint shadowPaint = Paint()
        ..color = Colors.black.withAlpha(95)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8;
      canvas.drawRRect(rrect, shadowPaint);

      // Primary crisp bounding box outline in matching disease color
      final Paint boxPaint = Paint()
        ..color = classColor.withAlpha(235)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;
      canvas.drawRRect(rrect, boxPaint);
    }

    // Pass 3: Calculate Intelligent, Collision-Free R1/R2/R3 Label Placements
    final List<PlacedLabel> placedLabels = layoutManager.computeLayout(
      results: regions.map((r) => r.segmentation).toList(),
      screenBoxes: screenBoxes,
      imageBounds: imageBounds,
      screenSize: screenSize,
      regionLabels: regions.map((r) => r.label).toList(),
    );

    // Pass 4: Render Leader / Connector Lines (if label was displaced to avoid overlap)
    for (final placed in placedLabels) {
      if (placed.needsConnector && placed.connectorStart != null && placed.connectorEnd != null) {
        final Color lineColor = placed.result.color.withAlpha(220);

        final Paint linePaint = Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;

        canvas.drawLine(placed.connectorStart!, placed.connectorEnd!, linePaint);

        // Subtle anchor dot on the region perimeter
        final Paint dotPaint = Paint()
          ..color = placed.result.color
          ..style = PaintingStyle.fill;

        canvas.drawCircle(placed.connectorEnd!, 2.5, dotPaint);
      }
    }

    // Pass 5: Render Professional Compact R-Labels (e.g. R1, R2, R3)
    for (final placed in placedLabels) {
      final Color classColor = placed.result.color;

      final RRect bgRRect = RRect.fromRectAndRadius(
        placed.labelRect,
        const Radius.circular(5.0),
      );

      // High-contrast background fill matching the disease color
      final Paint bgPaint = Paint()..color = classColor.withAlpha(240);
      canvas.drawRRect(bgRRect, bgPaint);

      // Subtle contrast border
      final Paint borderPaint = Paint()
        ..color = Colors.black.withAlpha(120)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8;
      canvas.drawRRect(bgRRect, borderPaint);

      // Paint compact label text (R1, R2, ...)
      placed.textPainter.paint(canvas, placed.textOffset);
    }
  }

  @override
  bool shouldRepaint(covariant SegmentationPainter oldDelegate) {
    return oldDelegate.results != results ||
        oldDelegate.diseaseGroups != diseaseGroups ||
        oldDelegate.letterbox != letterbox ||
        oldDelegate.screenSize != screenSize;
  }
}
