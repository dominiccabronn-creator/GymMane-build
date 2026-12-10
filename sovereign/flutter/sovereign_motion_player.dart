import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_motion_copy.dart';
import '../services/sovereign_motion_engine.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'sovereign_ui.dart';

/// 60 FPS procedural 2D articulated skeleton exercise player (`sovereign_2d_14j`).
///
/// Supports compact auto-play mode (workout session / library thumbnails) and
/// interactive coach mode (Front/Side camera, Play/Pause, 0.5×–1.5× speed,
/// frame scrubber, unilateral L/R mirror, tempo phase & muscle activation HUD).
class SovereignMotionPlayer extends StatefulWidget {
  const SovereignMotionPlayer({
    super.key,
    required this.spec,
    this.height = 210,
    this.radius = 20,
    this.live = false,
    this.bordered = true,
    this.loops,
    this.interactive = false,
    this.prescribedTempo,
    this.initialAngle = MotionAngle.side,
    this.onStageTap,
  });

  final MotionSpec spec;
  final double height;
  final double radius;
  final bool live;
  final bool bordered;
  final int? loops;
  final bool interactive;
  final String? prescribedTempo;
  final MotionAngle initialAngle;
  final VoidCallback? onStageTap;

  @override
  State<SovereignMotionPlayer> createState() => _SovereignMotionPlayerState();
}

