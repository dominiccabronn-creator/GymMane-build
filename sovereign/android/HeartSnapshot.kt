package com.gymmane.app

import android.content.ContentValues
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import org.json.JSONArray
import org.json.JSONObject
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
 * Versioned, bounded logical snapshot; no copying live database/WAL files.
 * - v1: legacy in-memory JSON (retained for backward-compatible restore).
 * - v2: streaming NDJSON+GZIP file snapshot (O(1) RAM, up to 5M rows / ~1,388h).
 */
internal object HeartSnapshot {
    const val MAX_BYTES = 16 * 1024 * 1024
    private const val MAX_ROWS = 250000
    const val MAX_STREAM_ROWS = 5_000_000
    const val MAX_STREAM_BYTES = 256L * 1024L * 1024L
    const val MAX_COMPRESSED_BYTES = 64L * 1024L * 1024L

    private val allowedEventKinds = setOf(
        "workout_start", "workout_end", "set_done", "set_undo",
        "pause", "resume", "exercise", "set_rpe", "symptoms",
        "rest_start", "rest_end", "set_start", "set_end"
    )

    private val columns = linkedMapOf(
        "sessions" to listOf("id", "started", "ended", "complete"),
        "samples" to listOf("id", "sid", "at", "elapsed", "bpm"),
        "events" to listOf("id", "sid", "at", "elapsed", "kind", "payload", "workout_key"),
        "checkins" to listOf("id", "at", "sleep", "energy", "resting")
    )

    fun export(db: SQLiteDatabase): String {
        db.beginTransaction()
        try {
            val root = JSONObject().put("version", 1)
            var rows = 0
            var bytes = 128
            for ((table, names) in columns) {
                val out = JSONArray()
                db.query(table, names.toTypedArray(), null, null, null, null, "id").use { cursor ->
                    while (cursor.moveToNext()) {
                        require(++rows <= MAX_ROWS)
                        val row = cursorRow(cursor, names.size)
                        bytes += row.toString().toByteArray(Charsets.UTF_8).size + 1
                        require(bytes <= MAX_BYTES)
                        out.put(row)
                    }
                }
                root.put(table, out)
            }
            val result = root.toString()
            require(result.toByteArray(Charsets.UTF_8).size <= MAX_BYTES)
            db.setTransactionSuccessful()
            return result
        } finally {
            db.endTransaction()
        }
    }

    /** Streaming NDJSON+GZIP v2 export to an app-private temp file in O(1) memory. */
    fun exportFile(db: SQLiteDatabase, target: File) {
        val tmp = File(target.parentFile, "${target.name}.part")
        db.beginTransaction()
        try {
            var rows = 0
            var rawBytes = 0L
            BufferedWriter(OutputStreamWriter(GZIPOutputStream(BufferedOutputStream(FileOutputStream(tmp), 16384)), Charsets.UTF_8), 16384).use { writer ->
                val header = "{\"version\":2}\n"
                rawBytes += header.length
                writer.write(header)
                for ((table, names) in columns) {
                    db.query(table, names.toTypedArray(), null, null, null, null, "id").use { cursor ->
                        while (cursor.moveToNext()) {
                            require(++rows <= MAX_STREAM_ROWS)
                            val entry = JSONArray().put(table)
                            for (i in names.indices) {
                                entry.put(cursorValue(cursor, i))
                            }
                            val line = entry.toString()
                            rawBytes += line.toByteArray(Charsets.UTF_8).size + 1L
                            require(rawBytes <= MAX_STREAM_BYTES)
                            writer.write(line)
                            writer.write('\n'.code)
                        }
                    }
                }
            }
            require(tmp.length() in 1..MAX_COMPRESSED_BYTES)
            if (target.exists()) target.delete()
            check(tmp.renameTo(target)) { "Could not finalize snapshot file" }
            db.setTransactionSuccessful()
        } catch (e: Exception) {
            tmp.delete()
            throw e
        } finally {
            db.endTransaction()
        }
    }

    private fun cursorRow(cursor: Cursor, size: Int): JSONArray {
        val row = JSONArray()
        for (i in 0 until size) row.put(cursorValue(cursor, i))
        return row
    }

    private fun cursorValue(cursor: Cursor, index: Int): Any = when (cursor.getType(index)) {
        Cursor.FIELD_TYPE_NULL -> JSONObject.NULL
        Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(index)
        Cursor.FIELD_TYPE_FLOAT -> cursor.getDouble(index)
        Cursor.FIELD_TYPE_STRING -> cursor.getString(index)
        else -> error("Unsupported column")
    }

