import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/polar_analytics.dart';
import '../theme/app_colors.dart';
import 'sovereign_ui.dart';

/// Zone palette aligned with Sovereign's Obsidian theme tokens.
List<Color> sovereignZoneColors(GymColors gc) => [
      gc.textTertiary,
      gc.info.withValues(alpha: 0.75),
      gc.sage,
      gc.accent,
      gc.warn,
      gc.danger,
    ];

/// Full recorded session HR curve with Z1–Z5 background bands and downsampling.
class SovereignHrChart extends StatelessWidget {
  const SovereignHrChart({
    super.key,
    required this.samples,
    required this.hrMax,
    this.config = HeartZoneConfig.standard,
    this.height = 156,
  });

  final List<({int elapsedMs, int bpm})> samples;
  final int hrMax;
  final HeartZoneConfig config;
  final double height;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    return ExcludeSemantics(
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: gc.bgRaised2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: gc.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: _SessionHrPainter(
            samples: samples,
            hrMax: hrMax,
            config: config,
            gc: gc,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _SessionHrPainter extends CustomPainter {
  _SessionHrPainter({
    required this.samples,
    required this.hrMax,
    required this.config,
    required this.gc,
  });

  final List<({int elapsedMs, int bpm})> samples;
  final int hrMax;
  final HeartZoneConfig config;
  final GymColors gc;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2 || size.isEmpty) return;
    final bounds = config.boundaries(hrMax);
    var minBpm = samples.first.bpm;
    var maxBpm = samples.first.bpm;
    for (final s in samples) {
      if (s.bpm < minBpm) minBpm = s.bpm;
      if (s.bpm > maxBpm) maxBpm = s.bpm;
    }
    final lowY = math.max(35, math.min(minBpm - 8, bounds[0] - 5)).toDouble();
    final highY = math.min(250, math.max(maxBpm + 8, bounds[4] + 10)).toDouble();
    final spanY = math.max(10.0, highY - lowY);
    final minT = samples.first.elapsedMs;
    final maxT = samples.last.elapsedMs;
    final spanT = math.max(1, maxT - minT);

    const padL = 8.0, padR = 8.0, padT = 10.0, padB = 10.0;
    final w = math.max(1.0, size.width - padL - padR);
    final h = math.max(1.0, size.height - padT - padB);

    double yOf(double bpm) => padT + h - ((bpm - lowY) / spanY).clamp(0.0, 1.0) * h;
    double xOf(int elapsedMs) => padL + ((elapsedMs - minT) / spanT).clamp(0.0, 1.0) * w;

    // Draw translucent Z1..Z5 horizontal reference bands.
    final zoneColors = sovereignZoneColors(gc);
    final bandEdges = <double>[
      bounds[0].toDouble(),
      bounds[1].toDouble(),
      bounds[2].toDouble(),
      bounds[3].toDouble(),
      bounds[4].toDouble(),
      highY,
    ];
    for (var z = 1; z <= 5; z++) {
      final top = yOf(bandEdges[z]);
      final bottom = yOf(bandEdges[z - 1]);
      if (bottom <= top) continue;
      canvas.drawRect(
        Rect.fromLTRB(padL, top, padL + w, bottom),
        Paint()..color = zoneColors[z].withValues(alpha: 0.08),
      );
      canvas.drawLine(
        Offset(padL, bottom),
        Offset(padL + w, bottom),
        Paint()
          ..color = zoneColors[z].withValues(alpha: 0.22)
          ..strokeWidth = 0.8,
      );
    }

    // Downsample to at most 180 points for smooth O(1) rendering.
    final step = math.max(1, samples.length ~/ 180);
    final path = Path();
    final fill = Path();
    var started = false;
    var lastX = padL;
    var firstX = padL;
    for (var i = 0; i < samples.length; i += step) {
      final s = samples[i];
      final x = xOf(s.elapsedMs);
      final y = yOf(s.bpm.toDouble());
      if (!started) {
        path.moveTo(x, y);
        fill.moveTo(x, padT + h);
        fill.lineTo(x, y);
        firstX = x;
        started = true;
      } else {
        path.lineTo(x, y);
        fill.lineTo(x, y);
      }
      lastX = x;
    }
    if ((samples.length - 1) % step != 0) {
      final last = samples.last;
      final x = xOf(last.elapsedMs);
      final y = yOf(last.bpm.toDouble());
      path.lineTo(x, y);
      fill.lineTo(x, y);
      lastX = x;
    }
    if (started) {
      fill.lineTo(lastX, padT + h);
      fill.lineTo(firstX, padT + h);
      fill.close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              gc.accent.withValues(alpha: 0.28),
              gc.accent.withValues(alpha: 0.02),
            ],
          ).createShader(Rect.fromLTWH(padL, padT, w, h)),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = gc.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_SessionHrPainter old) =>
      old.samples.length != samples.length ||
      old.hrMax != hrMax ||
      old.config.mode != config.mode ||
      old.gc != gc;
}

