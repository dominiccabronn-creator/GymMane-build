import 'dart:math' as math;

import '../models/daily_readiness.dart';
import 'heart_zones.dart';
import 'vo2_coach.dart';

/// Heart-rate zone threshold mode: standard %HRmax, Karvonen HRR%, or custom bpm.
enum HeartZoneMode { percentMax, karvonen, custom }

/// User-configurable heart-rate zone model (descriptive software reference, not clinical).
class HeartZoneConfig {
  const HeartZoneConfig({
    this.mode = HeartZoneMode.percentMax,
    this.restingHr,
    this.customBounds,
  });

  static const standard = HeartZoneConfig();

  final HeartZoneMode mode;
  final int? restingHr;
  final List<int>? customBounds;

  static bool validCustomBounds(List<int>? bounds, {int maxHr = 250}) {
    if (bounds == null || bounds.length != 5) return false;
    var prev = 39;
    for (final b in bounds) {
      if (b <= prev || b > maxHr || b > 249) return false;
      prev = b;
    }
    return true;
  }

  /// Lower bpm boundary for each of Z1, Z2, Z3, Z4, Z5.
  List<int> boundaries(int hrMax) {
    if (hrMax < 100 || hrMax > 250) {
      throw ArgumentError('Invalid configured HRmax');
    }
    if (mode == HeartZoneMode.custom &&
        validCustomBounds(customBounds, maxHr: hrMax)) {
      return List<int>.unmodifiable(customBounds!);
    }
    if (mode == HeartZoneMode.karvonen &&
        restingHr != null &&
        restingHr! >= 30 &&
        restingHr! <= 120 &&
        hrMax - restingHr! >= 30) {
      final rhr = restingHr!;
      final reserve = hrMax - rhr;
      return [
        for (final pct in const [0.50, 0.60, 0.70, 0.80, 0.90])
          (rhr + reserve * pct).round(),
      ];
    }
    return [
      for (final pct in const [50, 60, 70, 80, 90])
        (hrMax * pct + 99) ~/ 100,
    ];
  }

  int zoneFor(int bpm, int hrMax) {
    if (hrMax < 100 || hrMax > 250 || bpm < 20 || bpm > 250) {
      throw ArgumentError('Invalid heart rate or configured maximum');
    }
    if (mode == HeartZoneMode.percentMax) {
      return HeartZones.zone(bpm, hrMax);
    }
    final b = boundaries(hrMax);
    if (bpm < b[0]) return 0;
    if (bpm < b[1]) return 1;
    if (bpm < b[2]) return 2;
    if (bpm < b[3]) return 3;
    if (bpm < b[4]) return 4;
    return 5;
  }

  /// Credit the preceding sample only for gaps <= 5 seconds (ms per zone 0..5).
  List<int> durationsFor(List<({int elapsedMs, int bpm})> samples, int hrMax) {
    if (mode == HeartZoneMode.percentMax) {
      return HeartZones.durations(samples, hrMax);
    }
    final totals = List<int>.filled(6, 0);
    for (var i = 1; i < samples.length; i++) {
      final previous = samples[i - 1];
      final gap = samples[i].elapsedMs - previous.elapsedMs;
      if (gap <= 0 || gap > 5000) continue;
      totals[zoneFor(previous.bpm, hrMax)] += gap;
    }
    return totals;
  }

  Map<String, Object?> toJson() => {
        'mode': mode.name,
        if (restingHr != null) 'restingHr': restingHr,
        if (customBounds != null) 'customBounds': customBounds,
      };

  static HeartZoneConfig fromJson(Object? raw) {
    if (raw is! Map) return standard;
    final modeName = raw['mode'];
    final mode = HeartZoneMode.values
        .where((m) => m.name == modeName)
        .firstOrNull;
    if (mode == null) return standard;
    final rawRhr = raw['restingHr'];
    final rhr = rawRhr is int && rawRhr >= 30 && rawRhr <= 120 ? rawRhr : null;
    List<int>? bounds;
    final rawBounds = raw['customBounds'];
    if (rawBounds is List && rawBounds.length == 5 && rawBounds.every((x) => x is int)) {
      final parsed = rawBounds.cast<int>().toList(growable: false);
      if (validCustomBounds(parsed)) bounds = parsed;
    }
    if (mode == HeartZoneMode.custom && bounds == null) return standard;
    if (mode == HeartZoneMode.karvonen && rhr == null) return standard;
    return HeartZoneConfig(mode: mode, restingHr: rhr, customBounds: bounds);
  }
}

