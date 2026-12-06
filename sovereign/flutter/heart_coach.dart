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
}
