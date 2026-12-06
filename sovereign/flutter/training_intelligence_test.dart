import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/workout.dart';
import 'package:gymmane/services/training_intelligence.dart';

void main() {
  final now = DateTime(2026, 12, 6);
  final routine = Routine('r', 'A', ['bench'],
      plan: {'bench': List.filled(3, const PlannedSet(reps: 8, repsMax: 12, weightKg: 60))});
  LoggedSession session(int days, {double? rpe = 8, int reps = 12, bool deload = false,
      double weight = 60, double? incline, int count = 3}) =>
      LoggedSession(now.subtract(Duration(days: days)), 3600, [
        LoggedExercise('bench', 'Bench', 'chest', List.generate(count, (_) => LoggedSet(reps, weight, rpe: rpe)), incline: incline),
      ], routineId: 'r', deload: deload);
  TrainingInsight assess(List<LoggedSession> sessions, {bool recovered = true, bool symptoms = false, Routine? plan}) =>
      TrainingIntelligence.evaluate(routine: plan ?? routine, slot: 'bench', history: sessions,
          now: now, recovered: recovered, symptoms: symptoms);

  test('two comparable successes permit only review of an increment', () {
    final a = assess([session(5), session(2)]);
    expect(a.action, InsightAction.considerIncrease);
    expect(a.weight, 60);
    expect(a.target, 12);
    expect(routine.plan['bench']!.first.weightKg, 60);
  });
  test('missing RPE, incomplete sets, mixed load, incline and stale data block increase', () {
    for (final other in [session(5, rpe: null), session(5, count: 2), session(5, weight: 55),
      session(5, incline: 15), session(50), session(2)]) {
      expect(assess([session(2), other]).action, InsightAction.insufficient);
    }
  });
  test('high effort, low reps, deload and unconfirmed recovery hold', () {
    for (final other in [session(5, rpe: 9), session(5, reps: 10), session(5, deload: true)]) {
      expect(assess([session(2), other]).action, InsightAction.hold);
    }
    expect(assess([session(2), session(5)], recovered: false).action, InsightAction.hold);
    expect(assess([], symptoms: true).action, InsightAction.review);
  });
  test('duplicate exercise slot, missing targets and zero load are rejected', () {
    final duplicate = Routine('r', 'A', ['bench', 'bench#2'], plan: routine.plan);
    final empty = Routine('r', 'A', ['bench']);
    final zero = Routine('r', 'A', ['bench'], plan: {'bench': [const PlannedSet(reps: 8, repsMax: 12, weightKg: 0)]});
    for (final p in [duplicate, empty, zero]) {
      expect(assess([session(2), session(5)], plan: p).action, InsightAction.insufficient);
    }
  });
}