/// Descriptive Edwards TRIMP from observed seconds in zones Z0..Z5.
/// Z0 (<50% HRmax) contributes 0; Z1..Z5 carry weights 1..5 per minute.
double edwardsTrimp(List<int> zoneSeconds) {
  if (zoneSeconds.length < 6) return 0;
  var weighted = 0;
  for (var z = 1; z <= 5; z++) {
    final s = zoneSeconds[z];
    if (s > 0) weighted += s * z;
  }
  return weighted / 60.0;
}

enum CardioLoadStatus {
  insufficient,
  detraining,
  maintaining,
  productive,
  overreaching,
}

/// Local acute (7d) vs chronic (28d) Edwards TRIMP balance (descriptive, non-clinical).
class CardioLoadSummary {
  const CardioLoadSummary({
    required this.strain7d,
    required this.tolerance28d,
    required this.totalTrimp7d,
    required this.sessions7d,
    required this.sessions28d,
    required this.status,
    required this.dailyLoads14d,
    this.ratio,
  });

  final double strain7d;
  final double tolerance28d;
  final double totalTrimp7d;
  final int sessions7d;
  final int sessions28d;
  final CardioLoadStatus status;
  final List<double> dailyLoads14d;
  final double? ratio;

  static CardioLoadSummary compute(Iterable<AerobicLog> logs, DateTime now) {
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final byDay = List<double>.filled(28, 0.0);
    var sessions7d = 0;
    var sessions28d = 0;

    for (final log in logs) {
      if (log.name == 'rockport' || log.seconds <= 0 || log.at.isAfter(now)) {
        continue;
      }
      final lt = log.at.toLocal();
      final day = DateTime(lt.year, lt.month, lt.day);
      final ageDays = today.difference(day).inDays;
      if (ageDays < 0 || ageDays >= 28) continue;
      final load = edwardsTrimp(log.zones);
      if (!load.isFinite || load < 0) continue;
      byDay[ageDays] += load;
      sessions28d++;
      if (ageDays < 7) sessions7d++;
    }

    var sum7 = 0.0;
    for (var i = 0; i < 7; i++) {
      sum7 += byDay[i];
    }
    var sum28 = 0.0;
    for (var i = 0; i < 28; i++) {
      sum28 += byDay[i];
    }

    final strain = sum7 / 7.0;
    final tolerance = sum28 / 28.0;
    final daily14 = [for (var i = 13; i >= 0; i--) byDay[i]];

    if (sessions28d < 3 || tolerance < 2.0) {
      return CardioLoadSummary(
        strain7d: strain,
        tolerance28d: tolerance,
        totalTrimp7d: sum7,
        sessions7d: sessions7d,
        sessions28d: sessions28d,
        status: CardioLoadStatus.insufficient,
        dailyLoads14d: daily14,
      );
    }

    final ratio = strain / tolerance;
    final status = ratio < 0.80
        ? CardioLoadStatus.detraining
        : ratio < 1.00
            ? CardioLoadStatus.maintaining
            : ratio <= 1.30
                ? CardioLoadStatus.productive
                : CardioLoadStatus.overreaching;

    return CardioLoadSummary(
      strain7d: strain,
      tolerance28d: tolerance,
      totalTrimp7d: sum7,
      sessions7d: sessions7d,
      sessions28d: sessions28d,
      status: status,
      dailyLoads14d: daily14,
      ratio: ratio,
    );
  }
}

enum HrvBand { insufficient, belowBaseline, typical, aboveBaseline }

/// Rolling 7-day vs 30-day baseline morning HRV (RMSSD, ms) summary.
class HrvTrendSummary {
  const HrvTrendSummary({
    required this.count7d,
    required this.count30d,
    required this.band,
    this.latestMs,
    this.latestDay,
    this.avg7dMs,
    this.baseline30dMs,
    this.deltaPct,
    this.recentValues = const [],
  });

  final int count7d;
  final int count30d;
  final HrvBand band;
  final double? latestMs;
  final String? latestDay;
  final double? avg7dMs;
  final double? baseline30dMs;
  final double? deltaPct;
  final List<double> recentValues;

