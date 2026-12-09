package com.gymmane.app

import android.content.ContentValues
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Versioned, bounded logical snapshot; no copying live database/WAL files.
 * - v1: legacy in-memory JSON (retained for backward-compatible restore).
 * - v2: streaming NDJSON+GZIP file snapshot via HeartSnapshotCodec (O(1) RAM, up to 5M rows).
 */
internal object HeartSnapshot {
    const val MAX_BYTES = 16 * 1024 * 1024
    private const val MAX_ROWS = 250000
    private val columns = HeartSnapshotCodec.tableColumns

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
                            row.put(cursorValue(cursor, i) ?: JSONObject.NULL)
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

    /** Streaming NDJSON+GZIP v2 export to an app-private temp file in O(1) memory. */
    fun exportFile(db: SQLiteDatabase, target: File) {
        db.beginTransaction()
        try {
            HeartSnapshotCodec.writeStreamFile(target) { emit ->
                for ((table, names) in columns) {
                    db.query(table, names.toTypedArray(), null, null, null, null, "id").use { cursor ->
                        while (cursor.moveToNext()) {
                            val row = ArrayList<Any?>(names.size)
                            for (i in names.indices) row.add(cursorValue(cursor, i))
                            emit(table, row)
                        }
                    }
                }
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    private fun cursorValue(cursor: Cursor, index: Int): Any? = when (cursor.getType(index)) {
        Cursor.FIELD_TYPE_NULL -> null
        Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(index)
        Cursor.FIELD_TYPE_FLOAT -> cursor.getDouble(index)
        Cursor.FIELD_TYPE_STRING -> cursor.getString(index)
        else -> error("Unsupported column")
    }

    private fun toContentValues(table: String, validated: List<Any?>): ContentValues {
        val names = columns[table] ?: error("Unknown table $table")
        val out = ContentValues()
        for ((i, name) in names.withIndex()) {
            when (val v = validated[i]) {
                null -> out.putNull(name)
                is Long -> out.put(name, v)
                is Int -> out.put(name, v.toLong())
                is Double -> out.put(name, v)
                is String -> out.put(name, v)
                else -> error("Unsupported value")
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
            for (table in columns.keys) {
                val rows = root.getJSONArray(table)
                for (i in 0 until rows.length()) {
                    val arr = rows.getJSONArray(i)
                    val list = ArrayList<Any?>(arr.length())
                    for (j in 0 until arr.length()) list.add(if (arr.isNull(j)) null else arr.get(j))
                    val validated = HeartSnapshotCodec.validateRow(table, list) { JSONObject(it) }
                    db.insertOrThrow(table, null, toContentValues(table, validated))
                }
            }
            db.rawQuery("PRAGMA foreign_key_check", null).use { require(!it.moveToFirst()) }
            if (!validateOnly) db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    /** Streaming NDJSON+GZIP v2 restore/validate in O(1) memory inside one transaction. */
    fun restoreFile(db: SQLiteDatabase, file: File, validateOnly: Boolean) {
        db.beginTransaction()
        try {
            for (table in columns.keys.toList().asReversed()) db.delete(table, null, null)
            HeartSnapshotCodec.readStreamFile(file, jsonObjectValidator = { JSONObject(it) }) { table, validated ->
                db.insertOrThrow(table, null, toContentValues(table, validated))
            }
            db.rawQuery("PRAGMA foreign_key_check", null).use { require(!it.moveToFirst()) }
            if (!validateOnly) db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }
}
