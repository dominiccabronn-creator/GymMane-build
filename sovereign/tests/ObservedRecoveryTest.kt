package com.gymmane.app

fun main() {
    val start = 1000L
    val end = 31000L
    val points = (26000L..31000L step 1000L).map { HrPoint(it, 145) } +
        (86000L..96000L step 1000L).map { HrPoint(it, 118) }
    val result = checkNotNull(observedRecovery(points, start, end, 96000L))
    check(result.drop == 27 && result.endCount == 6 && result.afterCount == 11)
    check(observedRecovery(points, start, end, 95000L) == null)
    check(observedRecovery(points.take(6), start, end, 96000L) == null)
    check(observedRecovery(points.filter { it.elapsed !in 89000L..93000L }, start, end, 96000L) == null)
    check(observedRecovery(points.map { if(it.elapsed > end) it.copy(bpm = 0) else it }, start, end, 96000L) == null)
    check(observedRecovery(points.map { if(it.elapsed > end) it.copy(bpm = 150) else it }, start, end, 96000L)?.drop == -5)
    println("PASS: observed recovery windows, incomplete and invalid samples, signed difference")
}
