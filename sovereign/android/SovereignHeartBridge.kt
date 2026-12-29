package com.gymmane.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/** Process-owned BLE engine; an explicit foreground service owns active recordings. */
@SuppressLint("MissingPermission")
class SovereignHeartBridge private constructor(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val dbExec = Executors.newSingleThreadExecutor { r ->
        Thread(r, "sovereign-heart-db").apply { isDaemon = true }
    }
    private val adapter get() = (context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
    private val hrService = uuid("180d")
    private val hrMeasurement = uuid("2a37")
    private val cccd = uuid("2902")
    private val batteryService = uuid("180f")
    private val batteryLevel = uuid("2a19")
    private val devices = linkedMapOf<String, BluetoothDevice>()
    private val names = linkedMapOf<String, String>()
    private var scanner: BluetoothLeScanner? = null
    private var scanning = false
    private var gatt: BluetoothGatt? = null
    private var nextWorkoutStream = 0
    private var linkedWorkout = false
    private var workoutFile: WorkoutStreamFile? = null

    private val streams: VerityStreams = VerityStreams(::endWorkoutStream) { gatt?.let { fail(it, "Polar stream interrupted") } }
    private var lastDevice: BluetoothDevice? = null
    private var reconnectAttempt = 0
    private val reconnectDelaysMs = longArrayOf(2000L, 4000L, 6000L, 10000L, 15000L, 20000L)
    @Volatile private var state = "idle"
    private var error = ""
    private var bpm: Int? = null
    private var battery: Int? = null
    private var lastSample = 0L
    private var pulseIntervalMs: Long? = null
    private var pulseSeq = 0L
    private var pulseChannel: EventChannel? = null
    private var pulseSink: EventChannel.EventSink? = null
    private var pendingPermission: MethodChannel.Result? = null
    @Volatile private var recording: Long? = null
    @Volatile private var startElapsed = 0L
    private var count = 0
    private var sum = 0L
    private var peak = 0
    private val db = HeartDb(context)
    private val settings = context.getSharedPreferences("sovereign_heart_settings", Context.MODE_PRIVATE)
    private var closed = false

    private data class PendingSample(val sid: Long, val at: Long, val elapsed: Long, val bpm: Int)
    private val sampleBuffer = mutableListOf<PendingSample>()

    init {
        dbExec.execute {
            runCatching {
                db.writableDatabase.execSQL(
                    "UPDATE sessions SET ended = COALESCE((SELECT MAX(at) FROM samples WHERE sid=sessions.id),started), complete=0 WHERE ended IS NULL"
                )
            }
        }
    }

    /** Executes SQLite work on the single-threaded DB executor and replies on Main. */
    private fun <T> runDb(
        result: MethodChannel.Result,
        errorCode: String = "SENSOR_OPERATION",
        errorMessage: String? = null,
        block: () -> T
    ) {
        dbExec.execute {
            try {
                flushSamplesOnDbThread()
                val value = block()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error(errorCode, errorMessage ?: e.message ?: "Sensor operation failed", null) }
            }
        }
    }

    private fun flushSamplesOnDbThread() {
        if (sampleBuffer.isEmpty()) return
        val batch = sampleBuffer.toList()
        sampleBuffer.clear()
        val writable = db.writableDatabase
        writable.beginTransaction()
        try {
            writable.compileStatement("INSERT INTO samples(sid,at,elapsed,bpm) VALUES(?,?,?,?)").use { stmt ->
                for (s in batch) {
                    stmt.clearBindings()
                    stmt.bindLong(1, s.sid)
                    stmt.bindLong(2, s.at)
                    stmt.bindLong(3, s.elapsed)
                    stmt.bindLong(4, s.bpm.toLong())
                    stmt.executeInsert()
                }
            }
            writable.setTransactionSuccessful()
        } finally {
            writable.endTransaction()
        }
    }

    private fun cacheFile(path: String): File {
        val file = File(path).canonicalFile
        val cacheRoot = context.cacheDir.canonicalFile.path + File.separator
        require(file.path.startsWith(cacheRoot)) { "Snapshot path must reside in app cache" }
        return file
    }

    fun attach(activity: Activity, channel: MethodChannel, pulses: EventChannel) {
        pulseChannel = pulses
        pulses.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                pulseSink = events
                // Cover any packet received between the first status call and listen.
                events.success(pulseSnapshot())
            }

            override fun onCancel(arguments: Any?) { pulseSink = null }
        })
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "status" -> result.success(status())
                    "permission" -> {
                        if (Build.VERSION.SDK_INT < 31 || allowed()) {
                            result.success(allowed())
                        } else {
                            pendingPermission?.success(allowed())
                            pendingPermission = result
                            try {
                                activity.requestPermissions(
                                    arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT),
                                    PERMISSION_REQUEST
                                )
                            } catch (e: Exception) {
                                pendingPermission = null
                                result.error("SENSOR_OPERATION", e.message ?: "Permission request failed", null)
                            }
                        }
                    }
                    "scan" -> { scan(); result.success(null) }
                    "connect" -> { connect(call.argument<String>("id") ?: ""); result.success(null) }
                    "reconnectCoach" -> {
                        // A coach-only session has no foreground recording to retry for it.
                        // Never preempt a recording or another connection attempt.
                        check(state == "idle" && recording == null && allowed() && adapter?.isEnabled == true)
                        val targetId = lastDevice?.address ?: settings.getString("lastDeviceId", null)
                        if (targetId.isNullOrBlank()) {
                            result.success(false)
                        } else {
                            connect(targetId)
                            result.success(true)
                        }
                    }
                    "disconnect" -> { disconnect(); result.success(null) }
                    "workoutStream" -> {
                        val type = call.argument<Int>("type") ?: error("Missing Polar stream")
                        require(type in 0..2)
                        check(type == 0 || streams.status()["active"] != true)
                        if (type == 0) endWorkoutStream()
                        nextWorkoutStream = type
                        if (linkedWorkout && type != 0) startWorkoutStream()
                        result.success(null)
                    }
                    "startStream" -> {
                        val type = call.argument<Int>("type") ?: error("Missing Polar stream")
                        check(workoutFile == null && state == "connected" && (type != 3 || recording == null))
                        streams.start(checkNotNull(gatt), type)
                        result.success(null)
                    }
                    "stopStream" -> { streams.stop(); result.success(null) }
                    "exportStream" -> result.success(streams.export())
                    "start" -> startAsync(result)
                    "stop" -> { finish(); result.success(null) }
                    "setAutoWorkout" -> {
                        check(settings.edit().putBoolean("autoWorkout", call.argument<Boolean>("value") == true).commit())
                        result.success(null)
                    }
                    "setHrMax" -> {
                        val value = call.argument<Number>("value")?.toInt() ?: error("Missing HRmax")
                        require(value in 100..250)
                        check(settings.edit().putInt("hrMax", value).commit())
                        result.success(null)
                    }
                    "setCeiling" -> {
                        val value = call.argument<Number>("value")?.toInt() ?: error("Missing ceiling")
                        require(value == 0 || value in 80..250)
                        check(settings.edit().putInt("ceiling", value).commit())
                        result.success(null)
                    }
                    "event" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                        val id = recording
                        val expected = (args["recordingId"] as? Number)?.toLong()
                        if (id != null && id == expected) {
                            val kind = args["kind"] as? String ?: error("Missing event kind")
                            require(kind in setOf("workout_start","workout_end","set_done","set_undo","pause","resume","exercise","set_rpe","symptoms","rest_start","rest_end"))
                            if (kind == "workout_start" && !linkedWorkout) {
                                linkedWorkout = true
                                startWorkoutStream()
                            }
                            val payload = JSONObject(args).toString()
                            require(payload.length <= 16000)
                            val nowMs = System.currentTimeMillis()
                            val elapsedMs = SystemClock.elapsedRealtime() - startElapsed
                            val workoutKey = args["workoutKey"] as? String ?: ""
                            runDb(result) {
                                db.writableDatabase.insertOrThrow("events", null, ContentValues().apply {
                                    put("sid", id); put("at", nowMs)
                                    put("elapsed", elapsedMs)
                                    put("kind", kind); put("payload", payload)
                                    put("workout_key", workoutKey)
                                })
                                id
                            }
                        } else {
                            result.success(null)
                        }
                    }
                    "finishWorkout" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        val complete = call.argument<Boolean>("complete") == true
                        val key = call.argument<String>("key") ?: ""
                        if (recording == id) finish(complete)
                        runDb(result) { workoutSummary(id, key) }
                    }
                    "setWindow" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        val key = call.argument<String>("key") ?: ""
                        runDb(result) { setWindow(id, key) }
                    }
                    "events" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        runDb(result) { events(id) }
                    }
                    "history" -> {
                        val limit = (call.argument<Number>("limit")?.toInt() ?: 200).coerceIn(1, 1000)
                        val offset = (call.argument<Number>("offset")?.toInt() ?: 0).coerceAtLeast(0)
                        runDb(result) { history(limit, offset) }
                    }
                    "delete" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        check(id != recording)
                        runDb(result) {
                            db.writableDatabase.delete("sessions", "id=?", arrayOf(id.toString()))
                            null
                        }
                    }
                    "csv" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        runDb(result) { csv(id) }
                    }
                    "checkin" -> {
                        val sleep = call.argument<Number>("sleep")?.toDouble() ?: error("Missing sleep")
                        val energy = call.argument<Number>("energy")?.toInt() ?: error("Missing energy")
                        val resting = call.argument<Number>("resting")?.toInt()
                        require(sleep in 0.0..24.0 && energy in 1..5 && (resting == null || resting in 20..250))
                        val nowMs = System.currentTimeMillis()
                        runDb(result) {
                            db.writableDatabase.insertOrThrow("checkins", null, ContentValues().apply {
                                put("at", nowMs); put("sleep", sleep); put("energy", energy)
                                if (resting != null) put("resting", resting)
                            })
                            null
                        }
                    }
                    "checkins" -> runDb(result) { checkins() }
                    "deleteCheckin" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        runDb(result) {
                            db.writableDatabase.delete("checkins", "id=?", arrayOf(id.toString()))
                            null
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("SENSOR_OPERATION", e.message ?: "Sensor operation failed", null)
            }
        }
    }

    private fun uuid(short: String) = UUID.fromString("0000$short-0000-1000-8000-00805f9b34fb")
    private fun allowed(): Boolean = Build.VERSION.SDK_INT >= 31 &&
        context.checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED &&
        context.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    private fun pulseSnapshot(): Map<String, Any?> {
        val age = bpm?.let { SystemClock.elapsedRealtime() - lastSample }
        return mapOf(
            "pulseSeq" to pulseSeq,
            "pulseIntervalMs" to pulseIntervalMs,
            "bpm" to bpm.takeIf { age != null && age in 0L..5000L },
            "sampleAgeMs" to age
        )
    }

    // Called on Main. Never make BLE recording depend on a Flutter listener.
    private fun publishPulse(value: Int?) {
        if (value == null) pulseIntervalMs = null
        bpm = value
        pulseSeq++
        pulseSink?.let { sink ->
            runCatching { sink.success(pulseSnapshot()) }.onFailure { pulseSink = null }
        }
    }

    private fun status(): Map<String, Any?> = pulseSnapshot() + mapOf(
        "supported" to (Build.VERSION.SDK_INT >= 31 && adapter != null),
        "permission" to allowed(), "enabled" to (allowed() && adapter?.isEnabled == true),
        "state" to state, "reconnecting" to (state == "reconnecting"), "error" to error,
        "battery" to battery,
        "verityStreams" to (state == "connected" && (names[lastDevice?.address] ?: settings.getString("lastDeviceName", null))?.contains("Verity", true) == true &&
            gatt?.getService(VerityStreams.service) != null),
        "hasLastDevice" to (lastDevice != null || !settings.getString("lastDeviceId", null).isNullOrBlank()),
        "lastDeviceName" to (names[lastDevice?.address] ?: settings.getString("lastDeviceName", null)),
        "stream" to streams.status(), "plannedStream" to nextWorkoutStream,
        "workoutStream" to (workoutFile?.type ?: 0),
        "autoWorkout" to settings.getBoolean("autoWorkout", false),
        "hrMax" to settings.getInt("hrMax", 0).takeIf { it > 0 },
        "ceiling" to settings.getInt("ceiling", 0).takeIf { it > 0 },
        "recording" to (recording != null), "recordingId" to recording, "count" to count,
        "avg" to if (count > 0) sum.toDouble() / count else null, "max" to peak,
        "devices" to names.map { mapOf("id" to it.key, "name" to it.value) }
    )

    private val callback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            main.post {
                if (!scanning || closed) return@post
                val name = result.scanRecord?.deviceName ?: runCatching { result.device.name }.getOrNull()
                val isHr = result.scanRecord?.serviceUuids?.contains(ParcelUuid(hrService)) == true
                if (!isHr && name?.contains("Polar", ignoreCase = true) != true) return@post
                val id = result.device.address
                if (devices.size >= 100 && !devices.containsKey(id)) return@post
                devices[id] = result.device
                names[id] = name ?: "BLE heart-rate sensor"
            }
        }
        override fun onScanFailed(errorCode: Int) { main.post { stopScan(); error = "Scan failed ($errorCode)"; state = "idle" } }
    }

    private val scanTimeout = Runnable { stopScan(); if (state == "scanning") state = "idle" }
    private val connectTimeout = Runnable {
        if (state == "connecting") {
            disconnect(); error = "Connection timed out"
        } else if (state == "reconnecting") {
            closeGattOnly()
            scheduleReconnect("Reconnect attempt timed out")
        }
    }
    private val reconnectTask = Runnable { attemptReconnect() }

    private fun closeGattOnly() {
        streams.detach()
        main.removeCallbacks(connectTimeout)
        val old = gatt; gatt = null
        runCatching { old?.disconnect() }
        runCatching { old?.close() }
        publishPulse(null)
    }

    private fun scheduleReconnect(message: String) {
        main.removeCallbacks(reconnectTask)
        val device = lastDevice
        if (recording == null || device == null || !allowed() || adapter?.isEnabled != true ||
            reconnectAttempt >= reconnectDelaysMs.size) {
            disconnect()
            error = message
            return
        }
        val delayMs = reconnectDelaysMs[reconnectAttempt++]
        state = "reconnecting"
        error = "$message · reconnecting (${reconnectAttempt}/${reconnectDelaysMs.size})"
        main.postDelayed(reconnectTask, delayMs)
    }

    private fun attemptReconnect() {
        val device = lastDevice
        if (recording == null || device == null || !allowed() || adapter?.isEnabled != true) {
            disconnect()
            return
        }
        closeGattOnly()
        state = "reconnecting"
        gatt = device.connectGatt(context, false, listener, BluetoothDevice.TRANSPORT_LE)
        if (gatt == null) {
            scheduleReconnect("Reconnect unavailable")
            return
        }
        main.postDelayed(connectTimeout, 12000)
    }

    private fun scan() {
        check(allowed()) { "Nearby devices permission required (Android 12+)" }
        check(adapter?.isEnabled == true) { "Enable Bluetooth first" }
        disconnect()
        devices.clear(); names.clear(); error = ""
        scanner = adapter?.bluetoothLeScanner ?: error("BLE scanner unavailable")
        scanning = true; state = "scanning"
        try {
            scanner?.startScan(callback)
            main.postDelayed(scanTimeout, 12000)
        } catch (e: Exception) { stopScan(); state = "idle"; throw e }
    }

    private fun stopScan() {
        main.removeCallbacks(scanTimeout)
        scanning = false
        runCatching { scanner?.stopScan(callback) }
        scanner = null
    }

    private fun connect(id: String) {
        check(allowed()) { "Nearby devices permission required" }
        val device = devices[id]
            ?: lastDevice?.takeIf { it.address == id }
            ?: id.takeIf { BluetoothAdapter.checkBluetoothAddress(it) }?.let { runCatching { adapter?.getRemoteDevice(it) }.getOrNull() }
            ?: error("Scan and select a device first")
        disconnect()
        lastDevice = device
        reconnectAttempt = 0
        error = ""; state = "connecting"
        try {
            gatt = device.connectGatt(context, false, listener, BluetoothDevice.TRANSPORT_LE)
        } catch (e: Exception) {
            state = "idle"
            throw e
        }
        if (gatt == null) { state = "idle"; error("Connection unavailable") }
        main.postDelayed(connectTimeout, 20000)
    }

    private fun disconnect() {
        stopScan()
        main.removeCallbacks(reconnectTask)
        reconnectAttempt = 0
        finish(complete = false)
        closeGattOnly()
        battery = null; state = "idle"
    }

    fun pause() { if (recording == null && scanning) { stopScan(); state = "idle" } }
    fun onPermissionResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        val pending = pendingPermission
        pendingPermission = null
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED } &&
            allowed()
        pending?.success(granted)
        return true
    }
    fun detach() {
        pendingPermission?.success(allowed())
        pendingPermission = null
        pulseSink = null
        pulseChannel?.setStreamHandler(null)
        pulseChannel = null
        if (recording == null) disconnect()
    }
    fun active(): Boolean = recording != null
    fun serviceEnded() { if (recording != null) disconnect() }

    private fun fail(g: BluetoothGatt, message: String) {
        if (gatt !== g) return
        closeGattOnly()
        if (recording != null) {
            scheduleReconnect(message)
        } else {
            battery = null
            state = "idle"
            error = message
        }
    }

    private val listener = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) {
            main.post {
                if (gatt !== g) return@post
                if (status != BluetoothGatt.GATT_SUCCESS || newState == BluetoothProfile.STATE_DISCONNECTED) {
                    fail(g, "Sensor disconnected ($status)")
                } else if (newState == BluetoothProfile.STATE_CONNECTED && !g.discoverServices()) {
                    fail(g, "Service discovery failed")
                }
            }
        }

        override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
            main.post {
                if (gatt !== g) return@post
                val ch = g.getService(hrService)?.getCharacteristic(hrMeasurement)
                val descriptor = ch?.getDescriptor(cccd)
                if (status != BluetoothGatt.GATT_SUCCESS || ch == null || descriptor == null ||
                    !g.setCharacteristicNotification(ch, true)) {
                    fail(g, "Standard heart-rate service unavailable"); return@post
                }
                val accepted = if (Build.VERSION.SDK_INT >= 33) {
                    g.writeDescriptor(descriptor, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE) == BluetoothStatusCodes.SUCCESS
                } else {
                    @Suppress("DEPRECATION")
                    descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                    @Suppress("DEPRECATION")
                    g.writeDescriptor(descriptor)
                }
                if (!accepted) fail(g, "Cannot subscribe to heart rate")
            }
        }

        override fun onMtuChanged(g: BluetoothGatt, mtu: Int, status: Int) {
            main.post { streams.mtu(g, mtu, status) }
        }

        override fun onDescriptorWrite(g: BluetoothGatt, descriptor: BluetoothGattDescriptor, status: Int) {
            main.post {
                if (gatt !== g || descriptor.uuid != cccd) return@post
                val id = descriptor.characteristic.uuid
                if (id != hrMeasurement) { streams.descriptor(g, id, status); return@post }
                if (status == BluetoothGatt.GATT_SUCCESS) {
                    main.removeCallbacks(connectTimeout)
                    main.removeCallbacks(reconnectTask)
                    reconnectAttempt = 0
                    error = ""
                    state = "connected"
                    lastDevice?.let { dev ->
                        val label = names[dev.address] ?: runCatching { dev.name }.getOrNull() ?: settings.getString("lastDeviceName", null)
                        settings.edit().putString("lastDeviceId", dev.address).apply {
                            if (!label.isNullOrBlank()) putString("lastDeviceName", label)
                        }.apply()
                    }
                    // Battery is optional; do not fail an otherwise working heart-rate link.
                    if (linkedWorkout && (workoutFile != null || nextWorkoutStream != 0)) startWorkoutStream()
                    else g.getService(batteryService)?.getCharacteristic(batteryLevel)?.let { ch ->
                        runCatching { g.readCharacteristic(ch) }
                    }
                } else fail(g, "Heart-rate subscription failed ($status)")
            }
        }

        @Deprecated("Legacy Android characteristic read")
        override fun onCharacteristicRead(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) {
            @Suppress("DEPRECATION")
            val value = characteristic.value?.copyOf() ?: return
            readBattery(g, characteristic.uuid, value, status)
        }

        override fun onCharacteristicRead(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray, status: Int) {
            readBattery(g, characteristic.uuid, value.copyOf(), status)
        }

        @Deprecated("Legacy Android notification callback")
        override fun onCharacteristicChanged(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            @Suppress("DEPRECATION")
            val value = characteristic.value?.copyOf() ?: return
            receive(g, characteristic.uuid, value)
        }

        override fun onCharacteristicChanged(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray) {
            receive(g, characteristic.uuid, value.copyOf())
        }
    }

    private fun readBattery(g: BluetoothGatt, characteristic: UUID, packet: ByteArray, status: Int) {
        if (characteristic != batteryLevel || status != BluetoothGatt.GATT_SUCCESS || packet.isEmpty()) return
        val value = packet[0].toInt() and 255
        main.post { if (gatt === g && value in 0..100) battery = value }
    }

    private fun receive(g: BluetoothGatt, characteristic: UUID, packet: ByteArray) {
        if (characteristic == VerityStreams.control || characteristic == VerityStreams.data) {
            main.post { streams.packet(g, characteristic, packet) }
            return
        }
        if (characteristic != hrMeasurement) return
        val hr = decodeHr(packet)
        val received = SystemClock.elapsedRealtime()
        main.post {
            if (gatt !== g || closed || state != "connected" || received < lastSample) return@post
            // Arrival spacing on Android, independent of Flutter polling and wall-clock changes.
            pulseIntervalMs = if (bpm != null && hr != null) received - lastSample else null
            // A no-contact or invalid notification invalidates the displayed pulse immediately.
            lastSample = received
            publishPulse(hr)
            if (hr == null) return@post
            val id = recording ?: return@post
            val elapsed = lastSample - startElapsed
            if (elapsed < 0) return@post
            if (elapsed > 6 * 3600_000L || count >= 100000) { finish(); return@post }
            val nowMs = System.currentTimeMillis()
            count++; sum += hr; peak = maxOf(peak, hr)
            val sample = PendingSample(id, nowMs, elapsed, hr)
            dbExec.execute {
                try {
                    sampleBuffer.add(sample)
                    if (sampleBuffer.size >= 5) flushSamplesOnDbThread()
                } catch (_: Exception) {
                    sampleBuffer.clear()
                    main.post { error = "Recording storage failed"; finish(complete = false) }
                }
            }
        }
    }

    private fun startAsync(result: MethodChannel.Result) {
        check(!streams.activePpi()) { "Stop PPI before recording a workout" }
        check(state == "connected" && recording == null) { "Connect sensor first" }
        val now = System.currentTimeMillis()
        dbExec.execute {
            try {
                val id = db.writableDatabase.insertOrThrow("sessions", null, ContentValues().apply { put("started", now) })
                main.post {
                    if (state != "connected" || recording != null || streams.activePpi()) {
                        dbExec.execute {
                            runCatching {
                                db.writableDatabase.update("sessions", ContentValues().apply {
                                    put("ended", System.currentTimeMillis()); put("complete", 0)
                                }, "id=?", arrayOf(id.toString()))
                            }
                        }
                        result.error("SENSOR_OPERATION", "Sensor disconnected before start", null)
                        return@post
                    }
                    recording = id
                    startElapsed = SystemClock.elapsedRealtime(); count = 0; sum = 0; peak = 0
                    try {
                        context.startForegroundService(Intent(context, SovereignHeartService::class.java))
                        result.success(null)
                    } catch (e: Exception) {
                        finish(complete = false)
                        result.error("SENSOR_OPERATION", e.message ?: "Foreground service failed", null)
                    }
                }
            } catch (e: Exception) {
                main.post { result.error("SENSOR_OPERATION", e.message ?: "Could not start recording", null) }
            }
        }
    }

    private fun startWorkoutStream() {
        val id = recording ?: return
        val g = gatt ?: return
        val type = workoutFile?.type ?: nextWorkoutStream
        if (type == 0 || state != "connected") return
        nextWorkoutStream = 0
        try {
            check(g.getService(VerityStreams.service) != null && streams.status()["active"] != true) {
                "Polar stream unavailable"
            }
            val file = workoutFile ?: WorkoutStreamFile(context, type, id) { failed, message ->
                if (failed === workoutFile) endWorkoutStream()
                error = message
            }.also { workoutFile = it }
            streams.start(g, type, file)
        } catch (e: Exception) {
            endWorkoutStream()
            error = e.message ?: "Workout CSV unavailable"
        }
    }

    private fun endWorkoutStream() {
        val file = workoutFile ?: return
        workoutFile = null
        streams.stop()
        file.close()
    }

    private fun finish(complete: Boolean = true) {
        main.removeCallbacks(reconnectTask)
        val id = recording ?: return
        linkedWorkout = false
        endWorkoutStream()
        recording = null
        val endedAt = System.currentTimeMillis()
        dbExec.execute {
            runCatching {
                flushSamplesOnDbThread()
                db.writableDatabase.update("sessions", ContentValues().apply {
                    put("ended", endedAt); put("complete", if (complete) 1 else 0)
                }, "id=?", arrayOf(id.toString()))
            }.onFailure { main.post { error = "Could not finalize recording" } }
        }
        context.stopService(Intent(context, SovereignHeartService::class.java))
    }

    private fun history(limit: Int = 200, offset: Int = 0): List<Map<String, Any?>> {
        val rows = mutableListOf<Map<String, Any?>>()
        db.readableDatabase.rawQuery(
            "SELECT s.id,s.started,s.ended,s.complete,COUNT(p.id),AVG(p.bpm),MAX(p.bpm) FROM sessions s LEFT JOIN samples p ON p.sid=s.id WHERE s.ended IS NOT NULL GROUP BY s.id ORDER BY s.started DESC LIMIT ? OFFSET ?",
            arrayOf(limit.toString(), offset.toString())
        ).use { c ->
            while (c.moveToNext()) rows.add(mapOf("id" to c.getLong(0), "started" to c.getLong(1),
                "ended" to c.getLong(2), "complete" to (c.getInt(3)==1), "count" to c.getInt(4),
                "avg" to if (c.isNull(5)) null else c.getDouble(5), "max" to if (c.isNull(6)) null else c.getInt(6)))
        }
        return rows
    }

    private fun csv(id: Long): String {
        val out = StringBuilder("timestamp_ms,elapsed_ms,bpm\n")
        db.readableDatabase.rawQuery("SELECT at,elapsed,bpm FROM samples WHERE sid=? ORDER BY id", arrayOf(id.toString())).use { c ->
            while (c.moveToNext()) out.append(c.getLong(0)).append(',').append(c.getLong(1)).append(',').append(c.getInt(2)).append('\n')
        }
        return out.toString()
    }

    private fun workoutSummary(id: Long, key: String): Map<String, Any?>? {
        if (key.isEmpty()) return null
        val args = arrayOf(id.toString(), key)
        var from = -1L
        var to: Long? = null
        db.readableDatabase.rawQuery("SELECT MIN(CASE WHEN kind='workout_start' THEN elapsed END),MAX(CASE WHEN kind='workout_end' THEN elapsed END) FROM events WHERE sid=? AND workout_key=?", args).use { c ->
            if (c.moveToFirst()) {
                if (!c.isNull(0)) from = c.getLong(0)
                if (!c.isNull(1)) to = c.getLong(1)
            }
        }
        if (from < 0) return null
        db.readableDatabase.rawQuery("SELECT COUNT(*),AVG(bpm),MAX(bpm) FROM samples WHERE sid=? AND elapsed>=? AND elapsed<=?", arrayOf(id.toString(), from.toString(), (to ?: Long.MAX_VALUE).toString())).use { c ->
            if (c.moveToFirst()) return mapOf("id" to id, "count" to c.getInt(0),
                "avg" to if (c.isNull(1)) null else c.getDouble(1),
                "max" to if (c.isNull(2)) null else c.getInt(2), "endMarked" to (to != null))
        }
        return null
    }

    private fun setWindow(id: Long, key: String): Map<String, Any?>? {
        if (key.isEmpty()) return null
        var at = -1L
        var payload: JSONObject? = null
        db.readableDatabase.rawQuery("SELECT elapsed,kind,payload FROM events WHERE sid=? AND workout_key=? AND kind IN ('set_done','set_undo') ORDER BY id DESC LIMIT 1", arrayOf(id.toString(), key)).use { c ->
            if (c.moveToFirst() && c.getString(1) == "set_done") {
                at = c.getLong(0); payload = JSONObject(c.getString(2))
            }
        }
        if (at < 0) return null
        // Logging completion is not the measured start/end of muscular effort.
        // Return only observed HR in the twenty seconds before that marker.
        db.readableDatabase.rawQuery("SELECT COUNT(*),AVG(bpm),MAX(bpm),MIN(elapsed),MAX(elapsed) FROM samples WHERE sid=? AND elapsed>=? AND elapsed<=?", arrayOf(id.toString(), maxOf(0L, at - 20000L).toString(), at.toString())).use { c ->
            if (c.moveToFirst()) return mapOf(
                "exercise" to payload?.optString("exerciseName"), "setIndex" to payload?.optInt("setIndex"),
                "count" to c.getInt(0), "avg" to if (c.isNull(1)) null else c.getDouble(1),
                "max" to if (c.isNull(2)) null else c.getInt(2),
                "spanMs" to if(c.isNull(3) || c.isNull(4)) 0 else c.getLong(4)-c.getLong(3))
        }
        return null
    }

    private fun events(id: Long): String {
        val out = org.json.JSONArray()
        db.readableDatabase.rawQuery("SELECT at,elapsed,kind,payload FROM events WHERE sid=? ORDER BY id", arrayOf(id.toString())).use { c ->
            while (c.moveToNext()) out.put(JSONObject().apply {
                put("timestamp_ms", c.getLong(0)); put("elapsed_ms", c.getLong(1))
                put("kind", c.getString(2)); put("data", JSONObject(c.getString(3)))
            })
        }
        return out.toString()
    }

    private fun checkins(): List<Map<String, Any?>> {
        val rows = mutableListOf<Map<String, Any?>>()
        db.readableDatabase.rawQuery("SELECT id,at,sleep,energy,resting FROM checkins ORDER BY at DESC LIMIT 200", null).use { c ->
            while (c.moveToNext()) rows.add(mapOf("id" to c.getLong(0), "at" to c.getLong(1), "sleep" to c.getDouble(2),
                "energy" to c.getInt(3), "resting" to if(c.isNull(4)) null else c.getInt(4)))
        }
        return rows
    }

    companion object {
        private const val PERMISSION_REQUEST = 5387
        private var instance: SovereignHeartBridge? = null
        fun get(context: Context): SovereignHeartBridge = instance ?: SovereignHeartBridge(context.applicationContext).also { instance = it }
        // Bluetooth SIG Heart Rate Measurement flags: bit 0 = 16-bit value;
        // bits 1/2 = contact detected/supported. Reject truncated/no-contact packets.
        internal fun decodeHr(packet: ByteArray): Int? {
            if (packet.size < 2) return null
            val flags = packet[0].toInt() and 255
            if (flags and 4 != 0 && flags and 2 == 0) return null
            val wide = flags and 1 != 0
            if (wide && packet.size < 3) return null
            val hr = (packet[1].toInt() and 255) + if (wide) ((packet[2].toInt() and 255) shl 8) else 0
            return hr.takeIf { it in 20..250 }
        }
    }

    private class HeartDb(context: Context) : SQLiteOpenHelper(context, "sovereign-heart.db", null, 3) {
        override fun onConfigure(db: SQLiteDatabase) {
            db.setForeignKeyConstraintsEnabled(true)
            db.enableWriteAheadLogging()
        }
        override fun onCreate(db: SQLiteDatabase) {
            db.execSQL("CREATE TABLE sessions(id INTEGER PRIMARY KEY, started INTEGER NOT NULL, ended INTEGER, complete INTEGER NOT NULL DEFAULT 0)")
            db.execSQL("CREATE TABLE samples(id INTEGER PRIMARY KEY, sid INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE, at INTEGER NOT NULL, elapsed INTEGER NOT NULL, bpm INTEGER NOT NULL CHECK(bpm BETWEEN 20 AND 250))")
            db.execSQL("CREATE INDEX samples_sid ON samples(sid)")
            db.execSQL("CREATE TABLE checkins(id INTEGER PRIMARY KEY, at INTEGER NOT NULL, sleep REAL NOT NULL, energy INTEGER NOT NULL, resting INTEGER)")
            createEvents(db)
            createV3Indexes(db)
        }
        private fun createEvents(db: SQLiteDatabase) {
            db.execSQL("CREATE TABLE events(id INTEGER PRIMARY KEY, sid INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE, at INTEGER NOT NULL, elapsed INTEGER NOT NULL, kind TEXT NOT NULL, payload TEXT NOT NULL, workout_key TEXT NOT NULL DEFAULT '')")
            db.execSQL("CREATE INDEX events_sid ON events(sid)")
        }
        private fun createV3Indexes(db: SQLiteDatabase) {
            db.execSQL("CREATE INDEX IF NOT EXISTS samples_sid_elapsed ON samples(sid, elapsed)")
            db.execSQL("CREATE INDEX IF NOT EXISTS events_sid_key ON events(sid, workout_key)")
        }
        override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
            if (oldVersion < 1 || newVersion > 3) error("Unsupported sensor database migration")
            if (oldVersion < 2) createEvents(db)
            if (oldVersion < 3) createV3Indexes(db)
        }
    }
}