  static HrvTrendSummary compute(Iterable<DailyReadiness> entries, DateTime now) {
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final todayKey = DailyReadiness.dayKey(today);

    final valid = entries
        .where((e) =>
            e.valid &&
            e.hrvRmssd != null &&
            e.day.compareTo(todayKey) <= 0)
        .toList()
      ..sort((a, b) => b.day.compareTo(a.day));

    if (valid.isEmpty) {
      return const HrvTrendSummary(
        count7d: 0,
        count30d: 0,
        band: HrvBand.insufficient,
      );
    }

    final values7 = <double>[];
    final values30 = <double>[];
    final prior30 = <double>[];
    final latest = valid.first;

    for (final e in valid) {
      final parsed = DateTime.tryParse(e.day);
      if (parsed == null) continue;
      final age = today.difference(DateTime(parsed.year, parsed.month, parsed.day)).inDays;
      if (age < 0 || age >= 30) continue;
      final v = e.hrvRmssd!;
      values30.add(v);
      if (age < 7) values7.add(v);
      if (e.day != latest.day) prior30.add(v);
    }

    final avg7 = values7.isEmpty
        ? null
        : values7.reduce((a, b) => a + b) / values7.length;
    final baselineSource = prior30.length >= 3 ? prior30 : values30;
    final baseline = baselineSource.length >= 3
        ? baselineSource.reduce((a, b) => a + b) / baselineSource.length
        : null;

    double? deltaPct;
    var band = HrvBand.insufficient;
    if (baseline != null && baseline > 0 && latest.hrvRmssd != null) {
      deltaPct = ((latest.hrvRmssd! - baseline) / baseline) * 100.0;
      if (deltaPct < -15.0) {
        band = HrvBand.belowBaseline;
      } else if (deltaPct > 15.0) {
        band = HrvBand.aboveBaseline;
      } else {
        band = HrvBand.typical;
      }
    }

    final recentOrdered = valid.take(14).map((e) => e.hrvRmssd!).toList().reversed.toList();

    return HrvTrendSummary(
      count7d: values7.length,
      count30d: values30.length,
      band: band,
      latestMs: latest.hrvRmssd,
      latestDay: latest.day,
      avg7dMs: avg7,
      baseline30dMs: baseline,
      deltaPct: deltaPct,
      recentValues: recentOrdered,
    );
  }
}

class PolarFlowImportResult {
  const PolarFlowImportResult({
    required this.log,
    required this.sampleCount,
    required this.format,
  });

  final AerobicLog log;
  final int sampleCount;
  final String format;
}

const polarFlowImportMaxBytes = 2000000;

Sport _mapPolarSport(String? raw, Sport fallback) {
  if (raw == null || raw.trim().isEmpty) return fallback;
  final s = raw.toLowerCase();
  if (s.contains('airbike') || s.contains('air bike') || s.contains('assault')) {
    return Sport.airBike;
  }
  if (s.contains('row') || s.contains('erg') || s.contains('vasl')) {
    return Sport.rowing;
  }
  if (s.contains('rope') || s.contains('skip') || s.contains('coard')) {
    return Sport.jumpRope;
  }
  if (s.contains('indoor') || s.contains('spin') || s.contains('stationary')) {
    return Sport.indoorBike;
  }
  if (s.contains('bik') || s.contains('cycl')) {
    return Sport.bike;
  }
  if (s.contains('run') || s.contains('jog') || s.contains('treadmill')) {
    return Sport.run;
  }
  return fallback;
}

int? _parseClockSeconds(String raw) {
  final parts = raw.trim().split(':');
  if (parts.length == 3) {
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final s = double.tryParse(parts[2]);
    if (h == null || m == null || s == null || h < 0 || m < 0 || m >= 60 || s < 0 || s >= 60) {
      return null;
    }
    return h * 3600 + m * 60 + s.round();
  }
  if (parts.length == 2) {
    final m = int.tryParse(parts[0]);
    final s = double.tryParse(parts[1]);
    if (m == null || s == null || m < 0 || s < 0 || s >= 60) return null;
    return m * 60 + s.round();
  }
  return null;
}

DateTime? _parsePolarDate(String dateRaw, String timeRaw) {
  final d = dateRaw.trim();
  final t = timeRaw.trim();
  int? y, mo, da;
  final iso = RegExp(r'^(\d{4})[-./](\d{1,2})[-./](\d{1,2})$').firstMatch(d);
  final eu = RegExp(r'^(\d{1,2})[-./](\d{1,2})[-./](\d{4})$').firstMatch(d);
  if (iso != null) {
    y = int.tryParse(iso.group(1)!);
    mo = int.tryParse(iso.group(2)!);
    da = int.tryParse(iso.group(3)!);
  } else if (eu != null) {
    da = int.tryParse(eu.group(1)!);
    mo = int.tryParse(eu.group(2)!);
    y = int.tryParse(eu.group(3)!);
  }
  if (y == null || mo == null || da == null || mo < 1 || mo > 12 || da < 1 || da > 31) {
    return null;
  }
  var hh = 0, mm = 0, ss = 0;
  final tm = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?').firstMatch(t);
  if (tm != null) {
    hh = int.tryParse(tm.group(1)!) ?? 0;
    mm = int.tryParse(tm.group(2)!) ?? 0;
    ss = int.tryParse(tm.group(3) ?? '0') ?? 0;
  }
  if (hh < 0 || hh > 23 || mm < 0 || mm > 59 || ss < 0 || ss > 59) return null;
  final dt = DateTime(y, mo, da, hh, mm, ss);
  if (dt.year != y || dt.month != mo || dt.day != da) return null;
  return dt;
}

