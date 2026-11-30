import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../config/disease_classes.dart';
import '../services/model_service.dart';

/// Settings screen for configuring inference threshold, target FPS, and reviewing model specs.
class SettingsScreen extends StatefulWidget {
  final ModelService modelService;
  final double currentConfidence;
  final int currentFps;

  const SettingsScreen({
    super.key,
    required this.modelService,
    required this.currentConfidence,
    required this.currentFps,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late double _confidence;
  late int _fps;

  @override
  void initState() {
    super.initState();
    _confidence = AppConfig.clampAndRoundConfidence(widget.currentConfidence);
    _fps = widget.currentFps;
  }

  void _onConfidenceChanged(double val) {
    final rounded = AppConfig.clampAndRoundConfidence(val);
    setState(() => _confidence = rounded);
    AppConfig.setConfidence(rounded);
  }

  void _saveAndExit() {
    AppConfig.setConfidence(_confidence);
    Navigator.pop(context, {
      'confidence': _confidence,
      'fps': _fps,
    });
  }

  @override
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF00E676);
    const darkBg = Color(0xFF0D130E);
    const cardBg = Color(0xFF161F18);

    final modelMeta = widget.modelService.getModelMetadata();

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: _saveAndExit,
        ),
        title: const Text(
          'Inference Settings',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Detection Confidence Section
            Container(
              padding: const EdgeInsets.all(18.0),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(18.0),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Detection Confidence',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16.0,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 4.0),
                        decoration: BoxDecoration(
                          color: primaryGreen.withAlpha(30),
                          borderRadius: BorderRadius.circular(8.0),
                          border: Border.all(color: primaryGreen.withAlpha(80)),
                        ),
                        child: Text(
                          '${(_confidence * 100).round()}%',
                          key: const Key('detection_confidence_display'),
                          style: const TextStyle(
                            color: primaryGreen,
                            fontSize: 16.0,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8.0),
                  const Text(
                    'Higher confidence filters more detections, while lower confidence may accept weaker detections.',
                    style: TextStyle(color: Colors.white54, fontSize: 12.5, height: 1.35),
                  ),
                  const SizedBox(height: 16.0),

                  // Confidence Slider with boundary percentage labels
                  Row(
                    children: [
                      const Text(
                        '25%',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 13.0,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: primaryGreen,
                            thumbColor: primaryGreen,
                            inactiveTrackColor: Colors.white12,
                            overlayColor: primaryGreen.withAlpha(40),
                            valueIndicatorColor: primaryGreen,
                            valueIndicatorTextStyle: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          child: Slider(
                            key: const Key('detection_confidence_slider'),
                            value: _confidence,
                            min: AppConfig.minConfidenceThreshold, // 0.25
                            max: AppConfig.maxConfidenceThreshold, // 0.80
                            divisions: 11, // 0.55 / 0.05 = 11 steps
                            label: '${(_confidence * 100).round()}%',
                            onChanged: _onConfidenceChanged,
                          ),
                        ),
                      ),
                      const Text(
                        '80%',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 13.0,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12.0),

                  // Preset chips (25%, 40%, 50%, 65%, 80%)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: AppConfig.supportedConfidenceOptions.map((opt) {
                      final bool isSelected = (_confidence - opt).abs() < 0.01;
                      return ChoiceChip(
                        label: Text('${(opt * 100).toInt()}%'),
                        selected: isSelected,
                        selectedColor: primaryGreen,
                        backgroundColor: Colors.white10,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.black : Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (selected) {
                          if (selected) {
                            _onConfidenceChanged(opt);
                          }
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20.0),

            // Target Inference FPS Section
            Container(
              padding: const EdgeInsets.all(18.0),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(18.0),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Target Inference Rate',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16.0,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '$_fps FPS',
                        style: const TextStyle(
                          color: primaryGreen,
                          fontSize: 16.0,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6.0),
                  const Text(
                    'Controls how frequently frames are processed by YOLO26x to maintain smooth camera preview and thermal efficiency.',
                    style: TextStyle(color: Colors.white54, fontSize: 12.0),
                  ),
                  const SizedBox(height: 16.0),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: AppConfig.supportedFpsOptions.map((opt) {
                      final bool isSelected = _fps == opt;
                      return ChoiceChip(
                        label: Text('$opt FPS'),
                        selected: isSelected,
                        selectedColor: primaryGreen,
                        backgroundColor: Colors.white10,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.black : Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (selected) {
                          if (selected) setState(() => _fps = opt);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20.0),

            // Model Information Section
            Container(
              padding: const EdgeInsets.all(18.0),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(18.0),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Model Specifications',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16.0,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Divider(color: Colors.white12, height: 24.0),
                  _buildSpecRow('Model Name', modelMeta['modelName'].toString()),
                  _buildSpecRow('Format', modelMeta['format'].toString()),
                  _buildSpecRow('Input Dimensions', modelMeta['inputResolution'].toString()),
                  _buildSpecRow('Model Size', '${modelMeta['fileSizeMb']} MB'),
                  _buildSpecRow('Classes Count', modelMeta['numClasses'].toString()),
                  _buildSpecRow('Target Classes', DiseaseClasses.allNames.join(', ')),
                  _buildSpecRow('Acceleration', 'CPU / NNAPI (ONNX Runtime FFI)'),
                  _buildSpecRow('Inference Mode', '100% Offline (On-Device)'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 13.0)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
