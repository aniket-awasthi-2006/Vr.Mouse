import 'package:flutter/services.dart';

class BluetoothService {
  static const int leftButtonMask = 0x01;
  static const int rightButtonMask = 0x02;

  final MethodChannel _channel = const MethodChannel('bluetooth_hid');

  Future<bool> connectToHost({String? address}) async {
    final bool? connected = await _channel.invokeMethod<bool>(
      'connect',
      <String, Object?>{'address': address},
    );
    return connected ?? false;
  }

  Future<void> sendMouse({
    int dx = 0,
    int dy = 0,
    int buttons = 0,
    int wheel = 0,
  }) async {
    await _channel.invokeMethod<void>('sendMouse', <String, Object>{
      'dx': _clampDelta(dx),
      'dy': _clampDelta(dy),
      'buttons': buttons & 0x07,
      'wheel': _clampDelta(wheel),
    });
  }

  Future<void> sendKeyboard({
    required int keyCode,
    required bool keyDown,
    int modifiers = 0,
  }) async {
    await _channel.invokeMethod<void>('sendKey', <String, Object>{
      'key': keyCode,
      'down': keyDown,
      'modifiers': modifiers & 0xFF,
    });
  }

  int _clampDelta(int value) => value.clamp(-127, 127).toInt();
}
