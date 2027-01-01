import 'dart:math' as math;

import 'heart_zones.dart';

enum Protocol { four, thirty, sixty, steady, progressive, monitor }
enum Stage { warm, work, recover, cool }
enum Cue { ease, settle, hold, build, extend }

/// Inclusive whole-bpm bounds shared by setup, live cues and the report.
/// Z2 ends strictly before 70%. The personal alert always takes precedence.
({int low, int high}) workTarget(Protocol plan, int maxHr, int? ceiling) {
  final (start, end) = switch (plan) {
    Protocol.steady || Protocol.monitor => (60, 70),
    Protocol.four => (85, 95),
    _ => (75, 85),
  };
  final low = (maxHr * start + 99) ~/ 100;
  final high = (maxHr * end - (end == 70 ? 1 : 0)) ~/ 100;
  return (low: low, high: math.min(high, (ceiling ?? 251) - 1));
}

typedef Block = ({Stage stage, int seconds, int round});

// Keep a single continuous recording within the existing per-zone storage bound.
const monitorLimitSeconds = 2 * 60 * 60;

List<Block> blocks(Protocol plan, int count) {
  final steady = plan == Protocol.steady;
  final rounds = plan == Protocol.four ? 4 : steady ? 1 : count.clamp(1, 16);
  final seconds = switch (plan) {
    Protocol.four => 240,
    Protocol.thirty => 30,
    Protocol.sixty => 60,
    Protocol.steady => count.clamp(10, 60).toInt() * 60,
    Protocol.progressive => 90,
    Protocol.monitor => monitorLimitSeconds,
  };
  if (plan == Protocol.monitor) return [(stage: Stage.work, seconds: seconds, round: 1)];
  return [
    (stage: Stage.warm, seconds: 600, round: 0),
    for (var i = 1; i <= rounds; i++) ...[
      (stage: Stage.work, seconds: seconds, round: i),
      if (i < rounds)
        (stage: Stage.recover, seconds: plan == Protocol.four ? 180 : seconds, round: i),
    ],
    (stage: Stage.cool, seconds: 300, round: 0),
  ];
}

// Kline et al., PMID 3600239. Rockport one-mile walk, relative units.
// No estimate from an interval session or from heart rate alone.
double? rockport({required int age, required double kg, required String sex,
    required int seconds, required int finishBpm}) {
  if (age < 30 || age > 69 || !kg.isFinite || kg < 25 || kg > 350 ||
      !{'male', 'female'}.contains(sex) || seconds < 480 || seconds > 3600 ||
      finishBpm < 40 || finishBpm > 230) {
    return null;
  }
  final value = 132.853 - .0769 * kg * 2.20462262 - .3877 * age +
      (sex == 'male' ? 6.315 : 0) - 3.2649 * seconds / 60 - .1565 * finishBpm;
  return value > 0 && value < 100 ? value : null;
}

enum Sport { run, bike, indoorBike, jumpRope, rowing, airBike }

extension OutdoorSport on Sport {
  bool get outdoor => this == Sport.run || this == Sport.bike;
}

class CardioReport {
  const CardioReport(this.sport, this.maxHr, this.resting, this.ceiling,
      this.work, this.inTarget, this.above, this.average, this.peak,
      this.recovery, this.extension, this.interrupted, this.rpe,
      {this.resistance, this.distanceMeters, this.distancePartial = false});
  final Sport sport;
  final int maxHr, work, inTarget, above, average, peak, recovery, extension;
  final int? resting, ceiling, rpe, resistance;
  final bool interrupted;
  final int? distanceMeters;
  final bool distancePartial;

  Map<String, Object?> json() => {
    if (sport.outdoor && distanceMeters != null) ...{
      'distanceMeters': distanceMeters,
      'distancePartial': distancePartial,
    },
    if (resistance != null) 'resistanceLevel': resistance,
    'sport': sport.name, 'hrMax': maxHr, 'restingBpm': resting, 'ceiling': ceiling,
    'workSec': work, 'targetSec': inTarget, 'aboveSec': above, 'workAvgBpm': average,
    'workPeakBpm': peak, 'recoverySec': recovery, 'extraSec': extension,
    'interrupted': interrupted, 'rpe': rpe,
  };

