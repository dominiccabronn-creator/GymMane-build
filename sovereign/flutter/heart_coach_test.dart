import 'package:flutter_test/flutter_test.dart';
import '../lib/services/heart_coach.dart';

void main() {
  CoachAction advice({bool symptoms = false, bool signal = true, bool cardio = false,
    int? bpm = 120, int? ceiling = 160, double? rpe = 7, bool target = true,
    bool repeated = false, bool deload = false}) => HeartCoach.assess(
      symptoms: symptoms, signalValid: signal, cardio: cardio, bpm: bpm,
      personalCeiling: ceiling, rpe: rpe, completedTarget: target,
      repeatedSuccess: repeated, deload: deload);

  test('symptoms override apparent favorable pulse and performance', () {
    expect(advice(symptoms: true, bpm: 90, repeated: true), CoachAction.stop);
  });
  test('personal ceiling prevents increases, with modality specific feedback', () {
    expect(advice(bpm: 160, repeated: true), CoachAction.rest);
    expect(advice(cardio: true, bpm: 170), CoachAction.ease);
  });
  test('very high perceived exertion blocks progression even without signal', () {
    expect(advice(signal: false, bpm: null, rpe: 9.5), CoachAction.rest);
    expect(advice(cardio: true, rpe: 10), CoachAction.ease);
  });
  test('never infer readiness from pulse alone', () {
    expect(advice(rpe: null, bpm: 80), CoachAction.insufficient);
    expect(advice(signal: false, repeated: true), CoachAction.insufficient);
  });
  test('non-finite RPE and out-of-range pulse cannot authorize progression', () {
    expect(advice(rpe: double.nan, repeated: true), CoachAction.insufficient);
    expect(advice(rpe: double.negativeInfinity, repeated: true), CoachAction.insufficient);
    expect(advice(rpe: double.infinity, repeated: true), CoachAction.rest);
    expect(advice(bpm: 19, repeated: true), CoachAction.insufficient);
    expect(advice(bpm: 251, ceiling: null, repeated: true), CoachAction.insufficient);
  });
  test('only appropriate completed targets allow conservative progression', () {
    expect(advice(), CoachAction.considerReps);
    expect(advice(repeated: true), CoachAction.reviewProgression);
    expect(advice(deload: true, repeated: true), CoachAction.maintain);
    expect(advice(target: false), CoachAction.maintain);
    expect(advice(cardio: true), CoachAction.maintain);
    expect(advice(rpe: 9), CoachAction.maintain);
  });
  test('repeatedSuccess enforces strict one-to-one prior set matching (A08)', () {
    const s100 = (weight: 100.0, reps: 10, rpe: 8.0);
    expect(HeartCoach.hasRepeatedSuccess(
      currentSets: [s100, s100, s100],
      priorSessions: [[s100], [s100, s100, s100]],
      targetHighReps: 10,
    ), isFalse);
    expect(HeartCoach.hasRepeatedSuccess(
      currentSets: [s100, s100],
      priorSessions: [[s100, s100], [s100, s100]],
      targetHighReps: 10,
    ), isTrue);
    expect(HeartCoach.hasRepeatedSuccess(
      currentSets: [s100, s100],
      priorSessions: [[s100, (weight: 100.0, reps: 10, rpe: 9.0)], [s100, s100]],
      targetHighReps: 10,
    ), isFalse);
  });
}