PolarFlowImportResult? _buildImportedLog({
  required List<({int elapsedMs, int bpm})> samples,
  required DateTime startedAt,
  required Sport sport,
  required int hrMax,
  required String format,
}) {
  if (samples.length < 2) return null;
  final zones = List<int>.filled(6, 0);
  var workSec = 0;
  var weightedBpm = 0;
  var peak = 0;

  for (var i = 1; i < samples.length && workSec < monitorLimitSeconds; i++) {
    final prev = samples[i - 1];
    final cur = samples[i];
    final gapMs = cur.elapsedMs - prev.elapsedMs;
    if (gapMs <= 0 || gapMs > 5000) continue;
    final sec = (gapMs / 1000.0).round().clamp(1, 5);
    final allowed = math.min(sec, monitorLimitSeconds - workSec);
    if (allowed <= 0) break;
    final z = HeartZones.zone(prev.bpm, hrMax);
    zones[z] += allowed;
    workSec += allowed;
    weightedBpm += prev.bpm * allowed;
    if (prev.bpm > peak) peak = prev.bpm;
    if (cur.bpm > peak) peak = cur.bpm;
  }

  if (workSec <= 0) return null;
  final avg = (weightedBpm / workSec).round().clamp(20, 250);
  if (peak < avg) peak = avg;
  final inTarget = zones[2];
  final above = zones[3] + zones[4] + zones[5];

  final report = CardioReport(
    sport,
    hrMax,
    null,
    null,
    workSec,
    inTarget,
    above,
    avg,
    peak,
    0,
    0,
    false,
    null,
  );
  final candidate = AerobicLog(
    startedAt,
    Protocol.monitor.name,
    zones,
    cardio: report,
    rounds: 1,
  );
  final verified = AerobicLog.decode([candidate.json()]);
  if (verified.isEmpty) return null;
  return PolarFlowImportResult(
    log: verified.single,
    sampleCount: samples.length,
    format: format,
  );
}

/// Offline bounded parser for Polar Flow .tcx and .csv session exports.
PolarFlowImportResult? parsePolarFlowExport(
  String content, {
  required int hrMax,
  Sport fallbackSport = Sport.run,
  DateTime? fallbackAt,
}) {
  if (content.isEmpty ||
      content.length > polarFlowImportMaxBytes ||
      hrMax < 100 ||
      hrMax > 250) {
    return null;
  }
  final trimmed = content.trimLeft();
  if (trimmed.startsWith('<') || trimmed.contains('<Trackpoint')) {
    return _parseTcx(trimmed, hrMax: hrMax, fallbackSport: fallbackSport, fallbackAt: fallbackAt);
  }
  return _parseCsv(trimmed, hrMax: hrMax, fallbackSport: fallbackSport, fallbackAt: fallbackAt);
}

PolarFlowImportResult? _parseTcx(
  String xml, {
  required int hrMax,
  required Sport fallbackSport,
  DateTime? fallbackAt,
}) {
  final sportAttr = RegExp(r'<Activity\b[^>]*\bSport="([^"]+)"', caseSensitive: false)
      .firstMatch(xml)
      ?.group(1);
  final sport = _mapPolarSport(sportAttr, fallbackSport);
  final tpRegex = RegExp(r'<Trackpoint\b[^>]*>([\s\S]*?)</Trackpoint>', caseSensitive: false);
  final timeRegex = RegExp(r'<Time>\s*([^<\s]+)\s*</Time>', caseSensitive: false);
  final hrRegex = RegExp(
    r'<HeartRateBpm\b[^>]*>[\s\S]*?<Value>\s*(\d+)\s*</Value>',
    caseSensitive: false,
  );

  final samples = <({int elapsedMs, int bpm})>[];
  DateTime? firstAt;

  for (final m in tpRegex.allMatches(xml)) {
    final block = m.group(1)!;
    final tm = timeRegex.firstMatch(block)?.group(1);
    final hrStr = hrRegex.firstMatch(block)?.group(1);
    if (tm == null || hrStr == null) continue;
    final dt = DateTime.tryParse(tm);
    final bpm = int.tryParse(hrStr);
    if (dt == null || bpm == null || bpm < 20 || bpm > 250) continue;
    firstAt ??= dt;
    final elapsedMs = dt.difference(firstAt).inMilliseconds;
    if (elapsedMs < 0) continue;
    samples.add((elapsedMs: elapsedMs, bpm: bpm));
  }

  return _buildImportedLog(
    samples: samples,
    startedAt: firstAt?.toLocal() ?? fallbackAt ?? DateTime.now(),
    sport: sport,
    hrMax: hrMax,
    format: 'tcx',
  );
}

