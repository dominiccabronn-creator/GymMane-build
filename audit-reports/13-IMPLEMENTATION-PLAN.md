# 13 — Phased Implementation Plan & Release Acceptance Gates

**Governance Rules:**
- **Do NOT modify `main`** directly; every phase lands via an isolated PR with unsigned audit CI green first.
- **No merge, signing, or release** until all Phase 1 P0/P1 blockers pass both automated fault-injection tests and physical Android + Polar H10 acceptance.
- **Approval Gates:** Explicit user approval is required before (a) migrating `SharedPreferences` to SQLite (Phase 3), and (b) processing the full 498-exercise animation library beyond the 25-exercise pilot (Phase 4).

---

## Phase 1 — Stabilization & Release Blockers (Weeks 1–2, €0 Cash)
*Goal: Close S01, S02, S03, N01, N02, W01, CI01 so Sovereign 7.1 is safe for daily use.*

1. **PR-1A (CI & Quick Wins — 1 day):**
   - Fix `.github/workflows/audit-sovereign.yml` branch gate (`CI01`) so Data Sovereignty tests + Kotlin compile run on all audit branches.
   - Remove redundant `jsonDecode` in `local_store.dart:76` and double ZIP decode in `auto_backup.dart:185` (`P01`).
   - Fix `HeartCoach` finite/range check ordering (`I01`), `SovereignWorkoutLink` index bounds (`W03`), and `SovereignTrainingScreen._recovered` pre-seed + duplicate links (`W04`/`U03`).
2. **PR-1B (Data Sovereignty Completion — 4–5 days):**
   - Replace `HeartSnapshot.kt` 250k-row in-memory JSON limit (`S01`) with a bounded streaming gzip NDJSON snapshot (or `VACUUM INTO` validated SQLite copy) executed on `ExecutorService` (`N02`).
   - Add `Store.instance.recoverWithVerifiedState()` to break `_corruptState` restore deadlock (`S02`) + "Export / Restore" button in `SovereignPersistenceNotice` (`U07`).
   - Add durable restore recovery journal + unify `mergeBackupZip()` with `_validatedState()`, `persistChecked()`, and Polar session merge (`S03`).
   - Add synthetic fault-injection unit tests (corrupt state recovery, 300k-row snapshot, mid-staging disk full, `heartSnapshotEntry`-only ZIP).
3. **PR-1C (Polar Reliability & Unified Progression — 4–5 days):**
   - Move all `SovereignHeartBridge.kt` SQLite ops to `ExecutorService` + WAL + 5s sample batching + composite index `(sid, elapsed)` + `history()` pagination (`N02`, `N04`).
   - Serialize `SovereignWorkoutLink` with a generation token + `Completer` lock (`N01`/A04); add 60s bounded BLE auto-reconnect without aborting active `sessions.id`; pause `SovereignWorkoutPanel` timer in background (`W02`).
   - Replace `SovereignWorkoutPanel.repeatedSuccess` with `TrainingIntelligence.evaluate()` (`W01`/A08).

---

## Phase 2 — Interconnectivity, Gym UX & Localization (Weeks 3–4, €0 Cash)
*Goal: Turn Sovereign 5.0–7.1 from disconnected overlays into a cohesive, 1-handed gym experience.*

1. **PR-2A (Unified Signals & Smart Rest — 4 days):**
   - Consolidate the 4 sleep stores and 3 resting-HR stores into `DailyReadiness` (with optional Health Connect pre-fill); surface cautious readiness banner on `SessionScreen` start (`I05`).
   - Wire Polar live HR & `ObservedRecovery` into `RestAlarm` as an advisory "HR Settled" indicator (`I04`); embed compact HR pill in `CircuitScreen`.
   - Add `hasExplicitTime` to `FoodEntry` to remove the noon-meal heuristic (`D03`).
2. **PR-2B (Obsidian Sovereign UI & 25-Locale i18n — 4 days):**
   - Collapse `SovereignWorkoutPanel` into a 56dp sticky HR/Rest pill; add `±2.5kg`/`±1rep` 48dp steppers + 1-tap RPE chips + "Apply to all sets" in `set_prescription_editor.dart` (`U02`).
   - Migrate all `sovereign_*_copy.dart`, `biomarker_record.dart`, `sovereign_workout_link.dart`, and `SovereignHeartService.kt` strings to `AppLocalizations` (`I03`), keeping the upstream i18n gate green.
   - Style Sovereign screens with `GymColors`/`Glass` (`U01`), format weights with `fit.weightText()` (`U06`), and add Command Center to `HomeScreen._desktop()` (`U04`).

---

## Phase 3 — 10-Year Scalability & Privacy Hardening (Weeks 5–6, €0 Cash — *Approval Gate*)
1. **Incremental Local SQLite State Store (`P02`):** Migrate `gymmane_v1` from monolithic `SharedPreferences` JSON to normalized local SQLite tables (workouts, sets, food_log, readiness, biomarkers) with automatic one-time migration & verified rollback. Target: `<10 ms` per save at 10-year scale.
2. **Streaming & Optional Encrypted Backups (`S05`):** Stream ZIP creation to disk (eliminating 3–4× RAM spikes), add optional WebP 1600px progress photo compression, and add opt-in AES-256-GCM passphrase export.
3. **Hardening & Supply Chain (`S06`):** Port safe `full` hardening rules (offline-only TTS voice, bonded-only RFCOMM) and pin GitHub Actions to full commit SHAs.

---

## Phase 4 — Exercise Animation Engine Rollout (Weeks 7–10, €0–€100 — *Approval Gate*)
1. **Pilot (25 Exercises, ~2 weeks, €0 cash):**
   - Implement the Flutter `CustomPainter` **Procedural 2D Articulated Skeleton Engine** (based on `audit-reports/poc/sovereign_motion_poc.html`) with Front/Side view, Tempo sync, Primary/Secondary muscle highlights, 0.5×–1.5× speed, Pause/Scrub, and Unilateral L/R badges.
   - Author & human-QA the 25 priority exercises from `MOTION-4.0.md` using strict `reviewed=true` publication gates.
   - Measure real-device FPS, RAM, battery, and gym-floor clarity before expanding.
2. **Full Library Scale-Up (498 Exercises — *Requires Post-Pilot Approval*):**
   - Roll out across the 18 movement families (~636 KB raw / ~160 KB APK compressed — **−9.16 MiB APK savings**), with fallback to custom-exercise templates and optional Rive/Blender hero packs if approved.

---

## Phase 5 — Physical-Device Acceptance & Signed Release
- Execute full Test Suite A (Polar H10 60-min soak, disconnect/reconnect, process kill) and Test Suite B (300k-row backup, corrupt recovery, same-key upgrade, TalkBack/200% font scale) on a spare Android 12–16 phone.
- Record device model, Android version, APK SHA-256, and signer digest (`3853e54e...`).
- Only after 100% PASS on all acceptance gates: merge to `main` and trigger permanent signed release.