  static CardioReport? decode(Object? data, int seconds, {bool monitor = false}) {
    if (data is! Map) return null;
    final sport = Sport.values.where((e) => e.name == data['sport']).firstOrNull;
    bool valid(String key, int min, int max, {bool optional = false}) {
      final v = data[key];
      return (optional && v == null) || (v is int && v >= min && v <= max);
    }
    if (sport == null || !valid('hrMax',100,250) || !valid('restingBpm',20,250,optional:true) ||
        !valid('ceiling',80,250,optional:true) || !valid('rpe',1,10,optional:true) ||
        !valid('workSec',1,monitor ? monitorLimitSeconds : 3600) || !valid('workAvgBpm',20,250) ||
        !valid('workPeakBpm',data['workAvgBpm'],250) || data['interrupted'] is! bool ||
        !valid('targetSec',0,data['workSec']) || !valid('aboveSec',0,data['workSec']-data['targetSec']) ||
        !valid('recoverySec',0,monitor ? 0 : 3600) || !valid('extraSec',0,data['recoverySec']) ||
        data['workSec'] + data['recoverySec'] + (monitor ? 0 : 900) != seconds) {
      return null;
    }
    final hasDistance = sport.outdoor && valid('distanceMeters', 0, 300000);
    return CardioReport(sport, data['hrMax'], data['restingBpm'], data['ceiling'],
        data['workSec'], data['targetSec'], data['aboveSec'], data['workAvgBpm'],
        data['workPeakBpm'], data['recoverySec'], data['extraSec'], data['interrupted'], data['rpe'],
        distanceMeters: hasDistance ? data['distanceMeters'] as int : null,
        distancePartial: hasDistance && data['distancePartial'] == true,
        resistance: sport == Sport.indoorBike && valid('resistanceLevel', 1, 100)
            ? data['resistanceLevel'] as int : null);
  }
}

enum Advice { baseline, repeat, easy, longer, anotherRound, fixed }

/// A voluntary, conservative trial after two comparable completed sessions.
Advice cardioAdvice(Iterable<AerobicLog> history, Sport sport, Protocol plan,
    int dose, int? maxHr, int? ceiling, bool cautious, DateTime now, {int? resistance}) {
  if (plan == Protocol.monitor) return Advice.baseline;
  if (cautious) return Advice.easy;
  final recent = history.where((r) => r.cardio?.sport == sport && r.name == plan.name &&
      !r.at.isAfter(now) && now.difference(r.at) <= const Duration(days: 42)).take(2).toList();
  if (recent.isEmpty || maxHr == null) return Advice.baseline;
  for (final r in recent) {
    final c = r.cardio!;
    if (sport == Sport.indoorBike && c.resistance != resistance) return Advice.baseline;
    if (c.maxHr != maxHr || c.ceiling != ceiling ||
        (plan == Protocol.steady ? c.work != dose * 60 : r.rounds != dose)) {
      return Advice.baseline;
    }
    if (c.interrupted || c.extension > 0 || c.above * 10 > c.work ||
        (c.rpe ?? 0) >= 9) {
      return Advice.easy;
    }
    if (c.rpe == null || c.rpe! > (plan == Protocol.steady ? 5 : 8) ||
        r.first == null || r.first! <= 0) {
      return Advice.repeat;
    }
    if ((plan == Protocol.steady || plan == Protocol.four) &&
        c.inTarget * 10 < c.work * 7) {
      return Advice.repeat;
    }
  }
  if (recent.length < 2 || recent.first.at.difference(recent.last.at) < const Duration(hours: 12)) {
    return Advice.baseline;
  }
  if (plan == Protocol.four) return Advice.fixed;
  if (plan == Protocol.steady) return dose <= 55 ? Advice.longer : Advice.repeat;
  return dose < (plan == Protocol.progressive ? 8 : 16) ? Advice.anotherRound : Advice.repeat;
}

class AerobicLog {
  AerobicLog(this.at, this.name, this.zones, {this.cardio, this.first, this.second, this.score, this.rounds = 0});
  final CardioReport? cardio;
  final DateTime at;
  final String name;
  final List<int> zones;
  final int? first, second;
  final double? score;
  final int rounds;
  int get seconds => zones.fold(0, (a, b) => a + b);
  Map<String, Object?> json() => {
    if (cardio != null) 'cardio': cardio!.json(),
    'at': at.millisecondsSinceEpoch, 'name': name, 'zones': zones,
    'first': first, 'second': second, 'score': score, 'rounds': rounds,
  };

  static List<AerobicLog> decode(Object? raw) {
    if (raw is! List) return [];
    final result = <AerobicLog>[];
    bool drop(dynamic x) => x == null || (x is int && x.abs() <= 230);
    for (final m in raw.take(365)) {
      if (m is! Map) continue;
      final at = m['at'], name = m['name'], z = m['zones'], v = m['score'], n = m['rounds'];
      if (at is! int || at <= 0 || at > 4102444800000 ||
          z is! List || z.length != 6 || !z.every((s) => s is int && s >= 0 && s <= 7200) ||
          n is! int || n < 0 || n > 16 || !drop(m['first']) || !drop(m['second'])) {
        continue;
      }
      if (name == 'rockport') {
        if (v is! num || !v.isFinite || v <= 0 || v >= 100) continue;
      } else if (v != null || !Protocol.values.any((p) => p.name == name)) {
        continue;
      }
      final zones = List<int>.from(z);
      final monitor = name == Protocol.monitor.name;
      final cardio = name == 'rockport' ? null
          : CardioReport.decode(m['cardio'], zones.reduce((a, b) => a + b), monitor: monitor);
      if (monitor && (cardio == null || n != 1 || m['first'] != null || m['second'] != null ||
          cardio.inTarget != zones[2] || cardio.above != zones[3] + zones[4] + zones[5])) {
        continue;
      }
      result.add(AerobicLog(DateTime.fromMillisecondsSinceEpoch(at), name as String,
          zones, first: m['first'] as int?, second: m['second'] as int?, cardio: cardio,
          score: (v as num?)?.toDouble(), rounds: n));
    }
    return result..sort((a, b) => b.at.compareTo(a.at));
  }
}

