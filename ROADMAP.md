# GymMane independent build — incremental roadmap

Upstream: InlitX/GymMane at 363ff5e5a56169bdf5335bb75b16c151aa69258f.
Working name: GymMane Sovereign (not an official upstream release).

## Release policy

Preserve useful upstream features and data portability. No mandatory account, telemetry, advertising, or cloud dependency. Keep the upstream license and notices. No claim of complete privacy solely from removing Internet permissions.

- Baseline is the default candidate, not a validated stable release until all acceptance gates pass.
- Full hardening is experimental and must not be used for irreplaceable data until migration and restore are tested on Android.
- Do not silently drop unsupported features; document limitations and keep explicit user choices.
- Every release records source commit, security diff, dependency inventory, build tool versions, permissions, signing mode and APK SHA-256.
- Permanent signing requires a securely generated and backed-up private key, never committed to Git. Temporary keys are for testing only.
- Maintain verified backup and rollback procedures; do not advise uninstalling an existing app before export and restore verification.

## Phase 1 — Foundation (current)
- [x] Pin audited upstream revision and locked Dart dependencies.
- [x] Replace obsolete Android SDK tools package request.
- [x] Separate baseline and experimental builds.
- [x] Configure static analysis, upstream tests, signature and permission gates.
- [x] Support signing via repository secrets; report temporary signing mode.
- [ ] Obtain successful ARM64 build and inspect actual APK.
- [ ] Test installation, launch, workout logging, restart and restore on Android.
- [ ] Establish permanent signing identity and versioning.

## Phase 2 — Privacy and recovery
- [ ] Test encrypted state migration, failure handling and persistence after process death.
- [ ] Design authenticated password-protected backup format with versioning and restore tests.
- [ ] Review photo/media encryption, EXIF removal and local sharing.
- [ ] Add optional biometric lock and privacy controls; preserve accessibility.
- [ ] Verify paired-device interoperability and explicit peer selection.

## Phase 3 — Data and performance
- [ ] Benchmark startup, save latency, long history, scrolling and memory before redesign.
- [ ] Consider transactional SQLite migration only if evidence supports it.
- [ ] Test crash recovery, schema migrations and import limits.
- [ ] Measure battery usage, optimize images and background work.

## Phase 4 — Training intelligence
- [ ] Inventory existing analytics to avoid duplicate features.
- [ ] Add transparent local progression, plateau and volume analysis with regression tests.
- [ ] Treat recovery/fatigue estimates as heuristics, not medical measurements.

## Phase 5 — Nutrition intelligence
- [ ] Inventory current nutrition features.
- [ ] Add opt-in local trend-based energy estimates with uncertainty and sensible bounds.

## Phase 6 — UX and localization
- [ ] Romanian localization, terminology consistency, accessibility and text scaling.
- [ ] Optional dashboards and focus mode without replacing the existing workflow.

## Acceptance gates for each increment
1. Analyze and run upstream + new regression tests.
2. Build signed APK from recorded inputs; inspect merged permissions.
3. Exercise affected flows on Android, including airplane mode and restart.
4. Verify data export/restore and migration where applicable.
5. Record known limitations. Promote only after gates pass.
