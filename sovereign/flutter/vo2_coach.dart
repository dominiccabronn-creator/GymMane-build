import 'dart:math' as math;

import 'heart_zones.dart';

enum Protocol { four, thirty, sixty, steady, progressive }
enum Stage { warm, work, recover, cool }
enum Cue { ease, settle, hold, build, extend }

typedef Block = ({Stage stage, int seconds, int round});

List<Block> blocks(Protocol plan, int count) {
  final steady = plan == Protocol.steady;
  final rounds = plan == Protocol.four ? 4 : steady ? 1 : count.clamp(1, 16);
  final seconds = switch (plan) {
    Protocol.four => 240,
    Protocol.thirty => 30,
    Protocol.sixty => 60,
    Protocol.steady => count.clamp(10, 60).toInt() * 60,
    Protocol.progressive => 90,
  };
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
      finishBpm < 40 || finishBpm > 230) return null;
  final value = 132.853 - .0769 * kg * 2.20462262 - .3877 * age +
      (sex == 'male' ? 6.315 : 0) - 3.2649 * seconds / 60 - .1565 * finishBpm;
  return value > 0 && value < 100 ? value : null;
}

class AerobicLog {
  AerobicLog(this.at, this.name, this.zones, {this.first, this.second, this.score, this.rounds = 0});
  final DateTime at;
  final String name;
  final List<int> zones;
  final int? first, second;
  final double? score;
  final int rounds;
  int get seconds => zones.fold(0, (a, b) => a + b);
  Map<String, Object?> json() => {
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
          n is! int || n < 0 || n > 16 || !drop(m['first']) || !drop(m['second'])) continue;
      if (name == 'rockport') {
        if (v is! num || !v.isFinite || v <= 0 || v >= 100) continue;
      } else if (v != null || !Protocol.values.any((p) => p.name == name)) {
        continue;
      }
      result.add(AerobicLog(DateTime.fromMillisecondsSinceEpoch(at), name as String,
          List<int>.from(z), first: m['first'] as int?, second: m['second'] as int?,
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
  AerobicSession(this.plan, int dose, this.maxHr, this.ceiling, this.resting)
      : phases = blocks(plan, dose);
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
  bool get hard => phase.stage == Stage.work && plan != Protocol.steady;
  int get low => (maxHr * (!hard ? .60 : plan == Protocol.four ? .85 : .75)).ceil();
  int get high => math.min((ceiling ?? 251) - 1,
      !hard ? (maxHr * .70).ceil() - 1 : (maxHr * (plan == Protocol.four ? .95 : .85)).floor());
  bool get incompatible => high < low;
  int get recoveryLimit => resting != null && resting! < maxHr
      ? math.min(high, (resting! + .5 * (maxHr - resting!)).round()) : high;

  Cue cue(int bpm) {
    if ((ceiling != null && bpm >= ceiling!) || incompatible) return Cue.ease;
    if (phase.stage == Stage.recover && bpm > recoveryLimit && remaining <= 10) return Cue.extend;
    if (bpm > high) return Cue.ease;
    if (!hard) return Cue.settle;
    // Do not chase delayed HR in short intervals.
    if (elapsed >= 90 && bpm < low && plan == Protocol.four) return Cue.build;
    return Cue.hold;
  }

  void interrupt() {
    if (!done && phase.stage == Stage.cool) recoveryInterrupted = true;
  }

  // One tick per observed second. Missing signal pauses the caller.
  void tick(int bpm) {
    if (done) return;
    zones[HeartZones.zone(bpm, maxHr)]++;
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
    if (phase.stage == Stage.work && phases[index + 1].stage == Stage.cool) endPulse = bpm;
    index++;
    elapsed = extra = 0;
  }

  AerobicLog report(DateTime now) => AerobicLog(now, plan.name, List.of(zones),
      first: first, second: second, rounds: phases.where((p) => p.stage == Stage.work).length);
}
