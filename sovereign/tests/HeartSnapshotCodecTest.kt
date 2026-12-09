import com.gymmane.app.HeartSnapshotCodec
import java.io.File
import java.io.FileOutputStream
import java.util.zip.GZIPOutputStream

fun main() {
    val dir = File(System.getProperty("java.io.tmpdir"), "heart-codec-test-${System.nanoTime()}").apply { mkdirs() }
    try {
        // 1. 300,000-row streaming roundtrip (exceeds old v1 250,000-row crash ceiling!)
        val bigFile = File(dir, "big-300k.ndjson.gz")
        val written = HeartSnapshotCodec.writeStreamFile(bigFile) { emit ->
            emit("sessions", listOf(1L, 1700000000000L, 1700300000000L, 1L))
            for (i in 1L..300_000L) {
                emit("samples", listOf(i, 1L, 1700000000000L + i * 1000L, i * 1000L, 60L + (i % 120L)))
            }
            emit("events", listOf(1L, 1L, 1700000005000L, 5000L, "set_done", "{\"reps\":10,\"note\":\"quoted \\\"ok\\\"\"}", "wk1"))
            emit("checkins", listOf(1L, 1700000000000L, 7.5, 4L, null))
        }
        check(written == 300_003) { "Expected 300003 written, got $written" }
        check(bigFile.length() < 4 * 1024 * 1024) { "Expected tight gzip compression (<4 MiB), got ${bigFile.length()}" }

        var readSamples = 0
        var readEventPayload = ""
        var readCheckinResting: Any? = "unset"
        val readTotal = HeartSnapshotCodec.readStreamFile(bigFile) { table, vals ->
            when (table) {
                "samples" -> readSamples++
                "events" -> readEventPayload = vals[5] as String
                "checkins" -> readCheckinResting = vals[4]
            }
        }
        check(readTotal == 300_003 && readSamples == 300_000) { "Roundtrip mismatch: $readTotal / $readSamples" }
        check(readEventPayload == "{\"reps\":10,\"note\":\"quoted \\\"ok\\\"\"}") { "JSON escape mismatch: $readEventPayload" }
        check(readCheckinResting == null) { "Expected null resting HR" }

        // 2. Reject GZIP bomb exceeding maxStreamBytes
        val bombFile = File(dir, "bomb.ndjson.gz")
        GZIPOutputStream(FileOutputStream(bombFile)).use { gz ->
            gz.write("{\"version\":2}\n".toByteArray())
            val line = "[\"samples\",1,1,1700000000000,1000,120]\n".toByteArray()
            repeat(500) { gz.write(line) }
        }
        var bombRejected = false
        try {
            HeartSnapshotCodec.readStreamFile(bombFile, maxStreamBytes = 1024L) { _, _ -> }
        } catch (_: IllegalArgumentException) {
            bombRejected = true
        }
        check(bombRejected) { "GZIP bomb must be rejected" }

        // 3. Reject out-of-range BPM & unknown event kind
        val badBpm = File(dir, "bad-bpm.ndjson.gz")
        HeartSnapshotCodec.writeStreamFile(badBpm) { emit ->
            emit("samples", listOf(1L, 1L, 1700000000000L, 1000L, 251L))
        }
        var badBpmRejected = false
        try {
            HeartSnapshotCodec.readStreamFile(badBpm) { _, _ -> }
        } catch (_: IllegalArgumentException) {
            badBpmRejected = true
        }
        check(badBpmRejected) { "Out-of-range BPM must be rejected" }

        // 4. Reject row count overflow
        var rowLimitRejected = false
        try {
            HeartSnapshotCodec.readStreamFile(bigFile, maxRows = 100) { _, _ -> }
        } catch (_: IllegalArgumentException) {
            rowLimitRejected = true
        }
        check(rowLimitRejected) { "Row limit overflow must be rejected" }

        println("HeartSnapshotCodecTest PASSED: 300,003-row streaming roundtrip (${bigFile.length()} B gzipped) + bounds/bomb checks OK.")
    } finally {
        dir.deleteRecursively()
    }
}
