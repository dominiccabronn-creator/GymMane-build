# Sovereign Motion 4.0 — production specification and acceptance

## Approved direction
Use the user-supplied anatomical suitcase-carry illustration as a **visual reference**, not as a rigged mesh. Gray neutral anatomy, black shorts, gray shoes, white studio background, red primary muscles, muted orange secondary muscles. Keep the same character proportions, scale, lighting and equipment style. Highlights are illustrative muscle involvement, not measured activation. The original bitmap is not an articulated 3D source; this branch does not contain a reconstructed mesh or new animations.

## Offline playback foundation
Exercise-ID keyed index, not shared art slug; personal media wins, reviewed bundled clips are next, original vector art remains fallback. Static posters for lists, silent H.264 video for active demonstrations, angle and playback speed selection on large preview, pause/play. No network permissions, services or subscriptions added. The index is intentionally empty until real media passes review. Compact finite previews play one clip, not indefinite loops. Background lifecycle pauses the video; recording Polar remains independent. Actual playback, memory and simultaneous BLE performance require device validation.

## Asset production
Create or acquire a properly licensed, rigged 3D anatomy character that matches the reference. Use Blender or equivalent, skeletal animation, IK for foot/hand contacts, equipment constraints, muscle materials, consistent cameras. Never use image crossfades as a substitute for joint motion. Distinguish dynamic repetitions, static holds and cyclic gait/cardio. Use two useful angles per exercise initially (side and 3/4 or front), add rear when informative. 720p target, constant 30fps, H.264/yuv420p, no audio, 3–10s typical, maximum 15s. Render WebP poster for each clip. Evaluate actual visual quality and size, not only bitrate.

## First 25 pilot exercises (catalog IDs)
| ID | Exercise | Focus |
|---|---|---|
| EIeI8Vf | Barbell Bench Press | bar path, grip, support |
| SpYC0Kp | Dumbbell Bench Press | independent dumbbell paths |
| 3TZduzM | Barbell Incline Bench Press | bench angle, shoulder movement |
| I4hDWkc | Push-up | trunk and hand contact |
| qXTaZnJ | Barbell Full Squat | balance, foot contact, hip/knee coordination |
| ila4NZS | Barbell Deadlift | hip/knee coordination, bar proximity |
| wQ2c4XD | Barbell Romanian Deadlift | hip hinge, knee bend |
| eZyBC3j | Barbell Bent Over Row | stable torso, elbow path |
| fUBheHs | Cable Seated Row | cable geometry, trunk control |
| RVwzP10 | Cable Pulldown | shoulder/elbow motion |
| lBDjFxJ | Pull-up | bar grip, shoulder motion |
| A6wtbuL | Dumbbell Standing Overhead Press | overhead path |
| DsgkuIt | Dumbbell Lateral Raise | shoulder plane, controlled raise |
| NbVPDMW | Dumbbell Biceps Curl | elbow movement, wrist |
| v-bar-pushdown | V-Bar Triceps Pushdown | elbow extension, cable |
| 7zdxRTl | Leg Press | machine constraints, pelvis |
| leg-extension | Leg Extension | machine pivot |
| seated-leg-curl | Seated Leg Curl | machine pivot |
| hip-thrust | Hip Thrust | hip extension, support |
| bulgarian-split-squat | Bulgarian Split Squat | foot contact, balance |
| 8ozhUIZ | Barbell Standing Calf Raise | ankle movement |
| plank-hold | Plank | static alignment, no artificial repetition |
| kettlebell-farmer-carry | Kettlebell Farmer Carry | gait, grip, trunk |
| running | Treadmill Run | cyclic gait, treadmill movement |
| cycling | Stationary Bike | crank/pedal synchronization |

Suitcase carry reference is unilateral, not the same as the catalog's bilateral kettlebell farmer carry. Add a dedicated exercise only when its own motion and catalog metadata are reviewed.

## Publication gates
Each new entry needs reviewer, rights and reviewed=true, fps=30 and local asset paths. The build rejects unrecognized IDs, nonlocal paths, missing assets, non-H264, audio streams, incompatible frame rates and pixel formats. Metadata checks are not a substitute for human biomechanical review. Validate anatomy, equipment, correct variant, continuity, camera, contact, tempo and reasonable ROM (individual variability acknowledged); check no impossible intersections or misleading overlays. Test fallback, angle selection, playback speed, background, memory, workout timers and Polar recording. Preserve upstream art attribution and CC BY-SA terms where derived, and GPL project attribution.

## Next milestones
1. Establish rig/rights and render first 3–5 pilot exercises, validate before adding to index.
2. Complete 25 and test on phone alongside continuous Polar capture.
3. Scale to 100 and then the catalog; do not assume 473 source art files equal 511 catalog exercises.
4. Add per-phase tempo integration and optional additional local packages after core stability. No 360-degree interactive camera claim for prerendered video.
