package com.gymmane.app

import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.BufferedReader
import java.io.BufferedWriter
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStream
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream

/**
 * Pure-Kotlin streaming NDJSON+GZIP v2 codec and schema validator for Polar
 * heart-rate snapshots (O(1) memory, up to 5,000,000 rows / ~1,388 hours).
 * Zero Android SDK dependencies so it is directly JVM-testable.
 */
internal object HeartSnapshotCodec {
    const val VERSION_V2 = 2
    const val MAX_STREAM_ROWS = 5_000_000
    const val MAX_STREAM_BYTES = 256L * 1024L * 1024L
    const val MAX_COMPRESSED_BYTES = 64L * 1024L * 1024L

    val allowedEventKinds = setOf(
        "workout_start", "workout_end", "set_done", "set_undo",
        "pause", "resume", "exercise", "set_rpe", "symptoms",
        "rest_start", "rest_end", "set_start", "set_end"
    )

    val tableColumns: LinkedHashMap<String, List<String>> = linkedMapOf(
        "sessions" to listOf("id", "started", "ended", "complete"),
        "samples" to listOf("id", "sid", "at", "elapsed", "bpm"),
        "events" to listOf("id", "sid", "at", "elapsed", "kind", "payload", "workout_key"),
        "checkins" to listOf("id", "at", "sleep", "energy", "resting")
    )

    class BoundedInputStream(private val inner: InputStream, private val limit: Long) : InputStream() {
        private var readTotal = 0L
        override fun read(): Int {
            val b = inner.read()
            if (b >= 0) {
                readTotal++
                if (readTotal > limit) throw IllegalArgumentException("Snapshot stream size limit exceeded")
            }
            return b
        }
        override fun read(b: ByteArray, off: Int, len: Int): Int {
            val n = inner.read(b, off, len)
            if (n > 0) {
                readTotal += n
                if (readTotal > limit) throw IllegalArgumentException("Snapshot stream size limit exceeded")
            }
            return n
        }
        override fun close() = inner.close()
    }

    /** Formats one validated row as a compact JSON array line (no external JSON lib needed). */
    fun formatRowLine(table: String, values: List<Any?>): String {
        val sb = StringBuilder(64)
        sb.append('[').append(quoteJson(table))
        for (v in values) {
            sb.append(',')
            when (v) {
                null -> sb.append("null")
                is Long -> sb.append(v)
                is Int -> sb.append(v)
                is Double -> {
                    require(v.isFinite()) { "Non-finite float" }
                    sb.append(v)
                }
                is String -> sb.append(quoteJson(v))
                else -> error("Unsupported value type")
            }
        }
        sb.append(']')
        return sb.toString()
    }

    fun quoteJson(s: String): String {
        val sb = StringBuilder(s.length + 2)
        sb.append('"')
        for (ch in s) {
            when (ch) {
                '"' -> sb.append("\\\"")
                '\\' -> sb.append("\\\\")
                '\b' -> sb.append("\\b")
                '\u000C' -> sb.append("\\f")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                else -> if (ch.code < 0x20) {
                    sb.append(String.format("\\u%04x", ch.code))
                } else {
                    sb.append(ch)
                }
            }
        }
        sb.append('"')
        return sb.toString()
    }

