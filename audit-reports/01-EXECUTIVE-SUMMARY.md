# 01 — Executive Summary: GymMane Sovereign Full System Audit

**Audit Date:** 2026-12-07  
**Repository:** `dominiccabronn-creator/GymMane-build` (private build & overlay repo)  
**Upstream Pin:** `InlitX/GymMane` @ `363ff5e5a56169bdf5335bb75b16c151aa69258f` (equals upstream HEAD; 0 commits behind)  
**Audited Revisions:**
- `main`: `5f56047` (includes PR #1–#12; Sovereign 7.0 + Graphify + PR #12 baseline audit)
- `audit/final-comprehensive`: `27dcfe2` (cumulative latest — includes PR #12 + PR #13 Sovereign 7.1 Data Sovereignty)
- `feature/sovereign-data-sovereignty`: `d5e7f87` (PR #13 source branch; merged into `audit/final-comprehensive`, **NOT in `main`**)
- `feature/motion-engine`: `c0bb835` (unmerged Motion 4.0 foundation & 6-exercise static WebP pilot plan)
- `graphify-index`: `7a32d00` (indexes `main` `5f56047` — **current for `main`**, **stale for PR #13**; 66 files, 863 nodes, 1,033 edges)

**Audit Branch:** `audit/antigravity-full-system-review` (branched from `27dcfe2`; `main` untouched; no merge, signing, or release performed).

---

## 1. Overall Maturity Assessment

| Dimension | Score (0–100) | Status | Key Evidence |
|---|---:|---|---|
| Core Workout & Routine Engine (Upstream + 5.2) | **78** | Mature, high value | 361k-line Flutter app, 127 test files, exact-mode targets, immutable snapshots; A08 progression mismatch & gym-floor tap friction remain |
| Data Sovereignty, Backup & Persistence (7.1 / PR #13) | **48** | **Release Blocker** | PR #13 fixed ZIP bounds & added `HeartSnapshot.kt`, but introduced a **P1 backup crash at 250k HR rows (~69h)**, a **P1 `_corruptState` restore deadlock**, non-atomic cross-store commit, and `AutoBackup` triple-decode / Polar merge omission |
| Polar BLE & Cardiac Recovery (5.3) | **54** | Functional prototype | Standard BLE HR GATT + foreground service work in code, but **no auto-reconnect**, **disconnect aborts recording**, **1 Hz SQLite fsync on UI thread**, A04 async link race still open, no physical-device acceptance |
| Sovereign Intelligence Modules (5.0–7.0) | **61** | Solid math, siloed UX | Conservative, non-medical rules verified by 14/14 pure-Dart tests; however **4 disconnected sleep stores**, **3 resting-HR stores**, **0 HR↔Rest timer link**, and hardcoded Romanian copy across all Sovereign screens |
| UI/UX & Accessibility | **62** | Split identity | Upstream has cohesive dark glass UI + 25 locales; Sovereign overlays use raw Material `Card`/`ListTile` in Romanian only, with 22 ad-hoc font sizes and 20 `BackdropFilter` blur layers |
| Performance & 10-Year Scalability | **52** | Degrades at 3–5+ yr | Monolithic `SharedPreferences` JSON hits **322 ms/save** at 5 yr (Dart VM measured); `HeartBridge` unbatched SQLite is **147× slower** than batched; `buildBackupZip` uses 3–4× RAM |
| Exercise Animation Library | **44** | **High-priority gap** | 473 raw SVG `.txt` files (2–3 frames each) consume **25.85 MiB raw / 9.32 MiB in APK** with choppy crossfades; PoC proves a **2D articulated procedural rig** cuts size **58× (~636 KB raw)** while enabling 60 FPS, Front/Side views, muscle highlights, and tempo sync |
| Security & Offline Privacy | **76** | Strong offline gate | `INTERNET` & `ACCESS_NETWORK_STATE` stripped (`tools:node="remove"`), `allowBackup=false`, `usesCleartextTraffic=false`, cert SHA-256 pinned on `main`; plaintext backups, `baseline` vs `full` hardening gaps, mutable CI action tags |
| **Weighted Overall Maturity** | **59 / 100** | **Advanced Preview — Not Release-Ready** | Strong foundation; resolve **6 P0/P1 blockers** before promoting Sovereign 7.1 to `main` |

---

## 2. Critical Findings (P0 / P1 Release Blockers)

1. **[P0 / S01] `HeartSnapshot.MAX_ROWS = 250,000` breaks ALL backups after ~69.4 hours of Polar recording** (`HeartSnapshot.kt:12,30`, `sovereign_heart_backup.dart:14`, `backup_zip.dart:129`). At 1 Hz, 4×1h workouts/week hits 250k samples in **~4 months**; `buildBackupZip()` throws an uncaught `PlatformException`, disabling both manual ZIP export and `AutoBackup`.
2. **[P1 / S02] `_corruptState` permanently deadlocks Backup Restore** (`local_store.dart:45,82`, `backup_zip.dart:177`). If stored JSON is corrupt, `Store.saveChecked()` refuses all writes, AND `restoreBackupZip()` calls `fit.persistChecked()` before restoring — preventing the user from even restoring a known-good backup ZIP!
3. **[P1 / S03] Non-crash-atomic cross-store commit + `mergeBackupZip` omits Polar & checked persistence** (`backup_zip.dart:221-222,249-312`). Process death between `persistChecked()` and `SovereignHeartBackup.restore()` splits Flutter state and SQLite; `mergeBackupZip()` ignores `sovereign-heart-v1.json`, uses unchecked `persistNow()`, and lacks the `heartSnapshotEntry` guard in `_findJson()`.
4. **[P1 / N01] A04 still open: `SovereignWorkoutLink` async start/finish race & orphan foreground recordings** (`sovereign_workout_link.dart:22-105`) + **BLE disconnect permanently aborts active HR recording** (`SovereignHeartBridge.kt:241-266`) with no auto-reconnect.
5. **[P1 / N02] Main-thread SQLite I/O & ANR risk in `SovereignHeartBridge`** (`SovereignHeartBridge.kt:123-136,346,377`). 1 Hz unbatched `insertOrThrow` on UI thread measured at **12.18 ms/sample (147× slower than batched)**; `HeartSnapshot.export/restore` on UI thread risks >5s Android ANR; `SovereignWorkoutPanel` polls 5 SQLite queries every 2s even when backgrounded (`sovereign_workout_panel.dart:74,90`).
6. **[P1 / W01] A08 still open: `SovereignWorkoutPanel.repeatedSuccess` false-positive progression** (`sovereign_workout_panel.dart:187-189`) allows 1 prior set to satisfy multiple current working sets and diverges from `TrainingIntelligence.evaluate()`.
7. **[P1 / CI01] `audit-sovereign.yml` skips PR #13 tests on `audit/final-comprehensive`** (`.github/workflows/audit-sovereign.yml:79,115,123`). Confirmed in CI run `47665000303`: Data Sovereignty overlay, tests, and Kotlin compile were all **skipped** because the condition checked `github.ref == 'refs/heads/feature/sovereign-data-sovereignty'`.

---

## 3. Implemented vs. Validated vs. Unvalidated Summary

- **Implemented & Validated (CI + Local):** Overlay assembly (15 scripts, 0 anchor conflicts), Graphify unit tests (3/3 PASS), Pure-Dart Sovereign logic tests (14/14 PASS), Dart VM & SQLite scaling benchmarks, 8-exercise Animation PoC (Procedural 2D Rig vs Animated WebP), CI run `47661605780` (full Flutter tests + focused tests + Kotlin compile on `feature/sovereign-data-sovereignty`).
- **Implemented, Partially Validated:** PR #13 Data Sovereignty (unit-tested for ZIP bounds, but fails at >250k HR rows, deadlocks on `_corruptState`, no cross-store crash-recovery journal, no native SQLite instrumented test).
- **Implemented, Unvalidated (Requires Physical Android + Polar H10):** BLE scan/connect/disconnect/lockscreen soak, `SovereignHeartService` foreground persistence under Doze, Health Connect permissions, Android 12–16 permission revocation, same-key in-place APK upgrade, DST/timezone fasting clock edge cases, screen-reader/TalkBack & 200% font scaling.

---

## 4. Recommended Future Development Order

1. **Wave 1 (Stabilization — P0/P1):** Fix `HeartSnapshot` row/chunking limit + background executor (`Dispatchers.IO`), fix `_corruptState` recovery/restore bypass, fix `audit-sovereign.yml` branch gate, fix A04 (`SovereignWorkoutLink` state machine + BLE auto-reconnect), unify progression evaluator (A08), and pause `SovereignWorkoutPanel` polling in background.
2. **Wave 2 (Architecture & Performance — P1/P2):** Move `SharedPreferences` monolithic JSON to SQLite (or chunked file store with atomic rename + remove redundant double-decode in `saveChecked` and `AutoBackup`), add composite index `(sid, elapsed)`, unify the 4 sleep stores & 3 resting-HR stores into a single local `SovereignSignals` hub, and wire Polar HR into Rest Timers (true Smart Rest).
3. **Wave 3 (UX, Localization & Exercise Animation Engine — P2):** Localize all Sovereign copy into `AppLocalizations` (25 locales), restyle Sovereign screens with `GymColors`/`Glass`, and launch the **Hybrid Procedural 2D Skeleton Engine** (zero-to-low budget, ~636 KB for 498 exercises) with human biomechanical QA on the top 25 exercises first.
4. **Wave 4 (Physical Device Acceptance & Release):** Execute the physical-device Polar H10 + backup fault-injection matrix before merging PR #13+ fixes to `main` and building a signed release APK.
