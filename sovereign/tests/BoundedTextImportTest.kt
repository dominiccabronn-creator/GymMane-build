package com.gymmane.app

import java.io.ByteArrayInputStream
import java.io.InputStream
import java.io.IOException

fun main() {
    check(readBoundedText(ByteArrayInputStream(byteArrayOf()), 0) == "")
    check(readBoundedText(ByteArrayInputStream("șir".toByteArray(Charsets.UTF_8)), 4) == "șir")
    check(readBoundedText(ByteArrayInputStream("șir".toByteArray(Charsets.UTF_8)), 3) == null)
    check(readBoundedText(ByteArrayInputStream("a".repeat(8192).toByteArray()), 8192)?.length == 8192)
    check(readBoundedText(ByteArrayInputStream("a".repeat(8193).toByteArray()), 8192) == null)
    var consumed = 0
    val neverEnding = object : InputStream() {
        override fun read(): Int { consumed++; return 65 }
        override fun read(b: ByteArray, off: Int, len: Int): Int {
            b.fill(65.toByte(), off, off + len)
            consumed += len
            return len
        }
    }
    check(readBoundedText(neverEnding) == null)
    check(consumed == 2_000_001)
    val zeroReads = object : InputStream() {
        var offset = 0
        override fun read(b: ByteArray, off: Int, len: Int): Int = 0
        override fun read(): Int = if (offset++ < 2) 65 else -1
    }
    check(readBoundedText(zeroReads, 2) == "AA")
    val failing = object : InputStream() {
        override fun read(): Int = throw IOException("test")
    }
    check(runCatching { readBoundedText(failing) }.exceptionOrNull() is IOException)
    println("PASS: bounded text import, UTF-8 byte limit, exact boundary, endless stream and read failures")
}
