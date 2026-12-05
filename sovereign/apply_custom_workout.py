#!/usr/bin/env python3
"""Small, regression-tested improvements to the existing custom routine editor."""
from pathlib import Path
import shutil
import sys
root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent

def replace(path, old, new):
    p = root / path
    s = p.read_text(encoding="utf-8")
    if s.count(old) != 1:
        raise SystemExit(f"Custom routine anchor mismatch: {path}: {old[:100]!r}")
    p.write_text(s.replace(old, new, 1), encoding="utf-8")

routines = "lib/state/routines_state.dart"
workout = "lib/state/workout_state.dart"
editor = "lib/screens/routine_edit_screen.dart"

# Count what is actually retained. Warm-up-only plans retain their existing semantics.
replace(routines, """      r.plan[exId] = List.unmodifiable(sets.take(20));
      r.sets[exId] = sets.where((p) => p.kind != SetKind.warmup).length.clamp(1, 20);""",
        """      final kept = sets.take(20).toList();
      r.plan[exId] = List.unmodifiable(kept);
      final working = kept.where((p) => p.kind != SetKind.warmup).length;
      r.sets[exId] = working == 0 ? kept.length : working;""")

# Repeated finish requests must not create duplicate history entries.
replace(workout, "  void finishSession() {\n    _holdTimer?.cancel();",
        "  void finishSession() {\n    if (session == null || session!.complete) return;\n    _holdTimer?.cancel();")
# A temporary deload must not silently become the normal routine.
replace(workout, """  List<({Exercise ex, String slot, int from, int to})> get _sessionSetChanges {
    final r = sessionRoutine;
    if (r == null) return const [];""",
        """  List<({Exercise ex, String slot, int from, int to})> get _sessionSetChanges {
    final r = sessionRoutine;
    if (r == null || session?.deload == true) return const [];""")
# Zero kg is a valid explicit target, distinct from null/automatic.
replace(workout, "        if (kg != null && st.weight > 0) {", "        if (kg != null && st.weight >= 0) {")
replace(workout, "      } else if (p.weightKg != null && st.weight > 0) {",
        "      } else if (p.weightKg != null && st.weight >= 0) {")
replace(workout, "          reps: modeOf(ex.id).isEmpty ? st.weakReps : null,\n          weightKg: st.weight > 0 ? st.weight : null,",
        "          reps: modeOf(ex.id).isEmpty ? st.weakReps : null,\n          weightKg: modeOf(ex.id) == 'cardio' || isRepsOnly(ex.id) ? null : st.weight,")
replace(workout, "            reps: timed ? null : st.weakReps,\n            weightKg: st.weight > 0 ? st.weight : null,",
        "            reps: timed ? null : st.weakReps,\n            weightKg: modeOf(exId) == 'cardio' || isRepsOnly(exId) ? null : st.weight,")

# Allow an explicit zero and use long-press to return to automatic weight.
replace(editor, "edit(i, shown <= 0 ? p.copyWith(autoWeight: true) : p.copyWith(weightKg: fit.fromDisplayWeight(shown)));",
        "edit(i, p.copyWith(weightKg: fit.fromDisplayWeight(shown.clamp(0, double.infinity))));")
replace(editor, "(v) => edit(i, v <= 0 ? p.copyWith(autoWeight: true) : p.copyWith(weightKg: fit.fromDisplayWeight(v))),\n          typedDecimals: true),",
        "(v) => edit(i, p.copyWith(weightKg: fit.fromDisplayWeight(v))),\n          typedDecimals: true),\n      onLongPress: () => edit(i, p.copyWith(autoWeight: true)),")
# Explain the existing progression mode and offer a deliberate bulk edit.
replace(editor, "import '../l10n/l10n.dart';",
        "import '../l10n/l10n.dart';\nimport '../l10n/sovereign_routine_copy.dart';")
replace(editor, """                  _planHeader(gc, mode, repsOnly),
                  const SizedBox(height: 8),""",
        """                  if (mode != 'cardio' && !repsOnly) ...[
                    Text(SovereignRoutineCopy.weightHint,
                        style: AppTheme.s(11.5, color: gc.textSecondary)),
                    const SizedBox(height: 8),
                  ],
                  _planHeader(gc, mode, repsOnly),
                  const SizedBox(height: 8),""")
replace(editor, """                  if (fit.hasPlan(routine, slot))
                    GestureDetector(""",
        """                  if (plan.where((p) => p.kind == SetKind.normal).length > 1)
                    GhostButton(
                      label: SovereignRoutineCopy.copyNormal,
                      icon: PhosphorIconsRegular.copy,
                      onTap: () async {
                        final ok = await askConfirm(sheet,
                            title: SovereignRoutineCopy.copyNormal,
                            body: SovereignRoutineCopy.copyConfirm,
                            confirmLabel: t.save);
                        if (!ok || !sheet.mounted) return;
                        final current = fit.routines.where((r) => r.id == _id).firstOrNull;
                        if (current == null || !current.exerciseIds.contains(slot)) return;
                        final latest = fit.hasPlan(current, slot)
                            ? fit.plannedSets(current, slot)
                            : List.generate(fit.routineSets(current, slot), (_) => const PlannedSet());
                        final first = latest.where((p) => p.kind == SetKind.normal).firstOrNull;
                        if (first == null) return;
                        save([for (final p in latest) p.kind == SetKind.normal ? first : p]);
                      },
                    ),
                  if (fit.hasPlan(routine, slot))
                    GestureDetector(""")

