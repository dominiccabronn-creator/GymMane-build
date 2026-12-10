#!/usr/bin/env bash
# Zero-cost unified audit runner for GymMane Sovereign (unsigned tests only).
# Reused identically across:
#   1. Antigravity VM (direct, 0 GitHub Actions minutes)
#   2. CircleCI Free (.circleci/config.yml)
#   3. Codemagic Free (codemagic.yaml)
#   4. Local PC / Docker (Dockerfile.audit) & GitHub Self-Hosted Runner
#
# Governance:
# - Never modifies `main`, never signs or packages a release APK.
# - Never marks skipped steps as PASS.
# - Uses the single canonical overlay chain: sovereign/apply_all.sh.
set -euo pipefail

UPSTREAM_REPO="https://github.com/InlitX/GymMane.git"
UPSTREAM_REF="363ff5e5a56169bdf5335bb75b16c151aa69258f"
EXPECTED_GRADLE="gradle-8.14-all.zip"

BUILDER="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_DIR=""
WORK_DIR="$BUILDER/.local-audit-work/upstream"
OUT_DIR="$BUILDER/.local-audit-out"
CHECK_ENV=false
OFFLINE_SMOKE=false
SKIP_GRADLE=false
BUILD_DEBUG_APK=false

usage() {
  cat <<'EOF'
Usage: bash scripts/local_audit.sh [options]

Options:
  --check-env             Inspect local SDKs/tools and package-host connectivity, then exit.
  --upstream-dir <path>   Reuse an existing clean checkout of InlitX/GymMane @ 363ff5e.
  --work-dir <path>       Scratch directory for assembled Flutter tree (default: .local-audit-work/upstream).
  --out-dir <path>        Directory for audit logs/reports (default: .local-audit-out).
  --offline-smoke         Run offline-only checks (overlay assembly, Dart AST, i18n literal scan, kotlinc if present).
  --skip-gradle           Skip Gradle :app:compileDebugKotlin for a fast Flutter-only test loop.
  --build-debug-apk       Also build an UNSIGNED debug APK and verify zero INTERNET permissions via aapt.
  -h, --help              Show this help.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check-env) CHECK_ENV=true; shift ;;
    --upstream-dir) UPSTREAM_DIR="${2:?missing path}"; shift 2 ;;
    --work-dir) WORK_DIR="${2:?missing path}"; shift 2 ;;
    --out-dir) OUT_DIR="${2:?missing path}"; shift 2 ;;
    --offline-smoke) OFFLINE_SMOKE=true; shift ;;
    --skip-gradle) SKIP_GRADLE=true; shift ;;
    --build-debug-apk) BUILD_DEBUG_APK=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

detect_android_sdk() {
  if [[ -n "${ANDROID_HOME:-}" && -d "$ANDROID_HOME" ]]; then
    echo "$ANDROID_HOME"
    return
  fi
  if [[ -n "${ANDROID_SDK_ROOT:-}" && -d "$ANDROID_SDK_ROOT" ]]; then
    echo "$ANDROID_SDK_ROOT"
    return
  fi
  for candidate in /opt/android-sdk "$HOME/Android/Sdk" "$HOME/Library/Android/sdk" /usr/local/lib/android/sdk; do
    if [[ -d "$candidate" ]]; then
      echo "$candidate"
      return
    fi
  done
  echo ""
}

detect_flutter_bin() {
  if command -v flutter >/dev/null 2>&1; then
    command -v flutter
  elif [[ -x /opt/flutter/bin/flutter ]]; then
    echo /opt/flutter/bin/flutter
  else
    echo ""
  fi
}

detect_dart_bin() {
  if command -v dart >/dev/null 2>&1; then
    command -v dart
  elif [[ -x /opt/flutter/bin/dart ]]; then
    echo /opt/flutter/bin/dart
  else
    echo ""
  fi
}

FLUTTER_BIN="$(detect_flutter_bin)"
DART_BIN="$(detect_dart_bin)"
ANDROID_SDK="$(detect_android_sdk)"
if [[ -n "$ANDROID_SDK" ]]; then
  export ANDROID_HOME="$ANDROID_SDK"
  export ANDROID_SDK_ROOT="$ANDROID_SDK"
fi

