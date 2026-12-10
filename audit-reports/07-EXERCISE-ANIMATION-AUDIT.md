# 07 — Exercise Animation: Complete Graphics Audit

**Priority:** High  
**Data Source:** Exact programmatic inventory (`art_inventory.py`) of `/home/antigravity/audit/assembled/lib/catalog/exercise_catalog.dart`, `assets/art/`, `lib/widgets/exercise_art.dart`, and `origin/feature/motion-engine`.

---

## 1. Exact Inventory of the Exercise Library & Graphic Assets

| Metric | Exact Measured Count | Details |
|---|---:|---|
| **Total exercises in `kExercises`** | **515** | Beginner: 281 · Intermediate: 174 · Advanced: 60 |
| **Exercises with `art` animation slug** | **498** (96.7%) | 0 broken file references (`art_refs_missing_file = []`) |
| **Exercises without `art` animation** | **17** (3.3%) | All 17 are Sports (`equipment: 'Other'`): Football, Basketball, Volleyball, Tennis, Padel, Badminton, Squash, Table Tennis, Handball, Rugby, Boxing, Martial Arts, Climbing, Skiing, Surfing, Dance, Golf — render static `PhosphorIconsRegular` icons |
| **Unique `.txt` art files in `assets/art/`** | **473** | 0 unreferenced files; 0 byte-identical duplicates |
| **Shared / reused art slugs** | **23 slugs** (25 extra refs) | 21 slugs shared by 2 exercises (e.g., `bicep-curl`, `standing-calf-raise`, `reverse-lunge`, `close-grip-bench-press`, `dumbbell-shrug`); 2 slugs shared by 3 exercises (`inverted-row`, `nordic-hamstring-curl`) |
| **Format** | **Raw SVG `<path d="...">` text** | 1 path per line; parsed at runtime on UI isolate via `path_drawing` (`parseSvgPathData`) with `PathFillType.evenOdd` |
| **Frames per animation** | **2 frames: 85 files (18.0%)**<br>**3 frames: 388 files (82.0%)** | Rendered as ping-pong loop over `2400 ms` (`_ArtPainter`) with a 14% opacity crossfade (`exerciseArtFrameAt`, `exercise_art.dart:244-256`) |
| **Total uncompressed size** | **27,102,116 bytes (25.85 MiB)** | Min: 14,429 B (`band-reverse-fly.txt`) · Median: 54,126 B · P90: 96,023 B · Max: **234,116 B** (`belt-squat.txt`) |
| **APK compressed size (DEFLATE-6)** | **9,772,815 bytes (9.32 MiB)** | Compression ratio: 36.06% — **single largest asset cost in the APK** |

### Breakdown by Equipment & Primary Muscle

| Equipment | Total | With Art | Primary Muscle | Count |
|---|---:|---:|---|---:|
| Bodyweight | 165 | 165 | Quads | 92 |
| Dumbbell | 72 | 72 | Shoulders | 71 |
| Barbell | 65 | 65 | Back | 68 |
| Machine | 55 | 55 | Chest | 51 |
| Cable | 44 | 44 | Glutes | 48 |
| Band | 29 | 29 | Abdomen | 43 |
| Kettlebell | 26 | 26 | Triceps | 36 |
| Other (Sports/Misc) | 23 | 6 | Biceps | 35 |
| Rings | 19 | 19 | Hamstrings | 23 |
| Weighted | 17 | 17 | Calves (17), Obliques (14), Traps (8), Forearm (6), Lower back (3) | 48 |

---

## 2. Visual, Biomechanical & Technical Quality Assessment

1. **Fluidity:** Very low. With only **2 or 3 discrete vector silhouettes** per exercise, `_ArtPainter` holds a static frame for 86% of each step and fades opacity for 14% (Motion Lite reduced ghosting, `apply_motion_lite.py`). There is **no skeletal interpolation** — the body teleports/crossfades between start, mid, and end poses.
2. **Biomechanical Clarity:** Moderate for simple sagittal movements (curls, squats), poor for complex/rotational/unilateral lifts (Bulgarian split squat, cable woodchop, snatch, Turkish get-up) where 2–3 monochrome silhouettes obscure bar path, depth, joint angles, and left/right limb distinction.
3. **Muscle Group Highlighting:** **None.** The entire silhouette is rendered in a single flat vertical gradient (`exercise_art.dart:294-303`). Users cannot visually see primary vs. secondary target muscles on the moving figure.
4. **Equipment & Character Consistency:** Silhouettes are auto-traced vector paths of varying stroke complexity (14 KB to 234 KB!), causing inconsistent limb thickness, occasional equipment-body merging (even-odd cutouts), and fixed single camera angle.
5. **Performance & Battery Impact:**
   - **Startup / Scroll CPU:** Opening an exercise parses 54–234 KB of SVG path commands on the Dart UI thread (`parseSvgPathData`). LRU cache holds 32 parsed `ExerciseArtData` + 160 rasterized `ui.Image` stills (`exercise_art.dart:41,76`).
   - **GPU/Battery:** Continuous `AnimationController.repeat` repaints complex multi-thousand-command `Path`s at 60 FPS inside `RepaintBoundary` even though the frame only changes 2–3 times per 2.4s!
   - **APK Size:** **9.32 MiB** of compressed APK space spent on 2–3 frame silhouettes.

---

## 3. Archetype & Skeleton Reuse Opportunity (Key Architectural Insight)

