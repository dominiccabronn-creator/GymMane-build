/// Conservative, advisory-only training feedback. No medical diagnosis.
enum CoachAction { stop, ease, rest, insufficient, maintain, considerReps, reviewProgression }

class HeartCoach {
  static CoachAction assess({
    required bool symptoms,
    required bool signalValid,
    required bool cardio,
    required int? bpm,
    required int? personalCeiling,
    required double? rpe,
    required bool completedTarget,
    required bool repeatedSuccess,
    required bool deload,
  }) {
    if (symptoms) return CoachAction.stop;
    if (signalValid && bpm != null && personalCeiling != null && bpm >= personalCeiling) {
      return cardio ? CoachAction.ease : CoachAction.rest;
    }
    if (rpe != null && rpe >= 9.5) return cardio ? CoachAction.ease : CoachAction.rest;
    if (!signalValid || bpm == null || bpm < 20 || bpm > 250 ||
        rpe == null || !rpe.isFinite || rpe < 1 || rpe > 10) {
      return CoachAction.insufficient;
    }
    if (cardio || deload || !completedTarget || rpe > 8) return CoachAction.maintain;
    if (repeatedSuccess) return CoachAction.reviewProgression;
    return CoachAction.considerReps;
  }

  /// Conservative 1-to-1 matcher: each current working set must match a
  /// distinct prior working set in each of the last two sessions.
  static bool hasRepeatedSuccess({
    required List<({double weight, int reps, double? rpe})> currentSets,
    required List<List<({double weight, int reps, double? rpe})>> priorSessions,
    required int targetHighReps,
  }) {
    if (currentSets.isEmpty || priorSessions.length < 2) return false;
    if (currentSets.any((s) => !s.weight.isFinite || s.reps < targetHighReps ||
        s.rpe == null || !s.rpe!.isFinite || s.rpe! < 1 || s.rpe! > 8)) {
      return false;
    }
    for (final prior in priorSessions.take(2)) {
      if (prior.length < currentSets.length) return false;
      final used = <int>{};
      for (final cur in currentSets) {
        var matched = false;
        for (var i = 0; i < prior.length; i++) {
          if (used.contains(i)) continue;
          final p = prior[i];
          if (p.weight.isFinite && (p.weight - cur.weight).abs() < .01 &&
              p.reps >= targetHighReps && p.rpe != null && p.rpe!.isFinite &&
              p.rpe! >= 1 && p.rpe! <= 8) {
            used.add(i);
            matched = true;
            break;
          }
        }
        if (!matched) return false;
      }
    }
    return true;
  }
}