int nextDose(Iterable<AerobicLog> history, int base, bool tired) {
  final previous = history.where((r) => r.name == Protocol.progressive.name).take(2).toList();
  if (tired) return math.max(1, base - 1);
  if (previous.length < 2) return base;
  final recent = math.min(previous.first.rounds, previous.last.rounds);
  return math.max(base, math.min(8, recent + 1));
}

class AerobicSession {
  AerobicSession(this.plan, int dose, this.maxHr, this.ceiling, this.resting, {this.sport, this.resistance})
      : phases = blocks(plan, dose);
  final Sport? sport;
  final int? resistance;
  int work = 0, target = 0, above = 0, totalBpm = 0, peak = 0, recovery = 0, extension = 0;
  bool interrupted = false;
  final Protocol plan;
  final int maxHr;
  final int? ceiling, resting;
  final List<Block> phases;
  final zones = List.filled(6, 0);
  int index = 0, elapsed = 0, extra = 0;
  int? endPulse, first, second;
  bool recoveryInterrupted = false;
  bool get done => index == phases.length;
  Block get phase => phases[index];
  int get remaining => phase.seconds + extra - elapsed;
  bool get monitoring => plan == Protocol.monitor;
  int? get averageBpm => work == 0 ? null : (totalBpm / work).round();
  bool get hard => phase.stage == Stage.work && plan != Protocol.steady && !monitoring;
  late final _effort = workTarget(plan, maxHr, ceiling);
  late final _easy = workTarget(Protocol.steady, maxHr, ceiling);
  int get low => (hard ? _effort : _easy).low;
  int get high => (hard ? _effort : _easy).high;
  bool get incompatible => high < low;
  int get recoveryLimit => resting != null && resting! < maxHr
      ? math.min(high, (resting! + .5 * (maxHr - resting!)).round()) : high;

  int _belowSeconds = 0;

  Cue cue(int bpm, {bool cautious = false}) {
    if (ceiling != null && bpm >= ceiling!) return Cue.ease;
    if (monitoring) return Cue.hold;
    if (incompatible) return Cue.ease;
    if (phase.stage == Stage.recover && bpm > recoveryLimit && remaining <= 10) return Cue.extend;
    if (bpm > high) return Cue.ease;
    if (phase.stage != Stage.work) return Cue.settle;
    if (plan == Protocol.steady) {
      if (bpm >= low) return Cue.hold;
      // Allow HR to settle after a change. Never chase a transient dip.
      if (cautious || _belowSeconds < 20 || remaining <= 30 || bpm * 2 < maxHr) {
        return Cue.settle;
      }
      return Cue.build;
    }
    // Do not chase delayed HR in short intervals.
    if (elapsed >= 90 && bpm < low && plan == Protocol.four) return Cue.build;
    return Cue.hold;
  }

  void interrupt() {
    interrupted = true;
    _belowSeconds = 0;
    if (!done && phase.stage == Stage.cool) recoveryInterrupted = true;
  }

  // One tick per observed second. Missing signal pauses the caller.
  void tick(int bpm) {
    if (done) return;
    final zone = HeartZones.zone(bpm, maxHr);
    zones[zone]++;
    if (phase.stage == Stage.work) {
      _belowSeconds = bpm < low && bpm * 2 >= maxHr ? _belowSeconds + 1 : 0;
      work++;
      totalBpm += bpm;
      peak = math.max(peak, bpm);
      // Free monitoring describes time in and above Z2 without prescribing a pace.
      if (monitoring ? zone == 2 : bpm >= low && bpm <= high) target++;
      if (monitoring ? zone > 2 : bpm > high) above++;
    } else if (phase.stage == Stage.recover) {
      recovery++;
      if (elapsed >= phase.seconds) extension++;
    }
    elapsed++;
    if (phase.stage == Stage.cool && !recoveryInterrupted && endPulse != null) {
      if (elapsed == 60) first = endPulse! - bpm;
      if (elapsed == 120) second = endPulse! - bpm;
    }
    if (remaining > 0) return;
    if (phase.stage == Stage.recover && bpm > recoveryLimit && extra < 90) {
      extra += 30;
      return;
    }
    if (phase.stage == Stage.work && !monitoring && phases[index + 1].stage == Stage.cool) endPulse = bpm;
    index++;
    elapsed = extra = 0;
  }

  AerobicLog report(DateTime now, {int? rpe, int? distanceMeters, bool distancePartial = false}) =>
      AerobicLog(now, plan.name, List.of(zones),
      cardio: sport == null || work == 0 ? null : CardioReport(sport!, maxHr, resting, ceiling,
          work, target, above, averageBpm!, peak, recovery, extension, interrupted, rpe,
          distanceMeters: sport!.outdoor ? distanceMeters : null,
          distancePartial: sport!.outdoor && distanceMeters != null && distancePartial,
          resistance: sport == Sport.indoorBike ? resistance : null),
      first: first, second: second, rounds: phases.where((p) => p.stage == Stage.work).length);
}
