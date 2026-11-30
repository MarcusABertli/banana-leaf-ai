import 'package:flutter/services.dart';
import '../config/app_config.dart';
import '../config/disease_classes.dart';

/// Service responsible for managing model asset discovery, integrity checks, and loading.
class ModelService {
  bool _isModelAvailable = false;
  int _modelSizeBytes = 0;
  String? _errorMessage;

  bool get isModelAvailable => _isModelAvailable;
  int get modelSizeBytes => _modelSizeBytes;
  String? get errorMessage => _errorMessage;

  /// Verifies whether the exported ONNX model asset exists and is readable.
  Future<bool> verifyModelStatus() async {
    try {
      final ByteData data = await rootBundle.load(AppConfig.modelAssetPath);
      _modelSizeBytes = data.lengthInBytes;
      _isModelAvailable = _modelSizeBytes > 0;
      _errorMessage = null;
      return _isModelAvailable;
    } catch (e) {
      _isModelAvailable = false;
      _modelSizeBytes = 0;
      _errorMessage = 'AI model file not found at ${AppConfig.modelAssetPath}: $e';
      return false;
    }
  }

  /// Loads the model raw bytes from asset bundle
  Future<Uint8List?> loadModelBytes() async {
    try {
      final ByteData data = await rootBundle.load(AppConfig.modelAssetPath);
      return data.buffer.asUint8List();
    } catch (e) {
      _errorMessage = 'Failed to load model bytes: $e';
      return null;
    }
  }

  /// Model metadata summary
  Map<String, dynamic> getModelMetadata() {
    return {
      'modelName': 'YOLO26x Segmentation',
      'assetPath': AppConfig.modelAssetPath,
      'fileSizeMb': (_modelSizeBytes / (1024 * 1024)).toStringAsFixed(2),
      'numClasses': DiseaseClasses.classes.length,
      'classes': DiseaseClasses.allNames,
      'inputResolution': '${AppConfig.modelInputWidth}x${AppConfig.modelInputHeight}',
      'format': 'ONNX (opset 17)',
      'isAvailable': _isModelAvailable,
    };
  }
}
