package com.example.virtual_mouse

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.max

class MainActivity : FlutterFragmentActivity() {
    private companion object {
        private const val HID_CHANNEL = "bluetooth_hid"
        private const val CAMERA_CHANNEL = "camera_processing"
        private const val REQUEST_BLUETOOTH_PERMISSION = 1001
        private const val CONNECT_TIMEOUT_MS = 12_000L

        private const val REPORT_ID_MOUSE = 0x01
        private const val REPORT_ID_KEYBOARD = 0x02

        private val HID_DESCRIPTOR = byteArrayOf(
            // Mouse report (Report ID 1)
            0x05,
            0x01,
            0x09,
            0x02,
            0xA1.toByte(),
            0x01,
            0x85.toByte(),
            0x01,
            0x09,
            0x01,
            0xA1.toByte(),
            0x00,
            0x05,
            0x09,
            0x19,
            0x01,
            0x29,
            0x03,
            0x15,
            0x00,
            0x25,
            0x01,
            0x95.toByte(),
            0x03,
            0x75,
            0x01,
            0x81.toByte(),
            0x02,
            0x95.toByte(),
            0x01,
            0x75,
            0x05,
            0x81.toByte(),
            0x03,
            0x05,
            0x01,
            0x09,
            0x30,
            0x09,
            0x31,
            0x09,
            0x38,
            0x15,
            0x81.toByte(), // -127
            0x25,
            0x7F,
            0x75,
            0x08,
            0x95.toByte(),
            0x03,
            0x81.toByte(),
            0x06,
            0xC0.toByte(),
            0xC0.toByte(),

            // Keyboard report (Report ID 2)
            0x05,
            0x01,
            0x09,
            0x06,
            0xA1.toByte(),
            0x01,
            0x85.toByte(),
            0x02,
            0x05,
            0x07,
            0x19,
            0xE0.toByte(),
            0x29,
            0xE7.toByte(),
            0x15,
            0x00,
            0x25,
            0x01,
            0x75,
            0x01,
            0x95.toByte(),
            0x08,
            0x81.toByte(),
            0x02,
            0x95.toByte(),
            0x01,
            0x75,
            0x08,
            0x81.toByte(),
            0x03,
            0x95.toByte(),
            0x05,
            0x75,
            0x01,
            0x05,
            0x08,
            0x19,
            0x01,
            0x29,
            0x05,
            0x91.toByte(),
            0x02,
            0x95.toByte(),
            0x01,
            0x75,
            0x03,
            0x91.toByte(),
            0x03,
            0x95.toByte(),
            0x06,
            0x75,
            0x08,
            0x15,
            0x00,
            0x25,
            0x65,
            0x05,
            0x07,
            0x19,
            0x00,
            0x29,
            0x65,
            0x81.toByte(),
            0x00,
            0xC0.toByte(),
        )
    }

    private lateinit var bluetoothManager: BluetoothManager

