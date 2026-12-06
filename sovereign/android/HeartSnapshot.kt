package com.gymmane.app

import android.content.ContentValues
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import org.json.JSONArray
import org.json.JSONObject

/** Versioned, bounded logical snapshot; no copying live database/WAL files. */
internal object HeartSnapshot {
    const val MAX_BYTES = 16 * 1024 * 1024
    private const val MAX_ROWS = 250000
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
                        val row = JSONArray()
                        for (i in names.indices) {
                            row.put(when (cursor.getType(i)) {
                                Cursor.FIELD_TYPE_NULL -> JSONObject.NULL
                                Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(i)
                                Cursor.FIELD_TYPE_FLOAT -> cursor.getDouble(i)
                                Cursor.FIELD_TYPE_STRING -> cursor.getString(i)
                                else -> error("Unsupported column")
                            })
                        }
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

    private fun values(table: String, names: List<String>, row: JSONArray): ContentValues {
        require(row.length() == names.size)
        val out = ContentValues()
        for ((i, name) in names.withIndex()) {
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
                    if (name == "kind") require(value in setOf("workout_start", "workout_end", "set_done", "set_undo", "pause", "resume", "exercise", "set_rpe", "symptoms", "rest_start", "rest_end", "set_start", "set_end"))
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
}