PolarFlowImportResult? _parseCsv(
  String csv, {
  required int hrMax,
  required Sport fallbackSport,
  DateTime? fallbackAt,
}) {
  final lines = csv
      .split(RegExp(r'\r?\n'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  if (lines.length < 3) return null;

  var sport = fallbackSport;
  DateTime? startedAt;
  var headerIdx = -1;
  var timeCol = -1;
  var hrCol = -1;
  var elapsedMsCol = -1;
  var timestampMsCol = -1;

  // Check optional Polar Flow 2-line session metadata preamble.
  final firstCols = lines[0].split(',').map((c) => c.trim().toLowerCase()).toList();
  if (firstCols.contains('sport') && lines.length >= 4) {
    final metaVals = lines[1].split(',').map((c) => c.trim()).toList();
    final sIdx = firstCols.indexOf('sport');
    if (sIdx >= 0 && sIdx < metaVals.length) {
      sport = _mapPolarSport(metaVals[sIdx], fallbackSport);
    }
    final dIdx = firstCols.indexOf('date');
    final tIdx = firstCols.indexOf('start time');
    if (dIdx >= 0 && dIdx < metaVals.length) {
      final tVal = tIdx >= 0 && tIdx < metaVals.length ? metaVals[tIdx] : '00:00:00';
      startedAt = _parsePolarDate(metaVals[dIdx], tVal);
    }
  }

  for (var i = 0; i < math.min(lines.length, 6); i++) {
    final cols = lines[i].split(',').map((c) => c.trim().toLowerCase()).toList();
    final foundHr = cols.indexWhere(
      (c) => c == 'hr (bpm)' || c == 'bpm' || c == 'heart rate' || c == 'hr',
    );
    if (foundHr >= 0) {
      headerIdx = i;
      hrCol = foundHr;
      timeCol = cols.indexWhere((c) => c == 'time' || c == 'elapsed');
      elapsedMsCol = cols.indexOf('elapsed_ms');
      timestampMsCol = cols.indexOf('timestamp_ms');
      break;
    }
  }

  if (headerIdx < 0 || hrCol < 0 || (timeCol < 0 && elapsedMsCol < 0)) {
    return null;
  }

  final samples = <({int elapsedMs, int bpm})>[];
  for (var i = headerIdx + 1; i < lines.length; i++) {
    final cols = lines[i].split(',');
    final maxCol = math.max(hrCol, math.max(timeCol, elapsedMsCol));
    if (cols.length <= maxCol) continue;
    final bpm = int.tryParse(cols[hrCol].trim());
    if (bpm == null || bpm < 20 || bpm > 250) continue;

    int? elapsedMs;
    if (elapsedMsCol >= 0) {
      elapsedMs = int.tryParse(cols[elapsedMsCol].trim());
      if (startedAt == null && timestampMsCol >= 0 && cols.length > timestampMsCol) {
        final ts = int.tryParse(cols[timestampMsCol].trim());
        if (ts != null && ts > 0) {
          startedAt = DateTime.fromMillisecondsSinceEpoch(ts);
        }
      }
    } else if (timeCol >= 0) {
      final secs = _parseClockSeconds(cols[timeCol]);
      if (secs != null) elapsedMs = secs * 1000;
    }
    if (elapsedMs == null || elapsedMs < 0) continue;
    samples.add((elapsedMs: elapsedMs, bpm: bpm));
  }

  return _buildImportedLog(
    samples: samples,
    startedAt: startedAt ?? fallbackAt ?? DateTime.now(),
    sport: sport,
    hrMax: hrMax,
    format: 'csv',
  );
}
