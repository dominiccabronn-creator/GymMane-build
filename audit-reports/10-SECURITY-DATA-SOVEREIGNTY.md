# 10 — Security & Data Sovereignty Audit (Including PR #13 A01–A03 Verdict)

**Scope:** Offline-first posture, Android manifest & permissions, local storage & SQLite, PR #13 (`Sovereign 7.1 Data Sovereignty`), `scripts/harden_gymmane.py`, media/temp files, Bluetooth security, supply chain (`pubspec.lock`), and GitHub Actions CI security. No signing keys, tokens, or real user health data were accessed.

---

## 1. PR #13 (`Sovereign 7.1 Data Sovereignty`) — Verdict on A01, A02, A03

| Finding | PR #13 Status | What PR #13 Fixed | Critical Remaining Gaps (Confirmed in Assembled Source) |
|---|---|---|---|
| **A01** (Polar `sovereign-heart.db` omitted from backup) | **PARTIALLY FIXED — STILL RELEASE BLOCKER** | Added `HeartSnapshot.kt` (versioned logical JSON export/import of all 4 tables with ID/FK preservation and `PRAGMA foreign_key_check`), `sovereign_heart_backup.dart`, and wired `sovereign-heart-v1.json` into `buildBackupZip()` and `restoreBackupZip()`. Blocks snapshot while recording is active (`SovereignHeartBridge.kt:124`). | 1. **[P0 / S01] Hard ceiling `MAX_ROWS = 250,000` (`HeartSnapshot.kt:12,30`)**: breaks ALL manual & auto backups after **~69.4 hours** (~4 months) of Polar H10 recording!<br>2. **[P1 / N02] Main-thread SQLite**: `export()` and `restore()` run synchronously on Android UI thread (ANR risk).<br>3. **[P1 / S03] `mergeBackupZip()` ignores `sovereign-heart-v1.json`** (cross-device auto-sync drops Polar history).<br>4. Native Polar preferences (`sovereign_heart_settings`: `hrMax`, `ceiling`, `autoWorkout`) are not included in the snapshot. |
| **A02** (Silent persistence failures in `local_store.dart`) | **PARTIALLY FIXED — NEW DEADLOCK INTRODUCED** | Serialized `saveChecked()` writes via `_writeTail` with synchronous read-your-writes `_pendingText`; checks `prefs.setString()` return value; sets `_corruptState = true` on invalid JSON load; displays non-dismissible `SovereignPersistenceNotice` banner. | 1. **[P1 / S02] `_corruptState` deadlocks Backup Restore**: `restoreBackupZip()` calls `fit.persistChecked()` at `backup_zip.dart:177`, which returns `false` when `_corruptState == true` — user **cannot restore a valid ZIP to recover!**<br>2. **[P2 / P01] Double-parse perf hit**: `saveChecked()` runs `jsonDecode` on the entire monolithic JSON on every save (**322 ms** at 5 yr).<br>3. `Store.setNote()` (`local_store.dart:63`) remains unchecked fire-and-forget.<br>4. `SovereignPersistenceNotice` has no recovery/export action button. |
| **A03** (Unbounded ZIP inflation & destructive restore) | **PARTIALLY FIXED — NOT CRASH-ATOMIC** | Added `decodeBoundedBackup()` (`sovereign_backup_bounds.dart`: 128 MiB cap, 4,096 entries, CRC32 check, overlap check, path-traversal/symlink/ZIP64 rejection); validates media references & alarm before apply; stages replacement media & alarm without deleting old files; compensating rollback on caught Dart exceptions. | 1. **[P1 / S03] Non-crash-atomic cross-store commit**: process death between `fit.persistChecked()` (`backup_zip.dart:221`) and `SovereignHeartBackup.restore()` (`L222`) leaves Flutter state updated and Polar SQLite stale. No durable recovery journal.<br>2. **[P1 / S03] `mergeBackupZip()` bug**: `_findJson()` at `L255` does NOT reject `heartSnapshotEntry`, uses unchecked `fit.persistNow()` (`L263`), and doesn't verify `persistChecked()` after `tryApplyBackup()` (`L307`).<br>3. **[P2 / P01] 3–4× RAM peak**: `buildBackupZip` + `isValidBackupZip` + `AutoBackup._write` decode the entire ZIP in RAM twice.<br>4. Old media files are intentionally never garbage-collected after successful restore (unbounded disk growth over repeated restores). |

---

## 2. Offline-First, Android Manifest & Hardening Profile Audit