    /** Minimal strict parser for a single NDJSON row array `[table, v1, ...]`. */
    fun parseRowArray(line: String): List<Any?> {
        var pos = 0
        val n = line.length
        fun skipWs() { while (pos < n && line[pos] <= ' ') pos++ }
        fun parseString(): String {
            require(pos < n && line[pos] == '"') { "Expected string" }
            pos++
            val sb = StringBuilder()
            while (pos < n) {
                val c = line[pos++]
                when {
                    c == '"' -> return sb.toString()
                    c == '\\' -> {
                        require(pos < n) { "Truncated escape" }
                        when (val esc = line[pos++]) {
                            '"' -> sb.append('"')
                            '\\' -> sb.append('\\')
                            '/' -> sb.append('/')
                            'b' -> sb.append('\b')
                            'f' -> sb.append('\u000C')
                            'n' -> sb.append('\n')
                            'r' -> sb.append('\r')
                            't' -> sb.append('\t')
                            'u' -> {
                                require(pos + 4 <= n) { "Truncated unicode escape" }
                                sb.append(line.substring(pos, pos + 4).toInt(16).toChar())
                                pos += 4
                            }
                            else -> throw IllegalArgumentException("Invalid escape \\$esc")
                        }
                    }
                    c.code < 0x20 -> throw IllegalArgumentException("Unescaped control char")
                    else -> sb.append(c)
                }
            }
            throw IllegalArgumentException("Unterminated string")
        }
        fun parseValue(): Any? {
            skipWs()
            require(pos < n) { "Unexpected end of line" }
            return when (line[pos]) {
                '"' -> parseString()
                'n' -> {
                    require(line.startsWith("null", pos)) { "Invalid token" }
                    pos += 4
                    null
                }
                '-', in '0'..'9' -> {
                    val start = pos
                    if (line[pos] == '-') pos++
                    while (pos < n && line[pos] in '0'..'9') pos++
                    var isFloat = false
                    if (pos < n && line[pos] == '.') {
                        isFloat = true
                        pos++
                        require(pos < n && line[pos] in '0'..'9') { "Malformed float" }
                        while (pos < n && line[pos] in '0'..'9') pos++
                    }
                    if (pos < n && (line[pos] == 'e' || line[pos] == 'E')) {
                        isFloat = true
                        pos++
                        if (pos < n && (line[pos] == '+' || line[pos] == '-')) pos++
                        require(pos < n && line[pos] in '0'..'9') { "Malformed exponent" }
                        while (pos < n && line[pos] in '0'..'9') pos++
                    }
                    val token = line.substring(start, pos)
                    if (isFloat) token.toDouble() else token.toLong()
                }
                else -> throw IllegalArgumentException("Unsupported JSON token")
            }
        }
        skipWs()
        require(pos < n && line[pos] == '[') { "Expected array" }
        pos++
        val out = mutableListOf<Any?>()
        skipWs()
        if (pos < n && line[pos] == ']') {
            pos++
            skipWs()
            require(pos == n) { "Trailing tokens" }
            return out
        }
        while (true) {
            out.add(parseValue())
            skipWs()
            require(pos < n) { "Unterminated array" }
            when (line[pos]) {
                ',' -> pos++
                ']' -> {
                    pos++
                    skipWs()
                    require(pos == n) { "Trailing tokens" }
                    return out
                }
                else -> throw IllegalArgumentException("Expected ',' or ']'")
            }
        }
    }

    /** Validates table name, arity, types, and physiological/schema bounds. */
    fun validateRow(table: String, row: List<Any?>, jsonObjectValidator: (String) -> Unit = { s ->
        val t = s.trim()
        require(t.startsWith("{") && t.endsWith("}")) { "Payload must be JSON object" }
    }): List<Any?> {
        val names = tableColumns[table] ?: throw IllegalArgumentException("Unknown table $table")
        require(row.size == names.size) { "Column count mismatch for $table" }
        val out = ArrayList<Any?>(names.size)
        for ((i, name) in names.withIndex()) {
            val v = row[i]
            when {
                v == null -> {
                    require(table == "checkins" && name == "resting") { "Null disallowed for $table.$name" }
                    out.add(null)
                }
                name == "sleep" -> {
                    require(v is Number) { "Invalid sleep" }
                    val d = v.toDouble()
                    require(d.isFinite() && d in 0.0..24.0) { "Out-of-range sleep" }
                    out.add(d)
                }
                name == "kind" || name == "payload" || name == "workout_key" -> {
                    require(v is String) { "Expected string for $name" }
                    val limit = if (name == "payload") 64000 else 4096
                    require(v.toByteArray(Charsets.UTF_8).size <= limit) { "$name exceeds byte limit" }
                    if (name == "payload") jsonObjectValidator(v)
                    if (name == "kind") require(v in allowedEventKinds) { "Unknown event kind $v" }
                    out.add(v)
                }
                else -> {
                    require(v is Long || v is Int) { "Expected integer for $table.$name" }
                    val num = (v as Number).toLong()
                    when (name) {
                        "id", "sid" -> require(num > 0) { "ID must be positive" }
                        "complete" -> require(num in 0L..1L) { "Invalid complete flag" }
                        "bpm", "resting" -> require(num in 20L..250L) { "Out-of-range BPM" }
                        "energy" -> require(num in 1L..5L) { "Out-of-range energy" }
                        else -> require(num >= 0L) { "Negative timestamp/elapsed" }
                    }
                    out.add(num)
                }
            }
        }
        return out
    }

