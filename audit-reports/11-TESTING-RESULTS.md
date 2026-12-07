# 11 — Testing & Validation Results

**Strict Reporting Rule:** No unexecuted test is marked PASS. Local execution results are separated from CI execution results and from tests that require a physical Android phone + Polar H10 sensor.

---

## 1. Local Execution Results (Executed on Audit VM, 2026-12-07)

*Environment Note:* The audit VM has Dart 3.14.0 / Flutter 3.50.0, Python 3.12, SQLite 3, Gradle 8.8, and Android SDK 34–36, with outbound network restricted to GitHub (no `pub.dev` or Maven Central access, so `flutter pub get` / full `flutter test` cannot resolve hosted packages locally; pure-Dart, Python, and SQLite verification ran locally, while full Flutter + Kotlin CI results were audited directly from GitHub Actions runs).*

| Suite / Check | Executed Locally? | Result | Evidence / Exact Output |
|---|---|---|---|
| **15-Script Overlay Assembly** (`harden_gymmane.py` + 15 `sovereign/apply*.py` on upstream `363ff5e`) | **YES** | **PASS** | 0 patch anchor errors; 23 modified files + 48 added files (71 total changes); clean commit `982554b` in `/home/antigravity/audit/assembled`. |
| **Graphify Code Index Unit Tests** (`python3 -m unittest discover -s tools/graphify`) | **YES** | **PASS (3/3)** | `test_denials`, `test_empty_graph_fails`, `test_index` — 0.006s. |
| **Pure-Dart Sovereign Verification Suite** (`dart run scratch/dart_verify.dart`) | **YES** | **PASS (14/14)** | Verified `HeartCoach` (incl. A07 NaN rejection & I01 Infinity edge case), `HeartZones`, `SovereignFastClock`, `DailyReadiness` (incl. A10 366-day truncation & invalid calendar date `2026-02-30`), `BiomarkerRecord` (same-unit prior match & NaN reject), `NutritionReview` (28-day maintenance = 2477 kcal, `1.79 ms/call`). |
| **Dart VM 5-Year State JSON Benchmark** (`dart_verify.dart`) | **YES** | **MEASURED (Issue P01)** | 2,441 KB state: encode `196 ms`, decode `126 ms`, `saveChecked(enc+dec) = 322 ms` on UI isolate. |
| **SQLite `sovereign-heart.db` & 1y–10y Scaling Benchmark** (`bench_scaling.py`) | **YES** | **MEASURED (Issues S01, N02, N04)** | Unbatched vs batched 200 inserts: `2435.4 ms` vs `16.6 ms` (**147×**); composite `(sid, elapsed)` index: `1.006 ms` vs `0.076 ms` (**13.2×**); `history()` JOIN over 360k rows: `119.6 ms`; confirmed 100×1h sessions (360k rows) **exceeds `HeartSnapshot.MAX_ROWS=250k` by +44%**. |
| **Exercise Catalog & Art Asset Audit** (`art_inventory.py` + DEFLATE-6) | **YES** | **MEASURED** | 515 exercises, 498 with art (0 broken refs), 17 sports without art, 473 `.txt` files (85 2-frame, 388 3-frame), `25.85 MiB` raw / `9.32 MiB` APK DEFLATE-6. |
| **8-Exercise Animation PoC Benchmark** (`poc_generator.py`) | **YES** | **PASS (8/8)** | Tech A 2D Rig JSON: `1,271–1,359 B/ex` (`~0.62 MiB` for 498); Tech B Animated WebP 320×320: `10.1–85.3 KB/ex` (`~25.2 MiB` for 498). |
| **Full `flutter analyze` / `flutter test` / Kotlin compile** | **NOT EXECUTED LOCALLY** (no `pub.dev` / Maven network) | **AUDITED VIA CI** | See Section 2 below. |
| **Android Emulator / UI Automation / Real RAM & Battery Profiling** | **NOT EXECUTED** (no Android emulator/device) | **UNVALIDATED** | See Section 3 below. |

---

## 2. GitHub Actions CI Audit Results

