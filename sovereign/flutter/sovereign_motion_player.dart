import 'dart:math' as math;
import 'dart:ui' as ui;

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
  static const int _defaultLoops = 6;

  late final AnimationController _controller;
  late MotionAngle _angle;
  double _speed = 1.0;
  bool _playing = false;
  bool _rightSide = false;
  bool _reduceMotion = false;
  bool _appPaused = false;
  int _completedLoops = 0;

  int get _maxLoops => widget.loops ?? _defaultLoops;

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
      if (_playing) _completedLoops = 0;
    }
    if (specChanged || tempoChanged) {
      _controller.duration = _cycleDuration;
      if (_shouldRun && _completedLoops < _maxLoops) {
        final v = _controller.value;
        _controller.forward(from: v >= 0.999 ? 0.0 : v);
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
    _completedLoops++;
    if (_completedLoops >= _maxLoops) {
      _controller.value = 0.0;
      if (mounted) {
        setState(() => _playing = false);
      } else {
        _playing = false;
      }
      return;
    }
    _controller.forward(from: 0.0);
  }

  bool get _shouldRun => _playing && !_reduceMotion && !_appPaused;

  void _syncPlayback() {
    _controller.duration = _cycleDuration;
    if (_shouldRun && _completedLoops < _maxLoops) {
      if (!_controller.isAnimating) {
        _controller.forward(
          from: _controller.value >= 0.999 ? 0.0 : _controller.value,
        );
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
    if (_shouldRun && _completedLoops < _maxLoops) {
      _controller.forward(from: v >= 0.999 ? 0.0 : v);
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
    final isDark = gc.bgRaised2.computeLuminance() < 0.35;

    // 1. Studio radial lighting, subtle architectural grid & floor plane.
    _drawStudioBackdrop(canvas, size, ox, oy, stageSide, isDark);

    // 2. Back-layer equipment props.
    _drawPropBack(canvas, prop, isFront, pt, xy, u, isDark);

    // 3. Articulated 14-joint anatomical figure.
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

    final bodyHi = isDark
        ? Color.lerp(gc.text, Colors.white, 0.25)!
        : Color.lerp(gc.text, Colors.white, 0.35)!;
    final bodyMid = isDark
        ? Color.lerp(gc.text, gc.bgRaised2, 0.16)!
        : Color.lerp(gc.text, gc.bgRaised2, 0.10)!;
    final bodyShade = isDark
        ? Color.lerp(gc.text, gc.bg, 0.42)!
        : Color.lerp(gc.text, gc.bg, 0.28)!;
    final outline = isDark
        ? gc.bg.withValues(alpha: 0.72)
        : gc.text.withValues(alpha: 0.42);
    final farHi = bodyMid.withValues(alpha: 0.56);
    final farShade = bodyShade.withValues(alpha: 0.50);
    final farOutline = outline.withValues(alpha: 0.45);
    final facingRight = _inferFacingRight(head, neck, shL, wrL, hipL, knL, anL, isFront);

    // Ground contact shadow beneath feet/bench.
    final floorY = oy + 0.895 * stageSide;
    final shadowCenterX = (anL.dx + anR.dx + hipL.dx + hipR.dx) * 0.25;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(shadowCenterX, floorY + u(0.004)),
        width: u(isFront ? 0.34 : 0.44),
        height: u(0.026),
      ),
      Paint()..color = Colors.black.withValues(alpha: isDark ? 0.30 : 0.10),
    );

    // Draw far limbs first in side view for crisp depth layering.
    if (!isFront) {
      _drawFoot(canvas, knR, anR, facingRight, farHi, farOutline, u);
      _drawSculptedLimb(
        canvas,
        hipR,
        knR,
        u(0.028),
        u(0.031),
        u(0.020),
        farHi,
        farShade,
        farOutline,
        bellyBias: facingRight ? 0.18 : -0.18,
      );
      _drawSculptedLimb(
        canvas,
        knR,
        anR,
        u(0.019),
        u(0.022),
        u(0.011),
        farHi,
        farShade,
        farOutline,
        bellyBias: facingRight ? -0.18 : 0.18,
      );
      _drawSculptedLimb(
        canvas,
        shR,
        elR,
        u(0.021),
        u(0.023),
        u(0.015),
        farHi,
        farShade,
        farOutline,
      );
      _drawSculptedLimb(
        canvas,
        elR,
        wrR,
        u(0.015),
        u(0.016),
        u(0.010),
        farHi,
        farShade,
        farOutline,
      );
    }

    // Sculpted anatomical torso (V-taper front or contoured ribcage/pelvis side).
    _drawSculptedTorso(
      canvas,
      neck,
      shL,
      shR,
      hipL,
      hipR,
      isFront,
      facingRight,
      bodyHi,
      bodyShade,
      outline,
      u,
    );

    // Sculpted near limbs (and symmetrical right limbs in front view).
    _drawFoot(canvas, knL, anL, facingRight, bodyMid, outline, u);
    _drawSculptedLimb(
      canvas,
      hipL,
      knL,
      u(0.030),
      u(0.033),
      u(0.021),
      bodyHi,
      bodyShade,
      outline,
      bellyBias: isFront ? 0.08 : (facingRight ? 0.20 : -0.20),
    );
    _drawSculptedLimb(
      canvas,
      knL,
      anL,
      u(0.020),
      u(0.023),
      u(0.011),
      bodyHi,
      bodyShade,
      outline,
      bellyBias: isFront ? -0.06 : (facingRight ? -0.20 : 0.20),
    );
    if (isFront) {
      _drawFoot(canvas, knR, anR, true, bodyMid, outline, u);
      _drawSculptedLimb(
        canvas,
        hipR,
        knR,
        u(0.030),
        u(0.033),
        u(0.021),
        bodyHi,
        bodyShade,
        outline,
        bellyBias: -0.08,
      );
      _drawSculptedLimb(
        canvas,
        knR,
        anR,
        u(0.020),
        u(0.023),
        u(0.011),
        bodyHi,
        bodyShade,
        outline,
        bellyBias: 0.06,
      );
    }

    // Neck & sculpted anatomical head silhouette.
    _drawSculptedLimb(
      canvas,
      neck,
      head,
      u(0.016),
      u(0.014),
      u(0.013),
      bodyHi,
      bodyShade,
      outline,
    );
    _drawSculptedHead(
      canvas,
      head,
      neck,
      isFront,
      facingRight,
      bodyHi,
      bodyShade,
      outline,
      u,
    );

    // Near arms (upper arm + forearm + hand).
    _drawSculptedLimb(
      canvas,
      shL,
      elL,
      u(0.023),
      u(0.025),
      u(0.016),
      bodyHi,
      bodyShade,
      outline,
      bellyBias: 0.10,
    );
    _drawSculptedLimb(
      canvas,
      elL,
      wrL,
      u(0.016),
      u(0.017),
      u(0.010),
      bodyHi,
      bodyShade,
      outline,
    );
    if (isFront) {
      _drawSculptedLimb(
        canvas,
        shR,
        elR,
        u(0.023),
        u(0.025),
        u(0.016),
        bodyHi,
        bodyShade,
        outline,
        bellyBias: -0.10,
      );
      _drawSculptedLimb(
        canvas,
        elR,
        wrR,
        u(0.016),
        u(0.017),
        u(0.010),
        bodyHi,
        bodyShade,
        outline,
      );
    }

    // Anatomical muscle activation heat-map (drawn ON TOP of sculpted body
    // with luminous coral-red primary & warm amber secondary muscle bellies).
    for (final m in spec.secondaryMuscles) {
      _drawAnatomicalMuscle(
        canvas,
        m,
        gc.warn,
        0.30 + 0.20 * eval.tension,
        isFront,
        facingRight,
        pt,
        u,
      );
    }
    for (final m in spec.primaryMuscles) {
      _drawAnatomicalMuscle(
        canvas,
        m,
        gc.danger,
        0.46 + 0.36 * eval.tension,
        isFront,
        facingRight,
        pt,
        u,
      );
    }

    // Subtle articulated biomechanical joint pins.
    final pinGlow = Paint()..color = gc.accent.withValues(alpha: 0.22);
    final pinFill = Paint()..color = gc.bgRaised2;
    final pinRing = Paint()
      ..color = gc.accent.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = u(0.0055).clamp(0.9, 2.0);
    final pinR = u(0.010).clamp(1.5, 3.5);
    for (final j in <Offset>[
      shL,
      elL,
      hipL,
      knL,
      if (isFront) ...[shR, elR, hipR, knR],
    ]) {
      canvas.drawCircle(j, pinR * 1.8, pinGlow);
      canvas.drawCircle(j, pinR, pinFill);
      canvas.drawCircle(j, pinR, pinRing);
    }

    // 4. Front-layer equipment props & dashed motion path guide.
    _drawPropFront(canvas, prop, isFront, pt, xy, u, isDark);
  }

  bool _inferFacingRight(
    Offset head,
    Offset neck,
    Offset shoulder,
    Offset wrist,
    Offset hip,
    Offset knee,
    Offset ankle,
    bool isFront,
  ) {
    if (isFront) return true;
    // Supine (bench/hip-thrust: chest up) vs prone (push-up/plank: hands on floor below shoulders).
    final dxTorso = hip.dx - neck.dx;
    if (dxTorso.abs() > (hip.dy - neck.dy).abs() * 0.85) {
      final prone = wrist.dy > shoulder.dy + 6.0;
      return prone ? dxTorso < 0 : dxTorso > 0;
    }
    return knee.dx >= hip.dx - 2.0 || ankle.dx >= hip.dx;
  }

  void _drawStudioBackdrop(
    Canvas canvas,
    Size size,
    double ox,
    double oy,
    double stageSide,
    bool isDark,
  ) {
    final center = Offset(size.width * 0.5, size.height * 0.44);
    final radius = math.max(size.width, size.height) * 0.72;
    final spotInner = isDark
        ? Color.lerp(gc.bgRaised2, gc.accent, 0.06)!
        : Color.lerp(gc.bgRaised2, Colors.white, 0.35)!;
    final spotOuter = gc.bgRaised2;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          <Color>[spotInner, spotOuter],
        ),
    );

    // Subtle studio blueprint grid.
    final gridPaint = Paint()
      ..color = gc.border.withValues(alpha: isDark ? 0.16 : 0.22)
      ..strokeWidth = 0.8;
    final step = (stageSide / 8.0).clamp(16.0, 48.0);
    for (double x = ox % step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = oy % step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Crisp horizon floor line & ruler ticks.
    final floorY = oy + 0.895 * stageSide;
    canvas.drawLine(
      Offset(12, floorY),
      Offset(size.width - 12, floorY),
      Paint()
        ..color = gc.border.withValues(alpha: 0.65)
        ..strokeWidth = 1.2,
    );
    final tickPaint = Paint()
      ..color = gc.border.withValues(alpha: 0.32)
      ..strokeWidth = 1.0;
    for (var i = 1; i <= 5; i++) {
      final tx = ox + (i / 6.0) * stageSide;
      canvas.drawLine(Offset(tx, floorY - 3), Offset(tx, floorY + 3), tickPaint);
    }
  }

  /// Draws a smooth, anatomically tapered limb capsule with muscle-belly bulge,
  /// directional studio gradient shading, and crisp contour outline.
  void _drawSculptedLimb(
    Canvas canvas,
    Offset a,
    Offset b,
    double rStart,
    double rMid,
    double rEnd,
    Color hiColor,
    Color shadeColor,
    Color outlineColor, {
    double bellyBias = 0.0,
  }) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1.0) return;
    final ux = dx / len;
    final uy = dy / len;
    final nx = -uy;
    final ny = ux;

    final midPos = Offset(a.dx + dx * 0.44, a.dy + dy * 0.44);
    final leftBulge = rMid * (1.0 + bellyBias);
    final rightBulge = rMid * (1.0 - bellyBias);

    final aL = Offset(a.dx + nx * rStart, a.dy + ny * rStart);
    final aR = Offset(a.dx - nx * rStart, a.dy - ny * rStart);
    final bL = Offset(b.dx + nx * rEnd, b.dy + ny * rEnd);
    final bR = Offset(b.dx - nx * rEnd, b.dy - ny * rEnd);
    final cL = Offset(midPos.dx + nx * leftBulge, midPos.dy + ny * leftBulge);
    final cR = Offset(midPos.dx - nx * rightBulge, midPos.dy - ny * rightBulge);

    // Rounded joint caps extending slightly past centers.
    final capA = Offset(a.dx - ux * rStart * 0.85, a.dy - uy * rStart * 0.85);
    final capB = Offset(b.dx + ux * rEnd * 0.85, b.dy + uy * rEnd * 0.85);

    final path = Path()
      ..moveTo(aL.dx, aL.dy)
      ..quadraticBezierTo(cL.dx, cL.dy, bL.dx, bL.dy)
      ..quadraticBezierTo(capB.dx, capB.dy, bR.dx, bR.dy)
      ..quadraticBezierTo(cR.dx, cR.dy, aR.dx, aR.dy)
      ..quadraticBezierTo(capA.dx, capA.dy, aL.dx, aL.dy)
      ..close();

    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = ui.Gradient.linear(
        Offset(midPos.dx + nx * rMid, midPos.dy + ny * rMid),
        Offset(midPos.dx - nx * rMid, midPos.dy - ny * rMid),
        <Color>[hiColor, shadeColor],
      );
    canvas.drawPath(path, fillPaint);

    // Subtle internal anatomical highlight ridge.
    canvas.drawLine(
      Offset.lerp(a, b, 0.22)! + Offset(nx * rMid * 0.28, ny * rMid * 0.28),
      Offset.lerp(a, b, 0.72)! + Offset(nx * rEnd * 0.22, ny * rEnd * 0.22),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.14)
        ..strokeWidth = (rEnd * 0.28).clamp(0.7, 1.8)
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = outlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = (rEnd * 0.14).clamp(0.9, 1.8)
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _drawFoot(
    Canvas canvas,
    Offset knee,
    Offset ankle,
    bool facingRight,
    Color color,
    Color outline,
    double Function(double) u,
  ) {
    final dir = facingRight ? 1.0 : -1.0;
    final shoeLen = u(0.048);
    final shoeH = u(0.017);
    final heel = Offset(ankle.dx - dir * shoeLen * 0.28, ankle.dy + shoeH * 0.45);
    final toe = Offset(ankle.dx + dir * shoeLen * 0.72, ankle.dy + shoeH * 0.45);
    final topToe = Offset(ankle.dx + dir * shoeLen * 0.56, ankle.dy - shoeH * 0.28);
    final topAnkle = Offset(ankle.dx - dir * shoeLen * 0.14, ankle.dy - shoeH * 0.45);
    final path = Path()
      ..moveTo(heel.dx, heel.dy)
      ..lineTo(toe.dx, toe.dy)
      ..quadraticBezierTo(toe.dx + dir * u(0.008), topToe.dy, topToe.dx, topToe.dy)
      ..lineTo(topAnkle.dx, topAnkle.dy)
      ..quadraticBezierTo(heel.dx - dir * u(0.006), ankle.dy, heel.dx, heel.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
  }

  void _drawSculptedHead(
    Canvas canvas,
    Offset head,
    Offset neck,
    bool isFront,
    bool facingRight,
    Color hiColor,
    Color shadeColor,
    Color outlineColor,
    double Function(double) u,
  ) {
    final r = u(0.042).clamp(4.0, 14.0);
    final headPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(head.dx - r * 0.28, head.dy - r * 0.30),
        r * 1.45,
        <Color>[hiColor, shadeColor],
      );
    final strokePaint = Paint()
      ..color = outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    if (isFront) {
      final oval = Rect.fromCenter(center: head, width: r * 1.88, height: r * 2.12);
      canvas.drawOval(oval, headPaint);
      canvas.drawOval(oval, strokePaint);
      return;
    }

    // Subtle side-profile cranium + jawline oriented along neck->head axis.
    final dx = head.dx - neck.dx;
    final dy = head.dy - neck.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    final ux = len > 0.5 ? dx / len : 0.0;
    final uy = len > 0.5 ? dy / len : -1.0;
    final dir = facingRight ? 1.0 : -1.0;
    final fx = -uy * dir;
    final fy = ux * dir;

    final cranium = head + Offset(ux * r * 0.14 - fx * r * 0.08, uy * r * 0.14 - fy * r * 0.08);
    final chin = head + Offset(-ux * r * 0.55 + fx * r * 0.68, -uy * r * 0.55 + fy * r * 0.68);
    final brow = head + Offset(ux * r * 0.36 + fx * r * 0.78, uy * r * 0.36 + fy * r * 0.78);

    final path = Path()
      ..addOval(Rect.fromCircle(center: cranium, radius: r * 0.96));
    final jaw = Path()
      ..moveTo(cranium.dx, cranium.dy)
      ..lineTo(brow.dx, brow.dy)
      ..quadraticBezierTo(
        brow.dx + fx * r * 0.16 - ux * r * 0.35,
        brow.dy + fy * r * 0.16 - uy * r * 0.35,
        chin.dx,
        chin.dy,
      )
      ..lineTo(neck.dx, neck.dy)
      ..close();

    canvas.drawPath(jaw, headPaint);
    canvas.drawPath(path, headPaint);
    canvas.drawPath(path, strokePaint);
  }

  void _drawSculptedTorso(
    Canvas canvas,
    Offset neck,
    Offset shL,
    Offset shR,
    Offset hipL,
    Offset hipR,
    bool isFront,
    bool facingRight,
    Color hiColor,
    Color shadeColor,
    Color outlineColor,
    double Function(double) u,
  ) {
    final shMid = Offset.lerp(shL, shR, 0.5)!;
    final hipMid = Offset.lerp(hipL, hipR, 0.5)!;

    if (isFront) {
      final padSh = u(0.018);
      final padHip = u(0.012);
      final waistL = Offset.lerp(shL, hipL, 0.62)! + Offset(u(0.014), 0);
      final waistR = Offset.lerp(shR, hipR, 0.62)! - Offset(u(0.014), 0);
      final trapL = Offset.lerp(neck, shL, 0.55)!;
      final trapR = Offset.lerp(neck, shR, 0.55)!;

      final path = Path()
        ..moveTo(neck.dx, neck.dy)
        ..quadraticBezierTo(trapR.dx, trapR.dy - u(0.008), shR.dx + padSh, shR.dy)
        ..quadraticBezierTo(waistR.dx + u(0.008), waistR.dy, hipR.dx + padHip, hipR.dy)
        ..quadraticBezierTo(hipMid.dx, hipMid.dy + u(0.022), hipL.dx - padHip, hipL.dy)
        ..quadraticBezierTo(waistL.dx - u(0.008), waistL.dy, shL.dx - padSh, shL.dy)
        ..quadraticBezierTo(trapL.dx, trapL.dy - u(0.008), neck.dx, neck.dy)
        ..close();

      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(shMid, hipMid, <Color>[hiColor, shadeColor]),
      );

      // Subtle anatomical sternum & rib/pec contour lines.
      final seam = Paint()
        ..color = outlineColor.withValues(alpha: 0.32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round;
      final chestY = Offset.lerp(shMid, hipMid, 0.32)!;
      canvas.drawLine(
        Offset.lerp(shMid, hipMid, 0.14)!,
        Offset.lerp(shMid, hipMid, 0.78)!,
        seam,
      );
      canvas.drawLine(
        Offset(shL.dx + u(0.012), chestY.dy),
        Offset(shR.dx - u(0.012), chestY.dy),
        seam,
      );

      canvas.drawPath(
        path,
        Paint()
          ..color = outlineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..strokeJoin = StrokeJoin.round,
      );
      return;
    }

    // Side view: sculpted ribcage chest + tapered waist + glute curve.
    final dx = hipMid.dx - shMid.dx;
    final dy = hipMid.dy - shMid.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1.0) return;
    final ux = dx / len;
    final uy = dy / len;
    // Perpendicular pointing toward chest/front side of athlete.
    final sign = facingRight ? 1.0 : -1.0;
    final fx = uy * sign;
    final fy = -ux * sign;

    final rib = Offset.lerp(shMid, hipMid, 0.30)!;
    final waist = Offset.lerp(shMid, hipMid, 0.66)!;
    final chestFront = rib + Offset(fx * u(0.056), fy * u(0.056));
    final bellyFront = waist + Offset(fx * u(0.036), fy * u(0.036));
    final hipFront = hipMid + Offset(fx * u(0.038), fy * u(0.038));
    final gluteBack = hipMid - Offset(fx * u(0.044), fy * u(0.044));
    final lumbarBack = waist - Offset(fx * u(0.026), fy * u(0.026));
    final upperBack = rib - Offset(fx * u(0.042), fy * u(0.042));
    final shTop = shMid - Offset(ux * u(0.020), uy * u(0.020));

    final path = Path()
      ..moveTo(shTop.dx, shTop.dy)
      ..quadraticBezierTo(chestFront.dx, chestFront.dy, bellyFront.dx, bellyFront.dy)
      ..quadraticBezierTo(hipFront.dx, hipFront.dy, hipMid.dx + ux * u(0.028), hipMid.dy + uy * u(0.028))
      ..quadraticBezierTo(gluteBack.dx, gluteBack.dy, lumbarBack.dx, lumbarBack.dy)
      ..quadraticBezierTo(upperBack.dx, upperBack.dy, shTop.dx, shTop.dy)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          chestFront,
          upperBack,
          <Color>[hiColor, shadeColor],
        ),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = outlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Draws a contoured anatomical muscle belly aligned to bone direction with
  /// subtle muscle-fiber striation lines and soft outer luminance.
  void _drawMuscleBelly(
    Canvas canvas,
    Offset a,
    Offset b,
    double radius,
    Color color,
    double alpha, {
    double startFrac = 0.15,
    double endFrac = 0.85,
    double lateralOffset = 0.0,
  }) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1.0) return;
    final ux = dx / len;
    final uy = dy / len;
    final nx = -uy;
    final ny = ux;

    final p0 = Offset(a.dx + dx * startFrac + nx * lateralOffset, a.dy + dy * startFrac + ny * lateralOffset);
    final p1 = Offset(a.dx + dx * endFrac + nx * lateralOffset, a.dy + dy * endFrac + ny * lateralOffset);
    final mid = Offset.lerp(p0, p1, 0.5)!;
    final bellyLen = (endFrac - startFrac) * len;

    canvas.save();
    canvas.translate(mid.dx, mid.dy);
    canvas.rotate(math.atan2(dy, dx));

    // Outer luminous halo.
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: bellyLen * 1.18, height: radius * 2.55),
      Paint()..color = color.withValues(alpha: (alpha * 0.34).clamp(0.0, 1.0)),
    );
    // Core sculpted muscle belly.
    final coreRect = Rect.fromCenter(center: Offset.zero, width: bellyLen, height: radius * 1.65);
    canvas.drawOval(
      coreRect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, -radius),
          Offset(0, radius),
          <Color>[
            Color.lerp(color, Colors.white, 0.22)!.withValues(alpha: alpha.clamp(0.0, 1.0)),
            color.withValues(alpha: (alpha * 0.85).clamp(0.0, 1.0)),
          ],
        ),
    );
    // Subtle anatomical fiber striations.
    final fiberPaint = Paint()
      ..color = Colors.white.withValues(alpha: (alpha * 0.32).clamp(0.0, 0.45))
      ..strokeWidth = 0.85
      ..strokeCap = StrokeCap.round;
    for (final oy in <double>[-radius * 0.36, 0.0, radius * 0.36]) {
      canvas.drawLine(
        Offset(-bellyLen * 0.32, oy),
        Offset(bellyLen * 0.32, oy),
        fiberPaint,
      );
    }
    canvas.restore();
  }

  void _drawMusclePatch(
    Canvas canvas,
    Offset center,
    double rx,
    double ry,
    double angleRad,
    Color color,
    double alpha,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angleRad);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: rx * 2.5, height: ry * 2.5),
      Paint()..color = color.withValues(alpha: (alpha * 0.34).clamp(0.0, 1.0)),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: rx * 1.55, height: ry * 1.55),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-rx * 0.18, -ry * 0.18),
          math.max(rx, ry) * 1.1,
          <Color>[
            Color.lerp(color, Colors.white, 0.20)!.withValues(alpha: alpha.clamp(0.0, 1.0)),
            color.withValues(alpha: (alpha * 0.82).clamp(0.0, 1.0)),
          ],
        ),
    );
    final fiber = Paint()
      ..color = Colors.white.withValues(alpha: (alpha * 0.28).clamp(0.0, 0.4))
      ..strokeWidth = 0.85;
    canvas.drawLine(Offset(-rx * 0.45, -ry * 0.20), Offset(rx * 0.45, -ry * 0.08), fiber);
    canvas.drawLine(Offset(-rx * 0.45, ry * 0.15), Offset(rx * 0.45, ry * 0.05), fiber);
    canvas.restore();
  }

  void _drawAnatomicalMuscle(
    Canvas canvas,
    String muscle,
    Color color,
    double alpha,
    bool isFront,
    bool facingRight,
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
    final torsoAngle = math.atan2(hipMid.dy - shMid.dy, hipMid.dx - shMid.dx);
    final sign = facingRight ? 1.0 : -1.0;
    final torsoLen = (hipMid - shMid).distance.clamp(1.0, 9999.0);
    final fx = ((hipMid.dy - shMid.dy) / torsoLen) * sign;
    final fy = -((hipMid.dx - shMid.dx) / torsoLen) * sign;

    switch (muscle) {
      case 'chest':
        if (isFront) {
          final cL = Offset.lerp(shL, hipMid, 0.34)!;
          final cR = Offset.lerp(shR, hipMid, 0.34)!;
          _drawMusclePatch(canvas, cL, u(0.036), u(0.025), 0.12, color, alpha);
          _drawMusclePatch(canvas, cR, u(0.036), u(0.025), -0.12, color, alpha);
        } else {
          final c = Offset.lerp(shMid, hipMid, 0.28)! + Offset(fx * u(0.026), fy * u(0.026));
          _drawMusclePatch(canvas, c, u(0.038), u(0.024), torsoAngle, color, alpha);
        }
      case 'back':
        if (isFront) {
          final cL = Offset.lerp(shL, hipL, 0.36)!;
          final cR = Offset.lerp(shR, hipR, 0.36)!;
          _drawMusclePatch(canvas, cL, u(0.028), u(0.048), 0.14, color, alpha);
          _drawMusclePatch(canvas, cR, u(0.028), u(0.048), -0.14, color, alpha);
        } else {
          final c = Offset.lerp(shMid, hipMid, 0.35)! - Offset(fx * u(0.022), fy * u(0.022));
          _drawMusclePatch(canvas, c, u(0.046), u(0.028), torsoAngle, color, alpha);
        }
      case 'trapezius':
        final c = Offset.lerp(neck, shMid, 0.62)!;
        _drawMusclePatch(canvas, c, u(isFront ? 0.056 : 0.032), u(0.022), isFront ? 0.0 : torsoAngle, color, alpha);
      case 'shoulders':
        _drawMusclePatch(canvas, shL, u(0.026), u(0.024), 0.0, color, alpha);
        if (isFront) _drawMusclePatch(canvas, shR, u(0.026), u(0.024), 0.0, color, alpha);
      case 'biceps':
        _drawMuscleBelly(canvas, shL, elL, u(0.017), color, alpha, lateralOffset: u(0.005));
        if (isFront) _drawMuscleBelly(canvas, shR, elR, u(0.017), color, alpha, lateralOffset: -u(0.005));
      case 'triceps':
        _drawMuscleBelly(canvas, shL, elL, u(0.017), color, alpha, lateralOffset: -u(0.005));
        if (isFront) _drawMuscleBelly(canvas, shR, elR, u(0.017), color, alpha, lateralOffset: u(0.005));
      case 'forearm':
        _drawMuscleBelly(canvas, elL, wrL, u(0.013), color, alpha, startFrac: 0.10, endFrac: 0.72);
        if (isFront) _drawMuscleBelly(canvas, elR, wrR, u(0.013), color, alpha, startFrac: 0.10, endFrac: 0.72);
      case 'abdomen':
        final c = Offset.lerp(shMid, hipMid, 0.64)! +
            (isFront ? Offset.zero : Offset(fx * u(0.018), fy * u(0.018)));
        _drawMusclePatch(canvas, c, u(isFront ? 0.034 : 0.038), u(isFront ? 0.044 : 0.022), isFront ? 0.0 : torsoAngle, color, alpha);
      case 'lowerback':
        final c = Offset.lerp(shMid, hipMid, 0.76)! -
            (isFront ? Offset.zero : Offset(fx * u(0.020), fy * u(0.020)));
        _drawMusclePatch(canvas, c, u(0.034), u(0.022), isFront ? 0.0 : torsoAngle, color, alpha);
      case 'glutes':
        final c = hipMid - (isFront ? Offset.zero : Offset(fx * u(0.022), fy * u(0.022)));
        _drawMusclePatch(canvas, c, u(isFront ? 0.052 : 0.036), u(0.030), 0.0, color, alpha);
      case 'quads':
        _drawMuscleBelly(canvas, hipL, knL, u(0.024), color, alpha, startFrac: 0.14, endFrac: 0.86, lateralOffset: isFront ? 0.0 : u(0.006 * sign));
        if (isFront) _drawMuscleBelly(canvas, hipR, knR, u(0.024), color, alpha, startFrac: 0.14, endFrac: 0.86);
      case 'hamstrings':
        _drawMuscleBelly(canvas, hipL, knL, u(0.022), color, alpha, startFrac: 0.16, endFrac: 0.84, lateralOffset: isFront ? 0.0 : -u(0.007 * sign));
        if (isFront) _drawMuscleBelly(canvas, hipR, knR, u(0.022), color, alpha, startFrac: 0.16, endFrac: 0.84);
      case 'calves':
        _drawMuscleBelly(canvas, knL, anL, u(0.017), color, alpha, startFrac: 0.12, endFrac: 0.70, lateralOffset: isFront ? 0.0 : -u(0.005 * sign));
        if (isFront) _drawMuscleBelly(canvas, knR, anR, u(0.017), color, alpha, startFrac: 0.12, endFrac: 0.70);
    }
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint, double dash, double gap) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1.0) return;
    final ux = dx / len;
    final uy = dy / len;
    var dist = 0.0;
    while (dist < len) {
      final next = math.min(dist + dash, len);
      canvas.drawLine(
        Offset(a.dx + ux * dist, a.dy + uy * dist),
        Offset(a.dx + ux * next, a.dy + uy * next),
        paint,
      );
      dist += dash + gap;
    }
  }

  void _drawPropBack(
    Canvas canvas,
    MotionProp prop,
    bool isFront,
    Offset Function(RigPt) pt,
    Offset Function(double, double) xy,
    double Function(double) u,
    bool isDark,
  ) {
    final metal = Paint()
      ..color = gc.textTertiary.withValues(alpha: isDark ? 0.65 : 0.55)
      ..strokeWidth = u(0.019).clamp(2.2, 6.5)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final pad = Paint()
      ..color = Color.lerp(gc.border, gc.textTertiary, 0.25)!
      ..strokeWidth = u(0.032).clamp(3.5, 10.0)
      ..strokeCap = StrokeCap.round;
    final padRim = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.12 : 0.24)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    void drawPad(Offset a, Offset b) {
      canvas.drawLine(a, b, pad);
      canvas.drawLine(a + const Offset(0, -1.5), b + const Offset(0, -1.5), padRim);
    }

    switch (prop) {
      case MotionProp.flatBenchBarbell:
      case MotionProp.flatBenchDumbbells:
        if (!isFront) {
          drawPad(xy(0.22, 0.67), xy(0.67, 0.67));
          canvas.drawLine(xy(0.28, 0.68), xy(0.28, 0.89), metal);
          canvas.drawLine(xy(0.60, 0.68), xy(0.60, 0.89), metal);
          canvas.drawLine(xy(0.24, 0.89), xy(0.32, 0.89), metal);
          canvas.drawLine(xy(0.56, 0.89), xy(0.64, 0.89), metal);
        } else {
          drawPad(xy(0.41, 0.65), xy(0.59, 0.65));
          canvas.drawLine(xy(0.50, 0.66), xy(0.50, 0.89), metal);
        }
      case MotionProp.inclineBenchBarbell:
        if (!isFront) {
          drawPad(xy(0.26, 0.43), xy(0.54, 0.70));
          drawPad(xy(0.54, 0.70), xy(0.67, 0.70));
          canvas.drawLine(xy(0.35, 0.53), xy(0.35, 0.89), metal);
          canvas.drawLine(xy(0.61, 0.71), xy(0.61, 0.89), metal);
        } else {
          canvas.drawLine(xy(0.42, 0.44), xy(0.42, 0.72), metal);
          canvas.drawLine(xy(0.58, 0.44), xy(0.58, 0.72), metal);
          drawPad(xy(0.42, 0.72), xy(0.58, 0.72));
        }
      case MotionProp.floorMat:
        drawPad(xy(0.12, 0.885), xy(0.90, 0.885));
      case MotionProp.latPulldown:
        if (!isFront) {
          canvas.drawLine(xy(0.38, 0.08), xy(0.38, 0.89), metal);
          canvas.drawLine(xy(0.38, 0.08), xy(0.50, 0.08), metal);
          drawPad(xy(0.41, 0.72), xy(0.59, 0.72));
          canvas.drawLine(xy(0.50, 0.73), xy(0.50, 0.89), metal);
        } else {
          canvas.drawLine(xy(0.22, 0.08), xy(0.78, 0.08), metal);
          canvas.drawLine(xy(0.22, 0.08), xy(0.22, 0.89), metal);
          canvas.drawLine(xy(0.78, 0.08), xy(0.78, 0.89), metal);
          drawPad(xy(0.41, 0.72), xy(0.59, 0.72));
        }
      case MotionProp.pullupBar:
        canvas.drawLine(xy(0.20, 0.13), xy(0.80, 0.13), metal);
        canvas.drawLine(xy(0.20, 0.13), xy(0.20, 0.89), metal);
        canvas.drawLine(xy(0.80, 0.13), xy(0.80, 0.89), metal);
      case MotionProp.seatedCableRow:
        if (!isFront) {
          canvas.drawLine(xy(0.20, 0.25), xy(0.20, 0.89), metal);
          drawPad(xy(0.48, 0.74), xy(0.75, 0.74));
          canvas.drawLine(xy(0.28, 0.70), xy(0.28, 0.89), metal);
        } else {
          drawPad(xy(0.42, 0.72), xy(0.58, 0.72));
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
          drawPad(xy(0.22, 0.57), xy(0.47, 0.78));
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
          drawPad(xy(0.33, 0.38), xy(0.38, 0.67));
          drawPad(xy(0.38, 0.68), xy(0.61, 0.68));
          canvas.drawLine(xy(0.44, 0.69), xy(0.44, 0.89), metal);
        } else {
          drawPad(xy(0.39, 0.68), xy(0.61, 0.68));
        }
      case MotionProp.hipThrustBench:
        if (!isFront) {
          drawPad(xy(0.16, 0.59), xy(0.37, 0.59));
          canvas.drawLine(xy(0.20, 0.60), xy(0.20, 0.89), metal);
          canvas.drawLine(xy(0.34, 0.60), xy(0.34, 0.89), metal);
        } else {
          drawPad(xy(0.30, 0.56), xy(0.70, 0.56));
        }
      case MotionProp.splitSquatBench:
        if (!isFront) {
          drawPad(xy(0.68, 0.68), xy(0.88, 0.68));
          canvas.drawLine(xy(0.72, 0.69), xy(0.72, 0.89), metal);
          canvas.drawLine(xy(0.84, 0.69), xy(0.84, 0.89), metal);
        }
      case MotionProp.calfRaiseBlock:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromPoints(xy(0.42, 0.855), xy(0.58, 0.895)),
            const Radius.circular(3),
          ),
          Paint()..color = gc.border,
        );
      case MotionProp.treadmill:
        drawPad(xy(0.18, 0.86), xy(0.76, 0.86));
        if (!isFront) {
          canvas.drawLine(xy(0.73, 0.86), xy(0.79, 0.44), metal);
          drawPad(xy(0.74, 0.44), xy(0.84, 0.42));
        }
        final phase = eval.cycleProgress;
        for (var i = 0; i < 6; i++) {
          final frac = ((i / 6.0) - phase) % 1.0;
          final f = frac < 0 ? frac + 1.0 : frac;
          final bx = 0.20 + f * 0.54;
          canvas.drawLine(
            xy(bx, 0.852),
            xy(bx, 0.876),
            Paint()
              ..color = gc.accent.withValues(alpha: 0.65)
              ..strokeWidth = 2.0,
          );
        }
      case MotionProp.stationaryBike:
        if (!isFront) {
          canvas.drawLine(xy(0.41, 0.59), xy(0.44, 0.86), metal);
          drawPad(xy(0.37, 0.58), xy(0.45, 0.58));
          canvas.drawLine(xy(0.44, 0.77), xy(0.74, 0.77), metal);
          canvas.drawLine(xy(0.74, 0.77), xy(0.72, 0.39), metal);
          drawPad(xy(0.68, 0.38), xy(0.77, 0.38));
          canvas.drawCircle(
            xy(0.76, 0.77),
            u(0.10),
            Paint()
              ..color = gc.border.withValues(alpha: 0.75)
              ..style = PaintingStyle.stroke
              ..strokeWidth = u(0.020).clamp(2.0, 6.0),
          );
        } else {
          drawPad(xy(0.39, 0.40), xy(0.61, 0.40));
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
    bool isDark,
  ) {
    final wrL = pt(pose.wrL);
    final wrR = pt(pose.wrR);
    final barPaint = Paint()
      ..color = Color.lerp(gc.text, gc.accent, 0.55)!
      ..strokeWidth = u(0.015).clamp(2.0, 5.0)
      ..strokeCap = StrokeCap.round;
    final plateFill = Paint()
      ..color = isDark
          ? Color.lerp(gc.bgRaised, gc.textTertiary, 0.38)!
          : Color.lerp(gc.bgRaised2, gc.textSecondary, 0.25)!;
    final plateEdge = Paint()
      ..color = gc.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = u(0.010).clamp(1.4, 3.0);
    final plateInnerRing = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.24 : 0.40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final cablePaint = Paint()
      ..color = gc.accent.withValues(alpha: 0.85)
      ..strokeWidth = u(0.008).clamp(1.3, 2.5);

    void drawBarbell(Offset left, Offset right) {
      if (isFront) {
        final extL = Offset(left.dx - u(0.12), left.dy);
        final extR = Offset(right.dx + u(0.12), right.dy);
        canvas.drawLine(extL, extR, barPaint);
        final pw = u(0.024);
        final ph = u(0.102);
        for (final px in <double>[extL.dx + u(0.025), extR.dx - u(0.025)]) {
          final r = Rect.fromCenter(
            center: Offset(px, left.dy),
            width: pw,
            height: ph,
          );
          canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3.5)), plateFill);
          canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3.5)), plateEdge);
        }
      } else {
        final mid = Offset.lerp(left, right, 0.5)!;
        final pr = u(0.056);
        canvas.drawCircle(mid, pr, plateFill);
        canvas.drawCircle(mid, pr, plateEdge);
        canvas.drawCircle(mid, pr * 0.64, plateInnerRing);
        canvas.drawCircle(mid, u(0.015), Paint()..color = gc.accent);
      }
    }

    void drawDumbbell(Offset wrist) {
      final r = Rect.fromCenter(center: wrist, width: u(0.074), height: u(0.028));
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(5)), plateFill);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(5)), plateEdge);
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
          _drawDashedLine(
            canvas,
            startMid,
            endMid,
            Paint()
              ..color = gc.accent.withValues(alpha: 0.52)
              ..strokeWidth = 1.6
              ..strokeCap = StrokeCap.round,
            5.0,
            4.0,
          );
          final beacon = Paint()..color = gc.accent.withValues(alpha: 0.78);
          canvas.drawCircle(startMid, u(0.009).clamp(1.8, 3.5), beacon);
          canvas.drawCircle(endMid, u(0.009).clamp(1.8, 3.5), beacon);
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
