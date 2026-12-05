# GymMane Sovereign 3.0 — implementation and validation

The installed 2.7 baseline remains unchanged. This branch of development produces a separate preview APK (application ID com.gymmane.sovereign, label Sovereign Preview). Upstream source remains pinned to the audited revision. The original source is not modified remotely.

## P0 sensor foundation — implemented in source, pending CI and real device validation
- Android 12+ standard Bluetooth Heart Rate Service (180D/2A37). No Polar cloud or extra SDK.
- User-initiated discovery, explicit device selection, GATT notifications, 8/16-bit parsing, sensor contact filtering, stale sample indication, optional battery level.
- Local private SQLite database for time series and completed/interrupted sessions. Samples are retained during process death; a recovered unfinished session is marked interrupted.
- Live BPM, sample average/maximum, manually configured HRmax zones, time in zones excluding gaps over 5 seconds; unit tests for the zone calculations.
- Session history, individual CSV export, deletion; Romanian Cardio & Longevity settings screen.
- Manual check-in for sleep, subjective energy, optional resting pulse, last-seven-record sleep average. These are not measurements from Polar.
- Baseline offline permission gates, no Internet/ACCESS_NETWORK_STATE, scan permission neverForLocation, independent application ID check, static analysis and regression test gates.
- Existing baseline not overwritten. Signing secrets are supported; otherwise preview signing remains temporary.

## Explicit limitations and follow-up
- The preview records only while its sensor screen is open and app foregrounded. Navigating away, locking or losing connection finalizes an interrupted session. No automatic reconnect yet; rescan and select manually.
- Sessions are not linked to the strength-workout timeline yet. Battery is optional and sensor-dependent.
- SQLite data is app-private but not additionally encrypted. CSV export is plaintext and user initiated. New sensor data and check-ins are not included in the existing GymMane backup; check-ins have no export yet. Do not rely on this preview as the only copy of irreplaceable data.
- No PPI/PPG/ACC, HRR, Polar device-memory sync, VO2max or Polar Flow algorithm equivalence yet. No medical interpretation or clinical readiness score.
- Android <12 direct BLE not included to avoid adding location permissions. Other existing app features are intended to remain available but require regression testing, especially widgets, NFC and wear sync with new application ID.

## Next implementation milestones
1. P0: CI pass, real Polar pairing, permission denial/retry, loss of contact/connection, force-stop recovery, Android foreground recording service and user-visible notification, workout session linkage, permanent signing key, encrypted backup/restore and sensor data storage.
2. P1: Official Polar BLE SDK feasibility and licensed dependencies; separate rest mode for valid PPI/PRV, signal-quality filtering, HRR protocol, internal-memory import. Validate against sensor reference.
3. P1: Longevity domain, biomarker vault with units/reference ranges, repeatable functional tests and longitudinal trends. No fabricated biological age.
4. P1: Transparent local training analysis, adaptive progression, plateau detection, periodization and fatigue estimates; never make HR the only recovery criterion.
5. P2: Nutrition trend-based TDEE, adequate data checks and uncertainty, micronutrient tracking.
6. P2: Dashboard, Romanian localization, accessibility and privacy controls.

## Physical device acceptance checklist
- Install preview alongside working baseline; confirm baseline still launches and retains history.
- Turn on Verity Sense in heart-rate mode; allow Nearby devices, scan, select correct sensor, verify live values against an independent display.
- Record several minutes; stop explicitly; reopen history, inspect CSV, verify time and value consistency, try zones with a known HRmax.
- Move sensor out of range; verify stale BPM is hidden, incomplete session flagged; manually reconnect.
- Repeat with Bluetooth disabled, permissions denied, app paused and process killed. No stale data shown as live.
- Check workout logging, backup/restore, notifications, widgets and NFC in the preview. Test airplane mode with Bluetooth manually enabled.
- Do not promote to production until a persistent signing key and reliable backup/restore exist.