- **Network Isolation (STRONG):** `AndroidManifest.xml:34-35` explicitly removes `INTERNET` and `ACCESS_NETWORK_STATE` via `tools:node="remove"`, enforced by CI APK permission gates (`aapt dump permissions`). `android:allowBackup="false"` and `android:usesCleartextTraffic="false"` (`L47-48`). Zero `HttpClient`/`Socket` runtime calls in Dart; external links are user-initiated `url_launcher` only.
- **Hardening Profile Gap (`scripts/harden_gymmane.py:36`, A06):** Sovereign builds apply the **`baseline`** profile, NOT `full`. Consequently, the assembled APK retains:
  1. `MainActivity` `<data android:scheme="file"/>` intent filter (`AndroidManifest.xml:112`) — though `apply_stability.py` caps incoming text reads at 2,000,001 bytes via `BoundedTextImport.kt`.
  2. `WatchLinkBridge.kt` insecure RFCOMM fallback (`listenUsingInsecureRfcommWithServiceRecord`) and unbonded peer fallback.
  3. `VoiceBridge.kt` allows network-flagged TTS voices (though `INTERNET` is stripped from GymMane itself, Android's system TTS service runs in its own process with network access!).
  4. `BackupBridge.kt` does not restrict `ACTION_OPEN_DOCUMENT_TREE` with `EXTRA_LOCAL_ONLY` (allows user to pick cloud SAF providers like Google Drive — may be intentional for user backup, should be explicitly documented).
- **Encryption at Rest & Export:**
  - App-private `SharedPreferences`, `sovereign-heart.db`, and media rely exclusively on Android OS File-Based Encryption (FBE) and app sandbox.
  - **ZIP backups are plaintext** (no passphrase encryption). Users exporting sensitive biomarkers, progress photos, and HR history should be warned clearly, with optional AES-256-GCM passphrase export planned for Wave 2.
- **Temporary Files:** `auto_backup.dart:194,227` writes temporary ZIPs to `getTemporaryDirectory()` and deletes in `finally` with empty `catch (_) {}`. If killed mid-write, plaintext backup ZIPs remain in app cache dir until OS eviction — should sweep stale `pull-*`/`gymmane-*` temp files on startup.
- **Bluetooth Security:** Polar H10 BLE GATT (`SovereignHeartBridge.kt`) uses standard unencrypted Heart Rate Service `0x180D` (hardware limitation of Polar H10 standard HRS broadcast); `BLUETOOTH_SCAN` properly declares `android:usesPermissionFlags="neverForLocation"` (`AndroidManifest.xml:13`).

---

## 3. Supply Chain & GitHub Actions Security

| Check | Status | Evidence & Recommendation |
|---|---|---|
| Dependency Lockfile | **Good** | CI runs `flutter pub get --enforce-lockfile` (127 hosted packages locked in `pubspec.lock`). No CVE audit / SBOM currently generated (A11). |
| APK Signing Continuity | **Strong on `main`** | `build-sovereign-preview.yml:165-170` enforces `persistent` mode, single signer, and exact SHA-256 pin `3853e54e6f07ed3d6f5fb5a444e15fbcd841698b41f793fdbc8ee8f975d255a2`. `build-gymmane-apk.yml` (legacy package) still allows ephemeral signing. |
| Workflow Permissions | **Good** | `permissions: contents: read` on all build/audit workflows; `persist-credentials: false` on checkouts; signing secrets masked and deleted in `if: always()`. |
| Action Pinning (A11) | **Gap (P3)** | Uses mutable tags (`actions/checkout@v4`, `subosito/flutter-action@v2`, `gradle/actions/setup-gradle@v4`) and `ubuntu-latest`. Pin to full commit SHAs. |
| Audit CI Gate Bug (CI01) | **Broken (P1)** | `.github/workflows/audit-sovereign.yml:79,115,123` checks `github.ref == 'refs/heads/feature/sovereign-data-sovereignty'`, causing PR #13 tests to be **skipped** on `audit/final-comprehensive` (run `47665000303`). |

---

## 4. Synthetic Fault-Injection Test Matrix (Backup & Restore)

| Scenario | Current Code Verdict | Verified By | Required Automated / Device Test |
|---|---|---|---|
| Full backup + restore (normal size) | **PASS** (within <250k HR rows) | CI `backup_roundtrip_test.dart`, `backup_complete_test.dart` | Add native SQLite Android instrumented roundtrip |
| Polar DB > 250,000 rows (~70h HR) | **FAIL (P0 / S01)** | `bench_scaling.py` + `HeartSnapshot.kt:30` | Add `HeartSnapshot` 300k-row streaming/chunked test |
| Corrupt `gymmane_v1` + valid ZIP restore | **FAIL (P1 / S02)** | Code trace `local_store.dart:82` + `backup_zip.dart:177` | Unit test: corrupt prefs -> `restoreBackupZip` succeeds via recovery path |
| Malformed / ZIP-bomb / path-traversal ZIP | **PASS** (rejected cleanly) | CI `sovereign_backup_bounds_test.dart` | Keep in CI + run on all branches (fix CI01) |
| Disk full during media staging | **PASS (caught)** | Code trace `backup_zip.dart:187,240` (cleans staged `added` files) | Fault-injection mock `MediaStore.saveBytes` returning `null` on 3rd file |
| Process kill between L221 (prefs) & L222 (SQLite) | **FAIL (P1 / S03)** | Code trace `backup_zip.dart:221-222` | Recovery-journal boot replay test |
| Legacy ZIP (no `sovereign-heart-v1.json`) | **PASS** (preserves Polar DB) | Code trace `backup_zip.dart:172,222` | Native instrumented test verifying Polar rows untouched |
| Restore while Polar recording active | **PASS** (rejected) | `SovereignHeartBridge.kt:124` + `backup_zip.dart:159` | Verify user sees clear error message instead of silent `false` |
