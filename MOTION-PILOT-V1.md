# Sovereign Motion 4.0 — pilot v1 implementation plan

## Scope and preflight
Keep the cumulative offline Custom Workout / Polar / Fasting build. Development branch: feature/motion-engine; do not merge to main until validation. First fix MotionCatalog's extension regex: the previous [a-z]+ rejected mp4, causing two motion_catalog_test.dart failures (run 47580122983). Fix committed as ad2876e6169601ce2a7ce560ad39c357b26488ed; rerun must pass. Do not remove tests or relax local-only path checks.

Input: Sovereign-Motion-Pilot-References.zip, SHA256 a699030b81001afb370bef1160234e4212897760d70b67b3401004f8d9ce18ee. Local inspection verified 18 WebP files (1024x1024) and all per-frame SHA256 values. Not uploaded to the repository yet. The images are user-provided, unreviewed static references, not 30 FPS clips. Confirm rights before redistribution.

## File-by-file sequence
1. Add binary ZIP at sovereign/motion/pilot/Sovereign-Motion-Pilot-References.zip (manual GitHub upload if binary transfer is unavailable). Never overwrite existing motion/index.json. Keep reference-index.json inside input archive.
2. Add sovereign/apply_motion_pilot.py: validate archive exact member allowlist, no traversal/symlinks, size limits, manifest schema and kind, six known exercise IDs, three unique frames each, SHA256, WebP decode and dimensions; safely copy individual images to assets/sovereign_motion_pilot/<id>-01.webp etc. Create a separate sanitized index.json with local asset paths and unreviewed status. No arbitrary runtime archive import.
3. Add sovereign/motion/pilot_catalog.dart -> lib/services/motion_pilot_catalog.dart: typed local static-reference parser, exact IDs, 3-frame limit, no remote paths, immutable data, cached load; missing or corrupt manifest returns empty catalog.
4. Add sovereign/motion/pilot_preview.dart -> lib/widgets/motion_pilot_preview.dart: static poster on list/compact views, large live view with explicit play/pause, previous/next, frame number and 0.5x/1x selection. Display label "Cadre ilustrative – nevalidate biomecanic". No crossfade, no inferred phase names, no fake 30 FPS; discrete frame slideshow only. Pause on lifecycle or TickerMode changes, cancel timer on dispose, respect reduced motion and finite preview policy; no timer on posters. Fall back on missing/failed image. Keep 1–3 frames in memory at bounded resolution.
5. Modify sovereign/motion/sovereign_motion.dart: priority personal media (already handled by ExerciseMedia), reviewed video, static pilot (explicit opt-in or clearly labeled), original vector art. Preserve height, radius, border, accessibility, live and loops behavior. Ensure async loading cannot show the wrong exercise. No edits to workout or Polar service state. Existing ExerciseMedia callers in detail and workout benefit; verify actual call sites and ensure demonstration accessible in both layouts.
6. Extend sovereign/apply_motion.py or run apply_motion_pilot.py after it: copy Dart files/tests and add flat asset directory to pubspec.yaml. Retain existing video schema and validation.
7. Add sovereign/motion/pilot_catalog_test.dart and pilot_preview_test.dart -> test/: valid six entries, malformed/missing manifest, remote/path traversal rejection, missing/corrupt frame fallback, correct ID, timer pause/disposal, manual stepping, reduced motion, no autoplay in list, lifecycle and finite cycles. Test personal-media precedence and existing original art with absent pilot.
8. Add localized copy in sovereign/motion/pilot_copy.dart -> lib/l10n/motion_pilot_copy.dart, maintain upstream i18n test. Use existing instruction/muscle data, don't assert physiological activation or publish new clinical claims.
9. Update .github/workflows/build-sovereign-preview.yml: run pilot asset patch, verify actual bundled images and count in APK, preserve all full/focused test gates and no INTERNET/ACCESS_NETWORK_STATE permissions, ARM64 release, SHA256, signing mode, reports; artifact GymMane-Sovereign-Motion-Pilot-arm64. Avoid disabling old tests. Test with airplane mode and Bluetooth enabled.

## Pilot mapping
- 8urJS9b Back Extension: side, verify hip hinge and neutral finish.
- 3d7wHyd Seated Dumbbell Shoulder Press: approximate 3/4, verify grip and stable equipment.
- bird-dog Bird Dog: side, check contralateral limbs, two close extended poses are not distinct validated phases.
- MvQPqVW Cable Woodchop: front, check cable path and trunk movement.
- pallof-press Pallof Press: front, anti-rotation, check cable attachment.
- ns0SIbU Dumbbell Incline Bench Press: approximate 3/4, check bench and dumbbell paths.

## Device acceptance
Open all six from library, routine preview and active workout; confirm other exercises and personal media remain intact. Play/pause, manual navigation, switching exercises, app background, rotate, lock/unlock, large fonts and dark mode. Compare Polar recording before/during/after media; workout timers, set/reps/weight, fasting state, history, backup must stay unchanged. Record memory/performance and file size. Test offline; no camera or Internet permissions. No claim of clinical or biomechanical validation until a qualified review. Real 30 FPS video and multiple actual angles follow in a separate media-production phase. Signing may still be ephemeral; backup before reinstall.