    private var hidDevice: BluetoothHidDevice? = null
    private var hostDevice: BluetoothDevice? = null
    private var isHidRegistered: Boolean = false
    private var previousLumaFrame: ByteArray? = null
    private var pendingTargetHost: BluetoothDevice? = null
    private var pendingConnectResult: MethodChannel.Result? = null
    private var pendingConnectAddress: String? = null
    private var pendingConnectTimeout: Runnable? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private val hidServiceListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (profile == BluetoothProfile.HID_DEVICE) {
                hidDevice = proxy as BluetoothHidDevice
                continuePendingConnectFlow()
            }
        }

        override fun onServiceDisconnected(profile: Int) {
            if (profile == BluetoothProfile.HID_DEVICE) {
                hidDevice = null
                hostDevice = null
                isHidRegistered = false
                pendingTargetHost = null
                failPendingConnect(
                    code = "hid_disconnected",
                    message = "HID profile disconnected while connecting.",
                )
            }
        }
    }

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            isHidRegistered = registered
            if (!registered) {
                hostDevice = null
                pendingTargetHost = null
                failPendingConnect(
                    code = "hid_registration_failed",
                    message = "HID app registration failed or was revoked.",
                )
                return
            }

            continuePendingConnectFlow()
        }

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    hostDevice = device
                    val target = pendingTargetHost
                    if (target == null || target.address.equals(device.address, ignoreCase = true)) {
                        pendingTargetHost = null
                        completePendingConnect()
                    }
                }

                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (hostDevice?.address == device.address) {
                        hostDevice = null
                    }
                    val target = pendingTargetHost
                    if (target != null && target.address.equals(device.address, ignoreCase = true)) {
                        pendingTargetHost = null
                        failPendingConnect(
                            code = "connect_failed",
                            message = "Host rejected or dropped HID connection.",
                        )
                    }
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bluetoothManager = getSystemService(BluetoothManager::class.java)

        setupBluetoothChannel(flutterEngine)
        setupCameraProcessingChannel(flutterEngine)
        initializeHidProfile()
    }

    override fun onDestroy() {
        clearPendingConnectTimeout()
        if (::bluetoothManager.isInitialized) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && hasBluetoothConnectPermission()) {
                hidDevice?.unregisterApp()
            }
            bluetoothManager.adapter?.closeProfileProxy(
                BluetoothProfile.HID_DEVICE,
                hidDevice,
            )
        }
        hidDevice = null
        hostDevice = null
        isHidRegistered = false
        pendingTargetHost = null
        pendingConnectResult = null
        pendingConnectAddress = null
        super.onDestroy()
    }

    private fun setupBluetoothChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HID_CHANNEL)
            .setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                when (call.method) {
                    "connect", "connectToHost" -> handleConnect(call, result)
                    "sendMouse" -> handleSendMouse(call, result)
                    "sendKey", "sendKeyboard" -> handleSendKeyboard(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun setupCameraProcessingChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CAMERA_CHANNEL)
            .setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                when (call.method) {
                    "processFrame" -> {
                        val arguments = call.arguments as? Map<*, *>
                        val frame = arguments?.get("lumaSample") as? ByteArray
                        val width = (arguments?.get("width") as? Number)?.toInt() ?: 0
                        val height = (arguments?.get("height") as? Number)?.toInt() ?: 0
                        val sampleStep = (arguments?.get("sampleStep") as? Number)?.toInt() ?: 1

                        if (frame == null || width <= 0 || height <= 0) {
                            result.success(mapOf("dx" to 0, "dy" to 0))
                            return@setMethodCallHandler
                        }

                        result.success(
                            estimateFrameMotion(
                                frame = frame,
                                width = width,
                                height = height,
                                sampleStep = sampleStep,
                            ),
                        )
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun handleConnect(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            result.error(
                "unsupported",
                "Bluetooth HID device mode requires Android 9 (API 28) or higher.",
                null,
            )
            return
        }

        if (pendingConnectResult != null) {
            result.error(
                "busy",
                "A Bluetooth HID connection flow is already in progress.",
                null,
            )
            return
        }

        pendingConnectResult = result
        pendingConnectAddress = call.argument<String>("address")
        pendingTargetHost = null
        continuePendingConnectFlow()
    }

    private fun requestBluetoothPermissions() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return
        }

        ActivityCompat.requestPermissions(
            this,
            arrayOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_ADVERTISE,
                Manifest.permission.BLUETOOTH_SCAN,
            ),
            REQUEST_BLUETOOTH_PERMISSION,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        if (requestCode != REQUEST_BLUETOOTH_PERMISSION) {
            return
        }

        if (pendingConnectResult == null) {
            return
        }

        val granted = grantResults.isNotEmpty() &&
            grantResults.all { permissionResult ->
                permissionResult == PackageManager.PERMISSION_GRANTED
            }

        if (!granted) {
            failPendingConnect(
                "permission_denied",
                "Bluetooth permissions were denied.",
            )
            return
        }

        continuePendingConnectFlow()
    }

    @SuppressLint("MissingPermission")
    private fun continuePendingConnectFlow() {
        if (pendingConnectResult == null) {
            return
        }

        if (!hasBluetoothPermissions()) {
            requestBluetoothPermissions()
            return
        }

        val adapter = bluetoothManager.adapter
        if (adapter == null) {
            failPendingConnect(
                code = "bluetooth_unavailable",
                message = "Bluetooth adapter is unavailable on this device.",
            )
            return
        }

        if (!adapter.isEnabled) {
            failPendingConnect(
                code = "bluetooth_off",
                message = "Enable Bluetooth on the phone and retry.",
            )
            return
        }

        if (hidDevice == null) {
            val profileRequested = initializeHidProfile()
            if (!profileRequested) {
                failPendingConnect(
                    code = "hid_profile_unavailable",
                    message = "Could not open HID profile. This phone may not support HID device mode.",
                )
                return
            }

            schedulePendingConnectTimeout(
                message = "Timed out waiting for Android HID profile service.",
            )
            return
        }

        if (!isHidRegistered) {
            val registrationStarted = ensureHidRegistered()
            if (!registrationStarted) {
                failPendingConnect(
                    code = "hid_registration_failed",
                    message = "Failed to register HID app profile.",
                )
                return
            }

            schedulePendingConnectTimeout(
                message = "Timed out waiting for HID app registration.",
            )
            return
        }

        connectToSelectedHost(adapter)
    }

    @SuppressLint("MissingPermission")
    private fun connectToSelectedHost(adapter: android.bluetooth.BluetoothAdapter) {
        if (pendingConnectResult == null) {
            return
        }

        if (pendingTargetHost != null) {
            schedulePendingConnectTimeout(
                message = "Timed out waiting for host HID connection.",
            )
            return
        }

        val bondedDevices = adapter.bondedDevices
        if (bondedDevices.isEmpty()) {
            failPendingConnect(
                code = "no_paired_hosts",
                message = "No paired Bluetooth host found. Pair your PC first.",
            )
            return
        }

        val requestedAddress = pendingConnectAddress
        val targetDevice = requestedAddress?.let { targetAddress ->
            bondedDevices.firstOrNull {
                it.address.equals(targetAddress, ignoreCase = true)
            }
        } ?: bondedDevices.firstOrNull {
            it.bluetoothClass?.majorDeviceClass == BluetoothClass.Device.Major.COMPUTER
        } ?: bondedDevices.first()

        val connectionRequested = hidDevice?.connect(targetDevice) ?: false
        if (!connectionRequested) {
            failPendingConnect(
                code = "connect_failed",
                message = "Failed to initiate HID connection to ${targetDevice.name ?: targetDevice.address}.",
            )
            return
        }

        pendingTargetHost = targetDevice
        schedulePendingConnectTimeout(
            message = "Timed out waiting for host acceptance.",
        )
    }

    private fun schedulePendingConnectTimeout(message: String) {
        clearPendingConnectTimeout()
        val timeoutRunnable = Runnable {
            failPendingConnect(
                code = "connect_timeout",
                message = message,
            )
        }
        pendingConnectTimeout = timeoutRunnable
        mainHandler.postDelayed(timeoutRunnable, CONNECT_TIMEOUT_MS)
    }

    private fun clearPendingConnectTimeout() {
        val timeoutRunnable = pendingConnectTimeout ?: return
        mainHandler.removeCallbacks(timeoutRunnable)
        pendingConnectTimeout = null
    }

    private fun completePendingConnect() {
        val callback = pendingConnectResult ?: return
        clearPendingConnectTimeout()
        pendingConnectResult = null
        pendingConnectAddress = null
        callback.success(true)
    }

    private fun failPendingConnect(code: String, message: String) {
        val callback = pendingConnectResult ?: return
        clearPendingConnectTimeout()
        pendingConnectResult = null
        pendingConnectAddress = null
        pendingTargetHost = null
        callback.error(code, message, null)
    }

    private fun handleSendMouse(call: MethodCall, result: MethodChannel.Result) {
        if (!canSendReports(result)) {
            return
        }

        val dx = (call.argument<Number>("dx") ?: 0).toInt()
        val dy = (call.argument<Number>("dy") ?: 0).toInt()
        val buttons = (
            call.argument<Number>("buttons")
                ?: call.argument<Number>("click")
                ?: 0
            ).toInt()
        val wheel = (call.argument<Number>("wheel") ?: 0).toInt()

        result.success(sendMouseReport(dx = dx, dy = dy, buttons = buttons, wheel = wheel))
    }

    private fun handleSendKeyboard(call: MethodCall, result: MethodChannel.Result) {
        if (!canSendReports(result)) {
            return
        }

        val keyCode = (call.argument<Number>("key") ?: 0).toInt()
        val keyDown = call.argument<Boolean>("down") ?: true
        val modifiers = (call.argument<Number>("modifiers") ?: 0).toInt()

        result.success(
            sendKeyboardReport(
                keyCode = keyCode,
                keyDown = keyDown,
                modifiers = modifiers,
            ),
        )
    }

    private fun canSendReports(result: MethodChannel.Result): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            result.error("unsupported", "HID reports require Android 9+.", null)
            return false
        }
        if (!hasBluetoothPermissions()) {
            result.error(
                "permission_denied",
                "BLUETOOTH_CONNECT, BLUETOOTH_ADVERTISE, and BLUETOOTH_SCAN permissions are required.",
                null,
            )
            return false
        }
        if (hidDevice == null || hostDevice == null) {
            result.error("not_connected", "No HID host is connected.", null)
            return false
        }
        return true
    }

    @SuppressLint("MissingPermission")
    private fun initializeHidProfile(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            return false
        }

        val adapter = bluetoothManager.adapter ?: return false
        if (!adapter.isEnabled || !hasBluetoothPermissions()) {
            return false
        }

        return adapter.getProfileProxy(this, hidServiceListener, BluetoothProfile.HID_DEVICE)
    }

    @SuppressLint("MissingPermission")
    private fun ensureHidRegistered(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            return false
        }
        if (!hasBluetoothPermissions()) {
            return false
        }

        if (isHidRegistered) {
            return true
        }

        val hid = hidDevice ?: return false
        val sdpSettings = BluetoothHidDeviceAppSdpSettings(
            "Virtual Bluetooth Controller",
            "Phone-based mouse and keyboard",
            "VirtualMouse",
            BluetoothHidDevice.SUBCLASS1_COMBO,
            HID_DESCRIPTOR,
        )

        return hid.registerApp(
            sdpSettings,
            null,
            null,
            ContextCompat.getMainExecutor(this),
            hidCallback,
        )
    }

    @SuppressLint("MissingPermission")
    private fun sendMouseReport(dx: Int, dy: Int, buttons: Int, wheel: Int): Boolean {
        val hid = hidDevice ?: return false
        val host = hostDevice ?: return false

        val report = byteArrayOf(
            (buttons and 0x07).toByte(),
            dx.coerceIn(-127, 127).toByte(),
            dy.coerceIn(-127, 127).toByte(),
            wheel.coerceIn(-127, 127).toByte(),
        )

        return hid.sendReport(host, REPORT_ID_MOUSE, report)
    }

    @SuppressLint("MissingPermission")
    private fun sendKeyboardReport(keyCode: Int, keyDown: Boolean, modifiers: Int): Boolean {
        val hid = hidDevice ?: return false
        val host = hostDevice ?: return false

        val report = ByteArray(8)
        report[0] = (modifiers and 0xFF).toByte()
        if (keyDown) {
            report[2] = keyCode.coerceIn(0, 101).toByte()
        }

        return hid.sendReport(host, REPORT_ID_KEYBOARD, report)
    }

    private fun hasBluetoothPermissions(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return true
        }

        val hasConnect = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.BLUETOOTH_CONNECT,
        ) == PackageManager.PERMISSION_GRANTED
        val hasAdvertise = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.BLUETOOTH_ADVERTISE,
        ) == PackageManager.PERMISSION_GRANTED
        val hasScan = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.BLUETOOTH_SCAN,
        ) == PackageManager.PERMISSION_GRANTED

        return hasConnect && hasAdvertise && hasScan
    }

    private fun hasBluetoothConnectPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return true
        }

        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.BLUETOOTH_CONNECT,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun estimateFrameMotion(
        frame: ByteArray,
        width: Int,
        height: Int,
        sampleStep: Int,
    ): Map<String, Int> {
        val previousFrame = previousLumaFrame
        previousLumaFrame = frame

        if (previousFrame == null || previousFrame.size != frame.size || frame.isEmpty()) {
            return mapOf("dx" to 0, "dy" to 0)
        }

        val effectiveStep = max(1, sampleStep)
        val sampleWidth = max(1, width / effectiveStep)
        val sampleHeight = max(1, height / effectiveStep)
        val validLength = minOf(frame.size, previousFrame.size, sampleWidth * sampleHeight)

        if (validLength <= 0) {
            return mapOf("dx" to 0, "dy" to 0)
        }

        var weightedX = 0L
        var weightedY = 0L

        val centerX = sampleWidth / 2
        val centerY = sampleHeight / 2

        for (index in 0 until validLength) {
            val x = index % sampleWidth
            val y = index / sampleWidth
            val currentValue = frame[index].toInt() and 0xFF
            val previousValue = previousFrame[index].toInt() and 0xFF
            val delta = currentValue - previousValue

            weightedX += delta.toLong() * (x - centerX)
            weightedY += delta.toLong() * (y - centerY)
        }

        val dx = (weightedX / 180_000L).toInt().coerceIn(-18, 18)
        val dy = (weightedY / 180_000L).toInt().coerceIn(-18, 18)

        return mapOf("dx" to dx, "dy" to dy)
    }
}
