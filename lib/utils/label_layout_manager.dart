import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/segmentation_result.dart';

/// Represents a successfully positioned, non-overlapping label with optional leader line
class PlacedLabel {
  /// The underlying segmentation/detection result
  final SegmentationResult result;

  /// Bounding box on the screen
  final Rect screenBox;

  /// Rendered background rectangle of the label (in screen coordinates)
  final Rect labelRect;

  /// Text painter used to draw the label
  final TextPainter textPainter;

  /// Inner padding for the label background
  final EdgeInsets padding;

  /// Display text of the label, e.g. "R1", "R2", or "Healthy"
  final String labelText;

  /// Whether a connector leader line should be rendered
  final bool needsConnector;

  /// Point on the label edge where connector line starts
  final Offset? connectorStart;

  /// Point on the bounding box edge where connector line ends
  final Offset? connectorEnd;

  const PlacedLabel({
    required this.result,
    required this.screenBox,
    required this.labelRect,
    required this.textPainter,
    required this.padding,
    required this.labelText,
    this.needsConnector = false,
    this.connectorStart,
    this.connectorEnd,
  });

  Offset get textOffset => Offset(
        labelRect.left + padding.left,
        labelRect.top + padding.top,
      );
}

/// Anchor position candidates relative to a bounding box
enum LabelAnchorSlot {
  topCenter,
  topLeft,
  topRight,
  bottomCenter,
  bottomLeft,
  bottomRight,
  leftMiddle,
  rightMiddle,
  insideTopCenter,
  insideTopLeft,
  insideBottomCenter,
}

/// Manages intelligent, collision-free positioning of detection labels.
class LabelLayoutManager {
  // Cache for temporal stability in live camera mode: classId -> last chosen relative offset
  final Map<int, Offset> _temporalPositionCache = {};

  static const TextStyle labelTextStyle = TextStyle(
    color: Colors.white,
    fontSize: 11.5,
    fontWeight: FontWeight.bold,
    letterSpacing: 0.2,
  );

  static const EdgeInsets labelPadding = EdgeInsets.symmetric(
    horizontal: 6.0,
    vertical: 3.0,
  );

  static const double interLabelGap = 3.0;
  static const double boxMargin = 4.0;
  static const double connectorDistanceThreshold = 10.0;

  /// Computes a collision-free list of [PlacedLabel] for given detections.
  /// If [regionLabels] is provided (e.g. ['R1', 'R2', ...]), uses those explicit labels.
  List<PlacedLabel> computeLayout({
    required List<SegmentationResult> results,
    required List<Rect> screenBoxes,
    required Rect imageBounds,
    required Size screenSize,
    List<String>? regionLabels,
  }) {
    if (results.isEmpty || screenBoxes.isEmpty) return [];

    final int count = math.min(results.length, screenBoxes.length);

    // 1. Package detection items with index for deterministic sorting
    final List<_DetectionItem> items = [];
    for (int i = 0; i < count; i++) {
      final res = results[i];
      final box = screenBoxes[i];

      String labelText;
      if (regionLabels != null && i < regionLabels.length) {
        labelText = regionLabels[i];
      } else if (res.isHealthy) {
        labelText = 'Healthy ${(res.confidence * 100).toStringAsFixed(1)}%';
      } else {
        labelText = 'R${i + 1}';
      }

      final textPainter = TextPainter(
        text: TextSpan(text: labelText, style: labelTextStyle),
        textDirection: TextDirection.ltr,
      )..layout();

      final double width = textPainter.width + labelPadding.horizontal;
      final double height = textPainter.height + labelPadding.vertical;

      items.add(_DetectionItem(
        originalIndex: i,
        result: res,
        screenBox: box,
        textPainter: textPainter,
        labelSize: Size(width, height),
        labelText: labelText,
      ));
    }

    // 2. Sort by confidence descending (tie-break on box top, then box left)
    items.sort((a, b) {
      final int comp = b.result.confidence.compareTo(a.result.confidence);
      if (comp != 0) return comp;
      final int topComp = a.screenBox.top.compareTo(b.screenBox.top);
      if (topComp != 0) return topComp;
      return a.screenBox.left.compareTo(b.screenBox.left);
    });

    // 3. Sequentially place labels avoiding collision
    final List<PlacedLabel> placed = [];
    final List<Rect> occupiedRects = [];

    // Keep labels strictly inside imageBounds (with 2px boundary padding)
    final Rect boundary = Rect.fromLTRB(
      imageBounds.left + 2.0,
      imageBounds.top + 2.0,
      imageBounds.right - 2.0,
      imageBounds.bottom - 2.0,
    );

    for (final item in items) {
      final Rect bestRect = _findBestPosition(
        item: item,
        boundary: boundary,
        occupiedRects: occupiedRects,
      );

      occupiedRects.add(bestRect);

      // Determine connector line
      final connectorInfo = _calculateConnector(bestRect, item.screenBox);

      placed.add(PlacedLabel(
        result: item.result,
        screenBox: item.screenBox,
        labelRect: bestRect,
        textPainter: item.textPainter,
        padding: labelPadding,
        labelText: item.labelText,
        needsConnector: connectorInfo.needsConnector,
        connectorStart: connectorInfo.start,
        connectorEnd: connectorInfo.end,
      ));

      // Update temporal stability cache
      _temporalPositionCache[item.result.classId] = Offset(
        bestRect.center.dx - item.screenBox.center.dx,
        bestRect.center.dy - item.screenBox.center.dy,
      );
    }

    return placed;
  }

