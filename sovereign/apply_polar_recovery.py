#!/usr/bin/env python3
from pathlib import Path
import shutil
import sys
root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
def replace(path, old, new):
    p = root / path
    s = p.read_text(encoding="utf-8")
    assert s.count(old) == 1, (path, old[:150])
    p.write_text(s.replace(old, new, 1), encoding="utf-8")
native = "android/app/src/main/kotlin/com/gymmane/app/"
assert not (root / (native + "ObservedRecovery.kt")).exists()
shutil.copyfile(source / "android/ObservedRecovery.kt", root / (native + "ObservedRecovery.kt"))
bridge = native + "SovereignHeartBridge.kt"
replace(bridge, '                    "events" -> {', '''                    "recoveryWindow" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: error("Missing ID")
                        val key = call.argument<String>("key") ?: ""
                        runDb(result) { recoveryWindow(id, key) }
                    }
                    "events" -> {''')
replace(bridge, "    private fun events(id: Long): String {", '''    private fun recoveryWindow(id: Long, key: String): Map<String, Any?>? {
        if (key.isEmpty() || recording != id || state != "connected") return null
        val args = arrayOf(id.toString(), key)
        var end = -1L
        var start = -1L
        var markerId = -1L
        var payload: JSONObject? = null
        db.readableDatabase.rawQuery("SELECT id,elapsed,kind,payload FROM events WHERE sid=? AND workout_key=? AND kind IN ('set_start','set_end') ORDER BY id DESC LIMIT 2", args).use { c ->
            if (!c.moveToFirst() || c.getString(2) != "set_end") return null
            markerId = c.getLong(0); end = c.getLong(1); payload = JSONObject(c.getString(3))
            val token = payload?.optString("token") ?: ""
            if (token.isEmpty() || !c.moveToNext() || c.getString(2) != "set_start") return null
            val begin = JSONObject(c.getString(3))
            if (begin.optString("token") != token ||
                begin.optInt("exerciseIndex", -1) != payload?.optInt("exerciseIndex", -2) ||
                begin.optInt("setIndex", -1) != payload?.optInt("setIndex", -2)) return null
            start = c.getLong(1)
        }
        val now = SystemClock.elapsedRealtime() - startElapsed
        if (end < 0 || now - end < 65000L || now - end > 600000L) return null
        val reported = payload?.optInt("workSeconds", 0) ?: 0
        if (reported <= 0 || kotlin.math.abs(end - start - reported * 1000L) > 4000L) return null
        db.readableDatabase.rawQuery("SELECT kind,payload FROM events WHERE sid=? AND workout_key=? AND id>? AND elapsed<=? AND kind IN ('set_done','set_undo','pause','resume','exercise','workout_end','set_start','symptoms')", arrayOf(id.toString(), key, markerId.toString(), (end+65000L).toString())).use { c ->
            while (c.moveToNext()) {
                if (c.getString(0) != "set_done") return null
                val done = JSONObject(c.getString(1))
                if (done.optInt("exerciseIndex", -1) != payload?.optInt("exerciseIndex", -2) ||
                    done.optInt("setIndex", -1) != payload?.optInt("setIndex", -2)) return null
            }
        }
        val points = mutableListOf<HrPoint>()
        db.readableDatabase.rawQuery("SELECT elapsed,bpm FROM samples WHERE sid=? AND ((elapsed>=? AND elapsed<=?) OR (elapsed>=? AND elapsed<=?)) ORDER BY elapsed LIMIT 200", arrayOf(id.toString(), maxOf(start,end-5000L).toString(), end.toString(), (end+55000L).toString(), (end+65000L).toString())).use { c ->
            while (c.moveToNext()) points.add(HrPoint(c.getLong(0), c.getInt(1)))
        }
        val result = observedRecovery(points, start, end, now) ?: return null
        return mapOf("endBpm" to result.endBpm, "afterBpm" to result.afterBpm, "drop" to result.drop,
            "endCount" to result.endCount, "afterCount" to result.afterCount,
            "exercise" to payload?.optString("exerciseName"))
    }

    private fun events(id: Long): String {''')
