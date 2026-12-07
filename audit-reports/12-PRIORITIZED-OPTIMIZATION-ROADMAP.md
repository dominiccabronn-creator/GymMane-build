# 12 — Prioritized Optimization Roadmap (P0–P4 & Top 20 High-Impact Improvements)

**Benefit/Effort Score:** Benefit (1–10) ÷ Effort (1–10, where 1 = <0.5 day, 5 = 3–5 days, 10 = 2+ weeks). Higher ratio = do first.

---

## 1. Master Prioritized Register (P0–P4)

| ID | Pri | Module | Summary & File:Line | Benefit | Effort | Ratio | Reg. Risk | Est. Cost | Confidence | Acceptance Test |
|---|---|---|---|:---:|:---:|:---:|:---:|---|---|---|
| **S01** | **P0** | Backup / Polar | Remove 250k-row `HeartSnapshot` crash (`HeartSnapshot.kt:12,30`) via streaming/chunked gzip snapshot | 10 | 4 | **2.50** | Med | €0 (2–3d) | Confirmed | 300k-row export/restore roundtrip PASS |
| **S02** | **P1** | Persistence | Fix `_corruptState` restore deadlock (`local_store.dart:82`, `backup_zip.dart:177`) + recovery CTA | 10 | 2 | **5.00** | Low | €0 (1d) | Confirmed | Corrupt prefs -> valid ZIP restore succeeds |
| **CI01** | **P1** | GitHub Actions | Fix branch-name gate skipping PR #13 tests (`audit-sovereign.yml:79,115,123`) | 9 | 1 | **9.00** | Low | €0 (0.2d) | Confirmed | CI runs Data Sovereignty & Kotlin compile on audit branches |
| **N02** | **P1** | Polar SQLite | Move SQLite & `HeartSnapshot` off Android Main Thread + WAL + 5s sample batching (`SovereignHeartBridge.kt:123,346`) | 9 | 3 | **3.00** | Med | €0 (2d) | Confirmed | 0 UI-thread DB calls; 147× faster inserts; 0 ANR |
| **N01** | **P1** | Polar Lifecycle | Fix A04 async start/finish race (`sovereign_workout_link.dart:22-105`) + 60s BLE auto-reconnect (`SovereignHeartBridge.kt:241-266`) | 10 | 5 | **2.00** | Med | €0 (3–4d) | Confirmed | Fake channel race test + Polar 30s drop test |
| **S03** | **P1** | Backup / Sync | Durable cross-store recovery journal + fix `mergeBackupZip` Polar/checked persistence (`backup_zip.dart:221,249-312`) | 9 | 5 | **1.80** | Med | €0 (3–4d) | Confirmed | Crash-injection & merge unit tests |
| **W01** | **P1** | Progression | Fix A08 `repeatedSuccess` (`sovereign_workout_panel.dart:187-189`); unify on `TrainingIntelligence` | 8 | 2 | **4.00** | Low | €0 (1d) | Confirmed | 1-prior-set vs 4-current-set regression test |
| **P01** | **P2** | Persistence/Perf | Remove redundant `jsonDecode` in `saveChecked` (`local_store.dart:76`) & double ZIP decode (`auto_backup.dart:185`) | 8 | 1 | **8.00** | Low | €0 (0.5d) | Confirmed | 5y save drops from 322 ms -> ~190 ms; -50% AutoBackup RAM |
| **N04** | **P2** | Polar SQLite | Add composite index `(sid, elapsed)` + session summary cols + `history()` pagination (`SovereignHeartBridge.kt:377,516`) | 7 | 2 | **3.50** | Low | €0 (1d) | Confirmed | Range query 13× faster; >200 sessions accessible |
| **W02** | **P2** | Workout Panel | Pause 2s `_timer` when backgrounded + replace polling with `EventChannel` (`sovereign_workout_panel.dart:74,90`) | 8 | 2 | **4.00** | Low | €0 (1d) | Confirmed | 0 background MethodChannel calls when paused |
| **W04** | **P2** | Training Intel | Pre-seed `_recovered` from `DailyReadiness` + remove 4 duplicate nav links (`sovereign_training_screen.dart:23,41-59`) | 7 | 1 | **7.00** | Low | €0 (0.5d) | Confirmed | Green readiness opens with `_recovered=true` |
| **U02** | **P2** | Session UX | Collapse `SovereignWorkoutPanel` into 56dp sticky HR/Rest pill + add `±2.5kg`/`±1rep`/RPE chips | 9 | 4 | **2.25** | Med | €0 (3d) | Confirmed | Saves ~80 taps/workout; all targets ≥48dp |
| **I04** | **P2** | Smart Rest | Wire `ObservedRecovery` / live Polar HR into `RestAlarm` as advisory "HR Ready" indicator | 8 | 3 | **2.67** | Low | €0 (2d) | Confirmed | Rest pill updates with live HR drop during rest |
| **I03** | **P2** | i18n & UI | Localize all Sovereign copy (`sovereign_*_copy.dart`, `biomarker_record.dart`, `SovereignHeartService.kt`) + `GymColors`/`Glass` + Desktop Command Center | 8 | 4 | **2.00** | Low | €0 (3d) | Confirmed | EN/RO widget tests; upstream i18n gate green |
| **A12** | **P2** | Animation Engine | Implement **Procedural 2D Articulated Skeleton Engine** (Pilot 25 -> Full 498) replacing 9.32 MiB `.txt` silhouettes | 10 | 7 | **1.43** | Med | €0–€100 | Confirmed (PoC) | 60 FPS, Front/Side, Tempo, Muscle highlights, -9 MiB APK |
| **I05** | **P2** | Interconnectivity | Unify 4 sleep stores & 3 resting-HR stores into `DailyReadiness`; surface caution banner on `SessionScreen` start | 8 | 4 | **2.00** | Med | €0 (3d) | Confirmed | Single sleep entry visible in Readiness, Training, Command Center |
| **P02** | **P2** | Storage Scaling | Migrate `gymmane_v1` monolithic `SharedPreferences` JSON to local SQLite tables (eliminates 10y 760 ms saves) | 9 | 8 | **1.13** | High | €0 (1–2w) | Confirmed | 10y synthetic save < 10 ms; full migration test |
| **S05** | **P3** | Privacy / Backup | Optional passphrase-encrypted ZIP export (AES-256-GCM) + stream ZIP to disk + startup temp-file sweep | 8 | 5 | **1.60** | Med | €0 (4d) | Confirmed | Encrypted roundtrip + wrong-passphrase rejection test |
| **N03** | **P3** | Polar Android | Fix async `requestPermissions` callback (`SovereignHeartBridge.kt:61`) + document/support API < 31 | 6 | 2 | **3.00** | Low | €0 (1d) | Confirmed | Single-tap BLE permission flow on fresh Android 12–16 |
| **S06** | **P3** | Hardening / CI | Port safe `full` hardening rules (`VoiceBridge` offline voice, `WatchLinkBridge` bonded-only) + SHA-pin GitHub Actions (A06/A11) | 7 | 3 | **2.33** | Low | €0 (2d) | Confirmed | CI passes with SHA-pinned actions & offline TTS check |