    /** Streams rows to a GZIP NDJSON v2 file atomically with strict row/byte caps. */
    fun writeStreamFile(
        target: File,
        maxRows: Int = MAX_STREAM_ROWS,
        maxStreamBytes: Long = MAX_STREAM_BYTES,
        maxCompressedBytes: Long = MAX_COMPRESSED_BYTES,
        producer: (emit: (table: String, values: List<Any?>) -> Unit) -> Unit
    ): Int {
        val tmp = File(target.parentFile, "${target.name}.part")
        var rows = 0
        var rawBytes = 0L
        try {
            BufferedWriter(
                OutputStreamWriter(
                    GZIPOutputStream(BufferedOutputStream(FileOutputStream(tmp), 16384)),
                    Charsets.UTF_8
                ),
                16384
            ).use { writer ->
                val header = "{\"version\":$VERSION_V2}\n"
                rawBytes += header.length
                writer.write(header)
                producer { table, values ->
                    require(++rows <= maxRows) { "Snapshot row limit exceeded" }
                    val line = formatRowLine(table, values)
                    rawBytes += line.toByteArray(Charsets.UTF_8).size + 1L
                    require(rawBytes <= maxStreamBytes) { "Snapshot uncompressed byte limit exceeded" }
                    writer.write(line)
                    writer.write('\n'.code)
                }
            }
            require(tmp.length() in 1..maxCompressedBytes) { "Snapshot compressed size limit exceeded" }
            if (target.exists()) target.delete()
            check(tmp.renameTo(target)) { "Could not finalize snapshot file" }
            return rows
        } catch (e: Exception) {
            tmp.delete()
            throw e
        }
    }

    /** Streams and validates rows from a GZIP NDJSON v2 file in O(1) memory. */
    fun readStreamFile(
        file: File,
        maxRows: Int = MAX_STREAM_ROWS,
        maxStreamBytes: Long = MAX_STREAM_BYTES,
        maxCompressedBytes: Long = MAX_COMPRESSED_BYTES,
        jsonObjectValidator: (String) -> Unit = { s ->
            val t = s.trim()
            require(t.startsWith("{") && t.endsWith("}")) { "Payload must be JSON object" }
        },
        consumer: (table: String, validatedValues: List<Any?>) -> Unit
    ): Int {
        require(file.isFile && file.length() in 1..maxCompressedBytes) { "Snapshot file size invalid" }
        var rows = 0
        val gzip = GZIPInputStream(BufferedInputStream(FileInputStream(file), 16384), 16384)
        BufferedReader(InputStreamReader(BoundedInputStream(gzip, maxStreamBytes), Charsets.UTF_8), 16384).use { reader ->
            val header = reader.readLine()?.trim() ?: throw IllegalArgumentException("Empty snapshot")
            require(header == "{\"version\":$VERSION_V2}") { "Unsupported snapshot header" }
            while (true) {
                val line = reader.readLine() ?: break
                if (line.isEmpty()) continue
                require(++rows <= maxRows) { "Snapshot row limit exceeded" }
                val parsed = parseRowArray(line)
                require(parsed.size >= 2 && parsed[0] is String) { "Malformed snapshot row" }
                val table = parsed[0] as String
                val validated = validateRow(table, parsed.subList(1, parsed.size), jsonObjectValidator)
                consumer(table, validated)
            }
        }
        return rows
    }
}
