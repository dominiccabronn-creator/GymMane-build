package com.gymmane.app

internal data class HrPoint(val elapsed: Long, val bpm: Int)
internal data class ObservedRecovery(val endBpm: Int, val afterBpm: Int, val endCount: Int, val afterCount: Int) {
    val drop get() = endBpm - afterBpm
}

/** Observed window medians, not a clinically standardized HR recovery test. */
internal fun observedRecovery(points: List<HrPoint>, start: Long, end: Long, now: Long): ObservedRecovery? {
    if (start < 0 || end <= start || end - start < 5000L || now - end < 65000L) return null
    val valid = points.filter { it.bpm in 20..250 }
    val before = valid.filter { it.elapsed in maxOf(start, end - 5000L)..end }
        .distinctBy { it.elapsed }.sortedBy { it.elapsed }
    val after = valid.filter { it.elapsed in (end + 55000L)..(end + 65000L) }
        .distinctBy { it.elapsed }.sortedBy { it.elapsed }
    fun covered(p: List<HrPoint>, from: Long, to: Long): Boolean =
        p.size >= 3 && p.first().elapsed - from <= 2500L &&
            to - p.last().elapsed <= 2500L &&
            p.zipWithNext().all { (a,b) -> b.elapsed - a.elapsed <= 3500L }
    if (!covered(before, maxOf(start, end - 5000L), end) ||
        !covered(after, end + 55000L, end + 65000L)) return null
    fun median(p: List<HrPoint>): Int {
        val values = p.map { it.bpm }.sorted()
        return (values[(values.size - 1) / 2] + values[values.size / 2]) / 2
    }
    return ObservedRecovery(median(before), median(after), before.size, after.size)
}