---

## 2. Top 20 Highest Practical-Impact Improvements (Ranked)

1. **Fix `audit-sovereign.yml` branch gate (CI01)** — *Ratio 9.0* — restores real CI coverage of PR #13 immediately.
2. **Remove redundant `jsonDecode` in `saveChecked()` & double ZIP decode in `AutoBackup` (P01)** — *Ratio 8.0* — instant −40% save CPU & −50% AutoBackup RAM.
3. **Pre-seed `SovereignTrainingScreen._recovered` from `DailyReadiness` & remove duplicate nav links (W04/U03)** — *Ratio 7.0*.
4. **Fix `_corruptState` restore deadlock + add Recovery CTA in `SovereignPersistenceNotice` (S02/U07)** — *Ratio 5.0* — eliminates permanent lockout.
5. **Fix A08 `repeatedSuccess` & unify progression on `TrainingIntelligence` (W01)** — *Ratio 4.0* — stops false progression advice.
6. **Pause `SovereignWorkoutPanel` 2s timer in background & push via `EventChannel` (W02)** — *Ratio 4.0* — cuts idle CPU/battery.
7. **Add SQLite composite index `(sid, elapsed)` + session summary columns + `history()` pagination (N04)** — *Ratio 3.5* — 13× faster range queries, >50× faster history.
8. **Move `SovereignHeartBridge` SQLite & `HeartSnapshot` to `ExecutorService` + WAL + 5s batching (N02)** — *Ratio 3.0* — 147× fewer disk syncs, eliminates UI-thread ANR.
9. **Fix `requestPermissions` async callback in `SovereignHeartBridge.kt` (N03)** — *Ratio 3.0*.
10. **Wire Polar live HR / `ObservedRecovery` into `RestAlarm` for real advisory Smart Rest (I04)** — *Ratio 2.67*.
11. **Fix `HeartSnapshot.MAX_ROWS = 250,000` backup crash via chunked gzip snapshot (S01)** — *Ratio 2.50* — prevents total backup failure at 4 months.
12. **Apply safe `full` hardening rules (offline TTS, bonded RFCOMM) + SHA-pin CI actions (S06)** — *Ratio 2.33*.
13. **Collapse `SovereignWorkoutPanel` into a 56dp sticky HR pill + add `±2.5kg`/`±1rep`/RPE quick chips (U02)** — *Ratio 2.25* — saves ~80 taps/workout.
14. **Fix A04 `SovereignWorkoutLink` race + add 60s silent Polar BLE auto-reconnect (N01)** — *Ratio 2.00* — stops ruined HR workouts on brief drops.
15. **Localize all Sovereign screens/biomarkers/notifications into 25 locales + `GymColors`/`Glass` + Desktop Command Center (I03/U01/U04)** — *Ratio 2.00*.
16. **Unify 4 sleep stores & 3 resting-HR stores + Readiness caution banner on `SessionScreen` (I05)** — *Ratio 2.00*.
17. **Add crash-atomic recovery journal + fix `mergeBackupZip` Polar/checked persistence (S03)** — *Ratio 1.80*.
18. **Stream ZIP backups to disk + compress progress photos (WebP 1600px) + optional AES-256-GCM passphrase encryption (S05)** — *Ratio 1.60*.
19. **Build Procedural 2D Articulated Skeleton Animation Engine (25-exercise pilot -> 498 library) (A12)** — *Ratio 1.43* — 60 FPS, Front/Side, Tempo, Muscle highlights, **−9.16 MiB APK**.
20. **Migrate monolithic `SharedPreferences` JSON to incremental SQLite tables (P02)** — *Ratio 1.13* — unlocks effortless 10+ year performance.
