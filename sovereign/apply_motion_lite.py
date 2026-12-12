#!/usr/bin/env python3
"""Lightweight visual upgrade on the existing vector exercise renderer."""
from pathlib import Path
import shutil
import sys

from motion_poses import generate

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
p = root / "lib/widgets/exercise_art.dart"
s = p.read_text(encoding="utf-8")

def replace(old, new):
    global s
    if s.count(old) != 1:
        raise SystemExit(f"Motion Lite anchor mismatch: {old[:100]!r}")
    s = s.replace(old, new, 1)

replace("import 'shimmer.dart';", "import 'exercise_motion.dart';\nimport 'shimmer.dart';")
replace("  static const _cycle = Duration(milliseconds: 1560);",
        """  static const _cycle = Duration(milliseconds: 2400);
  bool get _motion => widget.live && hasExerciseMotion(widget.slug);
  bool _reduceMotion = false;
  int _request = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce != _reduceMotion) {
      _reduceMotion = reduce;
      _c?.reset();
      _sync();
    }
  }""")
replace("""    if (old.slug != widget.slug || old.loops != widget.loops) {
      _c?.reset();
      _sync();
    }
    if (old.slug != widget.slug) {
      _art = null;
      _failed = false;
      _fetch();
    }
    if (old.live != widget.live) {
      if (widget.live && (_art?.frames.length ?? 0) < 2) {
        _fetch();
      } else {
        _sync();
      }
    }""", """    if (old.slug != widget.slug || old.live != widget.live) {
      _c?.reset();
      _art = null;
      _failed = false;
      _fetch();
    } else if (old.loops != widget.loops) {
      _c?.reset();
      _sync();
    }""")
replace("    if (widget.slug.isEmpty) return;", """    final request = ++_request;
    _sync();
    if (_motion || widget.slug.isEmpty) return;""")
replace("if (!mounted || slug != widget.slug)", "if (!mounted || request != _request)")
replace("if (mounted && slug == widget.slug)", "if (mounted && request == _request)")
replace("    if (widget.live && (_art?.frames.length ?? 0) > 1) {",
        """    final moving = _motion ? widget.slug != 'plank' : (_art?.frames.length ?? 0) > 1;
    if (widget.live && !_reduceMotion && moving) {""")
replace("      if (!c.isAnimating", """      c.duration = _motion ? const Duration(milliseconds: 3200) : _cycle;
      if (!c.isAnimating""")
replace("    } else if (art == null) {", """    } else if (_motion) {
      child = RepaintBoundary(
        child: CustomPaint(
          painter: ExerciseMotionPainter(widget.slug, gc, _reduceMotion || widget.slug == 'plank' ? null : _c),
          size: Size.infinite,
        ),
      );
    } else if (art == null) {""")
replace("    } else if (widget.live && art.frames.length > 1 && _c != null) {",
        "    } else if (widget.live && !_reduceMotion && art.frames.length > 1 && _c != null) {")

# Preserve the ping-pong order of real keyframes; shorten the transparent
# transition to reduce ghosting. No invented intermediate anatomy.
replace("class _ArtPainter extends CustomPainter {",
        """/// Frame selection for the original discrete exercise illustrations.
/// A short crossfade is visual polish, not skeletal motion interpolation.
({int from, int to, double blend}) exerciseArtFrameAt(int count, double progress) {
  if (count < 2) return (from: 0, to: 0, blend: 0.0);
  final steps = (count - 1) * 2;
  // Centre each dissolve between poses, so the first frame is already
  // moving toward the next pose after half a step on first playback.
  final fade = (steps * 120 / 2400).clamp(0.10, 0.30);
  final pos = progress.clamp(0.0, 1.0) * steps + .5 - fade / 2;
  final step = pos.floor() % steps;
  final fraction = pos - pos.floor();
  final ascending = step < count - 1;
  final from = ascending ? step : steps - step;
  final to = ascending ? from + 1 : from - 1;
  final blend = fraction <= 1 - fade ? 0.0 :
      Curves.easeInOut.transform(((fraction - (1 - fade)) / fade).clamp(0.0, 1.0));
  return (from: from, to: to, blend: blend);
}

class _ArtPainter extends CustomPainter {""")
replace("""    final steps = (n - 1) * 2;
    final pos = t * steps;
    final step = pos.floor() % steps;
    final f = pos - pos.floor();
    final ascending = step < n - 1;
    final from = ascending ? step : steps - step;
    final to = ascending ? from + 1 : from - 1;
    final blend = f < 0.72 ? 0.0 : Curves.easeInOut.transform(((f - 0.72) / 0.28).clamp(0.0, 1.0));""",
        "    final (:from, :to, :blend) = exerciseArtFrameAt(n, t);")
# A subtle, theme-aware tonal gradient adds depth without outlining or
# recoloring anatomical regions incorrectly. Stable bounds prevent flicker.
replace("    canvas.drawPath(path, Paint()..color = color.withValues(alpha: opacity));",
        """    final shade = Color.lerp(
        color, color.computeLuminance() > 0.4 ? Colors.black : Colors.white, 0.18)!;
    final bounds = art.bounds;
    final paint = Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.linear(bounds.topCenter, bounds.bottomCenter, [
        color.withValues(alpha: opacity),
        shade.withValues(alpha: opacity),
      ]);
    canvas.drawPath(path, paint);""")
# Mix the two silhouettes on an isolated layer so overlapping limbs retain
# their opacity. Stable poses need only one ordinary path draw.
replace("""    _draw(canvas, art.frames[from], 1 - blend);
    if (blend > 0) _draw(canvas, art.frames[to], blend);""", """    if (blend <= 0 || blend >= 1) {
      _draw(canvas, art.frames[blend <= 0 ? from : to], 1);
    } else {
      canvas.saveLayer(b.inflate(1 / scale), Paint());
      _draw(canvas, art.frames[from], 1 - blend);
      _draw(canvas, art.frames[to], blend, additive: true);
      canvas.restore();
    }""")
replace("void _draw(Canvas canvas, Path path, double opacity)",
        "void _draw(Canvas canvas, Path path, double opacity, {bool additive = false})")
replace("    if (opacity <= 0.01) return;", "    if (opacity <= 0) return;")
replace("      ..isAntiAlias = true", "      ..blendMode = additive ? BlendMode.plus : BlendMode.srcOver\n      ..isAntiAlias = true")
p.write_text(s, encoding="utf-8")
target = root / "test/motion_lite_test.dart"
assert not target.exists()
shutil.copyfile(source / "flutter/motion_lite_test.dart", target)
shutil.copyfile(source / "flutter/exercise_motion.dart", p.with_name("exercise_motion.dart"))
p.with_name("motion_samples.dart").write_text(generate(), encoding="utf-8")
print("Exercise motion: continuous demos and centred vector transitions installed.")

# The notes navigation test waits for all tickers to settle. Live bench press
# now starts synchronously and loops indefinitely, even without an asset bundle.
p = root / "test/exercise_notes_test.dart"
s = p.read_text(encoding="utf-8")
replace("""    addNotes(10);
    await tester.pumpWidget(_host(ExerciseDetailScreen.new));""",
        """    addNotes(10);
    // Keep the looping exercise demo still while testing notes navigation.
    await tester.pumpWidget(_host(() => const MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: ExerciseDetailScreen(),
    )));""")
p.write_text(s, encoding="utf-8")
