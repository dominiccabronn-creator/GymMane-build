# 05 — Complete UI/UX Audit

**Evidence Base:** Static metrics & source inspection across 293 Dart files (`lib/screens/`, `lib/widgets/`, `lib/theme/`, `lib/app/`) in `/home/antigravity/audit/assembled`.

---

## 1. Quantitative UI/UX Telemetry (Measured via Static Scan)

| Metric | Measured Value | Assessment |
|---|---:|---|
| Distinct `fontSize` literals in `lib/` | **22** (`9.0` to `46.0`, incl. `9.5, 10.5, 11.5, 12.5, 13.5`) | High typographic fragmentation; sub-11pt sizes fail WCAG readability in gym lighting |
| Hardcoded `Color(0x...)` literals | **186** | Mixed with `GymColors` theme tokens; risk of contrast breaks across Light/Dark/Sand themes |
| `BackdropFilter` / `ImageFilter.blur` layers | **20** (in `app_shell.dart`, `glass.dart`, `liquid_notch.dart`, `moments_screen.dart`, `progress_screen.dart`, `settings_screen.dart`, `sheet_page.dart`) | Visually premium, but expensive GPU overdraw on mid-range Android devices |
| `Semantics(...)` wrappers | **186** (upstream) / **0** (in all 7 Sovereign overlay screens) | Sovereign screens lack explicit semantic labels for TalkBack |
| `HapticFeedback.*` calls | **287** (upstream) / **0** (in Sovereign screens) | Sovereign screens feel detached from upstream tactile polish |
| `CircularProgressIndicator` loading states | **12** | Several async actions (e.g., `buildBackupZip`, `restoreBackupZip`, `HeartSnapshot`) lack progress/indeterminate feedback |
| Monolithic screen files (>1,500 lines) | **6** (`session_screen.dart` 3,924; `progress_screen.dart` 3,358; `settings_screen.dart` 3,310; `recap_screen.dart` 2,157; `exercise_detail_screen.dart` 1,956; `routine_edit_screen.dart` 1,825) | High visual density & difficult layout maintenance |

---

## 2. Navigation Architecture & Discoverability

```text
AppShell (Bottom Floating Glass Nav)
├── HomeScreen (mobile)
│   ├── [Card] SovereignCommandCenter  <-- OMITTED on Desktop/Tablet (home_screen.dart:42)
│   │   ├── SovereignTrainingScreen    <-- DUPLICATES 4 links below (redundant loop!)
│   │   │   ├── ReadinessScreen
│   │   │   ├── LongevityScreen
│   │   │   ├── NutritionIntelligenceScreen
│   │   │   └── FastingIntelligenceScreen
│   │   ├── ReadinessScreen
│   │   ├── NutritionIntelligenceScreen
│   │   ├── FastingIntelligenceScreen
│   │   ├── LongevityScreen
│   │   └── SovereignHeartScreen       <-- Also duplicated in SettingsScreen:157
│   ├── Hero / Today's Routine -> SessionScreen (embeds SovereignWorkoutPanel)
│   └── Modular Home Blocks (Weekdays, Routines, Folders, Nutrition, Steps, Recovery, Routes)
├── TrainScreen / RoutinesScreen -> RoutineEditScreen / CircuitScreen (NO Polar panel)
├── ExercisesScreen -> ExerciseDetailScreen (ExerciseMedia / ExerciseArt)
├── NutritionScreen (Food, Meals, Fasting, Recipes, Plans, Settings)
└── ProgressScreen / ProfileScreen -> SettingsScreen -> Backup / Polar / Health / Wear
```

---

## 3. UI/UX Findings Table

