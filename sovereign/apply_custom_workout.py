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
replace(workout, "          weightKg: st.weight > 0 ? st.weight : null,",
        "          weightKg: modeOf(ex.id) == 'cardio' || isRepsOnly(ex.id) ? null : st.weight,")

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
for name, target in [
    ("sovereign_routine_copy.dart", "lib/l10n/sovereign_routine_copy.dart"),
    ("sovereign_routine_qa_test.dart", "test/sovereign_routine_qa_test.dart"),
]:
    dest = root / target
    if dest.exists():
        raise SystemExit(f"Refusing overwrite: {dest}")
    shutil.copyfile(source / "flutter" / name, dest)
print("Custom routine fixes and regression tests installed.")
