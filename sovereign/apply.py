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
copy("flutter/sovereign_heart_screen.dart", "lib/screens/sovereign_heart_screen.dart")
copy("flutter/heart_zones.dart", "lib/services/heart_zones.dart")
copy("flutter/heart_zones_test.dart", "test/heart_zones_test.dart")

main = k + "MainActivity.kt"
replace(main, 'class MainActivity : FlutterActivity() {',
        'class MainActivity : FlutterActivity() {\n    private var sovereignHeart: SovereignHeartBridge? = null')
replace(main, '        HealthBridge.attach(this, MethodChannel(messenger, HealthBridge.CHANNEL))',
        '        sovereignHeart = SovereignHeartBridge(this, MethodChannel(messenger, "gymmane/sovereign-heart"))\n        HealthBridge.attach(this, MethodChannel(messenger, HealthBridge.CHANNEL))')
replace(main, '        WatchLinkBridge.detach()', '        sovereignHeart?.close()\n        sovereignHeart = null\n        WatchLinkBridge.detach()')
replace(main, '        NfcBridge.pause(this)', '        sovereignHeart?.pause()\n        NfcBridge.pause(this)')
replace(settings, "import 'about_screen.dart';", "import 'about_screen.dart';\nimport 'sovereign_heart_screen.dart';")
replace(settings, "      case 'general':\n        return [",
        """      case 'general':
        return [
          if (onAndroid)
            Card(child: ListTile(
              leading: const Icon(Icons.favorite_outline),
              title: const Text('Sovereign · Cardio & Longevity'),
              subtitle: const Text('Polar / BLE · date locale'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const SovereignHeartScreen(),
              )),
            )),""")
print("Installed additive Sovereign sensor preview.")