    private fun integer(row: JSONArray, index: Int): Long {
        val n = row.get(index)
        require(n is Int || n is Long)
        return (n as Number).toLong()
    }

    private fun boundedText(row: JSONArray, index: Int, limit: Int): String {
        val text = row.get(index)
        require(text is String && text.toByteArray(Charsets.UTF_8).size <= limit)
        return text
    }

    private fun values(table: String, names: List<String>, row: JSONArray, offset: Int = 0): ContentValues {
        require(row.length() == names.size + offset)
        val out = ContentValues()
        for ((idx, name) in names.withIndex()) {
            val i = idx + offset
            when {
                row.isNull(i) -> {
                    require(table == "checkins" && name == "resting")
                    out.putNull(name)
                }
                name == "sleep" -> {
                    val raw = row.get(i)
                    require(raw is Number)
                    val value = raw.toDouble()
                    require(value.isFinite() && value in 0.0..24.0)
                    out.put(name, value)
                }
                name in setOf("kind", "payload", "workout_key") -> {
                    val value = boundedText(row, i, if (name == "payload") 64000 else 4096)
                    if (name == "payload") JSONObject(value)
                    if (name == "kind") require(value in allowedEventKinds)
                    out.put(name, value)
                }
                else -> {
                    val value = integer(row, i)
                    when (name) {
                        "id", "sid" -> require(value > 0)
                        "complete" -> require(value in 0L..1L)
                        "bpm", "resting" -> require(value in 20L..250L)
                        "energy" -> require(value in 1L..5L)
                        else -> require(value >= 0L)
                    }
                    out.put(name, value)
                }
            }
        }
        return out
    }

    /** Validation uses the same transaction/constraints as restore but rolls back. */
    fun restore(db: SQLiteDatabase, text: String, validateOnly: Boolean) {
        require(text.length <= MAX_BYTES && text.toByteArray(Charsets.UTF_8).size <= MAX_BYTES)
        val root = JSONObject(text)
        require(root.get("version") == 1)
        require(root.keys().asSequence().toSet() == columns.keys + "version")
        var count = 0
        for (table in columns.keys) {
            val n = root.getJSONArray(table).length()
            require(n <= MAX_ROWS - count)
            count += n
        }
        db.beginTransaction()
        try {
            for (table in columns.keys.toList().asReversed()) db.delete(table, null, null)
            for ((table, names) in columns) {
                val rows = root.getJSONArray(table)
                for (i in 0 until rows.length()) {
                    db.insertOrThrow(table, null, values(table, names, rows.getJSONArray(i)))
                }
            }
            db.rawQuery("PRAGMA foreign_key_check", null).use { require(!it.moveToFirst()) }
            if (!validateOnly) db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    private class BoundedInputStream(private val inner: InputStream, private val limit: Long) : InputStream() {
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

    /** Streaming NDJSON+GZIP v2 restore/validate in O(1) memory inside one transaction. */
    fun restoreFile(db: SQLiteDatabase, file: File, validateOnly: Boolean) {
        require(file.isFile && file.length() in 1..MAX_COMPRESSED_BYTES)
        db.beginTransaction()
        try {
            for (table in columns.keys.toList().asReversed()) db.delete(table, null, null)
            val gzip = GZIPInputStream(BufferedInputStream(FileInputStream(file), 16384), 16384)
            BufferedReader(InputStreamReader(BoundedInputStream(gzip, MAX_STREAM_BYTES), Charsets.UTF_8), 16384).use { reader ->
                val headerLine = reader.readLine() ?: error("Empty snapshot")
                val header = JSONObject(headerLine)
                require(header.get("version") == 2 && header.length() == 1)
                var count = 0
                while (true) {
                    val line = reader.readLine() ?: break
                    if (line.isEmpty()) continue
                    require(++count <= MAX_STREAM_ROWS)
                    val entry = JSONArray(line)
                    require(entry.length() >= 2)
                    val table = entry.getString(0)
                    val names = columns[table] ?: error("Unknown table $table")
                    db.insertOrThrow(table, null, values(table, names, entry, offset = 1))
                }
            }
            db.rawQuery("PRAGMA foreign_key_check", null).use { require(!it.moveToFirst()) }
            if (!validateOnly) db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }
}
