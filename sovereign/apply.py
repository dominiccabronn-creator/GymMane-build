#!/usr/bin/env python3
"""Install the additive Sovereign sensor preview on the audited offline baseline."""
from pathlib import Path
import shutil
import subprocess
import sys

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
expected = "363ff5e5a56169bdf5335bb75b16c151aa69258f"
assert subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip() == expected

def replace(path, old, new):
    p = root / path
    s = p.read_text(encoding="utf-8")
    if s.count(old) != 1:
        raise SystemExit(f"Anchor mismatch: {path}: {old[:100]!r}")
    p.write_text(s.replace(old, new, 1), encoding="utf-8")

def copy(path, target):
    dst = root / target
    if dst.exists():
        raise SystemExit(f"Refusing overwrite: {dst}")
    shutil.copyfile(source / path, dst)

k = "android/app/src/main/kotlin/com/gymmane/app/"
manifest = "android/app/src/main/AndroidManifest.xml"
gradle = "android/app/build.gradle.kts"
settings = "lib/screens/settings_screen.dart"

# Separate package prevents the test APK from replacing the installed baseline.
# Keep the original Kotlin namespace so components/widgets resolve normally.
replace(gradle, 'applicationId = "com.gymmane.app"', 'applicationId = "com.gymmane.sovereign"')
m = root / manifest
s = m.read_text(encoding="utf-8")
assert s.count('android:label="GymMane"') > 0
m.write_text(s.replace('android:label="GymMane"', 'android:label="Sovereign Preview"'), encoding="utf-8")
anchor = '    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>'
replace(manifest, anchor, anchor + '\n    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>')
copy("android/SovereignHeartBridge.kt", k + "SovereignHeartBridge.kt")
copy("android/VerityStreams.kt", k + "VerityStreams.kt")
copy("android/WorkoutStreamFile.kt", k + "WorkoutStreamFile.kt")
java_package = "android/app/src/main/java/com/gymmane/app/"
(root / java_package).mkdir(parents=True, exist_ok=True)
copy("android/PolarFrame.java", java_package + "PolarFrame.java")
copy("flutter/sovereign_heart_screen.dart", "lib/screens/sovereign_heart_screen.dart")
copy("flutter/heart_zones.dart", "lib/services/heart_zones.dart")
copy("flutter/polar_pulse.dart", "lib/services/polar_pulse.dart")
copy("flutter/sovereign_locale.dart", "lib/l10n/sovereign_locale.dart")
copy("flutter/sovereign_copy.dart", "lib/l10n/sovereign_copy.dart")
copy("flutter/sovereign_intelligence_copy.dart", "lib/l10n/sovereign_intelligence_copy.dart")
copy("flutter/sovereign_ui.dart", "lib/widgets/sovereign_ui.dart")
copy("flutter/heart_zones_test.dart", "test/heart_zones_test.dart")
copy("flutter/polar_pulse_test.dart", "test/polar_pulse_test.dart")

main = k + "MainActivity.kt"
replace(main, 'class MainActivity : FlutterActivity() {',
        'class MainActivity : FlutterActivity() {\n    private var sovereignHeart: SovereignHeartBridge? = null')
replace(main, '        HealthBridge.attach(this, MethodChannel(messenger, HealthBridge.CHANNEL))',
        '''        sovereignHeart = SovereignHeartBridge.get(this).also {
            it.attach(this, MethodChannel(messenger, "gymmane/sovereign-heart"),
                io.flutter.plugin.common.EventChannel(messenger, "gymmane/sovereign-pulse"))
        }
        HealthBridge.attach(this, MethodChannel(messenger, HealthBridge.CHANNEL))''')
replace(main, '        WatchLinkBridge.detach()', '        sovereignHeart?.detach()\n        sovereignHeart = null\n        WatchLinkBridge.detach()')
replace(main, '        if (HealthBridge.onPermissionResult(requestCode, grantResults)) return',
        '        if (sovereignHeart?.onPermissionResult(requestCode, grantResults) == true) return\n        if (HealthBridge.onPermissionResult(requestCode, grantResults)) return')
replace(main, '        NfcBridge.pause(this)', '        sovereignHeart?.pause()\n        NfcBridge.pause(this)')
replace(settings, "import 'about_screen.dart';", "import 'about_screen.dart';\nimport 'sovereign_heart_screen.dart';\nimport '../l10n/sovereign_copy.dart';\nimport '../widgets/sovereign_ui.dart';")
replace(settings, "      case 'general':\n        return [",
        """      case 'general':
        return [
          if (onAndroid)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SovereignLocaleBuilder(
                builder: (context) => SovereignNavTile(
                  icon: Icons.favorite_rounded,
                  title: SovereignCopy.title,
                  subtitle: SovereignCopy.localBle,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const SovereignHeartScreen(),
                  )),
                ),
              ),
            ),""")
# Active recordings belong to a non-exported foreground service, not a Flutter screen.
replace(manifest, anchor, anchor + '\n    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>\n    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_CONNECTED_DEVICE"/>')
replace(manifest, '        <meta-data android:name="com.google.android.wearable.standalone" android:value="true"/>',
        '        <meta-data android:name="com.google.android.wearable.standalone" android:value="true"/>\n        <service android:name=".SovereignHeartService" android:exported="false" android:foregroundServiceType="connectedDevice"/>')
