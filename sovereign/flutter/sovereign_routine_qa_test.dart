import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/workout.dart';
import 'package:gymmane/models/progression.dart';
import 'package:gymmane/services/local_store.dart';
import 'package:gymmane/state/fit_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String bench;
  late Routine routine;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    fit.resetAllData();
    fit.setUnits('kg');
    bench = fit.matchExerciseByName('Barbell Bench Press')!.id;
    final id = fit.createRoutine('Sovereign QA');
    fit.toggleRoutineExercise(id, bench);
    routine = fit.routines.firstWhere((r) => r.id == id);
  });
  tearDown(() {
    if (fit.session != null) fit.saveAndExit();
  });
  test('retained set count matches the actual capped plan', () {
    fit.setPlannedSets(routine.id, bench, [
      for (var i = 0; i < 5; i++) const PlannedSet(kind: SetKind.warmup),
      for (var i = 0; i < 25; i++) const PlannedSet(reps: 8, weightKg: 50),
    ]);
    expect(fit.plannedSets(routine, bench).length, 20);
    expect(fit.routineSets(routine, bench), 15);
    expect(routine.sets[bench], 15);
  });
  test('explicit zero survives the plan and opens as zero', () {
    fit.setPlannedSets(routine.id, bench, const [PlannedSet(reps: 8, weightKg: 0)]);
    final json = fit.plannedSets(routine, bench).single.toJson();
    expect(PlannedSet.fromJson(json).weightKg, 0);
    fit.startRoutine(routine);
    expect(fit.session!.exercises.single.sets.single.weight, 0);
  });
  test('save session as routine preserves a deliberate zero weight', () {
    fit.setPlannedSets(routine.id, bench, const [PlannedSet(reps: 8, weightKg: 50)]);
    fit.startRoutine(routine);
    fit.setSessionWeight(0, 0, 0);
    final id = fit.saveSessionAsRoutine('Zero load');
    final copy = fit.routines.firstWhere((r) => r.id == id);
    expect(fit.plannedSets(copy, bench).first.weightKg, 0);
  });
  test('exact plan preserves explicit load and reps despite volume progression', () {
    fit.setProgressRule(bench, const ProgressRule(kind: ProgressKind.volume, low: 8, high: 12, sets: 3, maxSets: 5));
    fit.setPlannedSets(routine.id, bench, const [
      PlannedSet(reps: 5, weightKg: 37.5),
      PlannedSet(reps: 6, weightKg: 42.5),
    ]);
    fit.setRoutineExactPlan(routine.id, true);
    expect(Routine.fromJson(routine.toJson()).exactPlan, true);
    final copied = fit.duplicateRoutine(routine.id);
    expect(fit.routines.firstWhere((r) => r.id == copied).exactPlan, true);
    fit.startRoutine(routine);
    final sets = fit.session!.exercises.single.sets;
    expect(sets.map((s) => s.reps), [5, 6]);
    expect(sets.map((s) => s.weight), [37.5, 42.5]);
  });
  test('finishing twice cannot duplicate history', () {
    fit.startRoutine(routine);
    fit.endCountdown();
    fit.toggleSet(0, 0);
    fit.finishSession();
    expect(fit.sessions.length, 1);
    fit.finishSession();
    expect(fit.sessions.length, 1);
  });
  test('deload does not propose permanently shrinking routine', () {
    fit.setPlannedSets(routine.id, bench, const [
      PlannedSet(reps: 8, weightKg: 50),
      PlannedSet(reps: 8, weightKg: 50),
      PlannedSet(reps: 8, weightKg: 50),
    ]);
    fit.startRoutine(routine);
    fit.endCountdown();
    fit.session!.deload = true;
    fit.removeSet(0, 2);
    fit.toggleSet(0, 0);
    fit.finishSession();
    expect(fit.sessionRoutineChanges.sets, isEmpty);
    expect(fit.routineSets(routine, bench), 3);
  });
}
