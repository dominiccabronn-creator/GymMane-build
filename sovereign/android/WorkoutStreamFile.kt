package com.gymmane.app

import android.content.ContentValues
import android.content.Context
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import java.io.BufferedWriter
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/** Writes only after the user selects a workout CSV. One bounded queue per file. */
internal class WorkoutStreamFile(
    context: Context, val type: Int, id: Long,
    private val onError: (WorkoutStreamFile, String) -> Unit
) {
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private val pending = AtomicInteger()
    private var closed = false
    private var output: BufferedWriter? = null // owned by io
    private var failed = false // owned by io

    init {
        io.execute {
            try {
                val name = if (type == 1) "ppg" else "acc"
                val resolver = context.contentResolver
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, "polar-$id-$name.csv")
                    put(MediaStore.MediaColumns.MIME_TYPE, "text/csv")
                    put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/GymMane")
                }) ?: error("Cannot create CSV")
                output = checkNotNull(resolver.openOutputStream(uri)).bufferedWriter()
                output!!.appendLine(VerityStreams.header(type))
                output!!.flush()
            } catch (e: Exception) { report(e) }
        }
    }

    private fun report(e: Exception) {
        if (failed) return
        failed = true
        main.post { onError(this, e.message ?: "CSV write failed") }
    }

    fun append(frame: String) {
        if (closed) return
        if (pending.get() >= 64) {
            onError(this, "CSV storage too slow")
            return
        }
        pending.incrementAndGet()
        io.execute {
            try {
                if (!failed) {
                    output!!.write(frame)
                    output!!.flush()
                }
            } catch (e: Exception) { report(e) }
            finally { pending.decrementAndGet() }
        }
    }

    fun close() {
        if (closed) return
        closed = true
        io.execute { try { output?.close() } catch (e: Exception) { report(e) } }
        io.shutdown()
    }
}
