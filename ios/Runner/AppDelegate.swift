import CoreBluetooth
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let bluetoothHidManager = BluetoothHidManagerIOS()
  private let cameraFrameProcessor = CameraFrameProcessorIOS()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()

    let bluetoothChannel = FlutterMethodChannel(
      name: "bluetooth_hid",
      binaryMessenger: messenger
    )
    bluetoothChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(
          FlutterError(
            code: "app_delegate_unavailable",
            message: "AppDelegate unavailable",
            details: nil
          )
        )
        return
      }
      self.handleBluetoothMethod(call: call, result: result)
    }

    let cameraChannel = FlutterMethodChannel(
      name: "camera_processing",
      binaryMessenger: messenger
    )
    cameraChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(["dx": 0, "dy": 0])
        return
      }
      self.handleCameraMethod(call: call, result: result)
    }
  }

  private func handleBluetoothMethod(call: FlutterMethodCall, result: FlutterResult) {
    let args = call.arguments as? [String: Any]

    switch call.method {
    case "connect", "connectToHost":
      result(bluetoothHidManager.connectToHost())
    case "sendMouse":
      let dx = intValue(from: args, key: "dx")
      let dy = intValue(from: args, key: "dy")
      let buttons = intValue(from: args, key: "buttons", fallback: intValue(from: args, key: "click"))
      let wheel = intValue(from: args, key: "wheel")
      result(bluetoothHidManager.sendMouse(dx: dx, dy: dy, buttons: buttons, wheel: wheel))
    case "sendKey", "sendKeyboard":
      let keyCode = intValue(from: args, key: "key")
      let isKeyDown = (args?["down"] as? NSNumber)?.boolValue ?? true
      let modifiers = intValue(from: args, key: "modifiers")
      result(bluetoothHidManager.sendKey(keyCode: keyCode, isKeyDown: isKeyDown, modifiers: modifiers))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleCameraMethod(call: FlutterMethodCall, result: FlutterResult) {
    switch call.method {
    case "processFrame":
      let args = call.arguments as? [String: Any] ?? [:]
      result(cameraFrameProcessor.process(arguments: args))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func intValue(from args: [String: Any]?, key: String, fallback: Int = 0) -> Int {
    return (args?[key] as? NSNumber)?.intValue ?? fallback
  }
}

final class BluetoothHidManagerIOS: NSObject, CBPeripheralManagerDelegate {
  private var peripheralManager: CBPeripheralManager?
  private let queue = DispatchQueue(label: "com.virtualmouse.bluetooth.hid")
  private var canAdvertiseHid = false

  override init() {
    super.init()
    peripheralManager = CBPeripheralManager(delegate: self, queue: queue)
  }

  func connectToHost() -> Bool {
    guard canAdvertiseHid, let peripheralManager else {
      return false
    }

    if !peripheralManager.isAdvertising {
      peripheralManager.startAdvertising([
        CBAdvertisementDataLocalNameKey: "VirtualMouse",
        CBAdvertisementDataServiceUUIDsKey: [CBUUID(string: "1812")], // HID service UUID
      ])
    }

    return true
  }

  func sendMouse(dx: Int, dy: Int, buttons: Int, wheel: Int) -> Bool {
    guard canAdvertiseHid else {
      return false
    }

    // iOS does not expose a direct Classic Bluetooth HID host API for third-party apps.
    // This scaffold keeps method-channel flow functional while BLE HID profile wiring is added.
    _ = dx
    _ = dy
    _ = buttons
    _ = wheel
    return true
  }

  func sendKey(keyCode: Int, isKeyDown: Bool, modifiers: Int) -> Bool {
    guard canAdvertiseHid else {
      return false
    }

    _ = keyCode
    _ = isKeyDown
    _ = modifiers
    return true
  }

  func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
    canAdvertiseHid = peripheral.state == .poweredOn

    if canAdvertiseHid {
      let hidService = CBMutableService(type: CBUUID(string: "1812"), primary: true)
      hidService.characteristics = []
      peripheral.add(hidService)
    }
  }
}

final class CameraFrameProcessorIOS {
  private var previousFrame: [UInt8]?

  func process(arguments: [String: Any]) -> [String: Int] {
    guard let typedData = arguments["lumaSample"] as? FlutterStandardTypedData else {
      return ["dx": 0, "dy": 0]
    }

    let frame = [UInt8](typedData.data)
    defer { previousFrame = frame }

    guard let previousFrame, previousFrame.count == frame.count, !frame.isEmpty else {
      return ["dx": 0, "dy": 0]
    }

    let width = max(1, (arguments["width"] as? NSNumber)?.intValue ?? 1)
    let height = max(1, (arguments["height"] as? NSNumber)?.intValue ?? 1)
    let sampleStep = max(1, (arguments["sampleStep"] as? NSNumber)?.intValue ?? 1)

    let sampleWidth = max(1, width / sampleStep)
    let sampleHeight = max(1, height / sampleStep)
    let validLength = min(frame.count, min(previousFrame.count, sampleWidth * sampleHeight))

    if validLength <= 0 {
      return ["dx": 0, "dy": 0]
    }

    var weightedX: Int64 = 0
    var weightedY: Int64 = 0
    let centerX = sampleWidth / 2
    let centerY = sampleHeight / 2

    for index in 0..<validLength {
      let x = index % sampleWidth
      let y = index / sampleWidth
      let delta = Int(frame[index]) - Int(previousFrame[index])

      weightedX += Int64(delta * (x - centerX))
      weightedY += Int64(delta * (y - centerY))
    }

    let dx = max(-6, min(6, Int(weightedX / 500_000)))
    let dy = max(-6, min(6, Int(weightedY / 500_000)))

    return ["dx": dx, "dy": dy]
  }
}