  /// Finds the optimal non-overlapping position for a label around its box
  Rect _findBestPosition({
    required _DetectionItem item,
    required Rect boundary,
    required List<Rect> occupiedRects,
  }) {
    final Rect box = item.screenBox;
    final Size size = item.labelSize;
    final double w = size.width;
    final double h = size.height;

    // Temporal stability check: if we previously had a valid relative offset for this class,
    // test if that offset is still collision-free and inside boundary.
    final Offset? cachedOffset = _temporalPositionCache[item.result.classId];
    if (cachedOffset != null) {
      final double candLeft = (box.center.dx + cachedOffset.dx - w / 2).clamp(
        boundary.left,
        math.max(boundary.left, boundary.right - w),
      );
      final double candTop = (box.center.dy + cachedOffset.dy - h / 2).clamp(
        boundary.top,
        math.max(boundary.top, boundary.bottom - h),
      );
      final Rect candRect = Rect.fromLTWH(candLeft, candTop, w, h);
      if (!_collides(candRect, occupiedRects) && _isInside(candRect, boundary)) {
        return candRect;
      }
    }

    // Tier 1: Candidate anchor slots in preferred priority order
    final List<Rect> candidates = _generateAnchorCandidates(box, w, h, boundary);

    for (final cand in candidates) {
      if (!_collides(cand, occupiedRects) && _isInside(cand, boundary)) {
        return cand;
      }
    }

    // Tier 2: Layered vertical / horizontal offsets (pushing outward above, below, left, right)
    for (int layer = 1; layer <= 8; layer++) {
      final double vOffset = layer * (h + interLabelGap + 2.0);
      final double hOffset = layer * (w * 0.45);

      final List<Rect> layerCandidates = [
        // Stacked above
        Rect.fromLTWH(box.left + (box.width - w) / 2, box.top - h - boxMargin - vOffset, w, h),
        // Stacked below
        Rect.fromLTWH(box.left + (box.width - w) / 2, box.bottom + boxMargin + vOffset, w, h),
        // Displaced to the right
        Rect.fromLTWH(box.right + boxMargin + hOffset, box.top + (box.height - h) / 2, w, h),
        // Displaced to the left
        Rect.fromLTWH(box.left - w - boxMargin - hOffset, box.top + (box.height - h) / 2, w, h),
        // Top-right stepped
        Rect.fromLTWH(box.right + boxMargin + hOffset, box.top - vOffset, w, h),
        // Top-left stepped
        Rect.fromLTWH(box.left - w - boxMargin - hOffset, box.top - vOffset, w, h),
        // Bottom-right stepped
        Rect.fromLTWH(box.right + boxMargin + hOffset, box.bottom - h + vOffset, w, h),
        // Bottom-left stepped
        Rect.fromLTWH(box.left - w - boxMargin - hOffset, box.bottom - h + vOffset, w, h),
      ];

      for (final rawCand in layerCandidates) {
        // Clamp candidate so it doesn't escape boundary
        final double clampedX = rawCand.left.clamp(
          boundary.left,
          math.max(boundary.left, boundary.right - w),
        );
        final double clampedY = rawCand.top.clamp(
          boundary.top,
          math.max(boundary.top, boundary.bottom - h),
        );
        final Rect cand = Rect.fromLTWH(clampedX, clampedY, w, h);

        if (!_collides(cand, occupiedRects) && _isInside(cand, boundary)) {
          return cand;
        }
      }
    }

    // Tier 3: Spiral / Grid scan around bounding box center if heavily clustered
    const double step = 8.0;
    for (double r = h; r <= math.max(boundary.width, boundary.height); r += step) {
      for (double angle = 0; angle < 2 * math.pi; angle += math.pi / 6) {
        final double cx = box.center.dx + r * math.cos(angle);
        final double cy = box.center.dy + r * math.sin(angle);
        final double left = (cx - w / 2).clamp(
          boundary.left,
          math.max(boundary.left, boundary.right - w),
        );
        final double top = (cy - h / 2).clamp(
          boundary.top,
          math.max(boundary.top, boundary.bottom - h),
        );
        final Rect cand = Rect.fromLTWH(left, top, w, h);

        if (!_collides(cand, occupiedRects) && _isInside(cand, boundary)) {
          return cand;
        }
      }
    }

    // Tier 4: Fallback (minimize overlap with occupied rects and distance to box)
    return _findMinimalOverlapPosition(box, w, h, boundary, occupiedRects);
  }

