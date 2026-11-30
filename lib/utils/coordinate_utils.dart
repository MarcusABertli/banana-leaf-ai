import 'package:flutter/material.dart';

/// Information regarding letterboxing transformation applied during preprocessing
class LetterboxInfo {
  final double scale;
  final double padX;
  final double padY;
  final int sourceWidth;
  final int sourceHeight;
  final int targetWidth;
  final int targetHeight;

  const LetterboxInfo({
    required this.scale,
    required this.padX,
    required this.padY,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.targetWidth,
    required this.targetHeight,
  });

  /// Computes letterboxing parameters for scaling (srcWidth, srcHeight) into (targetWidth, targetHeight)
  factory LetterboxInfo.compute({
    required int sourceWidth,
    required int sourceHeight,
    required int targetWidth,
    required int targetHeight,
  }) {
    final double scale = (targetWidth / sourceWidth < targetHeight / sourceHeight)
        ? targetWidth / sourceWidth
        : targetHeight / sourceHeight;

    final double scaledW = sourceWidth * scale;
    final double scaledH = sourceHeight * scale;

    final double padX = (targetWidth - scaledW) / 2.0;
    final double padY = (targetHeight - scaledH) / 2.0;

    return LetterboxInfo(
      scale: scale,
      padX: padX,
      padY: padY,
      sourceWidth: sourceWidth,
      sourceHeight: sourceHeight,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
  }
}

/// Testable mathematical coordinate conversion utilities
class CoordinateUtils {
  /// Transforms a point from model space (e.g. 640x640) back to original source image coordinates
  static Offset modelToSourcePoint(Offset modelPoint, LetterboxInfo info) {
    final double x = (modelPoint.dx - info.padX) / info.scale;
    final double y = (modelPoint.dy - info.padY) / info.scale;
    return Offset(
      x.clamp(0.0, info.sourceWidth.toDouble()),
      y.clamp(0.0, info.sourceHeight.toDouble()),
    );
  }

  /// Transforms a bounding box from model space (e.g. 640x640) back to original source image coordinates
  static Rect modelToSourceRect(Rect modelRect, LetterboxInfo info) {
    final Offset topLeft = modelToSourcePoint(modelRect.topLeft, info);
    final Offset bottomRight = modelToSourcePoint(modelRect.bottomRight, info);
    return Rect.fromPoints(topLeft, bottomRight);
  }

  /// Transforms a bounding box from source image coordinates to Flutter screen preview coordinates
  static Rect sourceToScreenRect({
    required Rect sourceRect,
    required Size sourceSize,
    required Size screenSize,
    BoxFit fit = BoxFit.cover,
  }) {
    if (sourceSize.width <= 0 || sourceSize.height <= 0 || screenSize.width <= 0 || screenSize.height <= 0) {
      return sourceRect;
    }

    double scaleX = screenSize.width / sourceSize.width;
    double scaleY = screenSize.height / sourceSize.height;

    double scale;
    double offsetX = 0.0;
    double offsetY = 0.0;

    if (fit == BoxFit.cover) {
      scale = scaleX > scaleY ? scaleX : scaleY;
      offsetX = (screenSize.width - sourceSize.width * scale) / 2.0;
      offsetY = (screenSize.height - sourceSize.height * scale) / 2.0;
    } else {
      // BoxFit.contain
      scale = scaleX < scaleY ? scaleX : scaleY;
      offsetX = (screenSize.width - sourceSize.width * scale) / 2.0;
      offsetY = (screenSize.height - sourceSize.height * scale) / 2.0;
    }

    final double left = sourceRect.left * scale + offsetX;
    final double top = sourceRect.top * scale + offsetY;
    final double width = sourceRect.width * scale;
    final double height = sourceRect.height * scale;

    return Rect.fromLTWH(left, top, width, height);
  }

  /// Full conversion pipeline from model rectangle directly to screen preview rectangle
  static Rect modelToScreenRect({
    required Rect modelRect,
    required LetterboxInfo letterbox,
    required Size sourceSize,
    required Size screenSize,
    BoxFit fit = BoxFit.cover,
  }) {
    final Rect srcRect = modelToSourceRect(modelRect, letterbox);
    return sourceToScreenRect(
      sourceRect: srcRect,
      sourceSize: sourceSize,
      screenSize: screenSize,
      fit: fit,
    );
  }

  /// Maps a coordinate in the 160x160 prototype mask space to screen coordinates
  static Offset maskProtoToScreen({
    required double protoX,
    required double protoY,
    required int protoWidth,
    required int protoHeight,
    required LetterboxInfo letterbox,
    required Size sourceSize,
    required Size screenSize,
    BoxFit fit = BoxFit.cover,
  }) {
    // Convert proto (160x160) to model space (640x640)
    final double modelX = protoX * (letterbox.targetWidth / protoWidth);
    final double modelY = protoY * (letterbox.targetHeight / protoHeight);

    // Convert model to source space
    final Offset srcPoint = modelToSourcePoint(Offset(modelX, modelY), letterbox);

    // Convert source to screen space
    double scaleX = screenSize.width / sourceSize.width;
    double scaleY = screenSize.height / sourceSize.height;

    double scale;
    double offsetX = 0.0;
    double offsetY = 0.0;

    if (fit == BoxFit.cover) {
      scale = scaleX > scaleY ? scaleX : scaleY;
      offsetX = (screenSize.width - sourceSize.width * scale) / 2.0;
      offsetY = (screenSize.height - sourceSize.height * scale) / 2.0;
    } else {
      scale = scaleX < scaleY ? scaleX : scaleY;
      offsetX = (screenSize.width - sourceSize.width * scale) / 2.0;
      offsetY = (screenSize.height - sourceSize.height * scale) / 2.0;
    }

    return Offset(
      srcPoint.dx * scale + offsetX,
      srcPoint.dy * scale + offsetY,
    );
  }
}
