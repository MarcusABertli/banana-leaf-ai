import 'package:flutter/material.dart';
import '../config/disease_classes.dart';
import '../models/disease_group.dart';
import '../models/segmentation_result.dart';
import '../services/result_decision_service.dart';

/// Card summarizing detection results, healthy status, disease details, or out-of-class warnings.
/// Adheres strictly to the centralized ResultDecisionService architecture.
class DetectionCard extends StatelessWidget {
  final DecisionResult? decision;
  final List<SegmentationResult> results;
  final List<DiseaseGroup>? diseaseGroups;
  final VoidCallback? onInfoTap;
  final void Function(DiseaseInfo info)? onDiseaseTap;
  final bool isUpload;

  const DetectionCard({
    super.key,
    this.decision,
    this.results = const [],
    this.diseaseGroups,
    this.onInfoTap,
    this.onDiseaseTap,
    this.isUpload = false,
  });

  @override
  Widget build(BuildContext context) {
    // 1. If an explicit DecisionResult is provided, render according to DecisionState
    if (decision != null) {
      return _buildDecisionCard(context, decision!);
    }

    // 2. Fallback if only raw SegmentationResults are passed (e.g. in tests)
    if (results.isEmpty) {
      return _buildSearchingCard(
        context,
        isUpload ? 'No banana leaf detected' : 'Searching for banana leaf...',
        isUpload
            ? 'Please upload a banana leaf image.'
            : 'Point camera steadily at the banana leaf surface.',
      );
    }

    final primary = results.first;
    final groups = diseaseGroups ?? DiseaseGroup.fromDetections(results);
    final bool isAllHealthy = results.every((r) => r.isHealthy);

    if (isAllHealthy || (primary.isHealthy && groups.isEmpty)) {
      return _buildHealthyCard(
        context,
        primary.confidence,
        results,
      );
    } else {
      return _buildDiseaseCard(
        context,
        primary.className,
        primary.confidence,
        primary.color,
        results,
        groups,
      );
    }
  }

  Widget _buildDecisionCard(BuildContext context, DecisionResult dec) {
    switch (dec.state) {
      case DecisionState.searching:
        return _buildSearchingCard(
          context,
          'Searching for banana leaf...',
          dec.message,
        );

      case DecisionState.outOfClass:
        return _buildOutOfClassCard(context, dec.message);

      case DecisionState.validHealthyBananaLeaf:
        return _buildHealthyCard(
          context,
          dec.confidence,
          dec.validDetections,
        );

      case DecisionState.validDiseaseCordana:
      case DecisionState.validDiseasePestalotiopsis:
      case DecisionState.validDiseaseSigatoka:
        final groups = dec.diseaseGroups.isNotEmpty
            ? dec.diseaseGroups
            : (diseaseGroups ?? DiseaseGroup.fromDetections(dec.validDetections));
        return _buildDiseaseCard(
          context,
          dec.diseaseName ?? 'Fungal Disease',
          dec.confidence,
          dec.statusColor,
          dec.validDetections,
          groups,
        );
    }
  }

