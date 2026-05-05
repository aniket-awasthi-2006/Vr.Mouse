import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/bluetooth_service.dart';
import '../services/camera_service.dart';
import '../services/sensor_service.dart';
import '../widgets/controller_view.dart';
import '../widgets/keyboard_view.dart';
import '../widgets/mouse_pad.dart';
import '../widgets/pointer_view.dart';
import '../widgets/trackpad_view.dart';

enum ControllerMode { keyboard, mouse, trackpad, pointer, controller }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const int _hidKeyLeft = 0x50;
  static const int _hidKeyRight = 0x4F;
  static const int _hidKeyUp = 0x52;
  static const int _hidKeyDown = 0x51;
  static const int _hidModifierLeftAlt = 0x04;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _drawerScrollController = ScrollController();
  final BluetoothService _bluetoothService = BluetoothService();
  final SensorService _sensorService = SensorService();
  final CameraService _cameraService = CameraService();

  StreamSubscription<Offset>? _gyroSubscription;
  StreamSubscription<Offset>? _cameraMotionSubscription;

  ControllerMode _mode = ControllerMode.mouse;
  bool _isConnected = false;
  bool _isConnecting = false;
  bool _showDrawerTopHollow = false;
  bool _showDrawerBottomHollow = true;
  int _buttonState = 0;
  double _pendingMotionDx = 0;
  double _pendingMotionDy = 0;
  double _sensitivity = 1.00;
  bool _pipelinesSuspendedByLifecycle = false;
  String _statusMessage =
      'Open settings (top-left), select a mode, and connect to a paired PC.';

  DateTime _lastMouseDispatch = DateTime.fromMillisecondsSinceEpoch(0);

  bool get _isLeftPressed =>
      (_buttonState & BluetoothService.leftButtonMask) ==
      BluetoothService.leftButtonMask;
  bool get _isRightPressed =>
      (_buttonState & BluetoothService.rightButtonMask) ==
      BluetoothService.rightButtonMask;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _drawerScrollController.addListener(_updateDrawerHollowState);
    unawaited(_applyOrientationForMode(_mode));
    unawaited(_configurePipelinesForMode(_mode));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateDrawerHollowState();
      // Try a single auto-connect on app open for convenience.
      // Delay slightly so the UI and orientation settle first.
      Future<void>.delayed(const Duration(milliseconds: 220), () {
        if (!_isConnected && !_isConnecting) {
          unawaited(_connectToHost());
        }
      });
    });
  }

  Future<void> _applyOrientationForMode(ControllerMode mode) async {
    // Use a single explicit orientation per app mode so device rotation
    // (physical turning) does not flip between left/right or up/down.
    if (mode == ControllerMode.keyboard || mode == ControllerMode.controller) {
      await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
      ]);
      return;
    }

    // All other modes fixed to portrait-up only.
    await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]);
  }

  Future<void> _configurePipelinesForMode(ControllerMode mode) async {
    if (_pipelinesSuspendedByLifecycle) {
      await _stopMotionPipelines();
      return;
    }

    if (mode == ControllerMode.pointer) {
      await _startPointerModePipelines();
    } else if (mode == ControllerMode.mouse) {
      await _startMouseModePipelines();
    } else {
      await _stopMotionPipelines();
    }
  }

  Future<void> _startPointerModePipelines() async {
    _pendingMotionDx = 0;
    _pendingMotionDy = 0;
    _sensorService.startGyroscope();
    await _gyroSubscription?.cancel();
    _gyroSubscription = _sensorService.cursorDeltaStream.listen(_onMotionDelta);
    // Pointer mode is an "air mouse" — use the gyroscope (and accelerometer)
    // to drive cursor movement. We intentionally avoid the camera here to
    // provide low-latency orientation-based control.
    await _cameraMotionSubscription?.cancel();
    _cameraMotionSubscription = null;
    try {
      await _cameraService.stopImageStream();
      await _cameraService.setTorchEnabled(false);
    } catch (_) {
      // Ignore failures when camera wasn't running.
    }
  }

  Future<void> _startMouseModePipelines() async {
    _pendingMotionDx = 0;
    _pendingMotionDy = 0;
    _sensorService.stopGyroscope();
    await _gyroSubscription?.cancel();
    _gyroSubscription = null;
    await _cameraMotionSubscription?.cancel();
    _cameraMotionSubscription = null;

    try {
      await _cameraService.initializeRearCamera();
      await _cameraService.startImageStream();
      await _cameraService.setTorchEnabled(true);

      _cameraMotionSubscription = _cameraService.motionDeltaStream.listen(
        _onMotionDelta,
      );
    } on CameraException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _statusMessage =
            'Mouse camera init failed: ${error.description ?? error.code}.';
      });
    }
  }

  Future<void> _stopMotionPipelines() async {
    await _gyroSubscription?.cancel();
    _gyroSubscription = null;
    await _cameraMotionSubscription?.cancel();
    _cameraMotionSubscription = null;
    await _cameraService.stopImageStream();
    _sensorService.stopGyroscope();
    await _cameraService.setTorchEnabled(false);
    _pendingMotionDx = 0;
    _pendingMotionDy = 0;
  }

  void _onMotionDelta(Offset delta) {
    if (_mode != ControllerMode.pointer && _mode != ControllerMode.mouse) {
      return;
    }

    // Scale input by user sensitivity, then apply axis mapping. Scaling here
    // affects both pointer and camera-based mouse modes.
    final Offset scaled = delta * _sensitivity;

    // Some sensors/camera processing produce (dx,dy) in a coordinate
    // space that is swapped for the 'mouse' mode on our target devices.
    // Keep pointer mode unchanged but swap axes for mouse mode to ensure
    // horizontal and vertical movement map correctly to X/Y cursor deltas.
    if (_mode == ControllerMode.mouse) {
      _pendingMotionDx += scaled.dy;
      _pendingMotionDy += scaled.dx;
    } else {
      // Keep hover state stable in pointer mode by filtering tiny vertical
      // noise that can appear while the phone is held still.
      final double stabilizedDx = scaled.dx.abs() < 0.06 ? 0.0 : scaled.dx;
      final double stabilizedDy = scaled.dy.abs() < 0.14 ? 0.0 : scaled.dy;
      _pendingMotionDx += stabilizedDx;
      _pendingMotionDy += stabilizedDy;
    }

    final int dx = _pendingMotionDx.truncate();
    final int dy = _pendingMotionDy.truncate();
    if (dx == 0 && dy == 0) {
      return;
    }

    _pendingMotionDx -= dx;
    _pendingMotionDy -= dy;
    _dispatchMouse(dx: dx, dy: dy);
  }

  Future<void> _dispatchMouse({
    int dx = 0,
    int dy = 0,
    int wheel = 0,
    int? buttons,
    bool force = false,
  }) async {
    if (!_isConnected) {
      return;
    }

    final int resolvedButtons = buttons ?? _buttonState;
    if (!force && dx == 0 && dy == 0 && wheel == 0) {
      return;
    }

    final DateTime now = DateTime.now();
    if (!force &&
        wheel == 0 &&
        now.difference(_lastMouseDispatch).inMilliseconds < 8) {
      return;
    }
    _lastMouseDispatch = now;

    try {
      await _bluetoothService.sendMouse(
        dx: dx,
        dy: dy,
        buttons: resolvedButtons,
        wheel: wheel,
      );
    } on PlatformException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isConnected = false;
        _statusMessage =
            'Input transmission failed [${error.code}]: ${error.message ?? 'Unknown error'}';
      });
    }
  }

  Future<void> _setButtonPressed(int mask, bool pressed) async {
    final int nextState = pressed
        ? (_buttonState | mask)
        : (_buttonState & ~mask);
    if (nextState == _buttonState) {
      return;
    }

    setState(() {
      _buttonState = nextState;
    });
    await _dispatchMouse(buttons: _buttonState, force: true);
  }

  Future<void> _dispatchInvertedScroll(int tick) async {
    await _dispatchMouse(wheel: -tick);
  }

  Future<void> _dispatchNormalScroll(int tick) async {
    await _dispatchMouse(wheel: tick);
  }

  Future<void> _releaseAllButtons() async {
    if (_buttonState == 0) {
      return;
    }
    setState(() {
      _buttonState = 0;
    });
    await _dispatchMouse(buttons: 0, force: true);
  }

  Future<void> _pulseClick(int mask, {int repeat = 1}) async {
    for (int i = 0; i < repeat; i++) {
      await _dispatchMouse(buttons: mask, force: true);
      await Future<void>.delayed(const Duration(milliseconds: 28));
      await _dispatchMouse(buttons: 0, force: true);
      if (i < repeat - 1) {
        await Future<void>.delayed(const Duration(milliseconds: 58));
      }
    }
  }

  Future<void> _calibrateSensors() async {
    if (!mounted) return;
    setState(() {
      _statusMessage = 'Calibrating sensors...';
    });

    _pendingMotionDx = 0;
    _pendingMotionDy = 0;

    try {
      _sensorService.stopGyroscope();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      _sensorService.startGyroscope();
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Calibration complete.';
      });
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (!mounted) return;
      setState(() {
        _statusMessage = _modeDescription(_mode);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Calibration failed.';
      });
    }
  }

  Future<void> _onKeyboardKeyEvent(
    int keyCode,
    bool keyDown,
    int modifiers,
  ) async {
    if (!_isConnected) {
      return;
    }

    try {
      await _bluetoothService.sendKeyboard(
        keyCode: keyCode,
        keyDown: keyDown,
        modifiers: modifiers,
      );
    } on PlatformException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _statusMessage =
            'Keyboard send failed [${error.code}]: ${error.message ?? 'Unknown error'}';
      });
    }
  }

  Future<void> _pulseKey(int keyCode, {int modifiers = 0}) async {
    await _onKeyboardKeyEvent(keyCode, true, modifiers);
    await Future<void>.delayed(const Duration(milliseconds: 22));
    await _onKeyboardKeyEvent(keyCode, false, modifiers);
  }

  Future<void> _handlePointerCommand(PointerCommand command) async {
    switch (command) {
      case PointerCommand.up:
        await _pulseKey(_hidKeyUp);
        return;
      case PointerCommand.down:
        await _pulseKey(_hidKeyDown);
        return;
      case PointerCommand.left:
        await _pulseKey(_hidKeyLeft);
        return;
      case PointerCommand.right:
        await _pulseKey(_hidKeyRight);
        return;
      case PointerCommand.back:
        // Typical "go back" shortcut in many desktop apps/browsers.
        await _pulseKey(_hidKeyLeft, modifiers: _hidModifierLeftAlt);
        return;
      case PointerCommand.forward:
        // Typical "go forward" shortcut in many desktop apps/browsers.
        await _pulseKey(_hidKeyRight, modifiers: _hidModifierLeftAlt);
        return;
    }
  }

  void _onControllerDigitalChanged(ControllerDigital control, bool pressed) {
    // Controller D-pad input - map to arrow keys or other commands
    if (!_isConnected || !pressed) {
      return;
    }
    unawaited(switch (control) {
      ControllerDigital.up => _pulseKey(_hidKeyUp),
      ControllerDigital.down => _pulseKey(_hidKeyDown),
      ControllerDigital.left => _pulseKey(_hidKeyLeft),
      ControllerDigital.right => _pulseKey(_hidKeyRight),
      ControllerDigital.l1 => _pulseClick(BluetoothService.leftButtonMask),
      ControllerDigital.r1 => _pulseClick(BluetoothService.rightButtonMask),
    });
  }

  void _onControllerActionTap(ControllerAction action) {
    // Controller action buttons (A, B, X, Y, etc.)
    if (!_isConnected) {
      return;
    }
    // Placeholder for action handling
  }

  Future<void> _connectToHost() async {
    if (_isConnecting) {
      return;
    }

    setState(() {
      _isConnecting = true;
      _statusMessage = 'Connecting to paired host...';
    });

    try {
      final bool connected = await _bluetoothService.connectToHost();
      if (!mounted) {
        return;
      }
      setState(() {
        _isConnected = connected;
        _statusMessage = connected
            ? 'Connected. ${_modeTitle(_mode)} mode is active.'
            : 'No paired host found. Pair your PC first, then connect again.';
      });
    } on PlatformException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isConnected = false;
        _statusMessage =
            'Connection failed [${error.code}]: ${error.message ?? 'Unknown error'}';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isConnecting = false;
        });
      }
    }
  }

  Future<void> _setMode(ControllerMode mode) async {
    if (_mode == mode) {
      return;
    }

    await _releaseAllButtons();

    final bool wasLandscape =
        _mode == ControllerMode.keyboard || _mode == ControllerMode.controller;
    final bool willBeLandscape =
        mode == ControllerMode.keyboard || mode == ControllerMode.controller;

    // Apply orientation first so the UI switches after rotation settles.
    await _applyOrientationForMode(mode);

    // If switching between portrait/landscape, give the OS a moment for the rotation.
    if (wasLandscape != willBeLandscape) {
      await Future<void>.delayed(const Duration(milliseconds: 420));
    }

    if (!mounted) return;

    setState(() {
      _mode = mode;
      _statusMessage = _modeDescription(mode);
    });

    await _configurePipelinesForMode(mode);
  }

  String _modeTitle(ControllerMode mode) {
    switch (mode) {
      case ControllerMode.keyboard:
        return 'Keyboard';
      case ControllerMode.mouse:
        return 'Mouse';
      case ControllerMode.trackpad:
        return 'Trackpad';
      case ControllerMode.pointer:
        return 'Pointer';
      case ControllerMode.controller:
        return 'Controller';
    }
  }

  String _modeDescription(ControllerMode mode) {
    switch (mode) {
      case ControllerMode.keyboard:
        return 'Keyboard mode enabled in landscape.';
      case ControllerMode.mouse:
        return 'Mouse mode enabled with click buttons and scroll swipe.';
      case ControllerMode.trackpad:
        return 'Trackpad mode enabled with laptop-style gestures.';
      case ControllerMode.pointer:
        return 'Pointer mode enabled: move phone in air or use direction controls.';
      case ControllerMode.controller:
        return 'Controller mode enabled with D-pad and action buttons.';
    }
  }

  void _updateDrawerHollowState() {
    if (!_drawerScrollController.hasClients) {
      return;
    }

    final ScrollPosition position = _drawerScrollController.position;
    final bool top = position.pixels > 1;
    final bool bottom = position.pixels < (position.maxScrollExtent - 1);

    if (top == _showDrawerTopHollow && bottom == _showDrawerBottomHollow) {
      return;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _showDrawerTopHollow = top;
      _showDrawerBottomHollow = bottom;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (_pipelinesSuspendedByLifecycle) {
          _pipelinesSuspendedByLifecycle = false;
          unawaited(_configurePipelinesForMode(_mode));
        }
        return;
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        _pipelinesSuspendedByLifecycle = true;
        unawaited(_stopMotionPipelines());
        return;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _drawerScrollController.removeListener(_updateDrawerHollowState);
    _drawerScrollController.dispose();
    _gyroSubscription?.cancel();
    _cameraMotionSubscription?.cancel();
    unawaited(_stopMotionPipelines());
    unawaited(_sensorService.dispose());
    unawaited(_cameraService.dispose());
    unawaited(
      SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
        DeviceOrientation.portraitUp,
      ]),
    );
    super.dispose();
  }

  BoxDecoration _skeuoPanel({bool inset = false, double radius = 20}) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        colors: inset
            ? const <Color>[Color(0xFF0F0F0F), Color(0xFF050505)]
            : const <Color>[Color(0xFF272727), Color(0xFF101010)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: const Color(0xFF353535), width: 1.2),
      boxShadow: <BoxShadow>[
        const BoxShadow(
          color: Colors.black87,
          offset: Offset(8, 8),
          blurRadius: 18,
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: inset ? 0.03 : 0.09),
          offset: const Offset(-3, -3),
          blurRadius: 10,
        ),
      ],
    );
  }

  BoxDecoration _sidebarSectionDecoration({double radius = 16}) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: const LinearGradient(
        colors: <Color>[Color(0xFF171717), Color(0xFF0A0A0A)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: const Color(0xFF2E2E2E), width: 1.1),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.55),
          offset: const Offset(2, 3),
          blurRadius: 8,
          spreadRadius: 0.4,
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.05),
          offset: const Offset(-1, -1),
          blurRadius: 3,
        ),
      ],
    );
  }

  Widget _buildDrawerHollowEdge({required bool top}) {
    return IgnorePointer(
      child: Container(
        height: 26,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: const <Color>[Color(0xDD030303), Color(0x00030303)],
          ),
        ),
      ),
    );
  }

  Widget _buildModeOption(
    BuildContext context,
    ControllerMode mode, {
    required IconData icon,
    required String label,
  }) {
    final bool selected = _mode == mode;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        // Close the drawer first, then switch mode for a smoother UX.
        Navigator.of(context).pop();
        await _setMode(mode);
      },
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            colors: selected
                ? const <Color>[Color(0xFF4B4B4B), Color(0xFF232323)]
                : const <Color>[Color(0xFF2A2A2A), Color(0xFF131313)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: selected ? const Color(0xFF9A9A9A) : const Color(0xFF444444),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: selected ? 0.5 : 0.35),
              offset: const Offset(2, 2),
              blurRadius: 4,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 17,
              color: selected ? Colors.white : Colors.white70,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsDrawer(BuildContext context) {
    return Drawer(
      backgroundColor: Colors.transparent,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return Container(
              margin: const EdgeInsets.fromLTRB(10, 6, 6, 10),
              decoration: _skeuoPanel(),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: Scrollbar(
                      controller: _drawerScrollController,
                      thickness: 4,
                      radius: const Radius.circular(12),
                      child: SingleChildScrollView(
                        controller: _drawerScrollController,
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight - 26,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  const Icon(
                                    Icons.settings_rounded,
                                    color: Colors.white70,
                                  ),
                                  const SizedBox(width: 10),
                                  const Text(
                                    'Settings',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: _sidebarSectionDecoration(),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: <Widget>[
                                    _buildModeOption(
                                      context,
                                      ControllerMode.keyboard,
                                      icon: Icons.keyboard_rounded,
                                      label: 'Keyboard',
                                    ),
                                    _buildModeOption(
                                      context,
                                      ControllerMode.mouse,
                                      icon: Icons.mouse_rounded,
                                      label: 'Mouse',
                                    ),
                                    _buildModeOption(
                                      context,
                                      ControllerMode.trackpad,
                                      icon: Icons.touch_app_rounded,
                                      label: 'Trackpad',
                                    ),
                                    _buildModeOption(
                                      context,
                                      ControllerMode.pointer,
                                      icon: Icons.air_rounded,
                                      label: 'Pointer',
                                    ),
                                    _buildModeOption(
                                      context,
                                      ControllerMode.controller,
                                      icon: Icons.videogame_asset_rounded,
                                      label: 'Controller',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: _sidebarSectionDecoration(),
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      _isConnected
                                          ? Icons.check_circle_rounded
                                          : Icons.error_outline_rounded,
                                      color: _isConnected
                                          ? Colors.greenAccent
                                          : Colors.orangeAccent,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _isConnected
                                          ? 'Connected'
                                          : 'Disconnected',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: _isConnecting
                                      ? null
                                      : _connectToHost,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF2C2C2C),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                  ),
                                  icon: _isConnecting
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.bluetooth_searching_rounded,
                                        ),
                                  label: Text(
                                    _isConnecting
                                        ? 'Connecting...'
                                        : 'Connect Host',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: _sidebarSectionDecoration(),
                                child: Text(
                                  _modeDescription(_mode),
                                  style: const TextStyle(color: Colors.white60),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: _sidebarSectionDecoration(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Row(
                                      children: <Widget>[
                                        const Expanded(
                                          child: Text(
                                            'Motion Sensitivity',
                                            style: TextStyle(
                                              color: Colors.white70,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${_sensitivity.toStringAsFixed(2)}x',
                                          style: const TextStyle(
                                            color: Colors.white60,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Slider(
                                      value: _sensitivity,
                                      min: 0.4,
                                      max: 3.0,
                                      divisions: 26,
                                      label:
                                          '${_sensitivity.toStringAsFixed(2)}x',
                                      onChanged: (double v) {
                                        setState(() {
                                          _sensitivity = v;
                                        });
                                      },
                                    ),
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton(
                                        onPressed: _calibrateSensors,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xFF2C2C2C,
                                          ),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 14,
                                          ),
                                        ),
                                        child: const Text(
                                          'Calibrate Air Mouse',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Virtual Mouse Controller',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_showDrawerTopHollow)
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: SizedBox(
                          height: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: Color(0xFF343434)),
                          ),
                        ),
                      ),
                    ),
                  if (_showDrawerTopHollow)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: _buildDrawerHollowEdge(top: true),
                    ),
                  if (_showDrawerBottomHollow)
                    const Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: SizedBox(
                          height: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: Color(0xFF050505)),
                          ),
                        ),
                      ),
                    ),
                  if (_showDrawerBottomHollow)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: _buildDrawerHollowEdge(top: false),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildActiveView() {
    switch (_mode) {
      case ControllerMode.keyboard:
        return KeyboardView(
          key: const ValueKey<String>('keyboard-view'),
          enabled: _isConnected,
          onKeyEvent: _onKeyboardKeyEvent,
        );
      case ControllerMode.mouse:
        return MousePad(
          key: const ValueKey<String>('mouse-view'),
          helperText: 'Standard mouse controls',
          isLeftPressed: _isLeftPressed,
          isRightPressed: _isRightPressed,
          onScrollTick: _dispatchNormalScroll,
          onLeftButtonChanged: (bool pressed) =>
              _setButtonPressed(BluetoothService.leftButtonMask, pressed),
          onRightButtonChanged: (bool pressed) =>
              _setButtonPressed(BluetoothService.rightButtonMask, pressed),
        );
      case ControllerMode.trackpad:
        return TrackpadView(
          key: const ValueKey<String>('trackpad-view'),
          isLeftDragging: _isLeftPressed,
          onMove: (int dx, int dy) => _dispatchMouse(dx: dx, dy: dy),
          onScrollTick: _dispatchInvertedScroll,
          onLeftClick: () => _pulseClick(BluetoothService.leftButtonMask),
          onRightClick: () => _pulseClick(BluetoothService.rightButtonMask),
          onLeftDragHoldChanged: (bool pressed) =>
              _setButtonPressed(BluetoothService.leftButtonMask, pressed),
        );
      case ControllerMode.pointer:
        return PointerView(
          key: const ValueKey<String>('pointer-view'),
          isLeftPressed: _isLeftPressed,
          isRightPressed: _isRightPressed,
          onCommand: _handlePointerCommand,
          onLeftButtonChanged: (bool pressed) =>
              _setButtonPressed(BluetoothService.leftButtonMask, pressed),
          onRightButtonChanged: (bool pressed) =>
              _setButtonPressed(BluetoothService.rightButtonMask, pressed),
        );
      case ControllerMode.controller:
        return ControllerView(
          key: const ValueKey<String>('controller-view'),
          enabled: _isConnected,
          onDigitalChanged: _onControllerDigitalChanged,
          onActionTap: _onControllerActionTap,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFF030303),
      drawer: _buildSettingsDrawer(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.settings_rounded, color: Colors.white70),
          tooltip: 'Settings',
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        title: Text(
          _statusMessage,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white70,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Column(
            children: <Widget>[
              Expanded(
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeInOut,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 420),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder:
                        (Widget child, Animation<double> animation) {
                          final Animation<double> rotate =
                              Tween<double>(begin: -0.03, end: 0.0).animate(
                                CurvedAnimation(
                                  parent: animation,
                                  curve: Curves.easeOutBack,
                                ),
                              );
                          return FadeTransition(
                            opacity: animation,
                            child: RotationTransition(
                              turns: rotate,
                              child: ScaleTransition(
                                scale: Tween<double>(begin: 0.95, end: 1.0)
                                    .animate(
                                      CurvedAnimation(
                                        parent: animation,
                                        curve: Curves.easeOutBack,
                                      ),
                                    ),
                                child: child,
                              ),
                            ),
                          );
                        },
                    child: _buildActiveView(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