copy("android/SovereignHeartService.kt", k + "SovereignHeartService.kt")
copy("flutter/heart_coach.dart", "lib/services/heart_coach.dart")
copy("flutter/sovereign_workout_link.dart", "lib/services/sovereign_workout_link.dart")
copy("flutter/sovereign_workout_panel.dart", "lib/screens/sovereign_workout_panel.dart")
copy("flutter/heart_coach_test.dart", "test/heart_coach_test.dart")
copy("flutter/sovereign_workout_link_test.dart", "test/sovereign_workout_link_test.dart")

# Hook the actual training state machine. Historical/manual sessions are not recorded.
fit = "lib/state/fit_state.dart"
workout = "lib/state/workout_state.dart"
screen = "lib/screens/session_screen.dart"
circuit = "lib/screens/circuit_screen.dart"
replace(fit, "import '../services/workout_import.dart';",
        "import '../services/workout_import.dart';\nimport '../services/sovereign_workout_link.dart';")
replace(workout, "    session = s;\n    route = 'session';\n    persistNow();\n    notifyListeners();\n  }",
        "    session = s;\n    if (!s.manual) unawaited(SovereignWorkoutLink.startFor(s, startSensor: false));\n    route = 'session';\n    persistNow();\n    notifyListeners();\n  }")
replace(workout, "    st.done = !st.done;\n    if (st.done) {",
        "    st.done = !st.done;\n    if (session?.manual == false) {\n      unawaited(SovereignWorkoutLink.setEvent(session!, exIdx, setIdx, st.done ? 'set_done' : 'set_undo'));\n    }\n    if (st.done) {")
replace(workout, "    sets[setIdx].rpe = rpe;\n    _persist();",
        "    sets[setIdx].rpe = rpe;\n    if (sets[setIdx].done && !s.manual) unawaited(SovereignWorkoutLink.setEvent(s, exIdx, setIdx, 'set_rpe'));\n    _persist();")
replace(workout, "      sessionPaused = true;\n    }\n    persistNow();\n    notifyListeners();\n  }\n\n  void toggleSessionLock()",
        "      sessionPaused = true;\n    }\n    if (s != null && !s.manual) unawaited(SovereignWorkoutLink.mark(s, sessionPaused ? 'pause' : 'resume'));\n    persistNow();\n    notifyListeners();\n  }\n\n  void toggleSessionLock()")
replace(workout, "    restTotal = seconds;\n    _armRest(seconds);\n    session!.restSwitch = switchSides;",
        "    restTotal = seconds;\n    _armRest(seconds);\n    unawaited(SovereignWorkoutLink.mark(session!, 'rest_start', {'seconds': seconds, 'exerciseId': exId}));\n    session!.restSwitch = switchSides;")
replace(workout, "    s.clearRest();\n    restDoneTick++;",
        "    s.clearRest();\n    unawaited(SovereignWorkoutLink.mark(s, 'rest_end'));\n    restDoneTick++;")
replace(workout, "  void skipRest() {\n    _restTimer?.cancel();",
        "  void skipRest() {\n    final s = session;\n    if (s != null) unawaited(SovereignWorkoutLink.mark(s, 'rest_end', {'skipped': true}));\n    _restTimer?.cancel();")
replace(workout, "    s.summaryDuration = s.manual ? _elapsedBefore : sessionElapsed;\n    s.complete = true;",
        "    s.summaryDuration = s.manual ? _elapsedBefore : sessionElapsed;\n    final sovereignSummary = SovereignWorkoutLink.finish(s, complete: true);\n    s.complete = true;")
replace(workout, "      sessions.add(entry);\n      sessions.sort((a, b) => a.date.compareTo(b.date));",
        "      sessions.add(entry);\n      unawaited(sovereignSummary.then<void>((summary) {\n        if (summary == null || !sessions.contains(entry)) return;\n        SovereignWorkoutLink.applySummary(entry, summary);\n        persistNow();\n        notifyListeners();\n      }));\n      sessions.sort((a, b) => a.date.compareTo(b.date));")
replace(workout, "  void saveAndExit() {\n    _holdTimer?.cancel();",
        "  void saveAndExit() {\n    final s = session;\n    if (s != null && !s.complete) unawaited(SovereignWorkoutLink.finish(s, complete: false).then<void>((_) {}));\n    _holdTimer?.cancel();")
replace(screen, "import '../state/fit_state.dart';",
        "import '../state/fit_state.dart';\nimport '../services/host.dart';\nimport 'sovereign_workout_panel.dart';")
replace(screen, "        _progressStrip(context, gc, s, locked),",
        "        if (onAndroid && !s.manual) SovereignWorkoutPanel(session: s),\n        _progressStrip(context, gc, s, locked),")
replace(screen, """            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
              child: s.manual ? _manualBar(context, gc, s) : _liveBar(gc, locked),
            ),
            Expanded(""",
        """            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
              child: s.manual ? _manualBar(context, gc, s) : _liveBar(gc, locked),
            ),
            if (onAndroid && !s.manual)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
                child: SovereignWorkoutPanel(session: s),
              ),
            Expanded(""")
replace(circuit, "import '../services/screen_awake.dart';",
        "import '../services/screen_awake.dart';\nimport '../services/host.dart';\nimport 'sovereign_workout_panel.dart';")
replace(circuit, """      const SizedBox(height: 18),
      _stepDots(gc, phase),""",
        """      if (onAndroid) ...[
        const SizedBox(height: 10),
        const SovereignCircuitHeartPill(),
      ],
      const SizedBox(height: 14),
      _stepDots(gc, phase),""")
print("Installed continuous workout recording and advisory overlay.")


