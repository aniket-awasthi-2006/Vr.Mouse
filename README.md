# Virtual Mouse Controller

A Flutter app that turns a phone into a Bluetooth HID input controller for a PC.

Android App: https://drive.google.com/file/d/1SujEWYmz0vkH51os1r-ZvGJbIFf1qDfZ/view?usp=sharing

## Overview
This project provides:
- Bluetooth HID mouse and keyboard reporting (Android native path)
- Multiple control modes: `Mouse`, `Trackpad`, `Pointer (Air Mouse)`, `Keyboard`, `Controller`
- Camera-based motion tracking for cursor control
- Gyroscope + accelerometer based air-mouse control
- Dark skeuomorphic interface with settings drawer and sensitivity tuning

Note: biometric authentication has been removed. The app opens directly to `HomeScreen`.

## Technologies Used

### Framework and Language
- `Flutter`
- `Dart`

### Flutter Packages
- `camera`: rear camera initialization and image stream for motion estimation
- `sensors_plus`: gyroscope and user accelerometer streams for pointer mode
- `torch_light`: flashlight fallback control for mouse mode tracking conditions
- `flutter/services` (`MethodChannel`): Flutter-native bridge for HID and frame processing

### Native Android
- `Kotlin`
- `BluetoothHidDevice` APIs for HID registration, host connection, and report sending

### Tooling
- `flutter_lints`
- `flutter_launcher_icons`
- Android Gradle + Kotlin build toolchain

## Project Report

### 1. Objective
Build a mobile controller app that allows a phone to operate a computer as a Bluetooth mouse and keyboard with low-latency motion input and mode-based controls.

### 2. Implemented Features
- `Mouse Mode`
  - Camera-driven cursor movement
  - Left/right hold click buttons
  - Scroll support
- `Trackpad Mode`
  - Single-finger move
  - Multi-gesture click/drag/scroll interactions
- `Pointer (Air Mouse) Mode`
  - Gyroscope + accelerometer fusion
  - Directional command controls and navigation shortcuts
- `Keyboard Mode`
  - Custom keyboard UI
  - HID key press/release reporting
- `Controller Mode`
  - D-pad + action/shoulder button style layout
  - Keyboard/mouse action mapping hooks

### 3. Architecture

```text
lib/
  main.dart                       // App bootstrap (direct HomeScreen launch)
  screens/
    home_screen.dart              // Mode orchestration, pipelines, lifecycle handling
  services/
    bluetooth_service.dart        // HID method channel client
    camera_service.dart           // Camera stream, processing, motion output
    sensor_service.dart           // Sensor fusion and cursor deltas
  widgets/
    mouse_pad.dart
    trackpad_view.dart
    pointer_view.dart
    keyboard_view.dart
    controller_view.dart
android/
  app/src/main/kotlin/.../MainActivity.kt   // HID + native frame processing channel
ios/
  Runner/...                                   // iOS app scaffold and permissions
```

### 4. Data and Control Flow
1. User selects a mode from settings.
2. `HomeScreen` starts only the required input pipeline for that mode.
3. Motion/gesture input is converted to HID events.
4. Events are sent over Bluetooth HID to the paired host.
5. Lifecycle transitions pause/resume pipelines safely.

### 5. Native Channels
- `bluetooth_hid`
  - `connect` / `connectToHost`
  - `sendMouse`
  - `sendKey` / `sendKeyboard`
- `camera_processing`
  - `processFrame`

### 6. Key Engineering Notes
- Added motion smoothing, dead-zones, and axis stabilization for better pointer control.
- Added lifecycle-safe teardown/restart of camera/sensor pipelines to prevent renderer/JNI teardown race crashes.
- Controller digital input was adjusted to trigger on press events (not release) to avoid duplicate actions.

### 7. Platform Configuration Summary

#### Android
- Permissions: `CAMERA`, `VIBRATE`, `BLUETOOTH*` (`CONNECT`, `ADVERTISE`, `SCAN`, legacy flags)
- Features: Bluetooth, camera, optional flash/gyro/accelerometer

#### iOS
- Bluetooth and camera usage descriptions
- Bluetooth background modes (`bluetooth-central`, `bluetooth-peripheral`)

### 8. Build and Run
```bash
flutter pub get
flutter analyze
flutter run
```

Debug APK:
```bash
flutter build apk --debug
```

### 9. Usage Flow
1. Launch app.
2. Open settings drawer and choose mode.
3. Connect to paired host.
4. Use selected mode controls to operate the PC.

### 10. Current Limitations
- HID support depends on device/vendor implementation.
- Some OEM system logs may appear in `adb logcat` and are unrelated to app crashes.
- iOS support is scaffolded and does not match Android HID capability.

### 11. Future Improvements
- Explicit host picker UI for bonded devices
- Per-mode sensitivity profiles
- Expanded controller action mapping presets
- Additional integration and device compatibility testing
