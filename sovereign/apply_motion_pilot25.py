#!/usr/bin/env python3
"""Phase 4 Pilot 25: procedural 2D articulated skeleton exercise animation engine.

Resolution priority preserved:
  1. User's personal attached photo/video (`fit.mediaFor(ex.id)`)
  2. Reviewed Pilot 25 procedural 2D rig (`SovereignMotionCatalog.byId(ex.id)`)
     + archetype template for user-created custom exercises with no art
  3. Existing `ExerciseArt` vector silhouettes (all 473 original assets untouched)
"""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent


def replace(rel: str, old: str, new: str) -> None:
    p = root / rel
    s = p.read_text(encoding="utf-8")
    if s.count(old) != 1:
        raise SystemExit(f"Motion Pilot 25 anchor mismatch in {rel}: {old[:120]!r}")
    p.write_text(s.replace(old, new, 1), encoding="utf-8")


# 1. Copy new pure-Dart engine, Pilot 25 catalog, bilingual copy, Flutter player & tests.
files = [
    ("flutter/sovereign_motion_engine.dart", "lib/services/sovereign_motion_engine.dart"),
    ("flutter/sovereign_motion_catalog.dart", "lib/services/sovereign_motion_catalog.dart"),
    ("flutter/sovereign_motion_copy.dart", "lib/l10n/sovereign_motion_copy.dart"),
    ("flutter/sovereign_motion_player.dart", "lib/widgets/sovereign_motion_player.dart"),
    ("flutter/sovereign_motion_pilot_test.dart", "test/sovereign_motion_pilot_test.dart"),
]
for src, dst in files:
    target = root / dst
    if target.exists():
        raise SystemExit(f"Refusing to overwrite existing file: {dst}")
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source / src, target)

# 2. Wire ExerciseMedia fallback chain: personal media -> Pilot 25 / custom template -> ExerciseArt.
replace(
    "lib/widgets/exercise_media.dart",
    "import '../services/media_store.dart';\n",
    "import '../services/media_store.dart';\n"
    "import '../services/sovereign_motion_catalog.dart';\n",
)
replace(
    "lib/widgets/exercise_media.dart",
    "import 'exercise_art.dart';\n",
    "import 'exercise_art.dart';\n"
    "import 'sovereign_motion_player.dart';\n",
)
replace(
    "lib/widgets/exercise_media.dart",
    """class ExerciseMedia extends StatelessWidget {
  const ExerciseMedia({
    super.key,
    required this.ex,
    this.height = 210,
    this.radius = 20,
    this.live = false,
    this.bordered = true,
    this.loops,
  });

  final Exercise ex;
  final double height;
  final double radius;
  final bool live;
  final bool bordered;
  final int? loops;

  @override
  Widget build(BuildContext context) {
    final media = fit.mediaFor(ex.id);
    final path = media.isEmpty ? null : MediaStore.pathFor(media);
    if (path == null) {
      return ExerciseArt(
          slug: ex.art,
          icon: sportIcon(ex.id),
          height: height,
          radius: radius,
          live: live,
          bordered: bordered,
          loops: loops);
    }""",
    """class ExerciseMedia extends StatelessWidget {
  const ExerciseMedia({
    super.key,
    required this.ex,
    this.height = 210,
    this.radius = 20,
    this.live = false,
    this.bordered = true,
    this.loops,
    this.interactive = false,
    this.tempo,
    this.onStageTap,
  });

  final Exercise ex;
  final double height;
  final double radius;
  final bool live;
  final bool bordered;
  final int? loops;
  final bool interactive;
  final String? tempo;
  final VoidCallback? onStageTap;

  static bool hasInteractiveMotion(Exercise ex) {
    if (fit.mediaFor(ex.id).isNotEmpty) return false;
    final icon = sportIcon(ex.id);
    return SovereignMotionCatalog.resolveForExercise(
          id: ex.id,
          art: ex.art,
          primary: ex.primary,
          equipment: ex.equipment,
          hasSportIcon: icon != null,
        ) !=
        null;
  }

  @override
  Widget build(BuildContext context) {
    final media = fit.mediaFor(ex.id);
    final path = media.isEmpty ? null : MediaStore.pathFor(media);
    if (path == null) {
      final icon = sportIcon(ex.id);
      final motion = SovereignMotionCatalog.resolveForExercise(
        id: ex.id,
        art: ex.art,
        primary: ex.primary,
        equipment: ex.equipment,
        hasSportIcon: icon != null,
      );
      if (motion != null) {
        return SovereignMotionPlayer(
          spec: motion,
          height: height,
          radius: radius,
          live: live,
          bordered: bordered,
          loops: loops,
          interactive: interactive,
          prescribedTempo: tempo,
          onStageTap: onStageTap,
        );
      }
      return ExerciseArt(
          slug: ex.art,
          icon: icon,
          height: height,
          radius: radius,
          live: live,
          bordered: bordered,
          loops: loops);
    }""",
)