  /// Generates the standard priority candidate slots around the box
  List<Rect> _generateAnchorCandidates(Rect box, double w, double h, Rect boundary) {
    final List<Rect> raw = [
      // 1. Top-Left (Preferred default: top-left of bounding box)
      Rect.fromLTWH(box.left, box.top - h - boxMargin, w, h),
      // 2. Top-Center (Top edge)
      Rect.fromLTWH(box.left + (box.width - w) / 2, box.top - h - boxMargin, w, h),
      // 3. Top-Right
      Rect.fromLTWH(box.right - w, box.top - h - boxMargin, w, h),
      // 4. Bottom-Center (Second preferred)
      Rect.fromLTWH(box.left + (box.width - w) / 2, box.bottom + boxMargin, w, h),
      // 5. Bottom-Left
      Rect.fromLTWH(box.left, box.bottom + boxMargin, w, h),
      // 6. Bottom-Right
      Rect.fromLTWH(box.right - w, box.bottom + boxMargin, w, h),
      // 7. Right-Middle
      Rect.fromLTWH(box.right + boxMargin, box.top + (box.height - h) / 2, w, h),
      // 8. Left-Middle
      Rect.fromLTWH(box.left - w - boxMargin, box.top + (box.height - h) / 2, w, h),
      // 9. Inside Top-Left (for edge or large boxes)
      Rect.fromLTWH(box.left + boxMargin, box.top + boxMargin, w, h),
      // 10. Inside Top-Center
      Rect.fromLTWH(box.left + (box.width - w) / 2, box.top + boxMargin, w, h),
      // 11. Inside Bottom-Center
      Rect.fromLTWH(box.left + (box.width - w) / 2, box.bottom - h - boxMargin, w, h),
    ];

    // Clamp candidate horizontal/vertical so they stay inside boundary
    final List<Rect> candidates = [];
    for (final r in raw) {
      final double clampedX = r.left.clamp(
        boundary.left,
        math.max(boundary.left, boundary.right - w),
      );
      final double clampedY = r.top.clamp(
        boundary.top,
        math.max(boundary.top, boundary.bottom - h),
      );
      candidates.add(Rect.fromLTWH(clampedX, clampedY, w, h));
    }
    return candidates;
  }

  /// Checks if a candidate rectangle overlaps any already occupied label rectangles
  bool _collides(Rect candidate, List<Rect> occupied) {
    for (final occ in occupied) {
      // Inflate by interLabelGap to keep labels from touching
      final Rect inflated = occ.inflate(interLabelGap);
      if (candidate.overlaps(inflated)) {
        return true;
      }
    }
    return false;
  }

  /// Checks if candidate is within boundary
  bool _isInside(Rect candidate, Rect boundary) {
    return candidate.left >= boundary.left - 0.5 &&
        candidate.top >= boundary.top - 0.5 &&
        candidate.right <= boundary.right + 0.5 &&
        candidate.bottom <= boundary.bottom + 0.5;
  }