  /// OUT OF CLASS result card
  Widget _buildOutOfClassCard(BuildContext context, String message) {
    const errorRed = Color(0xFFFF5252);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      padding: const EdgeInsets.all(18.0),
      decoration: BoxDecoration(
        color: const Color(0xFF241414).withAlpha(245),
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(color: errorRed.withAlpha(180), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(120),
            blurRadius: 16.0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8.0),
                decoration: BoxDecoration(
                  color: errorRed.withAlpha(40),
                  borderRadius: BorderRadius.circular(10.0),
                ),
                child: const Icon(Icons.warning_amber_rounded, color: errorRed, size: 24.0),
              ),
              const SizedBox(width: 12.0),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'STATUS',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 10.0,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                    Text(
                      'OUT OF CLASS',
                      style: TextStyle(
                        color: errorRed,
                        fontSize: 18.0,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10.0),
          Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Divider(color: Colors.white12, height: 20.0),
          const Text(
            'Supported classes: Cordana, Healthy, Pestalotiopsis, Sigatoka',
            style: TextStyle(color: Colors.white54, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  /// Healthy Banana Leaf card - shows health status without disease masks, R labels, or detection lists
  Widget _buildHealthyCard(
    BuildContext context,
    double confidence,
    List<SegmentationResult> detections,
  ) {
    const healthyGreen = Color(0xFF00E676);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      padding: const EdgeInsets.all(18.0),
      decoration: BoxDecoration(
        color: const Color(0xFF142418).withAlpha(245),
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(color: healthyGreen.withAlpha(180), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(120),
            blurRadius: 16.0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8.0),
            decoration: BoxDecoration(
              color: healthyGreen.withAlpha(40),
              borderRadius: BorderRadius.circular(10.0),
            ),
            child: const Icon(Icons.eco_rounded, color: healthyGreen, size: 24.0),
          ),
          const SizedBox(width: 12.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'STATUS',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 10.0,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
                const Text(
                  'Healthy Banana Leaf',
                  style: TextStyle(
                    color: healthyGreen,
                    fontSize: 18.0,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Confidence: ${(confidence * 100).toStringAsFixed(1)}%',
                  style: const TextStyle(color: Colors.white70, fontSize: 13.0),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Diseased Banana Leaf card - displays primary status and ONE row per detected disease
  Widget _buildDiseaseCard(
    BuildContext context,
    String diseaseName,
    double confidence,
    Color diseaseColor,
    List<SegmentationResult> detections, [
    List<DiseaseGroup>? groups,
  ]) {
    final effectiveGroups = (groups != null && groups.isNotEmpty)
        ? groups
        : DiseaseGroup.fromDetections(detections);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      padding: const EdgeInsets.all(18.0),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1E19).withAlpha(245),
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(color: diseaseColor.withAlpha(180), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(120),
            blurRadius: 16.0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8.0),
                decoration: BoxDecoration(
                  color: diseaseColor.withAlpha(40),
                  borderRadius: BorderRadius.circular(10.0),
                ),
                child: Icon(Icons.coronavirus_outlined, color: diseaseColor, size: 24.0),
              ),
              const SizedBox(width: 12.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'STATUS',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 10.0,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                    Text(
                      'Disease Detected: $diseaseName',
                      style: TextStyle(
                        color: diseaseColor,
                        fontSize: 17.0,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Confidence: ${(confidence * 100).toStringAsFixed(1)}%',
                      style: const TextStyle(color: Colors.white70, fontSize: 13.0),
                    ),
                  ],
                ),
              ),
              if (onInfoTap != null)
                IconButton(
                  icon: const Icon(Icons.info_outline, color: Colors.white70),
                  onPressed: onInfoTap,
                  tooltip: 'Disease details',
                ),
            ],
          ),
          _buildDetectedDiseasesSection(context, effectiveGroups),
        ],
      ),
    );
  }

  /// Searching / Scanning card
  Widget _buildSearchingCard(BuildContext context, String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2420).withAlpha(235),
        borderRadius: BorderRadius.circular(16.0),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10.0),
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(12.0),
            ),
            child: const Icon(Icons.search, color: Colors.white70, size: 24.0),
          ),
          const SizedBox(width: 16.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16.0,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4.0),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white54, fontSize: 12.0),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Detected Diseases section: displays EXACTLY ONE ROW PER DISEASE with distinct color indicator,
  /// single highest representative confidence, and count of segmented regions.
  Widget _buildDetectedDiseasesSection(BuildContext context, List<DiseaseGroup> groups) {
    if (groups.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(color: Colors.white12, height: 20.0),
        const Text(
          'Detected Diseases',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 11.5,
            letterSpacing: 0.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8.0),
        ...groups.map((group) {
          return InkWell(
            onTap: () {
              final info = DiseaseClasses.getInfo(group.classId);
              if (info != null) {
                if (onDiseaseTap != null) {
                  onDiseaseTap!(info);
                } else if (onInfoTap != null) {
                  onInfoTap!();
                }
              }
            },
            borderRadius: BorderRadius.circular(10.0),
            child: Container(
              margin: const EdgeInsets.only(bottom: 6.0),
              padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(14),
                borderRadius: BorderRadius.circular(10.0),
                border: Border.all(color: group.displayColor.withAlpha(70), width: 1.0),
              ),
              child: Row(
                children: [
                  // Disease color indicator dot
                  Container(
                    width: 10.0,
                    height: 10.0,
                    decoration: BoxDecoration(
                      color: group.displayColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: group.displayColor.withAlpha(140),
                          blurRadius: 4.0,
                          spreadRadius: 0.5,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10.0),
                  // Disease class name
                  Expanded(
                    child: Text(
                      group.className,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  // Representative confidence and region count
                  Text(
                    '${group.formattedConfidence}  •  ${group.regionCountText}',
                    style: TextStyle(
                      color: group.displayColor,
                      fontSize: 13.0,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