# Opt-in exact routine targets. Existing routines default to historical behavior.
model = "lib/models/workout.dart"
replace(model, "      this.archived = false})\n      : sets = sets ?? {},", 
        "      this.archived = false,\n      this.exactPlan = false})\n      : sets = sets ?? {},")
replace(model, "  bool archived;\n  final List<String> exerciseIds;", "  bool archived;\n  bool exactPlan;\n  final List<String> exerciseIds;")
replace(model, "        if (archived) 'a': true,\n        if (plan.isNotEmpty)", 
        "        if (archived) 'a': true,\n        if (exactPlan) 'sovereignExactPlan': true,\n        if (plan.isNotEmpty)")
replace(model, "        archived: j['a'] == true,\n      );", 
        "        archived: j['a'] == true,\n        exactPlan: j['sovereignExactPlan'] == true,\n      );")
replace(routines, "    made.color = source.color;\n    _persist();", 
        "    made.color = source.color;\n    made.exactPlan = source.exactPlan;\n    _persist();")
replace(routines, "  bool hasPlan(Routine r, String exId) =>", 
        """  void setRoutineExactPlan(String id, bool enabled) {
    final r = _routine(id);
    if (r == null || r.exactPlan == enabled) return;
    r.exactPlan = enabled;
    persistNow();
    notifyListeners();
  }

  bool hasPlan(Routine r, String exId) =>""")
replace(workout, "List<SessionSet> _fromPlan(String id, List<PlannedSet> planned, [int nth = 0])",
        "List<SessionSet> _fromPlan(String id, List<PlannedSet> planned, int nth, {bool exact = false})")
replace(workout, "    if (_drivesSets(id) && base.length != working) {",
        "    if (!exact && _drivesSets(id) && base.length != working) {")
replace(workout, "      final own = !warm && _drivesReps(id);",
        "      final own = !exact && !warm && _drivesReps(id);")
replace(workout, "sec: !warm && hold != null ? hold : p.sec ?? b.sec,", 
        "sec: !warm && hold != null && (!exact || p.sec == null) ? hold : p.sec ?? b.sec,")
replace(workout, """  List<SessionSet> _openingSets(String id, {int? count, List<PlannedSet>? planned, int nth = 0}) =>
      _withSides(id, _openingSetsRaw(id, count: count, planned: planned, nth: nth));

  List<SessionSet> _openingSetsRaw(String id, {int? count, List<PlannedSet>? planned, int nth = 0}) {
    if (planned != null && planned.isNotEmpty) return _fromPlan(id, planned, nth);
    final sets = _workingOpeners(id, count: count, nth: nth);""",
        """  List<SessionSet> _openingSets(String id, {int? count, List<PlannedSet>? planned, int nth = 0, bool exact = false}) =>
      _withSides(id, _openingSetsRaw(id, count: count, planned: planned, nth: nth, exact: exact));

  List<SessionSet> _openingSetsRaw(String id, {int? count, List<PlannedSet>? planned, int nth = 0, bool exact = false}) {
    if (planned != null && planned.isNotEmpty) return _fromPlan(id, planned, nth, exact: exact);
    final sets = _workingOpeners(id, count: count, nth: nth, exact: exact);""")
replace(workout, "List<SessionSet> _workingOpeners(String id, {int? count, int nth = 0})",
        "List<SessionSet> _workingOpeners(String id, {int? count, int nth = 0, bool exact = false})")
replace(workout, "if (count == null || count == base.length || _drivesSets(id)) return base;",
        "if (count == null || count == base.length || (!exact && _drivesSets(id))) return base;")
replace(workout, "_openingSets(ex.id, count: plan?[key], planned: planned[key], nth: nth),",
        "_openingSets(ex.id, count: plan?[key], planned: planned[key], nth: nth, exact: routineId != null && (_routine(routineId)?.exactPlan ?? false)),")
replace(workout, "count: routineSets(r, slot), planned: hasPlan(r, slot) ? plannedSets(r, slot) : null, nth: nthInSession(e));",
        "count: routineSets(r, slot), planned: hasPlan(r, slot) ? plannedSets(r, slot) : null, nth: nthInSession(e), exact: r.exactPlan);")
replace(workout, "if (modeOf(l.e.id).isNotEmpty || _drivesReps(l.e.id)) continue;",
        "if (modeOf(l.e.id).isNotEmpty || (!r.exactPlan && _drivesReps(l.e.id))) continue;")
replace(editor, """                    _progressRow(sheet, gc, ex),
                  ],""",
        """                    _progressRow(sheet, gc, ex),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(SovereignRoutineCopy.exactPlan),
                    subtitle: const Text(SovereignRoutineCopy.exactHelp),
                    value: routine.exactPlan,
                    onChanged: (v) => fit.setRoutineExactPlan(routine.id, v),
                  ),""")

for name, target in [
    ("sovereign_routine_copy.dart", "lib/l10n/sovereign_routine_copy.dart"),
    ("sovereign_routine_qa_test.dart", "test/sovereign_routine_qa_test.dart"),
]:
    dest = root / target
    if dest.exists():
        raise SystemExit(f"Refusing overwrite: {dest}")
    shutil.copyfile(source / "flutter" / name, dest)
print("Custom routine fixes and regression tests installed.")