  /// Fallback position search that minimizes overlap area
  Rect _findMinimalOverlapPosition(
    Rect box,
    double w,
    double h,
    Rect boundary,
    List<Rect> occupied,
  ) {
    if (occupied.isEmpty) {
      return Rect.fromLTWH(
        box.left.clamp(boundary.left, boundary.right - w),
        (box.top - h - boxMargin).clamp(boundary.top, boundary.bottom - h),
        w,
        h,
      );
    }

    Rect bestRect = Rect.fromLTWH(
      box.left.clamp(boundary.left, boundary.right - w),
      (box.top - h - boxMargin).clamp(boundary.top, boundary.bottom - h),
      w,
      h,
    );
    double minPenalty = double.infinity;

    // Test a sample grid across the boundary
    for (double y = boundary.top; y <= boundary.bottom - h; y += h / 2) {
      for (double x = boundary.left; x <= boundary.right - w; x += w / 2) {
        final Rect testRect = Rect.fromLTWH(x, y, w, h);
        double overlapArea = 0.0;
        for (final occ in occupied) {
          final Rect intersection = testRect.intersect(occ);
          if (intersection.width > 0 && intersection.height > 0) {
            overlapArea += intersection.width * intersection.height;
          }
        }

        final double distToBox = (testRect.center - box.center).distance;
        final double penalty = overlapArea * 10.0 + distToBox;

        if (penalty < minPenalty) {
          minPenalty = penalty;
          bestRect = testRect;
        }
      }
    }

    return bestRect;
  }

  /// Computes connector line start (on label) and end (on box)
  _ConnectorInfo _calculateConnector(Rect labelRect, Rect boxRect) {
    // If the label is inside the box, no connector line is needed
    if (boxRect.contains(labelRect.center)) {
      return const _ConnectorInfo(needsConnector: false);
    }

    // Connect from closest point on label boundary to closest point on box boundary
    final Offset labelPoint = _closestPointOnRect(boxRect.center, labelRect);
    final Offset boxPoint = _closestPointOnRect(labelRect.center, boxRect);
    final double edgeDistance = (labelPoint - boxPoint).distance;

    // Normal immediately adjacent slots have edgeDistance around 4px (boxMargin).
    // When collision avoidance displaces the label further away (> 7px), draw connector.
    if (edgeDistance <= 7.0) {
      return const _ConnectorInfo(needsConnector: false);
    }

    return _ConnectorInfo(
      needsConnector: true,
      start: labelPoint,
      end: boxPoint,
    );
  }

  /// Returns the point on the perimeter of [rect] closest to [target]
  Offset _closestPointOnRect(Offset target, Rect rect) {
    final double cx = target.dx.clamp(rect.left, rect.right);
    final double cy = target.dy.clamp(rect.top, rect.bottom);

    // If target is inside the rect, push to nearest edge
    if (cx > rect.left && cx < rect.right && cy > rect.top && cy < rect.bottom) {
      final double dl = (cx - rect.left).abs();
      final double dr = (rect.right - cx).abs();
      final double dt = (cy - rect.top).abs();
      final double db = (rect.bottom - cy).abs();
      final double minD = math.min(math.min(dl, dr), math.min(dt, db));

      if (minD == dt) return Offset(cx, rect.top);
      if (minD == db) return Offset(cx, rect.bottom);
      if (minD == dl) return Offset(rect.left, cy);
      return Offset(rect.right, cy);
    }

    return Offset(cx, cy);
  }

  /// Clears temporal cache (e.g. when switching images or modes)
  void clearTemporalCache() {
    _temporalPositionCache.clear();
  }
}

class _DetectionItem {
  final int originalIndex;
  final SegmentationResult result;
  final Rect screenBox;
  final TextPainter textPainter;
  final Size labelSize;
  final String labelText;

  _DetectionItem({
    required this.originalIndex,
    required this.result,
    required this.screenBox,
    required this.textPainter,
    required this.labelSize,
    required this.labelText,
  });
}

class _ConnectorInfo {
  final bool needsConnector;
  final Offset? start;
  final Offset? end;

  const _ConnectorInfo({
    required this.needsConnector,
    this.start,
    this.end,
  });
}
