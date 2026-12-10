package com.gymmane.app

import android.annotation.SuppressLint
import android.bluetooth.*
import android.os.Handler
import android.os.Looper
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.UUID
import kotlin.math.sqrt

/** An opt-in PMD stream on the same connection as the ordinary HR subscription. */
@SuppressLint("MissingPermission")
@Suppress("DEPRECATION")
internal class VerityStreams(
    private val onStreamError: () -> Unit,
    private val resetLink: () -> Unit
) {
    companion object {
        fun header(kind: Int): String {
            val fields = when (kind) {
                1 -> "ppg0,ppg1,ppg2,ambient"
                2 -> "x_mg,y_mg,z_mg"
                else -> "ppi_ms,error_ms,bpm,quality_flags"
            }
            return "frame_time_ns,index_in_frame,$fields"
        }

        private fun pmd(short: String) = UUID.fromString("fb005c$short-02e7-f387-1cad-8acd2d8df0c8")
        val service = pmd("80")
        val control = pmd("81")
        val data = pmd("82")
        private val cccd = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    }
    private val main = Handler(Looper.getMainLooper())
    private var gatt: BluetoothGatt? = null
    private enum class Phase { IDLE, MTU, CONTROL, DATA, SETTINGS, START, LIVE, STOP }
    private var phase = Phase.IDLE
    private val response = java.io.ByteArrayOutputStream()
    private var type = 0
    private var output: WorkoutStreamFile? = null
    private var exportable = false
    private var stopRequested = false
    private var latest = emptyList<Int>()
    private var rows = 0
    private var factor = 1f
    private var csv = StringBuilder()
    private var previous: Int? = null
    private var squared = 0.0
    private var pairs = 0
    private var issue = ""
    private val timeout = Runnable {
        if (phase == Phase.LIVE) stop()
        else fail("Polar BLE timeout", phase == Phase.START || phase == Phase.STOP)
    }

    fun status() = mapOf("type" to type, "active" to (phase != Phase.IDLE), "live" to (phase == Phase.LIVE),
        "latest" to latest, "exportable" to exportable, "rows" to rows, "error" to issue, "rmssd" to if (pairs >= 10) sqrt(squared / pairs) else null)
    fun activePpi() = type == 3 && phase != Phase.IDLE
    fun export(): String { check(exportable && rows > 0 && phase == Phase.IDLE); return csv.toString() }

    private fun advance(next: Phase, delay: Long = 10000) {
        phase = next
        main.removeCallbacks(timeout)
        main.postDelayed(timeout, delay)
    }

    fun start(g: BluetoothGatt, kind: Int, output: WorkoutStreamFile? = null) {
        require(kind in 1..3)
        check(phase == Phase.IDLE && g.getService(service) != null)
        type = kind
        rows = 0
        latest = emptyList()
        pairs = 0
        previous = null
        squared = 0.0
        factor = 1f
        issue = ""
        csv = StringBuilder(header(kind)).append('\n')
        this.output = output
        exportable = output == null
        stopRequested = false
        gatt = g
        advance(Phase.MTU)
        if (!g.requestMtu(232)) fail("Could not request Polar MTU")
    }

    fun mtu(g: BluetoothGatt, size: Int, status: Int) {
        if (g !== gatt || phase != Phase.MTU) return
        if (status != 0 || size < 70) { fail("Polar MTU unavailable"); return }
        subscribe(control, Phase.CONTROL)
    }

    private fun subscribe(id: UUID, next: Phase) {
        val g = gatt ?: return
        val ch = g.getService(service)?.getCharacteristic(id)
        val descriptor = ch?.getDescriptor(cccd)
        if (ch == null || descriptor == null || !g.setCharacteristicNotification(ch, true)) {
            fail("Polar stream unavailable"); return
        }
        descriptor.value = if (ch.properties and BluetoothGattCharacteristic.PROPERTY_INDICATE != 0)
            BluetoothGattDescriptor.ENABLE_INDICATION_VALUE else BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
        advance(next)
        if (!g.writeDescriptor(descriptor)) fail("Bluetooth busy")
    }

    fun descriptor(g: BluetoothGatt, id: UUID, status: Int) {
        if (g !== gatt) return
        if (status != 0) { fail("Polar subscription failed ($status)"); return }
        if (id == control && phase == Phase.CONTROL) subscribe(data, Phase.DATA)
        if (id == data && phase == Phase.DATA) {
            if (type == 3) command(2, byteArrayOf(), Phase.START)
            else command(1, byteArrayOf(), Phase.SETTINGS)
        }
    }

    private fun command(op: Int, settings: ByteArray, next: Phase) {
        val g = gatt ?: return
        val ch = g.getService(service).getCharacteristic(control)
        ch.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
        ch.value = byteArrayOf(op.toByte(), type.toByte()) + settings
        response.reset()
        advance(next)
        if (!g.writeCharacteristic(ch)) fail("Polar command unavailable", next == Phase.STOP)
    }

    fun packet(g: BluetoothGatt, id: UUID, bytes: ByteArray) {
        if (g !== gatt) return
        if (id == control) {
            if (bytes.size < 4 || bytes[0] != 0xf0.toByte() || bytes[2].toInt() != type) return
            val start = phase == Phase.START && bytes[1].toInt() == 2
            val stop = phase == Phase.STOP && bytes[1].toInt() == 3
            val settings = phase == Phase.SETTINGS && bytes[1].toInt() == 1
            if (!start && !stop && !settings) return
            if (bytes[3].toInt() != 0) { fail("Polar command rejected (${bytes[3]})", stop); return }
            if (stop) { detach(); return }
            if (bytes.size > 5) response.write(bytes, 5, bytes.size - 5)
            if (response.size() > 4096) { fail("Polar settings too large", start); return }
            if (bytes.size > 4 && bytes[4].toInt() != 0) return
            try {
                val input = ByteBuffer.wrap(response.toByteArray()).order(ByteOrder.LITTLE_ENDIAN)
                val selected = java.io.ByteArrayOutputStream()
                while (input.hasRemaining()) {
                    val key = input.get().toInt() and 255
                    val count = input.get().toInt() and 255
                    val width = when (key) { 0,1,2 -> 2; 3,5 -> 4; 4 -> 1; else -> error("Unknown setting") }
                    require(count > 0 && input.remaining() >= count * width)
                    val value = ByteArray(width)
                    input.get(value)
                    input.position(input.position() + (count - 1) * width)
                    if (settings && key != 5) {
                        selected.write(key)
                        selected.write(1)
                        selected.write(value)
                    } else if (start && key == 5) {
                        factor = ByteBuffer.wrap(value).order(ByteOrder.LITTLE_ENDIAN).float
                        require(factor.isFinite() && factor > 0)
                    }
                }
                if (settings) { command(2, selected.toByteArray(), Phase.START); return }
            } catch (_: RuntimeException) { fail("Unsupported Polar settings", start); return }
            advance(Phase.LIVE, 60000)
            if (output != null) main.removeCallbacks(timeout)
            if (stopRequested) stop()
        } else if (id == data && phase == Phase.LIVE && bytes.firstOrNull()?.toInt() == type) {
            try {
                val file = output
                val samples = ArrayList<IntArray>()
                var frameTime = 0L
                PolarFrame.decode(bytes, type, factor) { time, _, values ->
                    require(samples.size < 1024)
                    frameTime = time
                    samples.add(values)
                }
                val batch = StringBuilder()
                for ((index, values) in samples.withIndex()) {
                    if (file == null && rows >= 12000) break
                    batch.append(frameTime).append(',').append(index)
                    values.forEach { batch.append(',').append(it) }
                    batch.append('\n')
                    rows++
                    if (type == 3) updateIntervals(values)
                }
                samples.lastOrNull()?.let { latest = it.toList() }
                if (file != null) file.append(batch.toString()) else csv.append(batch)
                if (file == null && rows >= 12000) stop()
            } catch (_: RuntimeException) {
                issue = "Unsupported or truncated Polar frame"
                stop()
                onStreamError()
            }
        }
    }

    private fun updateIntervals(v: IntArray) {
        val flags = v[3]
        val valid = v[0] > 0 && v[1] <= 30 && flags and 1 == 0 && (flags and 4 == 0 || flags and 2 != 0)
        if (valid) previous?.let { val d = v[0].toDouble() - it; squared += d * d; pairs++ }
        previous = if (valid) v[0] else null
    }

    fun stop() {
        stopRequested = true
        if (phase == Phase.LIVE) command(3, byteArrayOf(), Phase.STOP)
    }

    private fun fail(message: String, reset: Boolean = false) {
        issue = message
        detach()
        onStreamError()
        if (reset) resetLink()
    }

    fun detach() {
        main.removeCallbacks(timeout)
        phase = Phase.IDLE
        gatt = null
        output = null
    }
}
