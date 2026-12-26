import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/l10n/sovereign_locale.dart';
import 'package:gymmane/l10n/sovereign_polar_copy.dart';
import 'package:gymmane/models/biomarker_record.dart';
import 'package:gymmane/models/daily_readiness.dart';
import 'package:gymmane/services/heart_zones.dart';
import 'package:gymmane/services/polar_analytics.dart';
import 'package:gymmane/services/vo2_coach.dart';

void main() {
  test('HeartZoneConfig percentMax matches HeartZones.zone for all valid bpm', () {
    for (final hrMax in [160, 185, 200]) {
      for (var bpm = 50; bpm <= hrMax; bpm++) {
        expect(
          HeartZoneConfig.standard.zoneFor(bpm, hrMax),
          HeartZones.zone(bpm, hrMax),
        );
      }
    }
  });

  test('HeartZoneConfig supports Karvonen HRR and custom thresholds with round-trip', () {
    // HRmax=200, RHR=60 -> reserve=140 -> 50..90% = 130, 144, 158, 172, 186
    const karvonen = HeartZoneConfig(mode: HeartZoneMode.karvonen, restingHr: 60);
    expect(karvonen.boundaries(200), [130, 144, 158, 172, 186]);
    expect(karvonen.zoneFor(129, 200), 0);
    expect(karvonen.zoneFor(130, 200), 1);
    expect(karvonen.zoneFor(144, 200), 2);
    expect(karvonen.zoneFor(186, 200), 5);
    final decodedK = HeartZoneConfig.fromJson(karvonen.toJson());
    expect(decodedK.mode, HeartZoneMode.karvonen);
    expect(decodedK.restingHr, 60);

    const custom = HeartZoneConfig(
      mode: HeartZoneMode.custom,
      customBounds: [105, 125, 145, 165, 180],
    );
    expect(custom.zoneFor(124, 195), 1);
    expect(custom.zoneFor(125, 195), 2);
    expect(custom.zoneFor(180, 195), 5);
    final decodedC = HeartZoneConfig.fromJson(custom.toJson());
    expect(decodedC.mode, HeartZoneMode.custom);
    expect(decodedC.customBounds, [105, 125, 145, 165, 180]);

    // Invalid configs fall back safely to standard.
    expect(HeartZoneConfig.fromJson({'mode': 'custom', 'customBounds': [140, 130, 150, 160, 170]}).mode,
        HeartZoneMode.percentMax);
    expect(HeartZoneConfig.fromJson({'mode': 'karvonen', 'restingHr': 10}).mode,
        HeartZoneMode.percentMax);

    // durationsFor respects <= 5s gap rule.
    final samples = [
      (elapsedMs: 0, bpm: 130),
      (elapsedMs: 2000, bpm: 150),
      (elapsedMs: 12000, bpm: 170),
      (elapsedMs: 14000, bpm: 170),
    ];
    expect(custom.durationsFor(samples, 195), [0, 0, 2000, 0, 2000, 0]);
  });

  test('edwardsTrimp and CardioLoadSummary classify strain vs tolerance accurately', () {
    // 10 min Z2 (20) + 10 min Z4 (40) = 60 TRIMP; Z0 ignored.
    expect(edwardsTrimp([600, 0, 600, 0, 600, 0]), closeTo(60.0, 0.001));

    final now = DateTime(2026, 12, 26, 12, 0);
    AerobicLog logAt(int daysAgo, List<int> zones) => AerobicLog(
          now.subtract(Duration(days: daysAgo)),
          Protocol.steady.name,
          zones,
        );

    // Fewer than 3 sessions -> insufficient.
    final sparse = CardioLoadSummary.compute([
      logAt(1, [0, 0, 1800, 0, 0, 0]),
      AerobicLog(now.subtract(const Duration(days: 2)), 'rockport', List.filled(6, 0), score: 45),
    ], now);
    expect(sparse.status, CardioLoadStatus.insufficient);
    expect(sparse.ratio, isNull);

    // Steady 60 TRIMP every 3 days across 28 days -> ratio ~1.0 (productive/maintaining).
    final steadyLogs = [
      for (var d = 0; d < 28; d += 3) logAt(d, [0, 0, 1800, 0, 0, 0]),
    ];
    final steady = CardioLoadSummary.compute(steadyLogs, now);
    expect(steady.sessions28d, 10);
    expect(steady.dailyLoads14d.length, 14);
    expect(steady.status, isIn([CardioLoadStatus.maintaining, CardioLoadStatus.productive]));

    // Heavy recent spike (every day in last 7d, light earlier) -> overreaching.
    final spikeLogs = [
      for (var d = 0; d < 7; d++) logAt(d, [0, 0, 0, 0, 1800, 0]), // 120 TRIMP/day
      logAt(15, [0, 0, 600, 0, 0, 0]),
      logAt(22, [0, 0, 600, 0, 0, 0]),
    ];
    final spike = CardioLoadSummary.compute(spikeLogs, now);
    expect(spike.status, CardioLoadStatus.overreaching);
    expect(spike.ratio!, greaterThan(1.3));

    // Only older sessions (14..26 days ago) -> detraining.
    final detrainingLogs = [
      for (final d in [14, 17, 20, 23, 26]) logAt(d, [0, 0, 1800, 0, 0, 0]),
    ];
    final detraining = CardioLoadSummary.compute(detrainingLogs, now);
    expect(detraining.status, CardioLoadStatus.detraining);
    expect(detraining.strain7d, 0);
  });

  test('DailyReadiness hrvRmssd validates bounds and HrvTrendSummary tracks 7d vs 30d baseline', () {
    const valid = DailyReadiness(
      '2026-12-26',
      sleep: 4,
      energy: 4,
      recovery: 4,
      stress: 2,
      symptoms: false,
      hrvRmssd: 58.4,
    );
    expect(DailyReadiness.fromJson(valid.toJson())?.hrvRmssd, 58.4);
    expect(DailyReadiness.fromJson({...valid.toJson(), 'hrvRmssd': 2.0}), isNull);
    expect(DailyReadiness.fromJson({...valid.toJson(), 'hrvRmssd': 350.0}), isNull);
    expect(biomarkerSpecs.containsKey('hrvRmssd'), isTrue);

    final now = DateTime(2026, 12, 26, 9, 0);
    DailyReadiness entry(int daysAgo, double ms) => DailyReadiness(
          DailyReadiness.dayKey(now.subtract(Duration(days: daysAgo))),
          sleep: 4,
          energy: 4,
          recovery: 4,
          stress: 2,
          symptoms: false,
          hrvRmssd: ms,
        );

    final low = HrvTrendSummary.compute([
      entry(0, 40.0),
      entry(2, 60.0),
      entry(5, 62.0),
      entry(10, 58.0),
    ], now);
    expect(low.band, HrvBand.belowBaseline);
    expect(low.baseline30dMs, closeTo(60.0, 0.1));
    expect(low.deltaPct!, lessThan(-15));

    final typical = HrvTrendSummary.compute([
      entry(0, 61.0),
      entry(3, 60.0),
      entry(7, 58.0),
      entry(12, 62.0),
    ], now);
    expect(typical.band, HrvBand.typical);

    final high = HrvTrendSummary.compute([
      entry(0, 75.0),
      entry(3, 55.0),
      entry(8, 56.0),
      entry(14, 54.0),
    ], now);
    expect(high.band, HrvBand.aboveBaseline);
  });

  test('parsePolarFlowExport parses TCX and CSV exports safely and rejects oversized/malformed files', () {
    const tcx = '''<?xml version="1.0" encoding="UTF-8"?>
<TrainingCenterDatabase>
  <Activities>
    <Activity Sport="Biking">
      <Lap>
        <Track>
          <Trackpoint><Time>2026-12-20T08:00:00Z</Time><HeartRateBpm><Value>115</Value></HeartRateBpm></Trackpoint>
          <Trackpoint><Time>2026-12-20T08:00:01Z</Time><HeartRateBpm><Value>118</Value></HeartRateBpm></Trackpoint>
          <Trackpoint><Time>2026-12-20T08:00:02Z</Time><HeartRateBpm><Value>122</Value></HeartRateBpm></Trackpoint>
          <Trackpoint><Time>2026-12-20T08:00:20Z</Time><HeartRateBpm><Value>135</Value></HeartRateBpm></Trackpoint>
          <Trackpoint><Time>2026-12-20T08:00:21Z</Time><HeartRateBpm><Value>136</Value></HeartRateBpm></Trackpoint>
        </Track>
      </Lap>
    </Activity>
  </Activities>
</TrainingCenterDatabase>''';

    final tcxRes = parsePolarFlowExport(tcx, hrMax: 180);
    expect(tcxRes, isNotNull);
    expect(tcxRes!.format, 'tcx');
    expect(tcxRes.log.cardio!.sport, Sport.bike);
    // 18-second gap between 00:02 and 00:20 must NOT be interpolated -> only 3 measured seconds.
    expect(tcxRes.log.seconds, 3);
    expect(tcxRes.log.zones[2], 2);
    expect(tcxRes.log.zones[3], 1);

    const polarCsv = '''Name,Sport,Date,Start time
User,Indoor cycling,22-12-2026,09:30:00
Sample rate,Time,HR (bpm),Speed (km/h)
1,00:00:00,110,0
1,00:00:01,115,0
1,00:00:02,120,0
1,00:00:03,125,0
''';
    final csvRes = parsePolarFlowExport(polarCsv, hrMax: 180);
    expect(csvRes, isNotNull);
    expect(csvRes!.format, 'csv');
    expect(csvRes.log.cardio!.sport, Sport.indoorBike);
    expect(csvRes.log.seconds, 3);
    expect(csvRes.log.zones[2], 3);
    expect(csvRes.log.at.year, 2026);
    expect(csvRes.log.at.month, 12);
    expect(csvRes.log.at.day, 22);

    // Reject malformed and > 2 MB files.
    expect(parsePolarFlowExport('not a valid file', hrMax: 180), isNull);
    expect(parsePolarFlowExport('a' * (polarFlowImportMaxBytes + 1), hrMax: 180), isNull);

    // Verify bilingual copy switch.
    final prev = SovereignLocale.mode;
    SovereignLocale.setMode('ro');
    expect(SovereignPolarCopy.hrvTitle, contains('RMSSD'));
    SovereignLocale.setMode('en');
    expect(SovereignPolarCopy.cardioLoadStatusLabel('productive'), 'Productive');
    SovereignLocale.setMode(prev);
  });
}
