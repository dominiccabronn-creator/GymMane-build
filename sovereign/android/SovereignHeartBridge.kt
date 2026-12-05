package com.gymmane.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import org.json.JSONObject
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.os.SystemClock
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

/** Process-owned BLE engine; an explicit foreground service owns active recordings. */
@SuppressLint("MissingPermission")
class SovereignHeartBridge private constructor(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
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
    private var state = "idle"
    private var error = ""
    private var bpm: Int? = null
    private var battery: Int? = null
    private var lastSample = 0L
    private var recording: Long? = null
    private var startElapsed = 0L
    private var count = 0
    private var sum = 0L
    private var peak = 0
    private val db = HeartDb(context)
    private val settings = context.getSharedPreferences("sovereign_heart_settings", Context.MODE_PRIVATE)
    private var closed = false

    init {
        db.writableDatabase.execSQL("UPDATE sessions SET ended = COALESCE((SELECT MAX(at) FROM samples WHERE sid=sessions.id),started), complete=0 WHERE ended IS NULL")
    }

    fun attach(activity: Activity, channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "status" -> result.success(status())
                    "permission" -> {
                        if (Build.VERSION.SDK_INT >= 31 && !allowed()) activity.requestPermissions(
                            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT), 5387)
                        result.success(allowed())
                    }
                    "scan" -> { scan(); result.success(null) }
                    "connect" -> { connect(call.argument<String>("id") ?: ""); result.success(null) }
                    "disconnect" -> { disconnect(); result.success(null) }
                    "start" -> { start(); result.success(null) }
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
                            val payload = JSONObject(args).toString()
                            require(payload.length <= 16000)
                            db.writableDatabase.insertOrThrow("events", null, ContentValues().apply {
                                put("sid", id); put("at", System.currentTimeMillis())
                                put("elapsed", SystemClock.elapsedRealtime() - startElapsed)
                                put("kind", kind); put("payload", payload)
                                put("workout_key", args["workoutKey"] as? String ?: "")
                            })
                        }
                        result.success(id.takeIf { it == expected })
                    }
                    "finishWorkout" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        val complete = call.argument<Boolean>("complete") == true
                        if (recording == id) finish(complete)
                        result.success(workoutSummary(id, call.argument<String>("key") ?: ""))
                    }
                    "setWindow" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        result.success(setWindow(id, call.argument<String>("key") ?: ""))
                    }
                    "events" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        result.success(events(id))
                    }
                    "history" -> result.success(history())
                    "delete" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        check(id != recording)
                        db.writableDatabase.delete("sessions", "id=?", arrayOf(id.toString()))
                        result.success(null)
                    }
                    "csv" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        result.success(csv(id))
                    }
                    "checkin" -> {
                        val sleep = call.argument<Number>("sleep")?.toDouble() ?: error("Missing sleep")
                        val energy = call.argument<Number>("energy")?.toInt() ?: error("Missing energy")
                        val resting = call.argument<Number>("resting")?.toInt()
                        require(sleep in 0.0..24.0 && energy in 1..5 && (resting == null || resting in 20..250))
                        db.writableDatabase.insertOrThrow("checkins", null, ContentValues().apply {
                            put("at", System.currentTimeMillis()); put("sleep", sleep); put("energy", energy)
                            if (resting != null) put("resting", resting)
                        })
                        result.success(null)
                    }
                    "checkins" -> result.success(checkins())
                    "deleteCheckin" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        db.writableDatabase.delete("checkins", "id=?", arrayOf(id.toString()))
                        result.success(null)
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

    private fun status(): Map<String, Any?> = mapOf(
        "supported" to (Build.VERSION.SDK_INT >= 31 && adapter != null),
        "permission" to allowed(), "enabled" to (allowed() && adapter?.isEnabled == true),
        "state" to state, "error" to error,
        "bpm" to bpm.takeIf { SystemClock.elapsedRealtime() - lastSample <= 5000 },
        "battery" to battery,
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
    private val connectTimeout = Runnable { if (state == "connecting") { disconnect(); error = "Connection timed out" } }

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
        val device = devices[id] ?: error("Scan and select a device first")
        disconnect()
        error = ""; state = "connecting"
        gatt = device.connectGatt(context, false, listener, BluetoothDevice.TRANSPORT_LE)
        if (gatt == null) { state = "idle"; error("Connection unavailable") }
        main.postDelayed(connectTimeout, 20000)
    }

    private fun disconnect() {
        stopScan()
        main.removeCallbacks(connectTimeout)
        finish(complete = false)
        val old = gatt; gatt = null
        runCatching { old?.disconnect() }
        runCatching { old?.close() }
        bpm = null; battery = null; state = "idle"
    }

    fun pause() { if (recording == null && scanning) { stopScan(); state = "idle" } }
    fun detach() { if (recording == null) disconnect() }
    fun active(): Boolean = recording != null
    fun serviceEnded() { if (recording != null) disconnect() }

    private fun fail(g: BluetoothGatt, message: String) {
        if (gatt !== g) return
        disconnect(); error = message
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

        override fun onDescriptorWrite(g: BluetoothGatt, descriptor: BluetoothGattDescriptor, status: Int) {
            main.post {
                if (gatt !== g || descriptor.uuid != cccd) return@post
                if (status == BluetoothGatt.GATT_SUCCESS) {
                    main.removeCallbacks(connectTimeout); state = "connected"
                    // Battery is optional; do not fail an otherwise working heart-rate link.
                    g.getService(batteryService)?.getCharacteristic(batteryLevel)?.let { ch ->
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
        if (characteristic != hrMeasurement) return
        val hr = decodeHr(packet) ?: return
        main.post {
            if (gatt !== g || closed || state != "connected") return@post
            bpm = hr; lastSample = SystemClock.elapsedRealtime()
            val id = recording ?: return@post
            try {
                val elapsed = lastSample - startElapsed
                if (elapsed > 6 * 3600_000L || count >= 100000) { finish(); return@post }
                db.writableDatabase.insertOrThrow("samples", null, ContentValues().apply {
                    put("sid", id); put("at", System.currentTimeMillis()); put("elapsed", elapsed); put("bpm", hr)
                })
                count++; sum += hr; peak = maxOf(peak, hr)
            } catch (_: Exception) { error = "Recording storage failed"; finish(complete = false) }
        }
    }

    private fun start() {
        check(state == "connected" && recording == null) { "Connect sensor first" }
        val now = System.currentTimeMillis()
        recording = db.writableDatabase.insertOrThrow("sessions", null, ContentValues().apply { put("started", now) })
        startElapsed = SystemClock.elapsedRealtime(); count = 0; sum = 0; peak = 0
        try {
            context.startForegroundService(Intent(context, SovereignHeartService::class.java))
        } catch (e: Exception) { finish(complete = false); throw e }
    }

    private fun finish(complete: Boolean = true) {
        val id = recording ?: return
        recording = null
        runCatching {
            db.writableDatabase.update("sessions", ContentValues().apply {
                put("ended", System.currentTimeMillis()); put("complete", if (complete) 1 else 0)
            }, "id=?", arrayOf(id.toString()))
        }.onFailure { error = "Could not finalize recording" }
        context.stopService(Intent(context, SovereignHeartService::class.java))
    }

    private fun history(): List<Map<String, Any?>> {
        val rows = mutableListOf<Map<String, Any?>>()
        db.readableDatabase.rawQuery("SELECT s.id,s.started,s.ended,s.complete,COUNT(p.id),AVG(p.bpm),MAX(p.bpm) FROM sessions s LEFT JOIN samples p ON p.sid=s.id WHERE s.ended IS NOT NULL GROUP BY s.id ORDER BY s.started DESC LIMIT 200", null).use { c ->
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

    private class HeartDb(context: Context) : SQLiteOpenHelper(context, "sovereign-heart.db", null, 2) {
        override fun onConfigure(db: SQLiteDatabase) { db.setForeignKeyConstraintsEnabled(true) }
        override fun onCreate(db: SQLiteDatabase) {
            db.execSQL("CREATE TABLE sessions(id INTEGER PRIMARY KEY, started INTEGER NOT NULL, ended INTEGER, complete INTEGER NOT NULL DEFAULT 0)")
            db.execSQL("CREATE TABLE samples(id INTEGER PRIMARY KEY, sid INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE, at INTEGER NOT NULL, elapsed INTEGER NOT NULL, bpm INTEGER NOT NULL CHECK(bpm BETWEEN 20 AND 250))")
            db.execSQL("CREATE INDEX samples_sid ON samples(sid)")
            db.execSQL("CREATE TABLE checkins(id INTEGER PRIMARY KEY, at INTEGER NOT NULL, sleep REAL NOT NULL, energy INTEGER NOT NULL, resting INTEGER)")
            createEvents(db)
        }
        private fun createEvents(db: SQLiteDatabase) {
            db.execSQL("CREATE TABLE events(id INTEGER PRIMARY KEY, sid INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE, at INTEGER NOT NULL, elapsed INTEGER NOT NULL, kind TEXT NOT NULL, payload TEXT NOT NULL, workout_key TEXT NOT NULL DEFAULT '')")
            db.execSQL("CREATE INDEX events_sid ON events(sid)")
        }
        override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
            if (oldVersion == 1 && newVersion == 2) createEvents(db)
            else error("Unsupported sensor database migration")
        }
    }
}
