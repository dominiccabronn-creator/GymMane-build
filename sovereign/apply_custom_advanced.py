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
replace(editor, "import '../models/workout.dart';", "import '../models/workout.dart';\nimport '../widgets/set_prescription_editor.dart';")
replace(editor, """                  for (var i = 0; i < plan.length; i++)
                    _planRow(sheet, gc, plan, i, plan[i].kind == SetKind.warmup ? 0 : ++working, mode,
                        repsOnly, edit, save),""", """                  for (var i = 0; i < plan.length; i++) ...[
                    _planRow(sheet, gc, plan, i, plan[i].kind == SetKind.warmup ? 0 : ++working, mode,
                        repsOnly, edit, save),
                    if (mode.isEmpty && plan[i].kind == SetKind.normal && routine.exactPlan)
                      Align(alignment: Alignment.centerRight, child: TextButton(
                        onPressed: () async {
                          final updated = await editSetPrescription(sheet, plan[i]);
                          if (updated != null && sheet.mounted) edit(i, updated);
                        },
                        child: Text(prescriptionLabel(plan[i]).isEmpty ? 'Set tempo / RIR / rest' : prescriptionLabel(plan[i])),
                      )),
                  ],""")
panel = "lib/screens/sovereign_workout_panel.dart"
replace(panel, "import 'sovereign_heart_screen.dart';", "import 'sovereign_heart_screen.dart';\nimport '../widgets/set_prescription_editor.dart';")
replace(panel, "class _SovereignWorkoutPanelState extends State<SovereignWorkoutPanel> {",
        "class _SovereignWorkoutPanelState extends State<SovereignWorkoutPanel> with WidgetsBindingObserver {")
replace(panel, "    super.initState();", "    super.initState();\n    WidgetsBinding.instance.addObserver(this);")
replace(panel, "  @override\n  void dispose() {", """  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _timer?.cancel();
      _timer = null;
      if (_timedSet != null && mounted) setState(_cancelTiming);
    } else if (mounted) {
      _timer ??= Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_poll()));
      unawaited(_poll());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);""")
replace(panel, "  String? _error;", """  String? _error;
  SessionSet? _timedSet;
  final Stopwatch _workWatch = Stopwatch();
  String? _timingToken;
  void _cancelTiming() {
    _workWatch..stop()..reset();
    _timedSet = null;
    _timingToken = null;
  }
  void _toggleTiming(WorkoutSession s, SessionExercise ex, SessionSet target) {
    final exIdx = s.exercises.indexOf(ex);
    final setIdx = ex.sets.indexOf(target);
    if (exIdx < 0 || setIdx < 0 || target.done || fit.sessionPaused) {
      setState(_cancelTiming);
      return;
    }
    if (_timedSet == null) {
      setState(() {
        _timedSet = target;
        _timingToken = DateTime.now().microsecondsSinceEpoch.toString();
        _workWatch..reset()..start();
      });
      unawaited(SovereignWorkoutLink.mark(s, 'set_start', {'token': _timingToken,
        'exerciseId': ex.id, 'exerciseName': ex.name, 'exerciseIndex': exIdx, 'setIndex': setIdx}));
      return;
    }
    if (!identical(_timedSet, target)) {
      setState(_cancelTiming);
      return;
    }
    final elapsed = _workWatch.elapsed.inSeconds;
    final token = _timingToken;
    setState(_cancelTiming);
    if (fit.saveMeasuredWork(target, elapsed)) {
      unawaited(SovereignWorkoutLink.mark(s, 'set_end', {'token': token, 'workSeconds': elapsed,
        'exerciseId': ex.id, 'exerciseName': ex.name, 'exerciseIndex': exIdx, 'setIndex': setIdx}));
    }
  }""")
replace(panel, "      _symptoms = false;", "      _cancelTiming();\n      _symptoms = false;")
replace(panel, "    _timer?.cancel();\n    super.dispose();", "    _timer?.cancel();\n    _cancelTiming();\n    super.dispose();")
replace(panel, "    final cardio = ex != null && fit.modeOf(ex.id) == 'cardio';", """    final cardio = ex != null && fit.modeOf(ex.id) == 'cardio';
    final pending = ex?.sets.where((st) => !st.done).firstOrNull;
    final timed = ex != null && fit.modeOf(ex.id).isEmpty && pending != null &&
        pending.kind == SetKind.normal && pending.repsR == null && !fit.sessionPaused;
    if (_timedSet != null && (!timed || !identical(pending, _timedSet))) _cancelTiming();""")
replace(panel, "          if (!active)\n", """          if (pending != null && pending.prescription != null && prescriptionLabel(pending.prescription!).isNotEmpty)
            Text(prescriptionLabel(pending.prescription!)),
          if (timed) ...[
            Text(pending.workSeconds == null ? 'Optional measured work interval' :
              'Recorded work: ${pending.workSeconds}s'),
            TextButton(
              onPressed: () => _toggleTiming(s, ex, pending),
              child: Text(_timedSet == null ? 'Start set timer' : 'Stop set timer (${_workWatch.elapsed.inSeconds}s)'),
            ),
            if (_timedSet != null) TextButton(onPressed: () => setState(_cancelTiming), child: const Text('Cancel timer')),
            const Text('Stop before marking the set complete. Timing is manual; interrupted timers are discarded.'),
          ],
          if (!active)
""")

# The explicit measured markers must be accepted by the existing local recorder.
replace("android/app/src/main/kotlin/com/gymmane/app/SovereignHeartBridge.kt",
        '"rest_start","rest_end"))', '"rest_start","rest_end","set_start","set_end"))')
