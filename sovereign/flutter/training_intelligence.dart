import '../l10n/sovereign_intelligence_copy.dart';
import '../models/workout.dart';

enum InsightAction { insufficient, hold, review, considerIncrease }

class TrainingInsight {
  const TrainingInsight(this.action, this.reason, {this.weight, this.target, this.sets = 0});
  final InsightAction action;
  final String reason;
  final double? weight;
  final int? target;
  final int sets;
}

/// Advisory only. Compare the last two sessions for the exact same routine,
/// exercise, incline, explicit working-set plan and external load.
class TrainingIntelligence {
  static TrainingInsight evaluate({
    required Routine routine,
    required String slot,
    required Iterable<LoggedSession> history,
    required DateTime now,
    required bool recovered,
    required bool symptoms,
  }) {
    const insufficient = InsightAction.insufficient;
    const hold = InsightAction.hold;
    const review = InsightAction.review;
    if (symptoms) return TrainingInsight(review, SovereignIntelligenceCopy.msg1);
    if (!recovered) return TrainingInsight(hold, SovereignIntelligenceCopy.msg2);
    final id = slotExercise(slot);
    if (!routine.exerciseIds.contains(slot) || routine.slotsOf(id).length != 1) {
      return TrainingInsight(insufficient, SovereignIntelligenceCopy.msg3);
    }
    final plan = routine.plan[slot]?.where((p) => p.kind != SetKind.warmup).toList();
    if (plan == null || plan.isEmpty) {
      return TrainingInsight(insufficient, SovereignIntelligenceCopy.msg4);
    }
    final w = plan.first.weightKg;
    final low = plan.first.reps;
    final high = plan.first.repsMax;
    if (w == null ||
        !w.isFinite ||
        w <= 0 ||
        low == null ||
        high == null ||
        low < 1 ||
        high <= low ||
        plan.any((p) =>
            p.kind != SetKind.normal ||
            p.weightKg != w ||
            p.reps != low ||
            p.repsMax != high ||
            p.sec != null ||
            p.km != null)) {
      return TrainingInsight(insufficient, SovereignIntelligenceCopy.msg5);
    }
    final matching = history.where((s) => s.routineId == routine.id && !s.date.isAfter(now)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    if (matching.length < 2 ||
        now.difference(matching[1].date) > const Duration(days: 42) ||
        matching[0].date.difference(matching[1].date) < const Duration(hours: 12)) {
      return TrainingInsight(insufficient, SovereignIntelligenceCopy.msg6);
    }
    double? incline;
    var first = true;
    for (final session in matching.take(2)) {
      if (session.deload) return TrainingInsight(hold, SovereignIntelligenceCopy.msg7);
      final exercises = session.exercises.where((e) => e.id == id).toList();
      if (exercises.length != 1) return TrainingInsight(insufficient, SovereignIntelligenceCopy.msg8);
      final ex = exercises.single;
      if (!first && ex.incline != incline) return TrainingInsight(insufficient, SovereignIntelligenceCopy.msg9);
      incline = ex.incline;
      first = false;
      final sets = ex.workingSets;
      if (sets.length != plan.length ||
          sets.any((s) =>
              s.kind != SetKind.normal ||
              s.weight != w ||
              s.sided ||
              s.sec != null ||
              s.km != null ||
              s.reps <= 0)) {
        return TrainingInsight(insufficient, SovereignIntelligenceCopy.msg10);
      }
      if (sets.any((s) => s.rpe == null || !s.rpe!.isFinite || s.rpe! < 1 || s.rpe! > 10)) {
        return TrainingInsight(insufficient, SovereignIntelligenceCopy.msg11);
      }
      if (sets.any((s) => s.rpe! > 8 || s.reps < high)) {
        return TrainingInsight(
          hold,
          SovereignIntelligenceCopy.msg12,
          weight: w,
          target: high,
          sets: plan.length,
        );
      }
    }
    return TrainingInsight(
      InsightAction.considerIncrease,
      SovereignIntelligenceCopy.msg13,
      weight: w,
      target: high,
      sets: plan.length,
    );
  }
}
