import 'package:camera/camera.dart';

typedef OnCameraFrameCallback = void Function(CameraImage image, int sensorOrientation);

/// Manages camera discovery, initialization, streaming, and switching.
class CameraService {
  CameraController? _controller;
  List<CameraDescription> _camerasList = [];
  int _currentCameraIndex = 0;
  bool _isStreaming = false;
  String? _errorMessage;

  CameraController? get controller => _controller;
  bool get isInitialized => _controller != null && _controller!.value.isInitialized;
  bool get isStreaming => _isStreaming;
  String? get errorMessage => _errorMessage;
  int get currentCameraIndex => _currentCameraIndex;
  List<CameraDescription> get camerasList => _camerasList;

  /// Discovers available cameras and initializes the default rear camera.
  Future<bool> initialize() async {
    try {
      _camerasList = await availableCameras();
      if (_camerasList.isEmpty) {
        _errorMessage = 'No camera found on this device.';
        return false;
      }

      // Default to rear camera
      _currentCameraIndex = _camerasList.indexWhere(
        (cam) => cam.lensDirection == CameraLensDirection.back,
      );
      if (_currentCameraIndex < 0) _currentCameraIndex = 0;

      return await _initCurrentCamera();
    } catch (e) {
      _errorMessage = 'Failed to initialize camera: $e';
      return false;
    }
  }

  /// Initializes the camera at `_currentCameraIndex`
  Future<bool> _initCurrentCamera() async {
    final camera = _camerasList[_currentCameraIndex];

    _controller = CameraController(
      camera,
      ResolutionPreset.medium, // Optimal balance between latency and clarity
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    try {
      await _controller!.initialize();
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = 'Camera initialization error: $e';
      return false;
    }
  }

  /// Starts streaming camera frames to the callback
  Future<void> startImageStream(OnCameraFrameCallback onFrame) async {
    if (!isInitialized || _isStreaming) return;

    try {
      _isStreaming = true;
      final sensorOrientation = _camerasList[_currentCameraIndex].sensorOrientation;
      await _controller!.startImageStream((CameraImage image) {
        if (_isStreaming) {
          onFrame(image, sensorOrientation);
        }
      });
    } catch (e) {
      _errorMessage = 'Failed to start camera stream: $e';
      _isStreaming = false;
    }
  }

  /// Stops streaming frames
  Future<void> stopImageStream() async {
    if (!_isStreaming || !isInitialized) return;

    try {
      _isStreaming = false;
      await _controller!.stopImageStream();
    } catch (e) {
      _errorMessage = 'Failed to stop camera stream: $e';
    }
  }

  /// Switches between available cameras (e.g. rear and front)
  Future<bool> switchCamera(OnCameraFrameCallback? onFrame) async {
    if (_camerasList.length <= 1) return false;

    await stopImageStream();
    await _controller?.dispose();
    _controller = null;

    _currentCameraIndex = (_currentCameraIndex + 1) % _camerasList.length;
    final success = await _initCurrentCamera();

    if (success && onFrame != null) {
      await startImageStream(onFrame);
    }

    return success;
  }

  /// Disposes camera controller resources
  Future<void> dispose() async {
    _isStreaming = false;
    await _controller?.dispose();
    _controller = null;
  }
}