/// Compact rolling sparkline for live coaching sessions with optional target band.
class SovereignLiveHrSparkline extends StatelessWidget {
  const SovereignLiveHrSparkline({
    super.key,
    required this.values,
    this.targetLow,
    this.targetHigh,
    this.ceiling,
    this.height = 56,
  });

  final List<int> values;
  final int? targetLow;
  final int? targetHigh;
  final int? ceiling;
  final double height;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    return ExcludeSemantics(
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: gc.bgRaised2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: gc.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: _LiveSparkPainter(
            values: values,
            targetLow: targetLow,
            targetHigh: targetHigh,
            ceiling: ceiling,
            gc: gc,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _LiveSparkPainter extends CustomPainter {
  _LiveSparkPainter({
    required this.values,
    required this.targetLow,
    required this.targetHigh,
    required this.ceiling,
    required this.gc,
  });

  final List<int> values;
  final int? targetLow;
  final int? targetHigh;
  final int? ceiling;
  final GymColors gc;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.isEmpty) return;
    var lo = values.first;
    var hi = values.first;
    for (final v in values) {
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
    if (targetLow != null) lo = math.min(lo, targetLow!);
    if (targetHigh != null) hi = math.max(hi, targetHigh!);
    if (ceiling != null) hi = math.max(hi, ceiling!);
    final minY = (lo - 6).toDouble();
    final maxY = (hi + 6).toDouble();
    final spanY = math.max(10.0, maxY - minY);

    const pad = 6.0;
    final w = math.max(1.0, size.width - pad * 2);
    final h = math.max(1.0, size.height - pad * 2);
    double yOf(double v) => pad + h - ((v - minY) / spanY).clamp(0.0, 1.0) * h;

    if (targetLow != null && targetHigh != null && targetHigh! >= targetLow!) {
      canvas.drawRect(
        Rect.fromLTRB(pad, yOf(targetHigh!.toDouble()), pad + w, yOf(targetLow!.toDouble())),
        Paint()..color = gc.sage.withValues(alpha: 0.16),
      );
    }
    if (ceiling != null) {
      final cy = yOf(ceiling!.toDouble());
      canvas.drawLine(
        Offset(pad, cy),
        Offset(pad + w, cy),
        Paint()
          ..color = gc.danger.withValues(alpha: 0.65)
          ..strokeWidth = 1.2,
      );
    }

    final path = Path();
    final denom = math.max(1, values.length - 1);
    for (var i = 0; i < values.length; i++) {
      final x = pad + (i / denom) * w;
      final y = yOf(values[i].toDouble());
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = gc.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LiveSparkPainter old) =>
      old.values.length != values.length ||
      (values.isNotEmpty && old.values.isNotEmpty && old.values.last != values.last) ||
      old.targetLow != targetLow ||
      old.targetHigh != targetHigh ||
      old.gc != gc;
}

/// Horizontal proportional stacked bar for Z0–Z5 durations.
class SovereignZoneBar extends StatelessWidget {
  const SovereignZoneBar({
    super.key,
    required this.zones,
    this.height = 10,
  });

  final List<int> zones;
  final double height;

  @override
  Widget build(BuildContext context) {
    final total = zones.fold<int>(0, (a, b) => a + math.max(0, b));
    if (total <= 0) return const SizedBox.shrink();
    final gc = sovereignColors(context);
    final colors = sovereignZoneColors(gc);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              for (var i = 0; i < math.min(zones.length, colors.length); i++)
                if (zones[i] > 0)
                  Expanded(
                    flex: zones[i],
                    child: Container(color: colors[i]),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact 14-day mini bar strip for daily Cardio Load (TRIMP) or HRV trend.
class SovereignMiniBarStrip extends StatelessWidget {
  const SovereignMiniBarStrip({
    super.key,
    required this.values,
    this.color,
    this.height = 38,
  });

  final List<double> values;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    final gc = sovereignColors(context);
    final barColor = color ?? gc.accent;
    final peak = values.fold<double>(0, (a, b) => math.max(a, b));
    final denom = peak <= 0 ? 1.0 : peak;
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: FractionallySizedBox(
                    heightFactor: values[i] <= 0
                        ? 0.08
                        : (0.14 + 0.86 * (values[i] / denom)).clamp(0.14, 1.0),
                    alignment: Alignment.bottomCenter,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: values[i] <= 0
                            ? gc.border.withValues(alpha: 0.45)
                            : (i == values.length - 1
                                ? barColor
                                : barColor.withValues(alpha: 0.65)),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
