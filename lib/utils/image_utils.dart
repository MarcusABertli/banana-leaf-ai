import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import 'coordinate_utils.dart';

/// Utilities for camera frame conversion, letterboxing, and tensor generation.
class ImageUtils {
  /// Converts a CameraImage (YUV420 on Android or BGRA on iOS) directly into
  /// an NCHW Float32List [1, 3, 640, 640] normalized to [0.0, 1.0],
  /// while applying letterboxing with 114/255 gray padding.
  /// Reuses [outTensor] buffer if provided to avoid garbage collector churn.
  static ({Float32List tensor, LetterboxInfo letterbox}) cameraImageToNormalizedTensor({
    required CameraImage cameraImage,
    required int targetWidth,
    required int targetHeight,
    int sensorOrientation = 90,
    Float32List? outTensor,
  }) {
    final int srcW = cameraImage.width;
    final int srcH = cameraImage.height;

    // Depending on sensorOrientation, dimensions may be swapped when oriented portrait
    final bool isRotated = (sensorOrientation == 90 || sensorOrientation == 270);
    final int effectiveW = isRotated ? srcH : srcW;
    final int effectiveH = isRotated ? srcW : srcH;

    final letterbox = LetterboxInfo.compute(
      sourceWidth: effectiveW,
      sourceHeight: effectiveH,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );

    final int targetArea = targetWidth * targetHeight;
    // NCHW tensor size: 3 * 640 * 640
    final Float32List tensor = (outTensor != null && outTensor.length >= 3 * targetArea)
        ? outTensor
        : Float32List(3 * targetArea);

    // Default letterbox pad value: 114 / 255 = 0.4470588 (standard YOLO padding)
    const double padValue = 114.0 / 255.0;
    tensor.fillRange(0, 3 * targetArea, padValue);

    final double invScale = 1.0 / letterbox.scale;
    final int startX = letterbox.padX.round().clamp(0, targetWidth);
    final int startY = letterbox.padY.round().clamp(0, targetHeight);
    final int endX = (letterbox.padX + effectiveW * letterbox.scale).round().clamp(0, targetWidth);
    final int endY = (letterbox.padY + effectiveH * letterbox.scale).round().clamp(0, targetHeight);

    if (cameraImage.format.group == ImageFormatGroup.yuv420) {
      _convertYuv420ToNchwTensor(
        cameraImage: cameraImage,
        tensor: tensor,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
        targetArea: targetArea,
        startX: startX,
        startY: startY,
        endX: endX,
        endY: endY,
        padX: letterbox.padX,
        padY: letterbox.padY,
        invScale: invScale,
        effectiveW: effectiveW,
        effectiveH: effectiveH,
        sensorOrientation: sensorOrientation,
      );
    } else {
      // BGRA fallback
      _convertBgraToNchwTensor(
        cameraImage: cameraImage,
        tensor: tensor,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
        targetArea: targetArea,
        startX: startX,
        startY: startY,
        endX: endX,
        endY: endY,
        padX: letterbox.padX,
        padY: letterbox.padY,
        invScale: invScale,
        effectiveW: effectiveW,
        effectiveH: effectiveH,
        sensorOrientation: sensorOrientation,
      );
    }

    return (tensor: tensor, letterbox: letterbox);
  }

  /// High-performance YUV420 to RGB normalized NCHW tensor conversion
  static void _convertYuv420ToNchwTensor({
    required CameraImage cameraImage,
    required Float32List tensor,
    required int targetWidth,
    required int targetHeight,
    required int targetArea,
    required int startX,
    required int startY,
    required int endX,
    required int endY,
    required double padX,
    required double padY,
    required double invScale,
    required int effectiveW,
    required int effectiveH,
    required int sensorOrientation,
  }) {
    final Plane yPlane = cameraImage.planes[0];
    final Plane uPlane = cameraImage.planes[1];
    final Plane vPlane = cameraImage.planes[2];

    final Uint8List yBytes = yPlane.bytes;
    final Uint8List uBytes = uPlane.bytes;
    final Uint8List vBytes = vPlane.bytes;

    final int yRowStride = yPlane.bytesPerRow;
    final int uvRowStride = uPlane.bytesPerRow;
    final int uvPixelStride = uPlane.bytesPerPixel ?? 1;

    final int srcW = cameraImage.width;
    final int srcH = cameraImage.height;

    final int greenOffset = targetArea;
    final int blueOffset = targetArea * 2;

    for (int ty = startY; ty < endY; ty++) {
      final double origYFloat = (ty - padY) * invScale;
      int origY = origYFloat.toInt();
      if (origY < 0) origY = 0;
      if (origY >= effectiveH) origY = effectiveH - 1;

      final int rowTensorIdx = ty * targetWidth;

      for (int tx = startX; tx < endX; tx++) {
        final double origXFloat = (tx - padX) * invScale;
        int origX = origXFloat.toInt();
        if (origX < 0) origX = 0;
        if (origX >= effectiveW) origX = effectiveW - 1;

        // Map (origX, origY) back to sensor space based on sensorOrientation
        int sx = origX;
        int sy = origY;
        if (sensorOrientation == 90) {
          sx = origY;
          sy = srcH - 1 - origX;
        } else if (sensorOrientation == 270) {
          sx = srcW - 1 - origY;
          sy = origX;
        } else if (sensorOrientation == 180) {
          sx = srcW - 1 - origX;
          sy = srcH - 1 - origY;
        }

        if (sx < 0) sx = 0;
        if (sx >= srcW) sx = srcW - 1;
        if (sy < 0) sy = 0;
        if (sy >= srcH) sy = srcH - 1;

        // YUV sampling
        final int yIndex = sy * yRowStride + sx;
        final int uvIndex = (sy ~/ 2) * uvRowStride + (sx ~/ 2) * uvPixelStride;

        final int yVal = yBytes[yIndex];
        final int uVal = uBytes[uvIndex] - 128;
        final int vVal = vBytes[uvIndex] - 128;

        // Standard BT.601 YUV to RGB integer arithmetic
        int r = (yVal + ((1436 * vVal) >> 10)).clamp(0, 255);
        int g = (yVal - ((352 * uVal + 731 * vVal) >> 10)).clamp(0, 255);
        int b = (yVal + ((1815 * uVal) >> 10)).clamp(0, 255);

        // Normalize to [0.0, 1.0] and place in NCHW tensor
        final int tIndex = rowTensorIdx + tx;
        tensor[tIndex] = r / 255.0; // Red
        tensor[greenOffset + tIndex] = g / 255.0; // Green
        tensor[blueOffset + tIndex] = b / 255.0; // Blue
      }
    }
  }

