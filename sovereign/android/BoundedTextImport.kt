package com.gymmane.app

import java.io.ByteArrayOutputStream
import java.io.InputStream

/** Read at most limit + 1 bytes; the caller owns the stream. */
internal fun readBoundedText(input: InputStream, limit: Int = 2_000_000): String? {
    require(limit in 0..2_000_000)
    val buffer = ByteArray(8192)
    val output = ByteArrayOutputStream(minOf(limit, buffer.size))
    var remaining = limit
    while (true) {
        val count = input.read(buffer, 0, minOf(buffer.size, remaining + 1))
        if (count < 0) break
        if (count == 0) {
            val value = input.read()
            if (value < 0) break
            if (remaining == 0) return null
            output.write(value)
            remaining--
            continue
        }
        if (count > remaining) return null
        output.write(buffer, 0, count)
        remaining -= count
    }
    return String(output.toByteArray(), Charsets.UTF_8)
}