class _SovereignMotionPlayerState extends State<SovereignMotionPlayer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const List<double> _speeds = <double>[0.5, 1.0, 1.5];

  late final AnimationController _controller;
  late MotionAngle _angle;
  double _speed = 1.0;
  bool _playing = false;
  bool _rightSide = false;
  bool _reduceMotion = false;
  bool _appPaused = false;
  int _completedLoops = 0;

  MotionTempo get _activeTempo =>
      MotionTempo.parse(widget.prescribedTempo, widget.spec.defaultTempo);

  Duration get _cycleDuration => Duration(
        milliseconds: _activeTempo.cycleMilliseconds(
          widget.spec.kind,
          speed: _speed,
        ),
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _angle = widget.initialAngle;
    _playing = widget.live;
    _controller = AnimationController(vsync: this, duration: _cycleDuration);
    _controller.addStatusListener(_onStatus);
    _syncPlayback();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce != _reduceMotion) {
      _reduceMotion = reduce;
      if (reduce) {
        _controller.stop();
        _controller.value = 0.0;
      } else {
        _syncPlayback();
      }
    }
  }

  @override
  void didUpdateWidget(covariant SovereignMotionPlayer old) {
    super.didUpdateWidget(old);
    final specChanged = old.spec.id != widget.spec.id;
    final tempoChanged = old.prescribedTempo != widget.prescribedTempo;
    final liveChanged = old.live != widget.live;
    if (specChanged) {
      _completedLoops = 0;
      _rightSide = false;
    }
    if (liveChanged) {
      _playing = widget.live;
    }
    if (specChanged || tempoChanged) {
      _controller.duration = _cycleDuration;
      if (_shouldRun) {
        final v = _controller.value;
        _controller.repeat();
        _controller.value = v;
      }
    }
    if (specChanged || liveChanged) {
      _syncPlayback();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final paused = state != AppLifecycleState.resumed;
    if (paused == _appPaused) return;
    _appPaused = paused;
    _syncPlayback();
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (!_shouldRun) return;
    final maxLoops = widget.interactive ? null : widget.loops;
    if (maxLoops != null) {
      _completedLoops++;
      if (_completedLoops >= maxLoops) {
        _controller.value = 0.0;
        return;
      }
    }
    _controller.forward(from: 0.0);
  }

  bool get _shouldRun => _playing && !_reduceMotion && !_appPaused;

  void _syncPlayback() {
    _controller.duration = _cycleDuration;
    if (_shouldRun) {
      if (!widget.interactive && widget.loops != null) {
        if (_completedLoops < widget.loops! && !_controller.isAnimating) {
          _controller.forward(from: _controller.value >= 0.999 ? 0.0 : _controller.value);
        }
      } else if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
    }
  }

  void _togglePlay() {
    HapticFeedback.selectionClick();
    setState(() {
      _playing = !_playing;
      if (_playing) _completedLoops = 0;
    });
    _syncPlayback();
  }

  void _setAngle(MotionAngle next) {
    if (_angle == next) return;
    HapticFeedback.selectionClick();
    setState(() => _angle = next);
  }

  void _setSpeed(double next) {
    if (_speed == next) return;
    HapticFeedback.selectionClick();
    final v = _controller.value;
    setState(() => _speed = next);
    _controller.duration = _cycleDuration;
    if (_shouldRun) {
      _controller.repeat();
      _controller.value = v;
    }
  }

  void _setSide(bool rightSide) {
    if (_rightSide == rightSide) return;
    HapticFeedback.selectionClick();
    setState(() {
      _rightSide = rightSide;
      if (_angle == MotionAngle.side) {
        _angle = MotionAngle.front;
      }
    });
  }

  void _onScrub(double value) {
    if (_playing) {
      setState(() => _playing = false);
      _controller.stop();
    }
    _controller.value = value.clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SovereignLocaleBuilder(
      builder: (context) {
        final gc = sovereignColors(context);
        final tempo = _activeTempo;
        final stage = _buildStage(gc, tempo);

        if (!widget.interactive) {
          return stage;
        }

        return Container(
          decoration: BoxDecoration(
            color: gc.bgRaised,
            borderRadius: BorderRadius.circular(widget.radius),
            border: widget.bordered ? Border.all(color: gc.border) : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              stage,
              _buildControlDock(gc, tempo),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStage(GymColors gc, MotionTempo tempo) {
    final stageRadius = widget.interactive
        ? BorderRadius.vertical(top: Radius.circular(widget.radius))
        : BorderRadius.circular(widget.radius);
    final showCompactTempo = !widget.interactive &&
        widget.prescribedTempo != null &&
        widget.height >= 120;

    Widget canvasStack = Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final eval = widget.spec.evaluate(
                _controller.value,
                tempoOverride: tempo,
              );
              final pose = widget.spec.poseAt(
                _angle,
                _controller.value,
                tempoOverride: tempo,
                rightSide: _rightSide,
              );
              return CustomPaint(
                painter: _SovereignMotionPainter(
                  spec: widget.spec,
                  angle: _angle,
                  pose: pose,
                  eval: eval,
                  gc: gc,
                  rightSide: _rightSide,
                ),
                size: Size.infinite,
              );
            },
          ),
        ),
        if (widget.interactive || showCompactTempo)
          Positioned(
            left: 10,
            bottom: 10,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final eval = widget.spec.evaluate(
                    _controller.value,
                    tempoOverride: tempo,
                  );
                  final label = _reduceMotion
                      ? SovereignMotionCopy.reducedMotionBadge
                      : widget.interactive
                          ? '${SovereignMotionCopy.phaseLabel(eval.phase)} · ${SovereignMotionCopy.tempoChip(tempo.code)}'
                          : SovereignMotionCopy.tempoChip(tempo.code);
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: gc.bg.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: gc.border.withValues(alpha: 0.75),
                      ),
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sovereignNumStyle(
                        11,
                        weight: FontWeight.w700,
                        color: gc.text,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );

    if (widget.onStageTap != null) {
      canvasStack = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onStageTap,
        child: canvasStack,
      );
    }

    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: gc.bgRaised2,
        borderRadius: stageRadius,
        border: !widget.interactive && widget.bordered
            ? Border.all(color: gc.border)
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: canvasStack,
    );
  }

  Widget _buildControlDock(GymColors gc, MotionTempo tempo) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: gc.bgRaised,
        border: Border(top: BorderSide(color: gc.border.withValues(alpha: 0.7))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final progress = _controller.value.clamp(0.0, 1.0);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    slider: true,
                    label: SovereignMotionCopy.scrubLabel,
                    value: '${(progress * 100).round()}%',
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: gc.accent,
                        inactiveTrackColor: gc.border,
                        thumbColor: gc.accent,
                        overlayColor: gc.accent.withValues(alpha: 0.16),
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 7,
                        ),
                      ),
                      child: Slider(
                        key: const Key('sovereign_motion_scrubber'),
                        value: progress,
                        onChanged: _onScrub,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          SovereignMotionCopy.startMark,
                          style: AppTheme.f(
                            10.5,
                            weight: FontWeight.w600,
                            color: gc.textTertiary,
                          ),
                        ),
                        Text(
                          SovereignMotionCopy.peakMark,
                          style: AppTheme.f(
                            10.5,
                            weight: FontWeight.w600,
                            color: gc.textTertiary,
                          ),
                        ),
                        Text(
                          SovereignMotionCopy.endMark,
                          style: AppTheme.f(
                            10.5,
                            weight: FontWeight.w600,
                            color: gc.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _MotionChipButton(
                key: const Key('sovereign_motion_play_pause'),
                icon: _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                label: _playing
                    ? SovereignMotionCopy.pause
                    : SovereignMotionCopy.play,
                selected: _playing,
                accent: gc.accent,
                onTap: _togglePlay,
              ),
              _MotionChipButton(
                key: const Key('sovereign_motion_angle_side'),
                label: SovereignMotionCopy.angleSide,
                selected: _angle == MotionAngle.side,
                accent: gc.accent,
                onTap: () => _setAngle(MotionAngle.side),
              ),
              _MotionChipButton(
                key: const Key('sovereign_motion_angle_front'),
                label: SovereignMotionCopy.angleFront,
                selected: _angle == MotionAngle.front,
                accent: gc.accent,
                onTap: () => _setAngle(MotionAngle.front),
              ),
              for (final s in _speeds)
                _MotionChipButton(
                  key: Key('sovereign_motion_speed_${s.toStringAsFixed(1)}'),
                  label: SovereignMotionCopy.speedLabel(s),
                  selected: (_speed - s).abs() < 0.01,
                  accent: gc.accent,
                  onTap: () => _setSpeed(s),
                ),
              if (widget.spec.unilateral) ...[
                _MotionChipButton(
                  key: const Key('sovereign_motion_side_left'),
                  label: SovereignMotionCopy.leftSide,
                  selected: !_rightSide,
                  accent: gc.sage,
                  onTap: () => _setSide(false),
                ),
                _MotionChipButton(
                  key: const Key('sovereign_motion_side_right'),
                  label: SovereignMotionCopy.rightSide,
                  selected: _rightSide,
                  accent: gc.sage,
                  onTap: () => _setSide(true),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final m in widget.spec.primaryMuscles)
                _MusclePill(
                  label: SovereignMotionCopy.muscleName(m),
                  color: gc.danger,
                  primary: true,
                ),
              for (final m in widget.spec.secondaryMuscles)
                _MusclePill(
                  label: SovereignMotionCopy.muscleName(m),
                  color: gc.warn,
                  primary: false,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MotionChipButton extends StatelessWidget {
  const _MotionChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    final bg = selected ? accent.withValues(alpha: 0.2) : gc.bgRaised2;
    final fg = selected ? accent : gc.textSecondary;
    final border = selected ? accent : gc.border;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sovereignNumStyle(
                        12,
                        weight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MusclePill extends StatelessWidget {
  const _MusclePill({
    required this.label,
    required this.color,
    required this.primary,
  });

  final String label;
  final Color color;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: primary ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: color.withValues(alpha: primary ? 0.5 : 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.f(
                11,
                weight: primary ? FontWeight.w700 : FontWeight.w600,
                color: primary ? gc.text : gc.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SovereignMotionPainter extends CustomPainter {
  const _SovereignMotionPainter({
    required this.spec,
    required this.angle,
    required this.pose,
    required this.eval,
    required this.gc,
    required this.rightSide,
  });

  final MotionSpec spec;
  final MotionAngle angle;
  final RigPose pose;
  final MotionEvaluation eval;
  final GymColors gc;
  final bool rightSide;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Fit a square normalized studio stage centered inside any aspect ratio.
    final stageSide = math.min(size.width, size.height);
    final ox = (size.width - stageSide) * 0.5;
    final oy = (size.height - stageSide) * 0.5;
    Offset pt(RigPt p) => Offset(ox + p.x * stageSide, oy + p.y * stageSide);
    Offset xy(double x, double y) => Offset(ox + x * stageSide, oy + y * stageSide);
    double u(double v) => v * stageSide;

    final isFront = angle == MotionAngle.front;
    final angleSpec = spec.angle(angle);
    final prop = angleSpec.prop;

    // 1. Studio floor & subtle horizon grid.
    final floorY = oy + 0.895 * stageSide;
    final gridPaint = Paint()
      ..color = gc.border.withValues(alpha: 0.45)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(12, floorY), Offset(size.width - 12, floorY), gridPaint);

    final tickPaint = Paint()
      ..color = gc.border.withValues(alpha: 0.22)
      ..strokeWidth = 1.0;
    for (var i = 1; i <= 5; i++) {
      final tx = ox + (i / 6.0) * stageSide;
      canvas.drawLine(Offset(tx, floorY - 3), Offset(tx, floorY + 3), tickPaint);
    }

    // 2. Back-layer equipment props.
    _drawPropBack(canvas, prop, isFront, pt, xy, u);

    // 3. Articulated 14-joint skeleton.
    final head = pt(pose.head);
    final neck = pt(pose.neck);
    final shL = pt(pose.shL);
    final shR = pt(pose.shR);
    final elL = pt(pose.elL);
    final elR = pt(pose.elR);
    final wrL = pt(pose.wrL);
    final wrR = pt(pose.wrR);
    final hipL = pt(pose.hipL);
    final hipR = pt(pose.hipR);
    final knL = pt(pose.knL);
    final knR = pt(pose.knR);
    final anL = pt(pose.anL);
    final anR = pt(pose.anR);

    final bodyPrimary = gc.text;
    final bodyFar = gc.text.withValues(alpha: 0.48);
    final limbW = u(0.038).clamp(3.0, 12.0);
    final forearmW = u(0.030).clamp(2.4, 9.5);
    final shinW = u(0.032).clamp(2.6, 10.0);

    // Draw far limbs first in side view so near limbs read cleanly in front.
    if (!isFront) {
      _drawLimb(canvas, hipR, knR, bodyFar, limbW);
      _drawLimb(canvas, knR, anR, bodyFar, shinW);
      _drawLimb(canvas, shR, elR, bodyFar, limbW * 0.9);
      _drawLimb(canvas, elR, wrR, bodyFar, forearmW);
    }

    // Torso capsule / tapered silhouette.
    _drawTorso(canvas, neck, shL, shR, hipL, hipR, isFront, bodyPrimary, u);

    // Muscle activation glow layer (secondary first, primary on top).
    for (final m in spec.secondaryMuscles) {
      _drawMuscleGlow(
        canvas,
        m,
        gc.warn,
        0.22 + 0.18 * eval.tension,
        isFront,
        pt,
        u,
      );
    }
    for (final m in spec.primaryMuscles) {
      _drawMuscleGlow(
        canvas,
        m,
        gc.danger,
        0.34 + 0.34 * eval.tension,
        isFront,
        pt,
        u,
      );
    }

    // Near limbs (or both symmetrical limbs in front view).
    _drawLimb(canvas, hipL, knL, bodyPrimary, limbW);
    _drawLimb(canvas, knL, anL, bodyPrimary, shinW);
    if (isFront) {
      _drawLimb(canvas, hipR, knR, bodyPrimary, limbW);
      _drawLimb(canvas, knR, anR, bodyPrimary, shinW);
    }

    _drawLimb(canvas, shL, elL, bodyPrimary, limbW * 0.9);
    _drawLimb(canvas, elL, wrL, bodyPrimary, forearmW);
    if (isFront) {
      _drawLimb(canvas, shR, elR, bodyPrimary, limbW * 0.9);
      _drawLimb(canvas, elR, wrR, bodyPrimary, forearmW);
    }

    // Neck + head.
    _drawLimb(canvas, neck, head, bodyPrimary, u(0.022).clamp(2.0, 7.0));
    canvas.drawCircle(
      head,
      u(0.044).clamp(4.0, 14.0),
      Paint()..color = bodyPrimary,
    );

    // Subtle articulated joint pins.
    final pinFill = Paint()..color = gc.bgRaised2;
    final pinRing = Paint()
      ..color = gc.accent.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = u(0.006).clamp(0.8, 2.0);
    final pinR = u(0.011).clamp(1.4, 3.6);
    for (final j in <Offset>[shL, elL, hipL, knL, if (isFront) ...[shR, elR, hipR, knR]]) {
      canvas.drawCircle(j, pinR, pinFill);
      canvas.drawCircle(j, pinR, pinRing);
    }

    // 4. Front-layer equipment props (bars, plates, dumbbells, cables, pedals).
    _drawPropFront(canvas, prop, isFront, pt, xy, u);
  }

  void _drawTorso(
    Canvas canvas,
    Offset neck,
    Offset shL,
    Offset shR,
    Offset hipL,
    Offset hipR,
    bool isFront,
    Color color,
    double Function(double) u,
  ) {
    if (isFront) {
      final path = Path()
        ..moveTo(shL.dx, shL.dy)
        ..lineTo(shR.dx, shR.dy)
        ..lineTo(hipR.dx, hipR.dy)
        ..lineTo(hipL.dx, hipL.dy)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.92)
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = u(0.026).clamp(2.5, 9.0)
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      final hipMid = Offset((hipL.dx + hipR.dx) * 0.5, (hipL.dy + hipR.dy) * 0.5);
      final shMid = Offset((shL.dx + shR.dx) * 0.5, (shL.dy + shR.dy) * 0.5);
      _drawLimb(canvas, shMid, hipMid, color, u(0.068).clamp(5.5, 22.0));
      _drawLimb(canvas, neck, shMid, color, u(0.036).clamp(3.0, 12.0));
    }
  }

  void _drawLimb(Canvas canvas, Offset a, Offset b, Color color, double width) {
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawGlowBlob(Canvas canvas, Offset center, double rx, double ry, Color color, double alpha) {
    final outer = Rect.fromCenter(center: center, width: rx * 2.4, height: ry * 2.4);
    final inner = Rect.fromCenter(center: center, width: rx * 1.35, height: ry * 1.35);
    canvas.drawOval(outer, Paint()..color = color.withValues(alpha: alpha * 0.42));
    canvas.drawOval(inner, Paint()..color = color.withValues(alpha: alpha * 0.85));
  }

  void _drawSegmentGlow(Canvas canvas, Offset a, Offset b, double width, Color color, double alpha) {
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = color.withValues(alpha: alpha * 0.42)
        ..strokeWidth = width * 1.8
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = color.withValues(alpha: alpha * 0.85)
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawMuscleGlow(
    Canvas canvas,
    String muscle,
    Color color,
    double alpha,
    bool isFront,
    Offset Function(RigPt) pt,
    double Function(double) u,
  ) {
    final shL = pt(pose.shL);
    final shR = pt(pose.shR);
    final elL = pt(pose.elL);
    final elR = pt(pose.elR);
    final wrL = pt(pose.wrL);
    final wrR = pt(pose.wrR);
    final hipL = pt(pose.hipL);
    final hipR = pt(pose.hipR);
    final knL = pt(pose.knL);
    final knR = pt(pose.knR);
    final anL = pt(pose.anL);
    final anR = pt(pose.anR);
    final neck = pt(pose.neck);
    final shMid = Offset.lerp(shL, shR, 0.5)!;
    final hipMid = Offset.lerp(hipL, hipR, 0.5)!;
    final w = u(0.036).clamp(3.0, 12.0);

    switch (muscle) {
      case 'chest':
        final c = Offset.lerp(shMid, hipMid, 0.28)!;
        _drawGlowBlob(canvas, c, u(isFront ? 0.068 : 0.042), u(0.036), color, alpha);
      case 'back':
        final c = Offset.lerp(shMid, hipMid, 0.36)!;
        _drawGlowBlob(canvas, c, u(isFront ? 0.072 : 0.045), u(0.055), color, alpha);
      case 'trapezius':
        final c = Offset.lerp(neck, shMid, 0.6)!;
        _drawGlowBlob(canvas, c, u(isFront ? 0.065 : 0.035), u(0.028), color, alpha);
      case 'shoulders':
        _drawGlowBlob(canvas, shL, u(0.032), u(0.032), color, alpha);
        if (isFront) _drawGlowBlob(canvas, shR, u(0.032), u(0.032), color, alpha);
      case 'biceps':
      case 'triceps':
        _drawSegmentGlow(canvas, shL, elL, w, color, alpha);
        if (isFront) _drawSegmentGlow(canvas, shR, elR, w, color, alpha);
      case 'forearm':
        _drawSegmentGlow(canvas, elL, wrL, w * 0.85, color, alpha);
        if (isFront) _drawSegmentGlow(canvas, elR, wrR, w * 0.85, color, alpha);
      case 'abdomen':
        final c = Offset.lerp(shMid, hipMid, 0.65)!;
        _drawGlowBlob(canvas, c, u(isFront ? 0.046 : 0.038), u(0.048), color, alpha);
      case 'lowerback':
        final c = Offset.lerp(shMid, hipMid, 0.78)!;
        _drawGlowBlob(canvas, c, u(0.042), u(0.036), color, alpha);
      case 'glutes':
        _drawGlowBlob(canvas, hipMid, u(isFront ? 0.065 : 0.046), u(0.040), color, alpha);
      case 'quads':
      case 'hamstrings':
        _drawSegmentGlow(canvas, hipL, knL, w * 1.05, color, alpha);
        if (isFront) _drawSegmentGlow(canvas, hipR, knR, w * 1.05, color, alpha);
      case 'calves':
        _drawSegmentGlow(canvas, knL, anL, w * 0.9, color, alpha);
        if (isFront) _drawSegmentGlow(canvas, knR, anR, w * 0.9, color, alpha);
    }
  }

  void _drawPropBack(
    Canvas canvas,
    MotionProp prop,
    bool isFront,
    Offset Function(RigPt) pt,
    Offset Function(double, double) xy,
    double Function(double) u,
  ) {
    final metal = Paint()
      ..color = gc.textTertiary.withValues(alpha: 0.55)
      ..strokeWidth = u(0.018).clamp(2.0, 6.0)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final pad = Paint()
      ..color = gc.border.withValues(alpha: 0.9)
      ..strokeWidth = u(0.030).clamp(3.0, 9.0)
      ..strokeCap = StrokeCap.round;

    switch (prop) {
      case MotionProp.flatBenchBarbell:
      case MotionProp.flatBenchDumbbells:
        if (!isFront) {
          canvas.drawLine(xy(0.22, 0.67), xy(0.67, 0.67), pad);
          canvas.drawLine(xy(0.28, 0.68), xy(0.28, 0.89), metal);
          canvas.drawLine(xy(0.60, 0.68), xy(0.60, 0.89), metal);
        } else {
          canvas.drawLine(xy(0.41, 0.65), xy(0.59, 0.65), pad);
          canvas.drawLine(xy(0.50, 0.66), xy(0.50, 0.89), metal);
        }
      case MotionProp.inclineBenchBarbell:
        if (!isFront) {
          canvas.drawLine(xy(0.26, 0.43), xy(0.54, 0.70), pad);
          canvas.drawLine(xy(0.54, 0.70), xy(0.67, 0.70), pad);
          canvas.drawLine(xy(0.35, 0.53), xy(0.35, 0.89), metal);
          canvas.drawLine(xy(0.61, 0.71), xy(0.61, 0.89), metal);
        } else {
          canvas.drawLine(xy(0.42, 0.44), xy(0.42, 0.72), metal);
          canvas.drawLine(xy(0.58, 0.44), xy(0.58, 0.72), metal);
          canvas.drawLine(xy(0.42, 0.72), xy(0.58, 0.72), pad);
        }
      case MotionProp.floorMat:
        canvas.drawLine(xy(0.12, 0.885), xy(0.90, 0.885), pad);
      case MotionProp.latPulldown:
        if (!isFront) {
          canvas.drawLine(xy(0.38, 0.08), xy(0.38, 0.89), metal);
          canvas.drawLine(xy(0.38, 0.08), xy(0.50, 0.08), metal);
          canvas.drawLine(xy(0.41, 0.72), xy(0.59, 0.72), pad);
          canvas.drawLine(xy(0.50, 0.73), xy(0.50, 0.89), metal);
        } else {
          canvas.drawLine(xy(0.22, 0.08), xy(0.78, 0.08), metal);
          canvas.drawLine(xy(0.22, 0.08), xy(0.22, 0.89), metal);
          canvas.drawLine(xy(0.78, 0.08), xy(0.78, 0.89), metal);
          canvas.drawLine(xy(0.41, 0.72), xy(0.59, 0.72), pad);
        }
      case MotionProp.pullupBar:
        canvas.drawLine(xy(0.20, 0.13), xy(0.80, 0.13), metal);
        canvas.drawLine(xy(0.20, 0.13), xy(0.20, 0.89), metal);
        canvas.drawLine(xy(0.80, 0.13), xy(0.80, 0.89), metal);
      case MotionProp.seatedCableRow:
        if (!isFront) {
          canvas.drawLine(xy(0.20, 0.25), xy(0.20, 0.89), metal);
          canvas.drawLine(xy(0.48, 0.74), xy(0.75, 0.74), pad);
          canvas.drawLine(xy(0.28, 0.70), xy(0.28, 0.89), metal);
        } else {
          canvas.drawLine(xy(0.42, 0.72), xy(0.58, 0.72), pad);
        }
      case MotionProp.cablePushdown:
        if (!isFront) {
          canvas.drawLine(xy(0.30, 0.10), xy(0.30, 0.89), metal);
          canvas.drawLine(xy(0.30, 0.12), xy(0.45, 0.12), metal);
        } else {
          canvas.drawLine(xy(0.50, 0.08), xy(0.50, 0.20), metal);
        }
      case MotionProp.legPressMachine:
        if (!isFront) {
          canvas.drawLine(xy(0.22, 0.57), xy(0.47, 0.78), pad);
          canvas.drawLine(xy(0.48, 0.78), xy(0.82, 0.34), metal);
          canvas.drawLine(xy(0.34, 0.70), xy(0.34, 0.89), metal);
          canvas.drawLine(xy(0.76, 0.42), xy(0.76, 0.89), metal);
        } else {
          canvas.drawLine(xy(0.34, 0.26), xy(0.34, 0.89), metal);
          canvas.drawLine(xy(0.66, 0.26), xy(0.66, 0.89), metal);
        }
      case MotionProp.legExtensionMachine:
      case MotionProp.seatedLegCurlMachine:
        if (!isFront) {
          canvas.drawLine(xy(0.33, 0.38), xy(0.38, 0.67), pad);
          canvas.drawLine(xy(0.38, 0.68), xy(0.61, 0.68), pad);
          canvas.drawLine(xy(0.44, 0.69), xy(0.44, 0.89), metal);
        } else {
          canvas.drawLine(xy(0.39, 0.68), xy(0.61, 0.68), pad);
        }
      case MotionProp.hipThrustBench:
        if (!isFront) {
          canvas.drawLine(xy(0.16, 0.59), xy(0.37, 0.59), pad);
          canvas.drawLine(xy(0.20, 0.60), xy(0.20, 0.89), metal);
          canvas.drawLine(xy(0.34, 0.60), xy(0.34, 0.89), metal);
        } else {
          canvas.drawLine(xy(0.30, 0.56), xy(0.70, 0.56), pad);
        }
      case MotionProp.splitSquatBench:
        if (!isFront) {
          canvas.drawLine(xy(0.68, 0.68), xy(0.88, 0.68), pad);
          canvas.drawLine(xy(0.72, 0.69), xy(0.72, 0.89), metal);
          canvas.drawLine(xy(0.84, 0.69), xy(0.84, 0.89), metal);
        }
      case MotionProp.calfRaiseBlock:
        canvas.drawRect(
          Rect.fromPoints(xy(0.42, 0.855), xy(0.58, 0.895)),
          Paint()..color = gc.border,
        );
      case MotionProp.treadmill:
        canvas.drawLine(xy(0.18, 0.86), xy(0.76, 0.86), pad);
        if (!isFront) {
          canvas.drawLine(xy(0.73, 0.86), xy(0.79, 0.44), metal);
          canvas.drawLine(xy(0.74, 0.44), xy(0.84, 0.42), pad);
        }
        // Animated belt ticks driven by cycleProgress.
        final phase = eval.cycleProgress;
        for (var i = 0; i < 6; i++) {
          final frac = ((i / 6.0) - phase) % 1.0;
          final f = frac < 0 ? frac + 1.0 : frac;
          final bx = 0.20 + f * 0.54;
          canvas.drawLine(
            xy(bx, 0.855),
            xy(bx, 0.875),
            Paint()
              ..color = gc.accent.withValues(alpha: 0.55)
              ..strokeWidth = 2.0,
          );
        }
      case MotionProp.stationaryBike:
        if (!isFront) {
          // Saddle post, main frame, handlebar post, flywheel.
          canvas.drawLine(xy(0.41, 0.59), xy(0.44, 0.86), metal);
          canvas.drawLine(xy(0.37, 0.58), xy(0.45, 0.58), pad);
          canvas.drawLine(xy(0.44, 0.77), xy(0.74, 0.77), metal);
          canvas.drawLine(xy(0.74, 0.77), xy(0.72, 0.39), metal);
          canvas.drawLine(xy(0.68, 0.38), xy(0.77, 0.38), pad);
          canvas.drawCircle(
            xy(0.76, 0.77),
            u(0.10),
            Paint()
              ..color = gc.border.withValues(alpha: 0.7)
              ..style = PaintingStyle.stroke
              ..strokeWidth = u(0.020).clamp(2.0, 6.0),
          );
        } else {
          canvas.drawLine(xy(0.39, 0.40), xy(0.61, 0.40), pad);
          canvas.drawLine(xy(0.50, 0.40), xy(0.50, 0.88), metal);
        }
      case MotionProp.squatBarbell:
      case MotionProp.deadliftBarbell:
      case MotionProp.rdlBarbell:
      case MotionProp.bentRowBarbell:
      case MotionProp.dumbbells:
      case MotionProp.kettlebells:
        break;
    }
  }

  void _drawPropFront(
    Canvas canvas,
    MotionProp prop,
    bool isFront,
    Offset Function(RigPt) pt,
    Offset Function(double, double) xy,
    double Function(double) u,
  ) {
    final wrL = pt(pose.wrL);
    final wrR = pt(pose.wrR);
    final barPaint = Paint()
      ..color = gc.accent
      ..strokeWidth = u(0.015).clamp(2.0, 5.0)
      ..strokeCap = StrokeCap.round;
    final plateFill = Paint()..color = gc.accent.withValues(alpha: 0.28);
    final plateEdge = Paint()
      ..color = gc.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = u(0.010).clamp(1.4, 3.0);
    final cablePaint = Paint()
      ..color = gc.accent.withValues(alpha: 0.8)
      ..strokeWidth = u(0.008).clamp(1.2, 2.5);

    void drawBarbell(Offset left, Offset right) {
      if (isFront) {
        final extL = Offset(left.dx - u(0.12), left.dy);
        final extR = Offset(right.dx + u(0.12), right.dy);
        canvas.drawLine(extL, extR, barPaint);
        final pw = u(0.022);
        final ph = u(0.095);
        for (final px in <double>[extL.dx + u(0.025), extR.dx - u(0.025)]) {
          final r = Rect.fromCenter(
            center: Offset(px, left.dy),
            width: pw,
            height: ph,
          );
          canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), plateFill);
          canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), plateEdge);
        }
      } else {
        final mid = Offset.lerp(left, right, 0.5)!;
        canvas.drawCircle(mid, u(0.052), plateFill);
        canvas.drawCircle(mid, u(0.052), plateEdge);
        canvas.drawCircle(mid, u(0.014), Paint()..color = gc.accent);
      }
    }

    void drawDumbbell(Offset wrist) {
      final r = Rect.fromCenter(center: wrist, width: u(0.072), height: u(0.026));
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), plateFill);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), plateEdge);
    }

    switch (prop) {
      case MotionProp.flatBenchBarbell:
      case MotionProp.inclineBenchBarbell:
      case MotionProp.squatBarbell:
      case MotionProp.deadliftBarbell:
      case MotionProp.rdlBarbell:
      case MotionProp.bentRowBarbell:
      case MotionProp.calfRaiseBlock:
        final angleSpec = spec.angle(angle);
        if (!isFront) {
          final startMid = Offset.lerp(
            pt(angleSpec.start.wrL),
            pt(angleSpec.start.wrR),
            0.5,
          )!;
          final endMid = Offset.lerp(
            pt(angleSpec.end.wrL),
            pt(angleSpec.end.wrR),
            0.5,
          )!;
          canvas.drawLine(
            startMid,
            endMid,
            Paint()
              ..color = gc.accent.withValues(alpha: 0.25)
              ..strokeWidth = 1.5,
          );
        }
        drawBarbell(wrL, wrR);
      case MotionProp.hipThrustBench:
        final hipL = pt(pose.hipL);
        final hipR = pt(pose.hipR);
        drawBarbell(hipL, hipR);
      case MotionProp.flatBenchDumbbells:
      case MotionProp.dumbbells:
      case MotionProp.splitSquatBench:
        drawDumbbell(wrL);
        if (isFront) drawDumbbell(wrR);
      case MotionProp.kettlebells:
        for (final w in <Offset>[wrL, if (isFront) wrR]) {
          final bell = Offset(w.dx, w.dy + u(0.042));
          canvas.drawCircle(bell, u(0.032), plateFill);
          canvas.drawCircle(bell, u(0.032), plateEdge);
          canvas.drawLine(w, Offset(bell.dx, bell.dy - u(0.03)), barPaint);
        }
      case MotionProp.latPulldown:
        final topAnchor = isFront ? xy(0.50, 0.08) : xy(0.45, 0.08);
        final barMid = Offset.lerp(wrL, wrR, 0.5)!;
        canvas.drawLine(topAnchor, barMid, cablePaint);
        canvas.drawLine(
          isFront ? Offset(wrL.dx - u(0.04), wrL.dy) : Offset(wrL.dx - u(0.03), wrL.dy),
          isFront ? Offset(wrR.dx + u(0.04), wrR.dy) : Offset(wrR.dx + u(0.03), wrR.dy),
          barPaint,
        );
      case MotionProp.seatedCableRow:
        final anchor = isFront ? xy(0.50, 0.56) : xy(0.20, 0.55);
        final mid = Offset.lerp(wrL, wrR, 0.5)!;
        canvas.drawLine(anchor, mid, cablePaint);
        canvas.drawCircle(mid, u(0.018), Paint()..color = gc.accent);
      case MotionProp.cablePushdown:
        final anchor = isFront ? xy(0.50, 0.10) : xy(0.44, 0.12);
        final mid = Offset.lerp(wrL, wrR, 0.5)!;
        canvas.drawLine(anchor, mid, cablePaint);
        canvas.drawLine(wrL, wrR, barPaint);
      case MotionProp.legPressMachine:
        final anL = pt(pose.anL);
        final anR = pt(pose.anR);
        if (!isFront) {
          canvas.drawLine(
            Offset(anL.dx - u(0.04), anL.dy - u(0.08)),
            Offset(anL.dx + u(0.04), anL.dy + u(0.08)),
            barPaint,
          );
        } else {
          canvas.drawLine(
            Offset(anL.dx - u(0.06), anL.dy),
            Offset(anR.dx + u(0.06), anR.dy),
            barPaint,
          );
        }
      case MotionProp.legExtensionMachine:
      case MotionProp.seatedLegCurlMachine:
        final anL = pt(pose.anL);
        final anR = pt(pose.anR);
        final knL = pt(pose.knL);
        canvas.drawLine(knL, anL, cablePaint);
        canvas.drawCircle(anL, u(0.024), plateFill);
        canvas.drawCircle(anL, u(0.024), plateEdge);
        if (isFront) {
          canvas.drawCircle(anR, u(0.024), plateFill);
          canvas.drawCircle(anR, u(0.024), plateEdge);
        }
      case MotionProp.stationaryBike:
        if (!isFront) {
          final hub = xy(0.63, 0.77);
          final anL = pt(pose.anL);
          final anR = pt(pose.anR);
          canvas.drawLine(hub, anR, cablePaint);
          canvas.drawLine(hub, anL, barPaint);
          canvas.drawCircle(hub, u(0.022), Paint()..color = gc.accent);
        }
      case MotionProp.floorMat:
      case MotionProp.pullupBar:
      case MotionProp.treadmill:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _SovereignMotionPainter old) =>
      old.spec.id != spec.id ||
      old.angle != angle ||
      old.rightSide != rightSide ||
      old.eval.cycleProgress != eval.cycleProgress ||
      old.gc != gc;
}
