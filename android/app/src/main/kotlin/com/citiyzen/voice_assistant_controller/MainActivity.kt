// Declares package namespace matching AndroidManifest.xml
package com.citiyzen.voice_assistant_controller

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

// MainActivity hosts the Flutter engine and native Classic Bluetooth SPP bridge for HC-05 / HC-06.
class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.citiyzen.voice_assistant_controller/bluetooth"
        private const val REQUEST_BLUETOOTH_PERMISSIONS = 4102
        private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805f9b34fb")
    }

    private var methodChannel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor: ExecutorService = Executors.newCachedThreadPool()
    private val writeLock = Any()

    @Volatile
    private var activeSocket: BluetoothSocket? = null
    @Volatile
    private var inputStream: InputStream? = null
    @Volatile
    private var outputStream: OutputStream? = null
    @Volatile
    private var connectedDeviceName: String? = null
    @Volatile
    private var connectedDeviceAddress: String? = null
    @Volatile
    private var intentionalDisconnect = false

    private var pendingPermissionCallback: ((Boolean, String?) -> Unit)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        methodChannel = channel
        channel.setMethodCallHandler(::onMethodCall)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestPermissions" -> {
                ensureBluetoothPermissions { granted, errorMessage ->
                    if (granted) {
                        result.success(true)
                    } else {
                        result.error("PERMISSION_DENIED", errorMessage ?: "Bluetooth permission denied", null)
                    }
                }
            }

            "getPairedDevices" -> {
                ensureBluetoothPermissions { granted, errorMessage ->
                    if (!granted) {
                        result.error("PERMISSION_DENIED", errorMessage ?: "Bluetooth permission denied", null)
                        return@ensureBluetoothPermissions
                    }
                    handleGetPairedDevices(result)
                }
            }

            "connect" -> {
                val address = call.argument<String>("address")?.trim()
                if (address.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "Missing Bluetooth device MAC address.", null)
                    return
                }
                ensureBluetoothPermissions { granted, errorMessage ->
                    if (!granted) {
                        result.error("PERMISSION_DENIED", errorMessage ?: "Bluetooth permission denied", null)
                        return@ensureBluetoothPermissions
                    }
                    handleConnect(address, result)
                }
            }

            "send" -> {
                val payload = call.argument<String>("payload")
                if (payload == null) {
                    result.error("INVALID_ARGS", "Missing serial payload.", null)
                    return
                }
                handleSend(payload, result)
            }

            "disconnect" -> {
                closeConnection(notifyDart = false, reason = null)
                result.success(true)
            }

            "getConnectionStatus" -> {
                val isConnected = activeSocket?.isConnected == true && outputStream != null
                result.success(
                    mapOf(
                        "connected" to isConnected,
                        "name" to connectedDeviceName,
                        "address" to connectedDeviceAddress,
                        "sppUuid" to SPP_UUID.toString(),
                    )
                )
            }

            else -> result.notImplemented()
        }
    }

    private fun getBluetoothAdapter(): BluetoothAdapter? {
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        @Suppress("DEPRECATION")
        return manager?.adapter ?: BluetoothAdapter.getDefaultAdapter()
    }

    private fun requiredRuntimePermissions(): List<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            listOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_SCAN,
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            listOf(
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            )
        } else {
            emptyList()
        }
    }

    private fun hasMinimumBluetoothAccess(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BLUETOOTH_CONNECT
            ) == PackageManager.PERMISSION_GRANTED
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.ACCESS_FINE_LOCATION
            ) == PackageManager.PERMISSION_GRANTED ||
                ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.ACCESS_COARSE_LOCATION
                ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun hasScanPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BLUETOOTH_SCAN
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun ensureBluetoothPermissions(callback: (Boolean, String?) -> Unit) {
        val required = requiredRuntimePermissions()
        val missing = required.filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }

        if (missing.isEmpty() || hasMinimumBluetoothAccess() && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            callback(true, null)
            return
        }

        if (pendingPermissionCallback != null) {
            callback(false, "A Bluetooth permission prompt is already in progress.")
            return
        }

        pendingPermissionCallback = callback
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), REQUEST_BLUETOOTH_PERMISSIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_BLUETOOTH_PERMISSIONS) return

        val callback = pendingPermissionCallback ?: return
        pendingPermissionCallback = null

        if (hasMinimumBluetoothAccess()) {
            callback(true, null)
        } else {
            val detail = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                "Nearby devices (BLUETOOTH_CONNECT / BLUETOOTH_SCAN) permission is required."
            } else {
                "Location permission is required on Android 6-11 for Classic Bluetooth."
            }
            callback(false, detail)
        }
    }

    private fun isHcModuleName(name: String?): Boolean {
        if (name == null) return false
        val upper = name.uppercase(Locale.US)
        return upper.contains("HC-05") || upper.contains("HC-06")
    }

    @SuppressLint("MissingPermission")
    private fun handleGetPairedDevices(result: MethodChannel.Result) {
        val adapter = getBluetoothAdapter()
        if (adapter == null) {
            result.error("BLUETOOTH_UNAVAILABLE", "This device does not support Bluetooth.", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("BLUETOOTH_DISABLED", "Bluetooth is turned off. Please enable Bluetooth in Android settings.", null)
            return
        }

        try {
            val bonded: Set<BluetoothDevice> = adapter.bondedDevices ?: emptySet()
            // Include all bonded Classic/dual-mode/unknown devices (exclude pure BLE-only devices)
            // and sort HC-05 / HC-06 modules first so HC-06 is immediately visible and selectable.
            val devices = bonded
                .filter { device ->
                    device.type != BluetoothDevice.DEVICE_TYPE_LE || isHcModuleName(device.name)
                }
                .map { device ->
                    val safeName = device.name?.takeIf { it.isNotBlank() } ?: "Unknown Device"
                    mapOf(
                        "name" to safeName,
                        "address" to device.address,
                        "isHcModule" to isHcModuleName(safeName),
                    )
                }
                .sortedWith(
                    compareByDescending<Map<String, Any>> { it["isHcModule"] as Boolean }
                        .thenBy { (it["name"] as String).lowercase(Locale.US) }
                )

            result.success(devices)
        } catch (se: SecurityException) {
            result.error("PERMISSION_DENIED", "Bluetooth permission error: ${se.message}", null)
        }
    }

    @SuppressLint("MissingPermission")
    private fun handleConnect(address: String, result: MethodChannel.Result) {
        val adapter = getBluetoothAdapter()
        if (adapter == null) {
            result.error("BLUETOOTH_UNAVAILABLE", "This device does not support Bluetooth.", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("BLUETOOTH_DISABLED", "Bluetooth is turned off. Please enable Bluetooth first.", null)
            return
        }

        ioExecutor.execute {
            closeConnection(notifyDart = false, reason = null)
            intentionalDisconnect = false

            try {
                val device = adapter.getRemoteDevice(address)
                val deviceName = device.name?.takeIf { it.isNotBlank() } ?: address

                if (hasScanPermission()) {
                    try {
                        if (adapter.isDiscovering) {
                            adapter.cancelDiscovery()
                        }
                    } catch (_: SecurityException) {
                        // Ignore if BLUETOOTH_SCAN was declined; connect can still proceed on bonded devices.
                    }
                }

                var socket: BluetoothSocket? = null
                try {
                    socket = device.createRfcommSocketToServiceRecord(SPP_UUID)
                    socket.connect()
                } catch (primaryEx: IOException) {
                    try {
                        socket?.close()
                    } catch (_: IOException) {
                    }
                    // Fallback RFCOMM channel 1 for HC-05 / HC-06 modules on strict OEM stacks.
                    @Suppress("DEPRECATION")
                    val fallbackSocket = device.javaClass
                        .getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
                        .invoke(device, 1) as BluetoothSocket
                    socket = fallbackSocket
                    socket.connect()
                }

                val connectedSocket = socket ?: throw IOException("Unable to open RFCOMM socket.")
                val inStream = connectedSocket.inputStream
                val outStream = connectedSocket.outputStream

                activeSocket = connectedSocket
                inputStream = inStream
                outputStream = outStream
                connectedDeviceName = deviceName
                connectedDeviceAddress = address

                startReaderLoop(connectedSocket, inStream)

                mainHandler.post {
                    result.success(
                        mapOf(
                            "connected" to true,
                            "name" to deviceName,
                            "address" to address,
                            "sppUuid" to SPP_UUID.toString(),
                        )
                    )
                }
            } catch (se: SecurityException) {
                closeConnection(notifyDart = false, reason = null)
                mainHandler.post {
                    result.error("PERMISSION_DENIED", "Bluetooth permission error: ${se.message}", null)
                }
            } catch (ex: Exception) {
                closeConnection(notifyDart = false, reason = null)
                mainHandler.post {
                    result.error(
                        "CONNECT_FAILED",
                        "Failed to connect to $address: ${ex.message ?: ex.javaClass.simpleName}",
                        null,
                    )
                }
            }
        }
    }

    private fun startReaderLoop(socket: BluetoothSocket, stream: InputStream) {
        ioExecutor.execute {
            val buffer = ByteArray(256)
            val lineBuffer = StringBuilder()
            try {
                while (activeSocket === socket && socket.isConnected) {
                    val bytesRead = stream.read(buffer)
                    if (bytesRead == -1) {
                        throw IOException("Bluetooth stream closed by remote module.")
                    }
                    for (i in 0 until bytesRead) {
                        val ch = buffer[i].toInt().toChar()
                        if (ch == '\n' || ch == '\r') {
                            val line = lineBuffer.toString().trim()
                            lineBuffer.setLength(0)
                            if (line.isNotEmpty()) {
                                mainHandler.post {
                                    methodChannel?.invokeMethod("onBluetoothRx", mapOf("line" to line))
                                }
                            }
                        } else {
                            lineBuffer.append(ch)
                            if (lineBuffer.length > 512) {
                                lineBuffer.setLength(0)
                            }
                        }
                    }
                }
            } catch (ex: IOException) {
                if (!intentionalDisconnect && activeSocket === socket) {
                    closeConnection(notifyDart = true, reason = ex.message ?: "Connection lost")
                }
            }
        }
    }

    private fun handleSend(payload: String, result: MethodChannel.Result) {
        val out = outputStream
        val socket = activeSocket
        if (socket == null || !socket.isConnected || out == null) {
            result.error("NOT_CONNECTED", "No active Bluetooth SPP connection.", null)
            return
        }

        ioExecutor.execute {
            try {
                val bytes = payload.toByteArray(Charsets.UTF_8)
                synchronized(writeLock) {
                    out.write(bytes)
                    out.flush()
                }
                mainHandler.post { result.success(bytes.size) }
            } catch (ex: IOException) {
                closeConnection(notifyDart = true, reason = ex.message ?: "Write failed")
                mainHandler.post {
                    result.error("SEND_FAILED", "Bluetooth write failed: ${ex.message}", null)
                }
            }
        }
    }

    private fun closeConnection(notifyDart: Boolean, reason: String?) {
        intentionalDisconnect = !notifyDart
        val hadConnection = activeSocket != null || connectedDeviceAddress != null
        try {
            inputStream?.close()
        } catch (_: IOException) {
        }
        try {
            outputStream?.close()
        } catch (_: IOException) {
        }
        try {
            activeSocket?.close()
        } catch (_: IOException) {
        }
        inputStream = null
        outputStream = null
        activeSocket = null
        val prevName = connectedDeviceName
        connectedDeviceName = null
        connectedDeviceAddress = null

        if (notifyDart && hadConnection) {
            mainHandler.post {
                methodChannel?.invokeMethod(
                    "onBluetoothDisconnected",
                    mapOf(
                        "name" to prevName,
                        "reason" to (reason ?: "Disconnected"),
                    ),
                )
            }
        }
    }

    override fun onDestroy() {
        closeConnection(notifyDart = false, reason = null)
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
