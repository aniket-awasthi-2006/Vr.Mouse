import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:torch_light/torch_light.dart';

class CameraService {
  static const MethodChannel _processingChannel = MethodChannel(
    'camera_processing',
  );
  static const int _processingIntervalMs = 30;
  static const int _sampleStep = 5;

  final StreamController<Offset> _motionDeltaController =
      StreamController<Offset>.broadcast();

  CameraController? _controller;
  bool _isStreaming = false;
  bool _isTorchEnabled = false;
  bool _isProcessingFrame = false;
  bool _isDisposed = false;
  double _smoothedDx = 0;
  double _smoothedDy = 0;
  _LumaSampleFrame? _previousSampleFrame;
  DateTime _lastProcessedFrameAt = DateTime.fromMillisecondsSinceEpoch(0);

  Stream<Offset> get motionDeltaStream => _motionDeltaController.stream;

  CameraController? get controller => _controller;
  bool get isInitialized => _controller?.value.isInitialized ?? false;
  bool get isTorchEnabled => _isTorchEnabled;

  Future<void> initializeRearCamera() async {
    if (_isDisposed) {
      return;
    }
    if (isInitialized) {
      return;
    }

    final List<CameraDescription> cameras = await availableCameras();
    if (cameras.isEmpty) {
      throw CameraException('camera_unavailable', 'No camera found on device');
    }

    final CameraDescription rearCamera = cameras.firstWhere(
      (CameraDescription camera) =>
          camera.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );

    final CameraController controller = CameraController(
      rearCamera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isIOS
          ? ImageFormatGroup.bgra8888
          : ImageFormatGroup.yuv420,
    );

    _controller = controller;
    await controller.initialize();
    _previousSampleFrame = null;
    _smoothedDx = 0;
    _smoothedDy = 0;
    try {
      await controller.setFocusMode(FocusMode.auto);
      await controller.setExposureMode(ExposureMode.auto);
    } catch (_) {
      // Not all camera backends expose manual focus/exposure APIs.
    }
  }

  Future<void> configureNearFocusForMouseMode() async {
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    // Bias focusing toward close-range surface area in lower-center frame
    // where users usually point the phone while using mouse mode.
    const Offset nearSurfacePoint = Offset(0.5, 0.82);
    try {
      await controller.setFocusPoint(nearSurfacePoint);
    } catch (_) {
      // Ignore unsupported focus-point controls.
    }
    try {
      await controller.setExposurePoint(nearSurfacePoint);
    } catch (_) {
      // Ignore unsupported exposure-point controls.
    }

    // Let autofocus settle on the near surface, then lock to reduce hunting.
    try {
      await controller.setFocusMode(FocusMode.auto);
      await Future<void>.delayed(const Duration(milliseconds: 140));
      await controller.setFocusMode(FocusMode.locked);
    } catch (_) {
      // If focus lock is unsupported, fallback to auto focus mode.
      try {
        await controller.setFocusMode(FocusMode.auto);
      } catch (_) {
        // Ignore unsupported focus-mode controls.
      }
    }
  }

  Future<void> startImageStream({
    void Function(CameraImage image)? onFrame,
  }) async {
    final CameraController? controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isStreaming ||
        controller.value.isStreamingImages) {
      return;
    }

    await controller.startImageStream((CameraImage image) {
      if (_isDisposed || !_isStreaming) {
        return;
      }

      onFrame?.call(image);

      final DateTime now = DateTime.now();
      if (_isProcessingFrame ||
          now.difference(_lastProcessedFrameAt).inMilliseconds <
              _processingIntervalMs) {
        return;
      }

      _isProcessingFrame = true;
      _lastProcessedFrameAt = now;
      _processFrame(image).whenComplete(() {
        _isProcessingFrame = false;
      });
    });

