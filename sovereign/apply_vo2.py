"""Install the offline VO2 coach after the existing Polar and persistence patches."""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
native = "android/app/src/main/kotlin/com/gymmane/app/"


def edit(path, old, new):
    target = root / path
    text = target.read_text(encoding="utf-8")
    if text.count(old) != 1:
        raise SystemExit(f"VO2 anchor mismatch in {path}: {old[:80]}")
    target.write_text(text.replace(old, new), encoding="utf-8")


for src, dst in [
    ("flutter/vo2_coach.dart", "lib/services/vo2_coach.dart"),
    ("flutter/vo2_screen.dart", "lib/screens/vo2_screen.dart"),
    ("flutter/vo2_coach_test.dart", "test/vo2_coach_test.dart"),
    ("android/AerobicVoice.kt", native + "AerobicVoice.kt"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)

bridge = native + "SovereignHeartBridge.kt"
edit(bridge, '    fun attach(activity: Activity, channel: MethodChannel) {',
     '''    private val coachVoice = AerobicVoice(context)

    fun attach(activity: Activity, channel: MethodChannel) {''')
edit(bridge, '                    "status" -> result.success(status())',
     '''                    "status" -> result.success(status())
                    "prepareCoach" -> coachVoice.prepare(call.arguments as String, result)
                    "speakCoach" -> result.success(coachVoice.say(call.arguments as String))
                    "silenceCoach" -> { coachVoice.silence(); result.success(true) }
                    "closeCoach" -> { coachVoice.close(); result.success(true) }''')
edit(bridge, '    fun detach() { if (recording == null) disconnect() }',
     '    fun detach() { coachVoice.close(); if (recording == null) disconnect() }')
edit("android/app/src/main/AndroidManifest.xml", "    <queries>",
     '''    <queries>
        <intent><action android:name="android.intent.action.TTS_SERVICE"/></intent>''')

heart = "lib/screens/sovereign_heart_screen.dart"
edit(heart, "import 'dart:async';", "import 'dart:async';\n\nimport 'vo2_screen.dart';")
edit(heart, "                SovereignCard(\n                  borderColor: recording",
     '''                FilledButton.icon(
                  icon: const Icon(Icons.monitor_heart_outlined),
                  label: Text(vo2CoachTitle),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const Vo2Screen()),
                  ),
                ),
                const SizedBox(height: 12),
                SovereignCard(
                  borderColor: recording''')

state = "lib/state/fit_state.dart"
edit(state, "import '../models/daily_readiness.dart';",
     "import '../models/daily_readiness.dart';\nimport '../services/vo2_coach.dart' show AerobicLog;")
edit(state, "  final List<DailyReadiness> _dailyReadiness = [];",
     """  List<AerobicLog> _aerobicLogs = [];
  List<AerobicLog> get aerobicLogs => List.unmodifiable(_aerobicLogs);

  void saveAerobicLog(AerobicLog entry) {
    _aerobicLogs = [entry, ..._aerobicLogs.take(364)];
    persistNow();
    notifyListeners();
  }

  bool rateAerobicLog(AerobicLog original, AerobicLog updated) {
    final index = _aerobicLogs.indexOf(original);
    if (index < 0) return false;
    _aerobicLogs[index] = updated;
    persistNow();
    notifyListeners();
    return true;
  }

  void removeAerobicLog(AerobicLog entry) {
    if (!_aerobicLogs.remove(entry)) return;
    persistNow();
    notifyListeners();
  }

  final List<DailyReadiness> _dailyReadiness = [];""")
for key in ("data", "map"):
    anchor = f"    _loadReadiness({key}['sovereignReadiness']);"
    edit(state, anchor, anchor + f"\n    _aerobicLogs = AerobicLog.decode({key}['vo2Coach']);")
edit(state, "    _loadReadiness(null);", "    _loadReadiness(null);\n    _aerobicLogs = [];")
anchor = "        if (_dailyReadiness.isNotEmpty) 'sovereignReadiness':"
edit(state, anchor, "        if (_aerobicLogs.isNotEmpty) 'vo2Coach': _aerobicLogs.map((e) => e.json()).toList(),\n" + anchor)
