import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../models/disease_group.dart';
import '../models/segmentation_result.dart';
import '../utils/coordinate_utils.dart';
import 'segmentation_overlay.dart';

/// Full-screen camera preview container with integrated segmentation overlay
class LiveCameraView extends StatelessWidget {
  final CameraController controller;
  final List<SegmentationResult> results;
  final List<DiseaseGroup>? diseaseGroups;
  final LetterboxInfo? letterbox;
  final Size sourceSize;
  final bool isOutOfClass;
  final bool isHealthy;

  const LiveCameraView({
    super.key,
    required this.controller,
    required this.results,
    this.diseaseGroups,
    required this.letterbox,
    required this.sourceSize,
    this.isOutOfClass = false,
    this.isHealthy = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!controller.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF00E676)),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Camera Preview fitted to screen with BoxFit.cover
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: controller.value.previewSize?.height ?? constraints.maxWidth,
                  height: controller.value.previewSize?.width ?? constraints.maxHeight,
                  child: CameraPreview(controller),
                ),
              ),

              // 2. Real-time Segmentation Mask & R-label Overlay (Masks only, zero bounding boxes)
              SegmentationOverlay(
                results: results,
                diseaseGroups: diseaseGroups,
                letterbox: letterbox,
                sourceSize: sourceSize,
                fit: BoxFit.cover,
                isOutOfClass: isOutOfClass,
                isHealthy: isHealthy,
              ),
            ],
          ),
        );
      },
    );
  }
}

