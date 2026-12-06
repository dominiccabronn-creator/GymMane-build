import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/workout.dart';
import 'package:gymmane/models/live_session.dart';

void main() {
  test('optional prescription survives old and new plan serialization', () {
    final old = PlannedSet.fromJson({'r': 8, 'w': 0});
    expect(old.weightKg, 0);
    expect(old.tempo, isNull);
    final p = old.copyWith(tempo: '3-1-1-0', rirTarget: 2, restTargetSec: 0);
    final restored = PlannedSet.fromJson(p.toJson());
    expect(restored.tempo, '3-1-1-0');
    expect(restored.rirTarget, 2);
    expect(restored.restTargetSec, 0);
    expect(restored.copyWith(reps: 10).tempo, '3-1-1-0');
    expect(restored.copyWith(clearTempo: true, clearRir: true, clearRest: true).toJson(), {'r': 8, 'w': 0.0});
  });
  test('bad optional targets are discarded rather than inventing values', () {
    final p = PlannedSet.fromJson({'tempo': '0-0-0-0', 'rirTarget': 6, 'restTargetSec': -1});
    expect(p.tempo, isNull);
    expect(p.rirTarget, isNull);
    expect(p.restTargetSec, isNull);
  });
  test('exact snapshot and measured work survive live and historical serialization', () {
    const plan = PlannedSet(reps: 8, repsMax: 12, weightKg: 20, tempo: '3-1-1-0', rirTarget: 2);
    final live = SessionSet(10, 20, true, prescription: plan, workSeconds: 48, rpe: 8);
    final back = SessionSet.fromJson(live.toJson());
    expect(back.workSeconds, 48);
    expect(back.prescription?.repsMax, 12);
    final logged = LoggedSet.fromJson(back.logged.toJson());
    expect(logged.workSeconds, 48);
    expect(logged.prescription?.tempo, '3-1-1-0');
    expect(logged.rir, 2);
    expect(live.copy().workSeconds, isNull);
  });
}