Analysis of the 498 illustrated exercises shows that **~85% (~425 exercises)** share a **single articulated human rig (14–18 joints)** and fall into just **~18 fundamental biomechanical movement families** parameterized by equipment prop, bench/body angle, grip/stance width, and unilateral flag:

| Movement Family | Est. Exercises | Shared Base Motion + Parameterization |
|---|---:|---|
| Horizontal Push (Bench, Push-up, Fly, Dip) | ~55 | Bench angle (flat/incline/decline/floor) + prop (barbell/DB/cable/bodyweight) |
| Vertical Push (OHP, Arnold, Pike, Landmine) | ~38 | Seated/standing + bilateral/unilateral + prop |
| Horizontal Pull (Rows, Face Pull, Reverse Fly) | ~52 | Torso hinge angle + cable/barbell/DB/rings |
| Vertical Pull (Pull-up, Pulldown, Pullover) | ~32 | Grip width/pronation + bar/cable/rings |
| Knee Dominant / Squat & Lunge | ~95 | Bilateral/split/single-leg + bar position (back/front/goblet/DB) |
| Hip Hinge (Deadlift, RDL, Good Morning, Thrust, Swing) | ~48 | Knee flexion + bar/KB/DB/bench support |
| Elbow Flexion / Extension (Curls, Pushdowns, Extensions) | ~71 | Upper-arm elevation + cable/DB/barbell |
| Shoulder Isolation (Raises, Shrugs, Rotations) | ~34 | Plane of abduction/flexion + DB/cable/band |
| Core & Isometric (Planks, Hollow, Cranks, Twists, Carries) | ~57 | Static breathing pulse vs. flexion/anti-rotation |
| Calves, Forearms & Cardio/Cyclic (Run, Bike, Row, Jump) | ~33 | Ankle/wrist hinge or cyclic gait/crank |

**Conclusion:** Building a **custom, offline, reusable Exercise Animation Engine** (shared anatomical skeleton + parameterized equipment props + lightweight JSON keyframe definitions) eliminates redundant per-exercise artwork, cuts APK size by **>90%**, and unlocks **custom-exercise animation templates** for user-created lifts!

---

## 4. Prior Work on `feature/motion-engine` Branch

The unmerged `feature/motion-engine` branch (`c0bb835`) explored a **pre-rendered 30 FPS H.264 MP4 video** catalog (`MOTION-4.0.md`) and a **6-exercise 3-frame static WebP pilot** (`MOTION-PILOT-V1.md`). While its strict path-safety validation and human-review publication gates (`reviewed=true`, `rights`, `reviewer`) are excellent and should be preserved, bundling 30 FPS MP4 videos for 498 exercises × 2 angles would explode the APK by **~150–400 MB** and lose real-time tempo/muscle-highlight interactivity.

---

## 5. Proof of Concept Results (8 Representative Exercises — Isolated in `audit-reports/poc/`)

We built and measured two complete offline PoCs in `audit-reports/poc/` (without modifying `assets/art/`):
- **Tech A:** Procedural 2D Articulated Skeleton Engine (`exercises_skeleton_poc.json` + standalone interactive HTML5 Canvas viewer `sovereign_motion_poc.html`) — 60 FPS, Front/Side toggle, Primary/Secondary muscle highlights, Tempo phase visualizer (`3-1-1-0`), 0.5×/1×/1.5× speed, Start/End pose scrubber, Unilateral L/R badge, Equipment props.
- **Tech B:** Pre-rendered Animated WebP (`audit-reports/poc/webp/*.webp`) — 320×320, 15 FPS, 36 frames, rendered via Python Pillow.

| # | Exercise | Category | Orig `.txt` (B) | Tech A: 2D Rig JSON (B) | Tech B: Anim WebP (B) | WebP Render Time |
|---:|---|---|---:|---:|---:|---:|
| 1 | **Barbell Bench Press** | Compound Push | 64,278 | **1,323** | 54,538 | 351 ms |
| 2 | **Barbell Squat** | Compound Legs | *(slug `barbell-squat`)* | **1,314** | 72,414 | 289 ms |
| 3 | **Deadlift** | Hip Hinge | 26,391 | **1,314** | 77,942 | 277 ms |
| 4 | **Dumbbell Biceps Curl** | Simple Isolation | 29,539 | **1,271** | 22,250 | 182 ms |
| 5 | **Lat Pulldown** | Cable Pull | *(slug `lat-pulldown`)* | **1,324** | 32,360 | 220 ms |
| 6 | **Push-up** | Bodyweight | 67,017 | **1,271** | 69,832 | 274 ms |
| 7 | **Bulgarian Split Squat** | Unilateral | 63,023 | **1,359** | 85,326 | 313 ms |
| 8 | **Plank** | Static Isometric | 63,100 | **1,288** | 10,128 | 96 ms |
| | **Extrapolated to 498 Exercises** | **Full Library** | **25.85 MiB raw**<br>**(9.32 MiB APK)** | **~0.62 MiB raw**<br>**(~0.16 MiB APK)** | **~25.22 MiB** (1 view)<br>**~50.44 MiB** (2 views) | ~2.1 min total |

**Mandatory Human QA Gate:** AI or procedural generation must **never** ship unreviewed. Every animation requires a human biomechanical acceptance sign-off checklist (neutral spine, bar/cable path geometry, foot/bench contact, joint-angle sanity, no impossible limb intersections, correct unilateral/isometric behavior, and accurate primary/secondary muscle mapping).
