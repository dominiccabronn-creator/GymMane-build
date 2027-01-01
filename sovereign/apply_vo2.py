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
    ("flutter/outdoor_gps.dart", "lib/services/outdoor_gps.dart"),
    ("flutter/outdoor_gps_test.dart", "test/outdoor_gps_test.dart"),
    ("flutter/vo2_screen.dart", "lib/screens/vo2_screen.dart"),
    ("flutter/vo2_coach_test.dart", "test/vo2_coach_test.dart"),
    ("android/AerobicVoice.kt", native + "AerobicVoice.kt"),
    ("android/OutdoorGpsBridge.kt", native + "OutdoorGpsBridge.kt"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)

edit("android/app/src/main/AndroidManifest.xml", "    <queries>",
     '''    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
    <uses-feature android:name="android.hardware.location" android:required="false"/>
    <uses-feature android:name="android.hardware.location.gps" android:required="false"/>
    <uses-feature android:name="android.hardware.location.network" android:required="false"/>
    <queries>''')
main = native + "MainActivity.kt"
edit(main, 'class MainActivity : FlutterActivity() {',
     'class MainActivity : FlutterActivity() {\n    private var outdoorGps: OutdoorGpsBridge? = null')
edit(main, '        val messenger = flutterEngine.dartExecutor.binaryMessenger',
     '''        val messenger = flutterEngine.dartExecutor.binaryMessenger
        outdoorGps = OutdoorGpsBridge(this, messenger)''')
edit(main, '        NfcBridge.resume(this)', '        outdoorGps?.resume()\n        NfcBridge.resume(this)')
edit(main, '        NfcBridge.pause(this)', '        outdoorGps?.pause()\n        NfcBridge.pause(this)')
edit(main, '        NfcBridge.detach(this)',
     '        outdoorGps?.detach()\n        outdoorGps = null\n        NfcBridge.detach(this)')
edit(main, '        if (HealthBridge.onPermissionResult(requestCode, grantResults)) return',
     '''        if (outdoorGps?.permissionResult(requestCode) == true) return
        if (HealthBridge.onPermissionResult(requestCode, grantResults)) return''')

bridge = native + "SovereignHeartBridge.kt"
edit(bridge, '    fun attach(',
     '''    private val coachVoice = AerobicVoice(context)

    fun attach(''')
edit(bridge, '                    "status" -> result.success(status())',
     '''                    "status" -> result.success(status())
                    "prepareCoach" -> coachVoice.prepare(call.arguments as String, result)
                    "speakCoach" -> result.success(coachVoice.say(call.arguments as String))
                    "silenceCoach" -> { coachVoice.silence(); result.success(true) }
                    "closeCoach" -> { coachVoice.close(); result.success(true) }''')
edit(bridge, '    fun detach() {', '    fun detach() {\n        coachVoice.close()')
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
