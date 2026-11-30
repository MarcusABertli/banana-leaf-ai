import 'package:flutter/material.dart';

/// Glassmorphic badge displaying live performance metrics (latency, FPS, detection count).
class ConfidenceIndicator extends StatelessWidget {
  final int latencyMs;
  final double currentFps;
  final int detectionCount;
  final bool isInferring;

  const ConfidenceIndicator({
    super.key,
    required this.latencyMs,
    required this.currentFps,
    required this.detectionCount,
    required this.isInferring,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(165),
        borderRadius: BorderRadius.circular(24.0),
        border: Border.all(
          color: isInferring ? const Color(0xFF00E676) : Colors.white24,
          width: 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Blinking / solid status dot
          Container(
            width: 8.0,
            height: 8.0,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isInferring ? const Color(0xFF00E676) : Colors.amber,
            ),
          ),
          const SizedBox(width: 8.0),

          // Latency display
          Text(
            '${latencyMs}ms',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.0,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 10.0),

          // FPS display
          Text(
            '${currentFps.toStringAsFixed(1)} FPS',
            style: TextStyle(
              color: Colors.white.withAlpha(200),
              fontSize: 12.0,
            ),
          ),
          const SizedBox(width: 10.0),

          // Detection count
          Text(
            '$detectionCount ${detectionCount == 1 ? 'target' : 'targets'}',
            style: const TextStyle(
              color: Color(0xFF00E676),
              fontSize: 12.0,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
