#!/usr/bin/env python3
from pathlib import Path
import shutil
import sys
root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
def swap(s, old, new):
    assert s.count(old) == 1, old[:150]
    return s.replace(old, new, 1)
def replace(path, old, new):
    p = root / path
    p.write_text(swap(p.read_text(encoding="utf-8"), old, new), encoding="utf-8")
def section(path, start, end, changes):
    p = root / path
    s = p.read_text(encoding="utf-8")
    a, b = s.index(start), s.index(end, s.index(start))
    block = s[a:b]
    for old, new in changes:
        block = swap(block, old, new)
    p.write_text(s[:a] + block + s[b:], encoding="utf-8")

for src, dst in [
    ("flutter/set_prescription_editor.dart", "lib/widgets/set_prescription_editor.dart"),
    ("flutter/custom_workout_advanced_test.dart", "test/custom_workout_advanced_test.dart"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)

model = "lib/models/workout.dart"
section(model, "class PlannedSet {", "class SavedPlan {", [
    ("this.sec, this.km});", "this.sec, this.km, this.tempo, this.rirTarget, this.restTargetSec});"),
    ("  final double? km;", """  final double? km;
  final String? tempo;
  final int? rirTarget;
  final int? restTargetSec;

  static String? validTempo(Object? v) => v is String &&
      RegExp(r'^[0-9]-[0-9]-[0-9]-[0-9]$').hasMatch(v) && v != '0-0-0-0' ? v : null;
  static int? validRir(Object? v) => v is int && v >= 0 && v <= 5 ? v : null;
  static int? validRest(Object? v) => v is int && v >= 0 && v <= 3600 ? v : null;
  static PlannedSet? readSnapshot(Object? v) => v is Map
      ? PlannedSet.fromJson(v.cast<String, dynamic>()) : null;"""),
    ("    bool autoWeight = false,", """    bool autoWeight = false,
    String? tempo,
    bool clearTempo = false,
    int? rirTarget,
    bool clearRir = false,
    int? restTargetSec,
    bool clearRest = false,"""),
    ("        km: km ?? this.km,", """        km: km ?? this.km,
        tempo: clearTempo ? null : validTempo(tempo) ?? this.tempo,
        rirTarget: clearRir ? null : validRir(rirTarget) ?? this.rirTarget,
        restTargetSec: clearRest ? null : validRest(restTargetSec) ?? this.restTargetSec,"""),
    ("        if (km != null) 'km': km,", """        if (km != null) 'km': km,
        if (tempo != null) 'tempo': tempo,
        if (rirTarget != null) 'rirTarget': rirTarget,
        if (restTargetSec != null) 'restTargetSec': restTargetSec,"""),
    ("        km: (j['km'] as num?)?.toDouble(),", """        km: (j['km'] as num?)?.toDouble(),
        tempo: validTempo(j['tempo']),
        rirTarget: validRir(j['rirTarget']),
        restTargetSec: validRest(j['restTargetSec']),"""),
])
section(model, "class LoggedSet {", "enum PrKind {", [
    ("this.left, this.right});", "this.left, this.right, this.prescription, this.workSeconds});"),
    ("  final double? km;", """  final double? km;
  final PlannedSet? prescription;
  final int? workSeconds;
  static int? validWorkSeconds(Object? v) => v is int && v >= 1 && v <= 3600 ? v : null;"""),
    ("        if (km != null) 'km': km,", """        if (km != null) 'km': km,
        if (prescription != null) 'sovereignPlan': prescription!.toJson(),
        if (workSeconds != null) 'workSeconds': workSeconds,"""),
    ("        right: (j['rr'] as num?)?.toInt(),", """        right: (j['rr'] as num?)?.toInt(),
        prescription: PlannedSet.readSnapshot(j['sovereignPlan']),
        workSeconds: validWorkSeconds(j['workSeconds']),"""),
])
live = "lib/models/live_session.dart"
section(live, "class SessionSet {", "class SessionExercise {", [
    ("this.repsR, this.goal});", "this.repsR, this.goal, this.prescription, this.workSeconds});"),
    ("  double? km;", """  double? km;
  final PlannedSet? prescription;
  int? workSeconds;"""),
    ("right: repsR);", "right: repsR, prescription: prescription, workSeconds: workSeconds);"),
    ("        if (rest != null) 'rs': rest,", """        if (rest != null) 'rs': rest,
        if (prescription != null) 'sovereignPlan': prescription!.toJson(),
        if (workSeconds != null) 'workSeconds': workSeconds,"""),
    ("        goal: j['g'] as String?,", """        goal: j['g'] as String?,
        prescription: PlannedSet.readSnapshot(j['sovereignPlan']),
        workSeconds: LoggedSet.validWorkSeconds(j['workSeconds']),"""),
])
workout = "lib/state/workout_state.dart"
replace(workout, "        goal: own || warm || p.repsMax == null ? null : p.repsLabel,", """        goal: own || warm || p.repsMax == null ? null : p.repsLabel,
        prescription: exact ? p : null,
        rest: exact ? p.restTargetSec : null,""")
replace(workout, "    st.done = !st.done;", "    st.done = !st.done;\n    if (!st.done) st.workSeconds = null;")
replace(workout, "  void setSetRest(int exIdx, int setIdx, int? seconds) {", """  bool saveMeasuredWork(SessionSet target, int seconds) {
    final s = session;
    if (s == null || s.complete || s.manual || s.sessionPausedForMeasurement ||
        LoggedSet.validWorkSeconds(seconds) == null || target.done) return false;
    if (!s.exercises.any((e) => e.sets.any((st) => identical(st, target)))) return false;
    target.workSeconds = seconds;
    persistNow();
    notifyListeners();
    return true;
  }

  void setSetRest(int exIdx, int setIdx, int? seconds) {""".replace("s.sessionPausedForMeasurement", "sessionPaused"))
editor = "lib/screens/routine_edit_screen.dart"
replace(editor, "import '../models/workout.dart';", "import '../models/workout.dart';\nimport '../l10n/sovereign_intelligence_copy.dart';\nimport '../widgets/set_prescription_editor.dart';")
replace(editor, """                  for (var i = 0; i < plan.length; i++)
                    _planRow(sheet, gc, plan, i, plan[i].kind == SetKind.warmup ? 0 : ++working, mode,
                        repsOnly, edit, save),""", """                  for (var i = 0; i < plan.length; i++) ...[
                    _planRow(sheet, gc, plan, i, plan[i].kind == SetKind.warmup ? 0 : ++working, mode,
                        repsOnly, edit, save),
                    if (mode.isEmpty && plan[i].kind == SetKind.normal && routine.exactPlan)
                      Align(alignment: Alignment.centerRight, child: TextButton(
                        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                        onPressed: () async {
                          final normalCount = plan.where((p) => p.kind == SetKind.normal).length;
                          final updated = await editSetPrescription(
                            sheet,
                            plan[i],
                            onApplyToAllWorkingSets: normalCount > 1
                                ? (all) {
                                    if (!sheet.mounted) return;
                                    save([
                                      for (final p in plan)
                                        p.kind == SetKind.normal
                                            ? p.copyWith(
                                                tempo: all.tempo,
                                                clearTempo: all.tempo == null,
                                                rirTarget: all.rirTarget,
                                                clearRir: all.rirTarget == null,
                                                restTargetSec: all.restTargetSec,
                                                clearRest: all.restTargetSec == null,
                                              )
                                            : p,
                                    ]);
                                  }
                                : null,
                          );
                          if (updated != null && sheet.mounted) edit(i, updated);
                        },
                        child: Text(prescriptionLabel(plan[i]).isEmpty ? SovereignIntelligenceCopy.msg47 : prescriptionLabel(plan[i])),
                      )),
                  ],""")

# The explicit measured markers must be accepted by the existing local recorder.
replace("android/app/src/main/kotlin/com/gymmane/app/SovereignHeartBridge.kt",
        '"rest_start","rest_end"))', '"rest_start","rest_end","set_start","set_end"))')