    _isStreaming = true;
  }

  Future<void> stopImageStream() async {
    final CameraController? controller = _controller;
    if (controller == null || !_isStreaming) {
      return;
    }

    // Flip this flag first so late callbacks are ignored immediately.
    _isStreaming = false;
    _isProcessingFrame = false;

    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } on CameraException {
      // Ignore stop failures while camera is shutting down.
    }
    _previousSampleFrame = null;
    _smoothedDx = 0;
    _smoothedDy = 0;
  }

  Future<void> setTorchEnabled(bool enabled) async {
    if (enabled == _isTorchEnabled) {
      return;
    }

    final CameraController? controller = _controller;
    bool updated = false;

    if (controller != null && controller.value.isInitialized) {
      try {
        await controller.setFlashMode(
          enabled ? FlashMode.torch : FlashMode.off,
        );
        updated = true;
      } catch (_) {
        updated = false;
      }
    }

    if (!updated) {
      try {
        if (enabled) {
          await TorchLight.enableTorch();
        } else {
          await TorchLight.disableTorch();
        }
        updated = true;
      } catch (_) {
        updated = false;
      }
    }

    _isTorchEnabled = updated ? enabled : false;
  }

  Future<void> _processFrame(CameraImage image) async {
    if (_isDisposed) {
      return;
    }

    if (image.planes.isEmpty) {
      return;
    }

    final Plane lumaPlane = image.planes.first;
    final _LumaSampleFrame sampleFrame = _sampleLuma(
      bytes: lumaPlane.bytes,
      width: image.width,
      height: image.height,
      rowStride: lumaPlane.bytesPerRow,
      sampleStep: _sampleStep,
    );
    if (sampleFrame.width < 16 || sampleFrame.height < 16) {
      return;
    }

    final Offset localMotion = _estimateLocalMotion(sampleFrame);
    Offset nativeMotion = Offset.zero;

    try {
      final Map<Object?, Object?>? response = await _processingChannel
          .invokeMethod<Map<Object?, Object?>>('processFrame', <String, Object>{
            'width': image.width,
            'height': image.height,
            'sampleStep': _sampleStep,
            'lumaSample': sampleFrame.bytes,
          });

      nativeMotion = Offset(
        _toDouble(response?['dx']),
        _toDouble(response?['dy']),
      );
    } on PlatformException {
      // Channel failures should not block sensor flow.
    }

    final bool nativeHasSignal =
        nativeMotion.dx.abs() > 0.02 || nativeMotion.dy.abs() > 0.02;
    final double combinedDx = nativeHasSignal
        ? (localMotion.dx * 0.55) + (nativeMotion.dx * 0.45)
        : (localMotion.dx * 1.15);
    final double combinedDy = nativeHasSignal
        ? (localMotion.dy * 0.55) + (nativeMotion.dy * 0.45)
        : (localMotion.dy * 1.15);

    _smoothedDx = (_smoothedDx * 0.5) + (combinedDx * 0.5);
    _smoothedDy = (_smoothedDy * 0.5) + (combinedDy * 0.5);

    final double gainedDx = _smoothedDx * 4.2;
    final double gainedDy = _smoothedDy * 4.2;
    if ((_isDisposed || _motionDeltaController.isClosed)) {
      return;
    }

    if (gainedDx.abs() > 0.04 || gainedDy.abs() > 0.04) {
      _motionDeltaController.add(Offset(gainedDx, gainedDy));
    }
  }

  double _toDouble(Object? value) {
    if (value is int) {
      return value.toDouble();
    }
    if (value is double) {
      return value;
    }
    return 0;
  }

  Offset _estimateLocalMotion(_LumaSampleFrame currentFrame) {
    final _LumaSampleFrame? previousFrame = _previousSampleFrame;
    _previousSampleFrame = currentFrame;

    if (previousFrame == null ||
        previousFrame.width != currentFrame.width ||
        previousFrame.height != currentFrame.height) {
      return Offset.zero;
    }

    final int width = currentFrame.width;
    final int height = currentFrame.height;
    const int maxShift = 4;
    const int border = 4;
    const int stride = 2;

    int bestDx = 0;
    int bestDy = 0;
    double bestScore = double.infinity;

    for (int dy = -maxShift; dy <= maxShift; dy++) {
      for (int dx = -maxShift; dx <= maxShift; dx++) {
        final int startX = border + math.max(0, -dx);
        final int endX = width - border - math.max(0, dx);
        final int startY = border + math.max(0, -dy);
        final int endY = height - border - math.max(0, dy);

        if (startX >= endX || startY >= endY) {
          continue;
        }

        int sampleCount = 0;
        int sad = 0;

        for (int y = startY; y < endY; y += stride) {
          final int currentRow = y * width;
          final int previousRow = (y + dy) * width;
          for (int x = startX; x < endX; x += stride) {
            final int currentValue = currentFrame.bytes[currentRow + x];
            final int previousValue = previousFrame.bytes[previousRow + x + dx];
            sad += (currentValue - previousValue).abs();
            sampleCount++;
          }
        }

        if (sampleCount == 0) {
          continue;
        }

        final double normalizedScore = sad / sampleCount;
        if (normalizedScore < bestScore) {
          bestScore = normalizedScore;
          bestDx = dx;
          bestDy = dy;
        }
      }
    }

    if (bestScore.isInfinite || (bestDx == 0 && bestDy == 0)) {
      return Offset.zero;
    }

    // Surface shift in frame is opposite to intended cursor movement direction.
    return Offset((-bestDx).toDouble(), (-bestDy).toDouble());
  }

  _LumaSampleFrame _sampleLuma({
    required Uint8List bytes,
    required int width,
    required int height,
    required int rowStride,
    required int sampleStep,
  }) {
    final int sampleWidth = (width / sampleStep).ceil();
    final int sampleHeight = (height / sampleStep).ceil();
    final Uint8List sampled = Uint8List(sampleWidth * sampleHeight);

    for (int sy = 0; sy < sampleHeight; sy++) {
      final int y = math.min(sy * sampleStep, height - 1);
      final int rowOffset = y * rowStride;
      for (int sx = 0; sx < sampleWidth; sx++) {
        final int x = math.min(sx * sampleStep, width - 1);
        final int sourceIndex = rowOffset + x;
        if (sourceIndex >= 0 && sourceIndex < bytes.length) {
          sampled[(sy * sampleWidth) + sx] = bytes[sourceIndex];
        }
      }
    }

    return _LumaSampleFrame(
      bytes: sampled,
      width: sampleWidth,
      height: sampleHeight,
    );
  }

  Future<void> dispose() async {
    _isDisposed = true;
    await stopImageStream();
    await setTorchEnabled(false);
    try {
      await _controller?.dispose();
    } on CameraException {
      // Ignore dispose failures during app teardown.
    }
    if (!_motionDeltaController.isClosed) {
      await _motionDeltaController.close();
    }
    _previousSampleFrame = null;
    _controller = null;
  }
}

class _LumaSampleFrame {
  const _LumaSampleFrame({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}