| ID | Sev | Screen / File:Line | Issue & Evidence | User Impact | Recommendation |
|---|---|---|---|---|---|
| **U01** | **P1** | All 7 Sovereign screens + `sovereign_workout_panel.dart` | **Split Visual Identity & Hardcoded Romanian**: Upstream uses custom `GymColors`, `Glass`, `AppBackground`, and 25 `AppLocalizations` locales. All Sovereign screens use raw Material `Scaffold`/`AppBar`/`Card`/`ListTile`/`TextButton` with Romanian-only text. | Jarring visual mismatch; unreadable for non-Romanian users; breaks Dark/Sand theme cohesion. | Wrap Sovereign screens in `AppBackground` + `Glass` cards using `context.gc` tokens and migrate all copy to `AppLocalizations`. |
| **U02** | **P1** | `session_screen.dart:122,333`<br>`sovereign_workout_panel.dart:199-257` | **In-Workout Vertical Bloat**: `SovereignWorkoutPanel` renders a tall multi-paragraph Card (up to 12 stacked lines + 3 `TextButton`s + Divider) directly inside `SessionScreen`, pushing actual set-logging controls off-screen. | Extra scrolling on every set with sweaty hands; accidental taps on "Report symptoms" or "Cancel timer". | Replace with a **56dp sticky top pill** (`[♥ 134 bpm · Z3 | Rest 01:12 | ✓ Ready]`); tap expands a bottom sheet for work timer / symptoms / details. |
| **U03** | **P2** | `sovereign_training_screen.dart:41-59` | **Redundant Navigation Hub**: Duplicates 4 `ListTile` links (Readiness, Longevity, Nutrition, Fasting) that already sit 1 level up in `SovereignCommandCenter`. | Confusing circular navigation stack (`CommandCenter -> Training -> Readiness -> back`). | Remove the 4 duplicate links from `SovereignTrainingScreen`; keep only a compact Readiness status chip. |
| **U04** | **P2** | `home_screen.dart:42,82-100` | **Tablet/Desktop Dead End**: `_desktop()` omits the `SovereignCommandCenter` card completely. | Tablet & foldable users cannot reach Sovereign 5.0–7.0 modules from Home. | Add `SovereignCommandCenter` as a first-class block in `_blockMap()` for both mobile and desktop layouts. |
| **U05** | **P2** | `sovereign_workout_panel.dart:215-253`<br>`lib/` font sizes `9.0..10.5` | **Accessibility & Touch Targets**: Raw `TextButton`s in `SovereignWorkoutPanel` have compact vertical hit areas; 0 `Semantics` labels in Sovereign screens; sub-11pt fonts in upstream charts/badges fail WCAG AA at arm's length in a gym. | Mis-taps while moving; TalkBack & 200% font-scale clipping/overflow risk. | Enforce `minHeight: 48` on all interactive buttons, floor body/label text at `12sp`, add `Semantics` labels, and test `textScaler: 2.0`. |
| **U06** | **P2** | `sovereign_command_center.dart:83,99-100`<br>`sovereign_workout_panel.dart:227` | **Hardcoded Metric Units (`kg`)**: Ignores user's `lb` setting (`fit.unit`). | Confusing wrong-unit display for imperial users. | Format all weights through the upstream `fit.weightText()` formatter. |
| **U07** | **P2** | `sovereign_persistence_notice.dart` | **No Actionable Recovery CTA**: Displays a non-dismissible warning banner when persistence fails, but offers no button to "Export Emergency Backup" or "Restore Known-Good Backup". | User sees red warning with no clear next step. | Add 1-tap "Export / Recover" action button inside the notice banner. |
| **U08** | **P3** | `longevity_screen.dart`, `nutrition_intelligence_screen.dart`, `fasting_intelligence_screen.dart` | **Text-Wall Data Presentation**: Pure `Text` / `ListTile` lists with zero sparklines, progress bars, or visual reference bands. | Hard to scan trends at a glance. | Reuse `lib/widgets/charts.dart` lightweight sparklines for 28-day weight/kcal, fasting hours, and biomarker history. |

---

## 4. Top 10 Gym-Floor UX Simplifications (Estimated Tap Savings)

1. **Collapse `SovereignWorkoutPanel` into a 56dp sticky HR/Rest pill** — eliminates ~20–30 scroll gestures per workout.
2. **Add `±2.5 kg` and `±1 rep` 48dp stepper buttons + 1-tap RPE chip strip (`7·8·9·10`)** on the active set row — saves **~3–4 taps/set (~80 taps/workout)** and avoids soft keyboard with chalky/sweaty hands.
3. **Silent BLE auto-reconnect (up to 60s)** — saves **7–9 taps** and prevents ruined HR sessions on transient drops.
4. **"Apply prescription to all sets" in `set_prescription_editor.dart`** — saves **~15–25 taps** per routine created.
5. **Pre-seed `SovereignTrainingScreen._recovered` from `DailyReadiness`** — saves 1 mandatory checkbox tap every visit and removes false "Hold" states.
6. **Lock-screen rest notification `+30s` / `Skip` actions** — saves unlocking phone 15–20 times per session.
7. **Embed compact HR pill in `CircuitScreen`** — gives circuit/HIIT users live HR without switching screens.
8. **Auto-suggest "Mark nutrition day complete" when ≥3 meals logged** — removes tedious 28-checkbox ticking in `NutritionIntelligenceScreen`.
9. **One-tap "Deload Clone (-15%)" on routines** — automates deload week setup.
10. **Bottom-anchored thumb bar in `SessionScreen`** (`[Log Set] [Rest] [Pause]`) — enables true one-handed gym operation.

---

## 5. Proposed Premium Visual Direction ("Obsidian Sovereign" Design Tokens)

Preserves GymMane's dark obsidian/sand identity while unifying all Sovereign 5.0–7.1 screens and keeping rendering fast (minimal blur overdraw):
- **Color Roles:** Surface Base `#0C0B0A` · Raised Card `#161412` (1px `#2A2622` border, **no `BackdropFilter` inside scrolling lists**) · Primary Text `#F4F0E8` · Secondary Text `#9E978D` · Primary Accent (Active / Action) `#F5C65C` (Warm Gold) · Effort / Primary Muscle `#E85D4A` · Caution / Secondary `#E09F3E` · Positive / Ready `#4CAF7D`.
- **Typography Scale (6 tokens, replacing 22 ad-hoc sizes):** Display `32/38` (timer/BPM) · Title `22/28` · Section `17/22` · Body `15/21` · Label `13/18` · Caption `12/16` (hard floor `12sp`, `tabularFigures` for all numbers/timers).
- **Spacing Scale (4pt grid):** `4, 8, 12, 16, 20, 24, 32`.
- **Touch Targets:** Minimum `48×48 dp` on all gym-floor controls; `56 dp` for primary set-completion CTA.
- **Motion Rules:** Respect `MediaQuery.disableAnimations`; zero continuous `BackdropFilter` animations during active workouts.
