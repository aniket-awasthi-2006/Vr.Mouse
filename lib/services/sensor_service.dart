import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:sensors_plus/sensors_plus.dart';

class SensorService {
  SensorService({
    this.gyroSensitivity = 18.0,
    this.accelSensitivity = 1.8,
    this.deadZone = 0.05,
    this.axisDeadZoneX = 0.08,
    this.axisDeadZoneY = 0.14,
    this.accelSmoothing = 0.18,
    this.calibrationSamples = 24,
  });

  final double gyroSensitivity;
  final double accelSensitivity;
  final double deadZone;
  final double axisDeadZoneX;
  final double axisDeadZoneY;
  final double accelSmoothing;
  final int calibrationSamples;
  final StreamController<Offset> _cursorDeltaController =
      StreamController<Offset>.broadcast();

  StreamSubscription<GyroscopeEvent>? _gyroSubscription;
  StreamSubscription<UserAccelerometerEvent>? _accelerometerSubscription;
  double _accelX = 0;
  double _accelY = 0;
  double _accelBaselineX = 0;
  double _accelBaselineY = 0;
  double _baselineSumX = 0;
  double _baselineSumY = 0;
  int _baselineCount = 0;
  double _filteredAccelX = 0;
  double _filteredAccelY = 0;

  Stream<Offset> get cursorDeltaStream => _cursorDeltaController.stream;

  void startGyroscope() {
    stopGyroscope();
    _gyroSubscription = gyroscopeEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen(_onGyroscopeEvent);
    _accelerometerSubscription = userAccelerometerEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen(_onAccelerometerEvent);
  }

  void _onAccelerometerEvent(UserAccelerometerEvent event) {
    _accelX = event.x;
    _accelY = event.y;

    if (_baselineCount < calibrationSamples) {
      _baselineCount++;
      _baselineSumX += _accelX;
      _baselineSumY += _accelY;
      _accelBaselineX = _baselineSumX / _baselineCount;
      _accelBaselineY = _baselineSumY / _baselineCount;
      return;
    }

    final double centeredX = _accelX - _accelBaselineX;
    final double centeredY = _accelY - _accelBaselineY;

    // Smooth user-accel noise to keep hover state stable.
    _filteredAccelX += (centeredX - _filteredAccelX) * accelSmoothing;
    _filteredAccelY += (centeredY - _filteredAccelY) * accelSmoothing;
  }

  void _onGyroscopeEvent(GyroscopeEvent event) {
    // Wait for a short baseline calibration window before moving the pointer.
    if (_baselineCount < calibrationSamples) {
      return;
    }

    double dx =
        (event.y * gyroSensitivity) + (_filteredAccelX * accelSensitivity);
    double dy =
        (event.x * gyroSensitivity) + (_filteredAccelY * accelSensitivity);

    if (dx.abs() < axisDeadZoneX) {
      dx = 0;
    }
    if (dy.abs() < axisDeadZoneY) {
      dy = 0;
    }

    if (dx.abs() < deadZone && dy.abs() < deadZone) {
      return;
    }

    final double clampedDx = math.max(-26.0, math.min(26.0, dx));
    final double clampedDy = math.max(-26.0, math.min(26.0, dy));

    _cursorDeltaController.add(Offset(clampedDx, clampedDy));
  }

  void stopGyroscope() {
    _gyroSubscription?.cancel();
    _accelerometerSubscription?.cancel();
    _gyroSubscription = null;
    _accelerometerSubscription = null;
    _accelX = 0;
    _accelY = 0;
    _accelBaselineX = 0;
    _accelBaselineY = 0;
    _baselineSumX = 0;
    _baselineSumY = 0;
    _baselineCount = 0;
    _filteredAccelX = 0;
    _filteredAccelY = 0;
  }

  Future<void> dispose() async {
    stopGyroscope();
    if (!_cursorDeltaController.isClosed) {
      await _cursorDeltaController.close();
    }
  }
}
