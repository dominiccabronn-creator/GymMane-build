# Custom workout QA — Sovereign 3.0
Base: successful Fasting Edition, feature/fasting. Changes live only on feature/custom-workout-qa until validation.

## Existing evidence
Fasting run 47574562699: 1,344 Flutter tests passed, 3 skipped. Static analysis: 94 info-level lint findings (72 single quotes, 18 interpolation, 2 braces, 2 relative lib imports). APK release, permissions and signature gates passed. No physical device or Polar test is implied.

## Added fixes
- Count only retained planned sets at the 20-entry cap.
- Distinguish explicit 0 kg from automatic load; long press resets to auto.
- Retain explicit zero load when saving routine changes or saving as new routine.
- Guard repeated finish against duplicate session history.
- Do not propose permanent set-count reductions from deload workouts.
- Copy first normal set to all normal sets after confirmation, preserving warmups and special sets.
- Optional per-routine exact plan mode gives explicit reps, load, duration and planned set count precedence over automatic progression at session opening. Automatic fields and explicit deload remain available. Existing routines default to prior behavior. Exact flag is stored in routine JSON and copied on duplicate; separate text/plan-share interchange has not been extended to carry this flag.

## Acceptance checks still required
1. Create strength routine, mixed cardio/strength routine, repeated exercise slots; reorder and duplicate. Confirm fixed vs automatic values and rest intervals.
2. Start exact and adaptive plans, exercise type changes, kg/lb, warmups, unilateral exercises, drop sets and supersets. Verify only intended rows change during bulk edits.
3. Save, kill and restart; resume unfinished workouts; finish twice; skip and restore deload; verify backup roundtrip and legacy data.
4. Verify completed/undone/edited set markers and Polar summaries; disconnect, reconnect, screen lock, background and process kill. Current Polar integration has known limitations for reconnection and timing precision.
5. Verify UI behavior on small screen, large font and Romanian strings.
6. No promotion until full and focused test suites pass, release APK permissions/signature gates pass, and on-device tests are completed.

CI exports static analysis and complete machine-readable test reports even if a test fails. This is a debug/QA pass, not a claim of exhaustive absence of bugs. Release build remains separate from the installed Fasting APK; signing may be temporary and incompatible for in-place update.