  /// BGRA to RGB normalized NCHW tensor conversion
  static void _convertBgraToNchwTensor({
    required CameraImage cameraImage,
    required Float32List tensor,
    required int targetWidth,
    required int targetHeight,
    required int targetArea,
    required int startX,
    required int startY,
    required int endX,
    required int endY,
    required double padX,
    required double padY,
    required double invScale,
    required int effectiveW,
    required int effectiveH,
    required int sensorOrientation,
  }) {
    final Uint8List bytes = cameraImage.planes[0].bytes;
    final int rowStride = cameraImage.planes[0].bytesPerRow;
    final int srcW = cameraImage.width;
    final int srcH = cameraImage.height;

    final int greenOffset = targetArea;
    final int blueOffset = targetArea * 2;

    for (int ty = startY; ty < endY; ty++) {
      final double origYFloat = (ty - padY) * invScale;
      int origY = origYFloat.toInt().clamp(0, effectiveH - 1);
      final int rowTensorIdx = ty * targetWidth;

      for (int tx = startX; tx < endX; tx++) {
        final double origXFloat = (tx - padX) * invScale;
        int origX = origXFloat.toInt().clamp(0, effectiveW - 1);

        int sx = origX;
        int sy = origY;
        if (sensorOrientation == 90) {
          sx = origY;
          sy = srcH - 1 - origX;
        }

        sx = sx.clamp(0, srcW - 1);
        sy = sy.clamp(0, srcH - 1);

        final int pixelIndex = sy * rowStride + sx * 4;
        final int b = bytes[pixelIndex];
        final int g = bytes[pixelIndex + 1];
        final int r = bytes[pixelIndex + 2];

        final int tIndex = rowTensorIdx + tx;
        tensor[tIndex] = r / 255.0;
        tensor[greenOffset + tIndex] = g / 255.0;
        tensor[blueOffset + tIndex] = b / 255.0;
      }
    }
  }

  /// Converts an img.Image (e.g. from gallery upload) into a letterboxed
  /// NCHW Float32List [1, 3, 640, 640] normalized to [0.0, 1.0].
  static ({Float32List tensor, LetterboxInfo letterbox}) imageToNormalizedTensor({
    required img.Image image,
    required int targetWidth,
    required int targetHeight,
    Float32List? outTensor,
  }) {
    final int srcW = image.width;
    final int srcH = image.height;

    final letterbox = LetterboxInfo.compute(
      sourceWidth: srcW,
      sourceHeight: srcH,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );

    final int targetArea = targetWidth * targetHeight;
    final Float32List tensor = (outTensor != null && outTensor.length >= 3 * targetArea)
        ? outTensor
        : Float32List(3 * targetArea);

    const double padValue = 114.0 / 255.0;
    tensor.fillRange(0, 3 * targetArea, padValue);

    final double invScale = 1.0 / letterbox.scale;
    final int startX = letterbox.padX.round().clamp(0, targetWidth);
    final int startY = letterbox.padY.round().clamp(0, targetHeight);
    final int endX = (letterbox.padX + srcW * letterbox.scale).round().clamp(0, targetWidth);
    final int endY = (letterbox.padY + srcH * letterbox.scale).round().clamp(0, targetHeight);

    final int greenOffset = targetArea;
    final int blueOffset = targetArea * 2;

    for (int ty = startY; ty < endY; ty++) {
      final double origYFloat = (ty - letterbox.padY) * invScale;
      int origY = origYFloat.toInt().clamp(0, srcH - 1);
      final int rowTensorIdx = ty * targetWidth;

      for (int tx = startX; tx < endX; tx++) {
        final double origXFloat = (tx - letterbox.padX) * invScale;
        int origX = origXFloat.toInt().clamp(0, srcW - 1);

        final pixel = image.getPixel(origX, origY);
        final int tIndex = rowTensorIdx + tx;

        tensor[tIndex] = pixel.r / 255.0;
        tensor[greenOffset + tIndex] = pixel.g / 255.0;
        tensor[blueOffset + tIndex] = pixel.b / 255.0;
      }
    }

    return (tensor: tensor, letterbox: letterbox);
  }
}