link = "lib/services/sovereign_workout_link.dart"
replace(link, "  static Future<Map<dynamic, dynamic>?> setWindow(WorkoutSession s) async {", """  static Future<Map<dynamic, dynamic>?> recoveryWindow(WorkoutSession s) async {
    if (!linked(s)) return null;
    return await channel.invokeMapMethod<dynamic, dynamic>('recoveryWindow', {
      'id': _recordingId, 'key': _workoutKey,
    });
  }

  static Future<Map<dynamic, dynamic>?> setWindow(WorkoutSession s) async {""")
for src, dst in [
    ("flutter/smart_rest_advisor.dart", "lib/services/smart_rest_advisor.dart"),
    ("flutter/smart_rest_advisor_test.dart", "test/smart_rest_advisor_test.dart"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)

panel = "lib/screens/sovereign_workout_panel.dart"
replace(panel, "import '../services/heart_coach.dart';", "import '../services/heart_coach.dart';\nimport '../services/smart_rest_advisor.dart';")
replace(panel, "  Map<dynamic, dynamic>? _window;", "  Map<dynamic, dynamic>? _window;\n  Map<dynamic, dynamic>? _recovery;")
replace(panel, "      _window = null;", "      _window = null;\n      _recovery = null;")
replace(panel, "      final window = await SovereignWorkoutLink.setWindow(widget.session);", "      final window = await SovereignWorkoutLink.setWindow(widget.session);\n      final recovery = await SovereignWorkoutLink.recoveryWindow(widget.session);")
replace(panel, "        _window = window;", "        _window = window;\n        _recovery = recovery;")
replace(panel, "        if (bpm == null) const Text(SovereignCopy.missingSignal),", """        if (bpm == null) const Text(SovereignCopy.missingSignal),
            Builder(builder: (ctx) {
              final restSec = s.restRemaining;
              final drop = _recovery?['drop'] is num ? (_recovery!['drop'] as num).round() : null;
              final smart = SmartRestAdvisor.assess(
                restRemainingSec: restSec,
                signalValid: active && bpm != null,
                bpm: bpm,
                personalCeiling: ceiling,
                observedDropBpm: drop,
              );
              if (smart.state == SmartRestState.none) return const SizedBox.shrink();
              final ro = Localizations.localeOf(ctx).languageCode == 'ro';
              final clock = SmartRestAdvisor.formatRest(smart.restRemainingSec ?? 0);
              final label = switch (smart.state) {
                SmartRestState.aboveCeiling => ro
                    ? 'Pauză $clock · ${smart.bpm} bpm (la/peste plafon — ia pauză suplimentară)'
                    : 'Rest $clock · ${smart.bpm} bpm (at/above ceiling — consider extra rest)',
                SmartRestState.observedDrop => ro
                    ? 'Pauză $clock · ${smart.bpm} bpm (scădere observată −${smart.dropBpm} bpm)'
                    : 'Rest $clock · ${smart.bpm} bpm (observed drop −${smart.dropBpm} bpm)',
                SmartRestState.settling => ro
                    ? 'Pauză $clock · ${smart.bpm} bpm (puls monitorizat)'
                    : 'Rest $clock · ${smart.bpm} bpm (pulse settling)',
                SmartRestState.none => '',
              };
              return Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: smart.state == SmartRestState.aboveCeiling
                      ? Theme.of(ctx).colorScheme.error
                      : null,
                ),
              );
            }),
            if (bpm != null && ceiling != null && bpm >= ceiling)
              const Text('Smart Rest: pulse is at or above your configured ceiling. Consider additional rest; this is not a clearance to train.'),
            if (_recovery != null) ...[
              Text('Observed pulse: ${_recovery!['endBpm']} → ${_recovery!['afterBpm']} BPM (about 60s after the explicit set timer).'),
              const Text('Interpret only if you rested throughout the interval. This is not a clinical recovery test and cannot determine muscular readiness.'),
            ],""")