if [[ "$CHECK_ENV" == true ]]; then
  echo "=== GymMane Sovereign Local Environment Check ==="
  echo "Builder repo : $BUILDER"
  echo "Flutter      : ${FLUTTER_BIN:-NOT FOUND}"
  [[ -n "$FLUTTER_BIN" ]] && "$FLUTTER_BIN" --version | head -n 4 || true
  echo "Dart         : ${DART_BIN:-NOT FOUND}"
  echo "Java         : $(command -v java || echo 'NOT FOUND')"
  command -v java >/dev/null 2>&1 && java -version 2>&1 | head -n 2 || true
  echo "kotlinc      : $(command -v kotlinc || echo 'NOT FOUND')"
  echo "Gradle       : $(command -v gradle || echo 'NOT FOUND')"
  echo "Android SDK  : ${ANDROID_SDK:-NOT FOUND}"
  if [[ -n "$ANDROID_SDK" ]]; then
    echo "  platforms  : $(ls "$ANDROID_SDK/platforms" 2>/dev/null | tr '\n' ' ')"
    echo "  build-tools: $(ls "$ANDROID_SDK/build-tools" 2>/dev/null | tr '\n' ' ')"
  fi
  echo ""
  echo "=== Package-Host Connectivity (for Option 1 Antigravity VM / Local Dev) ==="
  missing_hosts=()
  for host in github.com pub.dev storage.googleapis.com dl.google.com repo.maven.apache.org services.gradle.org plugins.gradle.org; do
    code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 4 "https://$host" 2>/dev/null || echo 000)"
    if [[ "$code" != "000" ]]; then
      printf "  [OK  ] %-26s (HTTP %s)\n" "$host" "$code"
    else
      printf "  [MISS] %-26s (unreachable)\n" "$host"
      missing_hosts+=("$host")
    fi
  done
  if [[ ${#missing_hosts[@]} -gt 0 ]]; then
    echo ""
    echo "To run full Flutter + Gradle tests directly in this VM with 0 GitHub Actions minutes,"
    echo "enable Turbo mode or add these hosts to allowed_hosts:"
    echo "  ${missing_hosts[*]}"
  fi
  exit 0
fi

declare -A STATUS=(
  [overlay]="NOT RUN"
  [offline_static]="NOT RUN"
  [kotlin_jvm]="NOT RUN"
  [flutter_analyze]="NOT RUN"
  [flutter_test_all]="NOT RUN"
  [flutter_test_focused]="NOT RUN"
  [data_sovereignty]="NOT RUN"
  [gradle_kotlin]="NOT RUN"
  [debug_apk_gate]="SKIPPED (not requested)"
)

print_summary() {
  echo ""
  echo "============================================================"
  echo "  GymMane Sovereign Local Audit Summary (Unsigned Only)"
  echo "============================================================"
  for key in overlay offline_static kotlin_jvm flutter_analyze flutter_test_all flutter_test_focused data_sovereignty gradle_kotlin debug_apk_gate; do
    printf "  %-22s : %s\n" "$key" "${STATUS[$key]}"
  done
  echo "  Reports directory      : $OUT_DIR"
  echo "============================================================"
}
trap print_summary EXIT

mkdir -p "$(dirname "$WORK_DIR")" "$OUT_DIR"
rm -rf "$WORK_DIR"

echo "=== 1. Preparing pinned upstream ($UPSTREAM_REF) ==="
if [[ -n "$UPSTREAM_DIR" ]]; then
  actual_sha="$(git -C "$UPSTREAM_DIR" rev-parse HEAD)"
  if [[ "$actual_sha" != "$UPSTREAM_REF" ]]; then
    echo "ERROR: --upstream-dir HEAD is $actual_sha, expected $UPSTREAM_REF" >&2
    exit 1
  fi
  cp -a "$UPSTREAM_DIR" "$WORK_DIR"
else
  git clone --filter=blob:none --no-checkout "$UPSTREAM_REPO" "$WORK_DIR"
  git -C "$WORK_DIR" fetch --depth 1 origin "$UPSTREAM_REF"
  git -C "$WORK_DIR" checkout --detach "$UPSTREAM_REF"
fi

echo "=== 2. Applying canonical overlay chain (sovereign/apply_all.sh) ==="
(
  cd "$WORK_DIR"
  bash "$BUILDER/sovereign/apply_all.sh" .
) | tee "$OUT_DIR/overlay-apply.txt"
STATUS[overlay]="PASS"

echo "=== 3. Offline Dart AST + upstream i18n literal/calendar static checks ==="
if [[ -n "$DART_BIN" ]]; then
  "$DART_BIN" format --output=none "$WORK_DIR/lib" "$WORK_DIR/test" >/dev/null
fi
python3 - "$WORK_DIR" <<'PY'
import re, sys
from pathlib import Path

root = Path(sys.argv[1])
pattern = re.compile(r"""(?:Text\(\s*|label:\s*|hintText:\s*|ScreenTitle\(\s*|title:\s*)'([^']{2,})'""")
allowed = {'GymMane', 'GYMMANE', 'GYM · MANE', 'M', 'F', 'kg', 'lb', 'cm', 'EN', 'ES', 'NFC'}
offenders = []
cal_offenders = []
for sub in ('lib/screens', 'lib/widgets', 'lib/app'):
    for f in (root / sub).rglob('*.dart'):
        src = f.read_text(encoding='utf-8')
        for m in pattern.finditer(src):
            text = m.group(1)
            if '$' in text or not re.search(r'[A-Za-z]{2}', text):
                continue
            if not (re.match(r'^[A-Z]', text) or ' ' in text):
                continue
            if text in allowed:
                continue
            offenders.append(f'{f.name}: "{text}"')
        for word in ('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Jan', 'Feb', 'Dec'):
            if f"'{word}'" in src:
                cal_offenders.append(f'{f.name}: "{word}"')
if offenders or cal_offenders:
    raise SystemExit(f"Static i18n check failed: literals={offenders} calendar={cal_offenders}")
print("Static AST & i18n literal/calendar check: OK")
PY
STATUS[offline_static]="PASS"

echo "=== 4. Native Kotlin JVM unit tests ==="
if command -v kotlinc >/dev/null 2>&1; then
  TMP_JARS="$(mktemp -d)"
  (
    cd "$WORK_DIR"
    kotlinc android/app/src/main/kotlin/com/gymmane/app/BoundedTextImport.kt "$BUILDER/sovereign/tests/BoundedTextImportTest.kt" -include-runtime -d "$TMP_JARS/bounded-text-test.jar"
    java -jar "$TMP_JARS/bounded-text-test.jar" | tee "$OUT_DIR/native-import-test.txt"
    kotlinc android/app/src/main/kotlin/com/gymmane/app/ObservedRecovery.kt "$BUILDER/sovereign/tests/ObservedRecoveryTest.kt" -include-runtime -d "$TMP_JARS/recovery-test.jar"
    java -jar "$TMP_JARS/recovery-test.jar" | tee "$OUT_DIR/native-recovery-test.txt"
    kotlinc android/app/src/main/kotlin/com/gymmane/app/HeartSnapshotCodec.kt "$BUILDER/sovereign/tests/HeartSnapshotCodecTest.kt" -include-runtime -d "$TMP_JARS/heart-codec-test.jar"
    java -jar "$TMP_JARS/heart-codec-test.jar" | tee "$OUT_DIR/native-heart-codec-test.txt"
  )
  rm -rf "$TMP_JARS"
  STATUS[kotlin_jvm]="PASS"
else
  if [[ "$OFFLINE_SMOKE" == true ]]; then
    echo "kotlinc not installed; skipping native Kotlin JVM tests in --offline-smoke mode."
    STATUS[kotlin_jvm]="SKIPPED (kotlinc absent in --offline-smoke)"
  else
    echo "ERROR: kotlinc is required for full audit." >&2
    STATUS[kotlin_jvm]="FAIL (kotlinc missing)"
    exit 1
  fi
fi

if [[ "$OFFLINE_SMOKE" == true ]]; then
  STATUS[flutter_analyze]="SKIPPED (--offline-smoke)"
  STATUS[flutter_test_all]="SKIPPED (--offline-smoke)"
  STATUS[flutter_test_focused]="SKIPPED (--offline-smoke)"
  STATUS[data_sovereignty]="SKIPPED (--offline-smoke)"
  STATUS[gradle_kotlin]="SKIPPED (--offline-smoke)"
  exit 0
fi

if [[ -z "$FLUTTER_BIN" ]]; then
  echo "ERROR: flutter binary not found on PATH or /opt/flutter/bin/flutter." >&2
  exit 1
fi

echo "=== 5. Flutter pub get, static analysis & tests ==="
(
  cd "$WORK_DIR"
  "$FLUTTER_BIN" pub get --enforce-lockfile

  "$FLUTTER_BIN" analyze --no-fatal-infos | tee "$OUT_DIR/flutter-analysis.txt"
)
STATUS[flutter_analyze]="PASS"

(
  cd "$WORK_DIR"
  "$FLUTTER_BIN" test --machine | tee "$OUT_DIR/flutter-tests.jsonl"
)
STATUS[flutter_test_all]="PASS"

(
  cd "$WORK_DIR"
  "$FLUTTER_BIN" test \
    test/sovereign_gym_ux_test.dart \
    test/i18n_test.dart \
    test/sovereign_routine_qa_test.dart \
    test/routines_test.dart \
    test/routine_session_edit_test.dart \
    test/progression_test.dart \
    test/continue_session_test.dart \
    test/heart_coach_test.dart \
    test/sovereign_workout_link_test.dart \
    test/smart_rest_advisor_test.dart \
    test/motion_lite_test.dart \
    test/training_intelligence_test.dart \
    test/daily_readiness_test.dart \
    test/custom_workout_advanced_test.dart \
    test/biomarker_record_test.dart \
    test/nutrition_intelligence_test.dart \
    test/fasting_intelligence_test.dart \
    test/weekly_intelligence_test.dart \
    --machine | tee "$OUT_DIR/custom-routine-tests.jsonl"
)
STATUS[flutter_test_focused]="PASS"

(
  cd "$WORK_DIR"
  "$FLUTTER_BIN" test \
    test/sovereign_backup_bounds_test.dart \
    test/sovereign_persistence_test.dart \
    test/sovereign_restore_journal_test.dart \
    test/backup_zip_test.dart \
    test/backup_roundtrip_test.dart \
    test/backup_complete_test.dart \
    --machine | tee "$OUT_DIR/data-sovereignty-tests.jsonl"
)
STATUS[data_sovereignty]="PASS"

if [[ "$SKIP_GRADLE" == true ]]; then
  STATUS[gradle_kotlin]="SKIPPED (--skip-gradle)"
else
  echo "=== 6. Android Kotlin compile via Gradle (unsigned, no packaging) ==="
  if [[ -z "$ANDROID_SDK" ]]; then
    echo "ERROR: ANDROID_HOME / ANDROID_SDK_ROOT not found." >&2
    STATUS[gradle_kotlin]="FAIL (Android SDK missing)"
    exit 1
  fi
  FLUTTER_SDK="$(dirname "$(dirname "$(readlink -f "$FLUTTER_BIN")")")"
  test -d "$FLUTTER_SDK/packages/flutter_tools/gradle"
  (
    cd "$WORK_DIR/android"
    grep -F "$EXPECTED_GRADLE" gradle/wrapper/gradle-wrapper.properties
    printf 'sdk.dir=%s\nflutter.sdk=%s\n' "$ANDROID_SDK" "$FLUTTER_SDK" > local.properties
    gradle --version | tee "$OUT_DIR/gradle-version.txt"
    gradle :app:compileDebugKotlin --no-daemon --console=plain | tee "$OUT_DIR/kotlin-compile.txt"
  )
  STATUS[gradle_kotlin]="PASS"
fi

if [[ "$BUILD_DEBUG_APK" == true ]]; then
  echo "=== 7. Optional Unsigned Debug APK + Offline Permission Gate ==="
  (
    cd "$WORK_DIR"
    "$FLUTTER_BIN" build apk --debug --target-platform android-arm64
    apk="build/app/outputs/flutter-apk/app-debug.apk"
    aapt_bin="$(find "$ANDROID_SDK/build-tools" -maxdepth 2 -name aapt -type f | sort -V | tail -n 1)"
    test -x "$aapt_bin"
    "$aapt_bin" dump permissions "$apk" | tee "$OUT_DIR/debug-apk-permissions.txt"
    if grep -Eq 'android\.permission\.(INTERNET|ACCESS_NETWORK_STATE)([^A-Z_]|$)' "$OUT_DIR/debug-apk-permissions.txt"; then
      echo "ERROR: Network permission leaked into unsigned debug APK!" >&2
      exit 1
    fi
    cp "$apk" "$OUT_DIR/sovereign-unsigned-debug-arm64.apk"
  )
  STATUS[debug_apk_gate]="PASS"
fi
