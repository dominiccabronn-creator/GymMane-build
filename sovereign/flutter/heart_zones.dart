/// Descriptive, not clinical, heart-rate zone statistics.
class HeartZones {
  static int zone(int bpm, int hrMax) {
    if (hrMax < 100 || hrMax > 250 || bpm < 20 || bpm > 250) {
      throw ArgumentError('Invalid heart rate or configured maximum');
    }
    final ratio = bpm / hrMax;
    if (ratio < .5) return 0;
    if (ratio < .6) return 1;
    if (ratio < .7) return 2;
    if (ratio < .8) return 3;
    if (ratio < .9) return 4;
    return 5;
  }

  /// Credit the preceding sample only for gaps <= 5 seconds. Never fill
  /// longer gaps or assume time after the last sample. Result in milliseconds.
  static List<int> durations(List<({int elapsedMs, int bpm})> samples, int hrMax) {
    final totals = List<int>.filled(6, 0);
    for (var i = 1; i < samples.length; i++) {
      final previous = samples[i - 1];
      final gap = samples[i].elapsedMs - previous.elapsedMs;
      if (gap <= 0 || gap > 5000) continue;
      totals[zone(previous.bpm, hrMax)] += gap;
    }
    return totals;
  }

  static List<({int elapsedMs, int bpm})> parseCsv(String csv) {
    final result = <({int elapsedMs, int bpm})>[];
    for (final line in csv.split('\n').skip(1)) {
      final cols = line.trim().split(',');
      if (cols.length != 3) continue;
      final elapsed = int.tryParse(cols[1]);
      final bpm = int.tryParse(cols[2]);
      if (elapsed == null || elapsed < 0 || bpm == null || bpm < 20 || bpm > 250) continue;
      result.add((elapsedMs: elapsed, bpm: bpm));
    }
    return result;
  }
}
