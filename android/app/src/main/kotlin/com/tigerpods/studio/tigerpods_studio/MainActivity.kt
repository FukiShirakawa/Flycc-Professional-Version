package com.tigerpods.studio.tigerpods_studio

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.provider.OpenableColumns
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

@SuppressLint("MissingPermission")
class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.tigerpods.studio/native"
        private const val EVENT_CHANNEL = "com.tigerpods.studio/rx_events"

        private const val REQ_BT_PERMS = 0x5101
        private const val REQ_PICK_FILE = 0x5102
        private const val REQ_SAVE_FILE = 0x5103

        // Verified Airoha RACE SPP 128-bit UUID & standard SPP fallback
        private val AIROHA_RACE_SPP_UUID: UUID =
            UUID.fromString("00000000-0000-0000-0099-aabbccddeeff")
        private val STANDARD_SPP_UUID: UUID =
            UUID.fromString("00001101-0000-1000-8000-00805f9b34fb")

        // Verified Airoha RACE BLE GATT UUIDs (FlyCC UuidTable.java)
        private val AIROHA_GATT_SERVICE_UUID: UUID =
            UUID.fromString("5052494d-2dab-0341-6972-6f6861424c45")
        private val AIROHA_GATT_TX_UUID: UUID =
            UUID.fromString("43484152-2dab-3241-6972-6f6861424c45")
        private val AIROHA_GATT_RX_UUID: UUID =
            UUID.fromString("43484152-2dab-3141-6972-6f6861424c45")
        private val CCCD_UUID: UUID =
            UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var eventSink: EventChannel.EventSink? = null

    private var pendingPermResult: MethodChannel.Result? = null
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveBytes: ByteArray? = null

    // Classic SPP state
    private var rfcommSocket: BluetoothSocket? = null
    private var rfcommIn: InputStream? = null
    private var rfcommOut: OutputStream? = null
    private val readerRunning = AtomicBoolean(false)
    private var readerThread: Thread? = null

    // BLE GATT state
    private var bluetoothGatt: BluetoothGatt? = null
    private var gattTxChar: BluetoothGattCharacteristic? = null
    private var gattMtu: Int = 23
    private var gattConnectLatch: CountDownLatch? = null
    private var gattConnectError: String? = null
    private var gattWriteLatch: CountDownLatch? = null
    private var gattWriteOk: Boolean = false

    private var activeTransport: String? = null
    private var isScanningBle = false
    private var discoveryReceiverRegistered = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result -> handleMethodCall(call, result) }
    }

    private fun emitEvent(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
        }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPlatformInfo" -> {
                result.success(
                    mapOf(
                        "platform" to "android",
                        "sdkInt" to Build.VERSION.SDK_INT,
                        "supportsSpp" to true,
                        "supportsBle" to true
                    )
                )
            }
            "requestPermissions" -> requestBtPermissions(result)
            "getPairedDevices" -> getPairedDevices(result)
            "startScan" -> startScan(call, result)
            "stopScan" -> {
                stopAllScans()
                result.success(true)
            }
            "connect" -> {
                val id = call.argument<String>("id") ?: ""
                val transport = call.argument<String>("transport") ?: "auto"
                connectToDevice(id, transport, result)
            }
            "write" -> {
                val bytes = call.argument<ByteArray>("data")
                if (bytes == null) {
                    result.error("INVALID_ARGS", "Missing byte payload", null)
                    return
                }
                writeBytes(bytes, result)
            }
            "disconnect" -> {
                ioExecutor.execute {
                    closeActiveConnection(notifyDart = false)
                    mainHandler.post { result.success(true) }
                }
            }
            "pickFile" -> pickFile(call, result)
            "saveFile" -> saveFile(call, result)
            else -> result.notImplemented()
        }
    }

    private fun requiredPermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_SCAN
            )
        } else {
            arrayOf(
                Manifest.permission.BLUETOOTH,
                Manifest.permission.BLUETOOTH_ADMIN,
                Manifest.permission.ACCESS_FINE_LOCATION
            )
        }
    }

    private fun hasBtPermissions(): Boolean {
        return requiredPermissions().all {
            ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestBtPermissions(result: MethodChannel.Result) {
        if (hasBtPermissions()) {
            result.success(true)
            return
        }
        pendingPermResult = result
        ActivityCompat.requestPermissions(this, requiredPermissions(), REQ_BT_PERMS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_BT_PERMS) {
            val res = pendingPermResult
            pendingPermResult = null
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            res?.success(granted)
        }
    }

    private fun bluetoothAdapter(): BluetoothAdapter? {
        val mgr = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return mgr?.adapter
    }

    private fun getPairedDevices(result: MethodChannel.Result) {
        if (!hasBtPermissions()) {
            result.error("PERMISSION_DENIED", "请先授予蓝牙连接与附近设备权限", null)
            return
        }
        val adapter = bluetoothAdapter()
        if (adapter == null || !adapter.isEnabled) {
            result.error("BT_DISABLED", "系统蓝牙未开启，请先打开手机蓝牙并配对耳机", null)
            return
        }
        val list = mutableListOf<Map<String, Any?>>()
        val bonded = adapter.bondedDevices ?: emptySet()
        for (dev in bonded) {
            val uuids = dev.uuids?.map { it.uuid.toString().lowercase() } ?: emptyList()
            val hasAirohaUuid = uuids.contains(AIROHA_RACE_SPP_UUID.toString())
            val isAudioClass = dev.bluetoothClass?.majorDeviceClass == BluetoothClass.Device.Major.AUDIO_VIDEO
            if (isAudioClass || hasAirohaUuid || dev.type != BluetoothDevice.DEVICE_TYPE_LE) {
                list.add(
                    mapOf(
                        "id" to dev.address,
                        "name" to (dev.name ?: "未知蓝牙耳机 (${dev.address})"),
                        "address" to dev.address,
                        "rssi" to 0,
                        "transport" to "spp",
                        "bonded" to true,
                        "hasAirohaUuid" to hasAirohaUuid,
                        "isAudio" to isAudioClass
                    )
                )
            }
        }
        list.sortWith(
            compareByDescending<Map<String, Any?>> { it["hasAirohaUuid"] == true }
                .thenByDescending { it["isAudio"] == true }
        )
        result.success(list)
    }

    private val leScanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, scanResult: ScanResult) {
            val dev = scanResult.device ?: return
            val record = scanResult.scanRecord
            val serviceUuids = record?.serviceUuids?.map { it.uuid } ?: emptyList()
            val isAirohaBle = serviceUuids.contains(AIROHA_GATT_SERVICE_UUID)
            val name = dev.name ?: record?.deviceName
            if (!isAirohaBle && name.isNullOrBlank()) return
            emitEvent(
                mapOf(
                    "type" to "deviceFound",
                    "id" to dev.address,
                    "name" to (name ?: "Airoha BLE (${dev.address})"),
                    "address" to dev.address,
                    "rssi" to scanResult.rssi,
                    "transport" to "ble",
                    "bonded" to (dev.bondState == BluetoothDevice.BOND_BONDED),
                    "hasAirohaUuid" to isAirohaBle
                )
            )
        }
    }

    private val classicReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == BluetoothDevice.ACTION_FOUND) {
                val dev: BluetoothDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                }
                if (dev != null) {
                    val rssi = intent.getShortExtra(BluetoothDevice.EXTRA_RSSI, Short.MIN_VALUE).toInt()
                    val name = dev.name ?: return
                    emitEvent(
                        mapOf(
                            "type" to "deviceFound",
                            "id" to dev.address,
                            "name" to name,
                            "address" to dev.address,
                            "rssi" to if (rssi == Short.MIN_VALUE.toInt()) -60 else rssi,
                            "transport" to "spp",
                            "bonded" to (dev.bondState == BluetoothDevice.BOND_BONDED),
                            "hasAirohaUuid" to false
                        )
                    )
                }
            }
        }
    }

    private fun startScan(call: MethodCall, result: MethodChannel.Result) {
        if (!hasBtPermissions()) {
            result.error("PERMISSION_DENIED", "缺少蓝牙扫描权限", null)
            return
        }
        val adapter = bluetoothAdapter()
        if (adapter == null || !adapter.isEnabled) {
            result.error("BT_DISABLED", "蓝牙未开启", null)
            return
        }
        stopAllScans()
        val mode = call.argument<String>("mode") ?: "all"

        if (mode == "all" || mode == "ble") {
            val scanner = adapter.bluetoothLeScanner
            if (scanner != null) {
                val settings = ScanSettings.Builder()
                    .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                    .build()
                scanner.startScan(null, settings, leScanCallback)
                isScanningBle = true
            }
        }
        if (mode == "all" || mode == "spp") {
            if (!discoveryReceiverRegistered) {
                registerReceiver(classicReceiver, IntentFilter(BluetoothDevice.ACTION_FOUND))
                discoveryReceiverRegistered = true
            }
            adapter.startDiscovery()
        }
        result.success(true)
    }

    private fun stopAllScans() {
        try {
            val adapter = bluetoothAdapter()
            if (isScanningBle) {
                adapter?.bluetoothLeScanner?.stopScan(leScanCallback)
                isScanningBle = false
            }
            if (adapter?.isDiscovering == true) {
                adapter.cancelDiscovery()
            }
        } catch (_: Exception) {
        }
        if (discoveryReceiverRegistered) {
            try {
                unregisterReceiver(classicReceiver)
            } catch (_: Exception) {
            }
            discoveryReceiverRegistered = false
        }
    }

    private fun connectToDevice(address: String, mode: String, result: MethodChannel.Result) {
        if (!hasBtPermissions()) {
            result.error("PERMISSION_DENIED", "缺少蓝牙连接权限", null)
            return
        }
        val adapter = bluetoothAdapter()
        if (adapter == null || !adapter.isEnabled) {
            result.error("BT_DISABLED", "蓝牙未开启", null)
            return
        }
        stopAllScans()

        ioExecutor.execute {
            closeActiveConnection(notifyDart = false)
            val device: BluetoothDevice = try {
                adapter.getRemoteDevice(address)
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("INVALID_ADDRESS", "无效蓝牙地址: $address", e.message)
                }
                return@execute
            }

            var lastErr = "连接失败"

            if (mode == "spp" || mode == "auto") {
                val sppOk = tryConnectRfcomm(device)
                if (sppOk == null) {
                    activeTransport = "spp"
                    val devName = device.name ?: address
                    mainHandler.post {
                        result.success(
                            mapOf(
                                "ok" to true,
                                "transport" to "spp",
                                "mtu" to 1024,
                                "name" to devName
                            )
                        )
                    }
                    return@execute
                } else {
                    lastErr = sppOk
                }
            }

            if (mode == "ble" || mode == "auto") {
                val bleErr = tryConnectBleGatt(device)
                if (bleErr == null) {
                    activeTransport = "ble"
                    val devName = device.name ?: address
                    mainHandler.post {
                        result.success(
                            mapOf(
                                "ok" to true,
                                "transport" to "ble",
                                "mtu" to gattMtu,
                                "name" to devName
                            )
                        )
                    }
                    return@execute
                } else {
                    lastErr = "$lastErr; BLE: $bleErr"
                }
            }

            mainHandler.post {
                result.error(
                    "CONNECT_FAILED",
                    "无法连接到悦虎 RACE 通道 ($lastErr)。请确保两只耳机已从充电仓取出、已连接手机音频，且后台已彻底关闭 FlyCC。",
                    null
                )
            }
        }
    }

    private fun tryConnectRfcomm(device: BluetoothDevice): String? {
        val candidates = listOf(
            Pair(AIROHA_RACE_SPP_UUID, true),
            Pair(AIROHA_RACE_SPP_UUID, false),
            Pair(STANDARD_SPP_UUID, true),
            Pair(STANDARD_SPP_UUID, false)
        )
        var lastException: String? = null
        for ((uuid, insecure) in candidates) {
            var sock: BluetoothSocket? = null
            try {
                sock = if (insecure) {
                    device.createInsecureRfcommSocketToServiceRecord(uuid)
                } else {
                    device.createRfcommSocketToServiceRecord(uuid)
                }
                sock.connect()
                rfcommSocket = sock
                rfcommIn = sock.inputStream
                rfcommOut = sock.outputStream
                startRfcommReader(sock.inputStream)
                return null
            } catch (e: Exception) {
                lastException = "${uuid.toString().take(8)}: ${e.message}"
                try {
                    sock?.close()
                } catch (_: Exception) {
                }
            }
        }
        return lastException ?: "RFCOMM 握手失败"
    }

    private fun startRfcommReader(input: InputStream) {
        readerRunning.set(true)
        readerThread = Thread({
            val buf = ByteArray(4096)
            try {
                while (readerRunning.get()) {
                    val n = input.read(buf)
                    if (n <= 0) break
                    val copy = buf.copyOf(n)
                    emitEvent(mapOf("type" to "rx", "data" to copy))
                }
            } catch (_: IOException) {
            } finally {
                val wasRunning = readerRunning.getAndSet(false)
                if (wasRunning) {
                    closeActiveConnection(notifyDart = true, reason = "RFCOMM 蓝牙链路已断开")
                }
            }
        }, "AirohaRfcommReader").apply {
            isDaemon = true
            start()
        }
    }

    private fun tryConnectBleGatt(device: BluetoothDevice): String? {
        val latch = CountDownLatch(1)
        gattConnectLatch = latch
        gattConnectError = null
        gattTxChar = null
        gattMtu = 23

        val callback = object : BluetoothGattCallback() {
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                if (newState == BluetoothProfile.STATE_CONNECTED) {
                    if (!gatt.requestMtu(512)) {
                        gatt.discoverServices()
                    }
                } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                    if (gattConnectLatch?.count ?: 0L > 0L) {
                        gattConnectError = "GATT 连接断开 (status=$status)"
                        gattConnectLatch?.countDown()
                    } else if (activeTransport == "ble") {
                        closeActiveConnection(notifyDart = true, reason = "BLE GATT 链路已断开")
                    }
                }
            }

            override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
                if (status == BluetoothGatt.GATT_SUCCESS && mtu > 23) {
                    gattMtu = mtu
                }
                gatt.discoverServices()
            }

            override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    gattConnectError = "GATT 服务发现失败 ($status)"
                    gattConnectLatch?.countDown()
                    return
                }
                val svc = gatt.getService(AIROHA_GATT_SERVICE_UUID)
                if (svc == null) {
                    gattConnectError = "未找到洛达 Airoha RACE BLE 服务 (5052494D)"
                    gattConnectLatch?.countDown()
                    return
                }
                val tx = svc.getCharacteristic(AIROHA_GATT_TX_UUID)
                val rx = svc.getCharacteristic(AIROHA_GATT_RX_UUID)
                if (tx == null || rx == null) {
                    gattConnectError = "未找到 RACE TX/RX 特征值"
                    gattConnectLatch?.countDown()
                    return
                }
                gattTxChar = tx
                gatt.setCharacteristicNotification(rx, true)
                val cccd = rx.getDescriptor(CCCD_UUID)
                if (cccd != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        gatt.writeDescriptor(cccd, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
                    } else {
                        @Suppress("DEPRECATION")
                        cccd.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                        @Suppress("DEPRECATION")
                        gatt.writeDescriptor(cccd)
                    }
                } else {
                    gattConnectLatch?.countDown()
                }
            }

            override fun onDescriptorWrite(
                gatt: BluetoothGatt,
                descriptor: BluetoothGattDescriptor,
                status: Int
            ) {
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    gattConnectError = "启用 RX 通知失败 ($status)"
                }
                gattConnectLatch?.countDown()
            }

            override fun onCharacteristicChanged(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
                value: ByteArray
            ) {
                if (characteristic.uuid == AIROHA_GATT_RX_UUID) {
                    emitEvent(mapOf("type" to "rx", "data" to value.copyOf()))
                }
            }

            @Deprecated("Deprecated in API 33")
            override fun onCharacteristicChanged(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic
            ) {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU &&
                    characteristic.uuid == AIROHA_GATT_RX_UUID
                ) {
                    @Suppress("DEPRECATION")
                    val bytes = characteristic.value ?: return
                    emitEvent(mapOf("type" to "rx", "data" to bytes.copyOf()))
                }
            }

            override fun onCharacteristicWrite(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
                status: Int
            ) {
                gattWriteOk = (status == BluetoothGatt.GATT_SUCCESS)
                gattWriteLatch?.countDown()
            }
        }

        bluetoothGatt = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            device.connectGatt(this, false, callback, BluetoothDevice.TRANSPORT_LE)
        } else {
            device.connectGatt(this, false, callback)
        }

        val finished = latch.await(8, TimeUnit.SECONDS)
        if (!finished) {
            closeBleGatt()
            return "BLE GATT 连接超时"
        }
        if (gattConnectError != null) {
            val err = gattConnectError
            closeBleGatt()
            return err
        }
        return null
    }

    private fun writeBytes(data: ByteArray, result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                when (activeTransport) {
                    "spp" -> {
                        val out = rfcommOut
                            ?: throw IOException("RFCOMM 未连接")
                        out.write(data)
                        out.flush()
                        mainHandler.post { result.success(true) }
                    }
                    "ble" -> {
                        val gatt = bluetoothGatt
                            ?: throw IOException("BLE GATT 未连接")
                        val tx = gattTxChar
                            ?: throw IOException("BLE TX 特征值不可用")
                        val chunkSize = (gattMtu - 3).coerceAtLeast(20)
                        val props = tx.properties
                        val useNoResp =
                            (props and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0 &&
                                (props and BluetoothGattCharacteristic.PROPERTY_WRITE) == 0
                        val writeType = if (useNoResp) {
                            BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
                        } else {
                            BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                        }

                        var offset = 0
                        while (offset < data.size) {
                            val end = (offset + chunkSize).coerceAtMost(data.size)
                            val slice = data.copyOfRange(offset, end)
                            val wLatch = CountDownLatch(1)
                            gattWriteLatch = wLatch
                            gattWriteOk = false

                            val started = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                gatt.writeCharacteristic(tx, slice, writeType) == BluetoothStatusCodes.SUCCESS
                            } else {
                                @Suppress("DEPRECATION")
                                tx.writeType = writeType
                                @Suppress("DEPRECATION")
                                tx.value = slice
                                @Suppress("DEPRECATION")
                                gatt.writeCharacteristic(tx)
                            }
                            if (!started) {
                                throw IOException("BLE 分片发送启动失败 (offset=$offset)")
                            }
                            if (!wLatch.await(4, TimeUnit.SECONDS) || !gattWriteOk) {
                                throw IOException("BLE 分片写入超时或被拒绝 (offset=$offset)")
                            }
                            offset = end
                        }
                        mainHandler.post { result.success(true) }
                    }
                    else -> throw IOException("蓝牙传输通道未建立")
                }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("WRITE_ERROR", e.message ?: "蓝牙发送失败", null)
                }
            }
        }
    }

    private fun closeBleGatt() {
        try {
            bluetoothGatt?.disconnect()
        } catch (_: Exception) {
        }
        try {
            bluetoothGatt?.close()
        } catch (_: Exception) {
        }
        bluetoothGatt = null
        gattTxChar = null
    }

    private fun closeActiveConnection(notifyDart: Boolean, reason: String = "已断开连接") {
        readerRunning.set(false)
        try {
            rfcommIn?.close()
        } catch (_: Exception) {
        }
        try {
            rfcommOut?.close()
        } catch (_: Exception) {
        }
        try {
            rfcommSocket?.close()
        } catch (_: Exception) {
        }
        rfcommIn = null
        rfcommOut = null
        rfcommSocket = null
        closeBleGatt()
        val hadActive = activeTransport != null
        activeTransport = null
        if (notifyDart && hadActive) {
            emitEvent(mapOf("type" to "disconnected", "reason" to reason))
        }
    }

    private fun pickFile(call: MethodCall, result: MethodChannel.Result) {
        if (pendingPickResult != null) {
            result.error("BUSY", "文件选择器已打开", null)
            return
        }
        pendingPickResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        @Suppress("DEPRECATION")
        startActivityForResult(intent, REQ_PICK_FILE)
    }

    private fun saveFile(call: MethodCall, result: MethodChannel.Result) {
        if (pendingSaveResult != null) {
            result.error("BUSY", "保存对话框已打开", null)
            return
        }
        val name = call.argument<String>("name") ?: "firmware.bin"
        val bytes = call.argument<ByteArray>("bytes")
        val mime = call.argument<String>("mimeType") ?: "application/octet-stream"
        if (bytes == null) {
            result.error("INVALID_ARGS", "缺少保存文件内容", null)
            return
        }
        pendingSaveResult = result
        pendingSaveBytes = bytes
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mime
            putExtra(Intent.EXTRA_TITLE, name)
        }
        @Suppress("DEPRECATION")
        startActivityForResult(intent, REQ_SAVE_FILE)
    }

    @Deprecated("Deprecated in AndroidX, valid on FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == REQ_PICK_FILE) {
            val cb = pendingPickResult
            pendingPickResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                cb?.success(null)
                return
            }
            val uri = data.data!!
            ioExecutor.execute {
                try {
                    val fileName = queryFileName(uri) ?: "selected.bin"
                    val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                        ?: throw IOException("无法读取所选文件")
                    mainHandler.post {
                        cb?.success(
                            mapOf(
                                "name" to fileName,
                                "bytes" to bytes,
                                "size" to bytes.size
                            )
                        )
                    }
                } catch (e: Exception) {
                    mainHandler.post {
                        cb?.error("READ_FILE_FAILED", e.message, null)
                    }
                }
            }
        } else if (requestCode == REQ_SAVE_FILE) {
            val cb = pendingSaveResult
            val bytes = pendingSaveBytes
            pendingSaveResult = null
            pendingSaveBytes = null
            if (resultCode != Activity.RESULT_OK || data?.data == null || bytes == null) {
                cb?.success(mapOf("saved" to false))
                return
            }
            val uri = data.data!!
            ioExecutor.execute {
                try {
                    contentResolver.openOutputStream(uri)?.use {
                        it.write(bytes)
                        it.flush()
                    } ?: throw IOException("无法写入目标路径")
                    mainHandler.post {
                        cb?.success(mapOf("saved" to true, "path" to uri.toString()))
                    }
                } catch (e: Exception) {
                    mainHandler.post {
                        cb?.error("SAVE_FILE_FAILED", e.message, null)
                    }
                }
            }
        }
    }

    private fun queryFileName(uri: Uri): String? {
        contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            if (idx >= 0 && cursor.moveToFirst()) {
                return cursor.getString(idx)
            }
        }
        return uri.lastPathSegment
    }

    override fun onDestroy() {
        stopAllScans()
        closeActiveConnection(notifyDart = false)
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
