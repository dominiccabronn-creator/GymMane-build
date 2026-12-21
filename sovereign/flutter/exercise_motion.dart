import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

part 'motion_samples.dart';

bool hasExerciseMotion(String slug) => _motions.containsKey(slug);

/// Longer lowering phase with a brief pause at each reversal.
double exerciseDepth(String slug, double phase) {
  final upFirst = slug == 'deadlift';
  final end = upFirst ? .40 : .54;
  final start = end + .06;
  final t = phase.clamp(0.0, 1.0);
  final x = t <= end ? t / end : ((.94 - t) / (.94 - start)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

class ExerciseMotionPainter extends CustomPainter {
  ExerciseMotionPainter(this.slug, this.colors, this.clock) : super(repaint: clock);

  final String slug;
  final GymColors colors;
  final Animation<double>? clock;

  @override
  bool shouldRepaint(ExerciseMotionPainter old) =>
      old.slug != slug || old.colors != colors || old.clock != clock;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final (move, gear) = _motions[slug]!;
    final samples = _poses[move]!;
    final prone = move == 'push' || move == 'hold';
    final bench = move == 'press';
    final view = switch (move) {
      'hold' => const Rect.fromLTRB(-16, -58, 187, 20),
      'push' => const Rect.fromLTRB(-16, -85, 187, 20),
      'press' => const Rect.fromLTRB(-148, -126, 34, 20),
      'deep' || 'parallel' => const Rect.fromLTRB(-58, -182, 92, 20),
      _ => const Rect.fromLTRB(-66, -182, 86, 20),
    };
    final scale = math.min(size.width / view.width, size.height / view.height);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-view.center.dx, -view.center.dy);

    // Seven xy pairs per sample. Interpolate at display refresh rate.
    const stride = 14;
    final last = samples.length - stride;
    final pos = exerciseDepth(slug, clock?.value ?? 0) * (last ~/ stride);
    final index = pos.floor() * stride;
    final next = math.min(index + stride, last);
    final fraction = pos - pos.floor();
    double at(int i) => samples[index + i] +
        (samples[next + i] - samples[index + i]) * fraction;
    Offset joint(int i) => Offset(at(i * 2), at(i * 2 + 1));
    final ankle = joint(0);
    final knee = joint(1);
    final hip = joint(2);
    final shoulder = joint(3);
    final head = joint(4);
    final elbow = joint(5);
    final hand = joint(6);

    final ink = colors.text;
    final bg = colors.bgRaised2;
    final kit = colors.ember;
    final shade = Color.lerp(bg, ink, .55)!;
    final shorts = Color.lerp(bg, ink, .74)!;
    final brush = Paint();
    void dot(Offset p, double radius, Color c) =>
        canvas.drawCircle(p, radius, brush..color = c);

    // Rounded tapered sections share joint centres, including at full flexion.
    void limb(Offset a, Offset b, double r, double s, Color c) {
      final d = b - a;
      final n = Offset(-d.dy, d.dx) / d.distance;
      final path = Path()..addPolygon([a + n * r, b + n * s, b - n * s, a - n * r], true);
      canvas.drawPath(path, brush..color = c);
      dot(a, r, c);
      dot(b, s, c);
    }

    void beam(double left, double top, double right, double bottom, Color c) {
      final rect = Rect.fromLTRB(left, top, right, bottom);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(2)), brush..color = c);
    }

    beam(view.left + 8, 8, view.right - 8, 9.5, colors.border);
    if (bench) {
      beam(-122, -27, -116, 8, shade);
      beam(-48, -27, -42, 8, shade);
      beam(-138, -32, -31, -25, shorts);
    }

    limb(ankle, knee, 3.8, 6, shade);
    limb(ankle, Offset.lerp(ankle, knee, .66)!, 3.6, 6.4, ink);
    if (prone) {
      limb(ankle, const Offset(5, 4), 5, 4, shorts);
      beam(1, 5, 12, 8, kit);
    } else {
      limb(ankle, const Offset(15, 4), 6, 4, shorts);
      beam(-6, 5, 19, 8, kit);
    }
    limb(knee, hip, 6, 11, ink);
    limb(hip, Offset.lerp(hip, knee, .55)!, 11, 9, shorts);
    limb(hip, shoulder, 8, 11, kit);
    limb(hip, Offset.lerp(hip, shoulder, .16)!, 9, 8, shorts);
    limb(shoulder, head, 5, 4, shade);
    final forward = Offset(shoulder.dy - head.dy, head.dx - shoulder.dx) / 21;
    final crown = (head - shoulder) / 21;
    limb(head + crown * 2, head - crown * 4 + forward * 2, 9, 6, ink);
    dot(head + forward * 8, 2, ink);
    limb(head + crown * 5 - forward * 3, head + crown * 7 + forward * 4, 6, 4, shorts);

    // Separate the near arm from the torso with a narrow edge.
    limb(shoulder, elbow, 8, 5.6, bg);
    limb(elbow, hand, 5.7, 4, bg);
    limb(shoulder, elbow, 6.9, 4.5, ink);
    limb(elbow, hand, 4.6, 3.2, shade);
    dot(hand, 4, ink);
    if (prone) beam(hand.dx - 3, 3, hand.dx + 12, 8, ink);
    if (gear != 'none') {
      final radius = gear == 'bells' ? 8.0 : (move == 'pull' ? 23.0 : 14.0);
      dot(hand, radius + 1, bg);
      dot(hand, radius, shorts);
      dot(hand, radius * .78, shade);
      dot(hand, radius * .66, shorts);
      dot(hand, 3.5, kit);
      dot(hand, 1.6, ink);
    }
    canvas.restore();
  }
}