| CI Run ID | Workflow | Branch / SHA | Outcome | Key Audit Finding |
|---|---|---|---|---|
| **47661605780** | Sovereign final audit (unsigned) | `feature/sovereign-data-sovereignty` (`d5e7f87`) | **PASS** (all 17 steps) | Full Flutter analyze (`--no-fatal-infos`), full `flutter test`, focused custom routine tests, Data Sovereignty tests (`sovereign_backup_bounds_test`, `sovereign_persistence_test`, `backup_*`), native Kotlin JVM tests (`BoundedTextImportTest`, `ObservedRecoveryTest`), and Gradle 8.14 `:app:compileDebugKotlin` all **succeeded**. |
| **47665000303** | Sovereign final audit (unsigned) | `audit/final-comprehensive` (`27dcfe2`) | **MISLEADING GREEN (Bug CI01)** | Steps 14–16 (**Data Sovereignty tests, Gradle setup, Kotlin compile**) were **SKIPPED** because the workflow gated them on `github.ref == 'refs/heads/feature/sovereign-data-sovereignty'`! |
| **47661229917** | Build Sovereign Command Center | `main` (`5f56047`) | **FAILED / CANCELLED** | Passed analysis, full & focused Flutter tests, native JVM tests, signing config; cancelled at step 15 (`Build ARM64 release APK`) after 16 min due to transient GitHub runner error (`results-receiver.actions.githubusercontent.com`). |
| **47629155029** | Build Sovereign Command Center | `main` (`b5b1743`) | **PASS** (Reference Signed APK) | Last full green signed ARM64 release APK (`com.gymmane.sovereign`, cert SHA-256 `3853e54e...`). |
| **47661230047** | Graphify code index | `main` (`5f56047`) | **PASS** | Published `graphify-index` (`7a32d00`, 66 files, 863 nodes, 1,033 edges). |

---

## 3. Reproducible Physical-Device & Polar H10 Acceptance Procedures

Execute these on a spare Android 12–16 device (with Airplane Mode **ON** + Bluetooth **ON**, using synthetic dummy data only — never real health data):

### Test Suite A: Polar H10 BLE Lifecycle & 60-Min Soak
1. **Connect & Record:** Pair Polar H10 -> `SovereignHeartScreen` -> Grant `BLUETOOTH_SCAN`/`CONNECT` -> Scan -> Connect -> Verify live BPM & battery appear within 5s -> Start workout (`SessionScreen`) -> Verify `SovereignHeartService` persistent notification appears.
   - *Accept:* Continuous 1 Hz samples saved; `hrAvg`/`hrMax` attached to `LoggedSession` on finish; zero ANR/frame-jank spikes.
2. **Mid-Set Disconnect & Reconnect:** Walk out of BLE range for 30s mid-workout, then return.
   - *Current Expected Behavior:* **FAILS** (N01: recording aborts & marks `complete=0`).
   - *Post-Fix Accept:* Auto-reconnects within 60s and resumes the **same** `sessions.id` without user taps.
3. **Screen-Locked 60-Min Soak:** Lock screen for 60 min with active recording + rest timer.
   - *Accept:* Rest alarm fires within ±2s of wall-clock target; sample count ≈ 3,600 (±2%); battery drain < 6%/hr; thermal state nominal.
4. **Process Kill & Reboot Mid-Workout:** Swipe-kill app from recents (and test `adb shell am kill`) during active workout & active 16h fast.
   - *Accept:* Live workout resumes via `continue_session`; fasting elapsed time matches wall clock; Polar session cleanly closed or resumable without DB corruption.

### Test Suite B: Data Sovereignty & Backup Fault Injection
1. **Full Roundtrip (with Synthetic Polar + Media + Biomarkers):** Seed 10 workouts, 5 progress photos, 5 biomarkers, 3 Polar HR sessions -> Export ZIP -> Verify ZIP is valid -> Clear app data (or install on 2nd device) -> Restore ZIP.
   - *Accept:* 100% of workouts, photos, biomarkers, AND Polar HR sessions/samples/events restored identically.
2. **Large Polar History (>250k rows):** Seed 260,000 synthetic HR samples -> Trigger manual export + AutoBackup.
   - *Current Expected Behavior:* **FAILS (S01)**.
   - *Post-Fix Accept:* Export & restore succeed without ANR or OOM.
3. **Corrupt State Recovery:** Corrupt `gymmane_v1` in debug build -> Restart app -> Verify `SovereignPersistenceNotice` appears and blocks destructive overwrite -> Tap Recover & restore valid ZIP.
   - *Current Expected Behavior:* **FAILS (S02 deadlock)**.
   - *Post-Fix Accept:* Valid ZIP restores cleanly and clears `_corruptState`.
4. **Same-Key In-Place Upgrade:** Install reference signed APK (`b5b1743`) with dummy data -> Install new APK signed with same permanent key -> Verify zero data loss and same certificate SHA-256.
5. **Accessibility & Locale Check:** Enable TalkBack + 200% system font scale + switch app language to English & Romanian -> Walk Home, Command Center, Session, Polar, Readiness, Longevity.
   - *Accept:* Zero text clipping/overflow, all buttons ≥48dp, zero mixed-language copy.