# 3. Enable full interactive coach HUD + prescribed tempo passthrough in ExercisePreview.
replace(
    "lib/widgets/exercise_preview.dart",
    """Future<void> showExercisePreview(BuildContext context, Exercise ex,
    {bool suggestions = false, ValueGetter<bool>? added, VoidCallback? onAdd}) {
  HapticFeedback.selectionClick();
  FocusManager.instance.primaryFocus?.unfocus();
  return showAppDialog<void>(
    context: context,
    builder: (_) => _ExercisePreview(ex: ex, suggestions: suggestions, added: added, onAdd: onAdd),
  );
}

class _ExercisePreview extends StatefulWidget {
  const _ExercisePreview({required this.ex, required this.suggestions, this.added, this.onAdd});

  final Exercise ex;
  final bool suggestions;
  final ValueGetter<bool>? added;
  final VoidCallback? onAdd;""",
    """Future<void> showExercisePreview(BuildContext context, Exercise ex,
    {bool suggestions = false, ValueGetter<bool>? added, VoidCallback? onAdd, String? tempo}) {
  HapticFeedback.selectionClick();
  FocusManager.instance.primaryFocus?.unfocus();
  return showAppDialog<void>(
    context: context,
    builder: (_) => _ExercisePreview(
        ex: ex, suggestions: suggestions, added: added, onAdd: onAdd, tempo: tempo),
  );
}

class _ExercisePreview extends StatefulWidget {
  const _ExercisePreview(
      {required this.ex, required this.suggestions, this.added, this.onAdd, this.tempo});

  final Exercise ex;
  final bool suggestions;
  final ValueGetter<bool>? added;
  final VoidCallback? onAdd;
  final String? tempo;""",
)
replace(
    "lib/widgets/exercise_preview.dart",
    "ExerciseMedia(ex: ex, height: 250, radius: 20, live: true, bordered: false)",
    "ExerciseMedia(ex: ex, height: 250, radius: 20, live: true, bordered: false, interactive: true, tempo: widget.tempo)",
)

# 4. Enable inline interactive coach controls in ExerciseDetailScreen without button overlap.
replace(
    "lib/screens/exercise_detail_screen.dart",
    """    final media = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Stack(
        children: [
          GestureDetector(
            onTap: () => showExercisePreview(context, ex),
            child: SizedBox(
              width: double.infinity,
              child: ExerciseMedia(
                  ex: ex, height: 220, radius: 22, live: true, bordered: false),
            ),
          ),
          Positioned(
            bottom: 10,
            right: 10,""",
    """    final hasMotion = !hasMedia && ExerciseMedia.hasInteractiveMotion(ex);
    final media = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Stack(
        children: [
          hasMotion
              ? SizedBox(
                  width: double.infinity,
                  child: ExerciseMedia(
                    ex: ex,
                    height: 220,
                    radius: 22,
                    live: true,
                    bordered: false,
                    interactive: true,
                    onStageTap: () => showExercisePreview(context, ex),
                  ),
                )
              : GestureDetector(
                  onTap: () => showExercisePreview(context, ex),
                  child: SizedBox(
                    width: double.infinity,
                    child: ExerciseMedia(
                        ex: ex, height: 220, radius: 22, live: true, bordered: false),
                  ),
                ),
          Positioned(
            top: hasMotion ? 10 : null,
            bottom: hasMotion ? null : 10,
            right: 10,""",
)

# 5. Synchronize live workout demo in SessionScreen with the active set's prescribed tempo.
replace(
    "lib/screens/session_screen.dart",
    "    final loops = fit.demoLoop == 'short' ? 6 : null;\n",
    """    final loops = fit.demoLoop == 'short' ? 6 : null;
    String? activeTempo;
    if (ex != null) {
      for (final st in ex.sets) {
        if (!st.done && st.prescription?.tempo != null) {
          activeTempo = st.prescription!.tempo;
          break;
        }
      }
    }
""",
)
replace(
    "lib/screens/session_screen.dart",
    """                        GestureDetector(
                          onTap: () => showExercisePreview(context, def),
                          child: ExerciseMedia(
                              ex: def, height: 104, radius: 18, live: true, loops: loops),
                        ),""",
    """                        GestureDetector(
                          onTap: () => showExercisePreview(context, def, tempo: activeTempo),
                          child: ExerciseMedia(
                              ex: def,
                              height: 104,
                              radius: 18,
                              live: true,
                              loops: loops,
                              tempo: activeTempo),
                        ),""",
)
replace(
    "lib/screens/session_screen.dart",
    """                  GestureDetector(
                    onTap: () => showExercisePreview(context, def),
                    child: ExerciseMedia(ex: def, height: 170, live: true, loops: loops),
                  ),""",
    """                  GestureDetector(
                    onTap: () => showExercisePreview(context, def, tempo: activeTempo),
                    child: ExerciseMedia(
                        ex: def, height: 170, live: true, loops: loops, tempo: activeTempo),
                  ),""",
)

print("Motion Pilot 25: installed 2D procedural engine (25 priority rigs + custom templates, Front/Side, tempo sync, 0.5x-1.5x, pause/scrub).")
