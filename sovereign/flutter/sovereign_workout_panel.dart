import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_copy.dart';
import '../l10n/sovereign_intelligence_copy.dart';
import '../models/live_session.dart';
import '../models/workout.dart';
import '../services/heart_coach.dart';
import '../services/heart_zones.dart';
import '../services/polar_pulse.dart';
import '../services/smart_rest_advisor.dart';
import '../services/sovereign_workout_link.dart';
import '../state/fit_state.dart';
import '../theme/app_theme.dart';
import '../widgets/set_prescription_editor.dart';
import '../widgets/sovereign_ui.dart';
import 'sovereign_heart_screen.dart';

/// Compact 56dp sticky gym-floor HR / Smart Rest / Prescription pill.
/// Tapping opens a 1-handed bottom sheet with Polar telemetry, set work timer,
/// ±weight / ±reps / 1-tap RPE quick adjusters, and coach advisory.
/// Existing workout plans are never modified automatically.
class SovereignWorkoutPanel extends StatefulWidget {
  const SovereignWorkoutPanel({super.key, required this.session});
  final WorkoutSession session;

  @override
  State<SovereignWorkoutPanel> createState() => _SovereignWorkoutPanelState();
}

class _SovereignWorkoutPanelState extends State<SovereignWorkoutPanel>
    with WidgetsBindingObserver {
  Timer? _timer;
  Timer? _workUiTick;
  final ValueNotifier<int> _sheetTick = ValueNotifier<int>(0);
  late final _pulse = PolarPulse(() {
    if (!mounted) return;
    setState(() {});
    _bumpSheet();
  });
  Map<dynamic, dynamic> _status = {};
  Map<dynamic, dynamic>? _window;
  Map<dynamic, dynamic>? _recovery;
  bool _polling = false;
  bool _busy = false;
  bool _symptoms = false;
  String? _error;
  SessionSet? _timedSet;
  final Stopwatch _workWatch = Stopwatch();
  String? _timingToken;

  void _bumpSheet() => _sheetTick.value++;

  void _cancelTiming() {
    _workUiTick?.cancel();
    _workUiTick = null;
    _workWatch
      ..stop()
      ..reset();
    _timedSet = null;
    _timingToken = null;
    _bumpSheet();
  }

  void _toggleTiming(WorkoutSession s, SessionExercise ex, SessionSet target) {
    final exIdx = s.exercises.indexOf(ex);
    final setIdx = ex.sets.indexOf(target);
    if (exIdx < 0 || setIdx < 0 || target.done || fit.sessionPaused) {
      setState(_cancelTiming);
      return;
    }
    if (_timedSet == null) {
      HapticFeedback.mediumImpact();
      setState(() {
        _timedSet = target;
        _timingToken = DateTime.now().microsecondsSinceEpoch.toString();
        _workWatch
          ..reset()
          ..start();
        _workUiTick?.cancel();
        _workUiTick = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) {
            setState(() {});
            _bumpSheet();
          }
        });
      });
      _bumpSheet();
      unawaited(SovereignWorkoutLink.mark(s, 'set_start', {
        'token': _timingToken,
        'exerciseId': ex.id,
        'exerciseName': ex.name,
        'exerciseIndex': exIdx,
        'setIndex': setIdx,
      }));
      return;
    }
    if (!identical(_timedSet, target)) {
      setState(_cancelTiming);
      return;
    }
    HapticFeedback.mediumImpact();
    final elapsed = _workWatch.elapsed.inSeconds;
    final token = _timingToken;
    setState(_cancelTiming);
    if (fit.saveMeasuredWork(target, elapsed)) {
      unawaited(SovereignWorkoutLink.mark(s, 'set_end', {
        'token': token,
        'workSeconds': elapsed,
        'exerciseId': ex.id,
        'exerciseName': ex.name,
        'exerciseIndex': exIdx,
        'setIndex': setIdx,
      }));
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_poll());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_poll()));
  }

  @override
  void didUpdateWidget(covariant SovereignWorkoutPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session)) {
      _cancelTiming();
      _symptoms = false;
      _window = null;
      _recovery = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _pulse.stop();
      _timer?.cancel();
      _timer = null;
      if (_timedSet != null && mounted) setState(_cancelTiming);
    } else if (mounted) {
      _timer ??=
          Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_poll()));
      unawaited(_poll());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulse.stop();
    _timer?.cancel();
    _workUiTick?.cancel();
    _workWatch.stop();
    _sheetTick.dispose();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_polling || _busy) return;
    _polling = true;
    try {
      final status = await SovereignWorkoutLink.status();
      if (!mounted || _timer == null || !identical(fit.session, widget.session)) return;
      // Do not block live BPM on the set/recovery database queries below.
      _pulse.updateStatus(status);
      setState(() => _status = status);
      _bumpSheet();
      await SovereignWorkoutLink.onSensorStatus(widget.session, status);
      if (!mounted) return;
      final window = await SovereignWorkoutLink.setWindow(widget.session);
      final recovery =
          await SovereignWorkoutLink.recoveryWindow(widget.session);
      if (mounted) {
        setState(() {
          _window = window;
          _recovery = recovery;
          _error = SovereignWorkoutLink.lastError;
        });
        _bumpSheet();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
        _bumpSheet();
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    _bumpSheet();
    try {
      if (_status['state'] != 'connected' && _status['recording'] != true) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const SovereignHeartScreen()),
        );
      }
      if (!mounted) return;
      await SovereignWorkoutLink.startFor(widget.session);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _bumpSheet();
        unawaited(_poll());
      }
    }
  }

  String _advice(CoachAction a, bool cardio) => switch (a) {
        CoachAction.stop => SovereignCopy.adviceStop,
        CoachAction.ease => SovereignCopy.adviceEase,
        CoachAction.rest => SovereignCopy.adviceRest,
        CoachAction.insufficient => SovereignCopy.adviceInsufficient,
        CoachAction.maintain => cardio
            ? SovereignCopy.adviceCardioMaintain
            : SovereignCopy.adviceStrengthMaintain,
        CoachAction.considerReps => SovereignCopy.adviceReps,
        CoachAction.reviewProgression => SovereignCopy.adviceReview,
      };

  ({
    SessionExercise? ex,
    int exIdx,
    bool cardio,
    SessionSet? pending,
    int pendingIdx,
    bool timed,
    SessionSet? latest,
    double? rpe,
    int? bpm,
    int? ceiling,
    int? hrMax,
    bool active,
    CoachAction action,
    bool serious,
    bool warn,
    SmartRestStatus smart,
    bool cautiousToday,
  }) _computeSnapshot(WorkoutSession s) {
    final exIdx = s.exercises.isEmpty
        ? -1
        : s.currentIndex.clamp(0, s.exercises.length - 1);
    final ex = exIdx < 0 ? null : s.exercises[exIdx];
    final cardio = ex != null && fit.modeOf(ex.id) == 'cardio';
    var pendingIdx = -1;
    SessionSet? pending;
    if (ex != null) {
      for (var i = 0; i < ex.sets.length; i++) {
        if (!ex.sets[i].done) {
          pendingIdx = i;
          pending = ex.sets[i];
          break;
        }
      }
    }
    final timed = ex != null &&
        fit.modeOf(ex.id).isEmpty &&
        pending != null &&
        pending.kind == SetKind.normal &&
        pending.repsR == null &&
        !fit.sessionPaused;
    if (_timedSet != null && (!timed || !identical(pending, _timedSet))) {
      _cancelTiming();
    }
    final completed = ex?.sets
            .where((st) => st.done && st.kind == SetKind.normal)
            .toList() ??
        <SessionSet>[];
    final latest = completed.isEmpty ? null : completed.last;
    final rpe = latest?.rpe;
    final bpm = _pulse.bpm;
    final ceiling =
        _status['ceiling'] is int ? _status['ceiling'] as int : null;
    final rawHrMax = _status['hrMax'] is int ? _status['hrMax'] as int : null;
    final hrMax =
        rawHrMax != null && rawHrMax >= 100 && rawHrMax <= 250 ? rawHrMax : null;
    final active =
        _status['recording'] == true && SovereignWorkoutLink.linked(s);
    var completedTarget = false;
    var repeatedSuccess = false;
    if (ex != null &&
        latest != null &&
        !cardio &&
        fit.hasProgress(ex.id) &&
        fit.modeOf(ex.id).isEmpty) {
      final rule = fit.progressRule(ex.id);
      if (rule.usesRange) {
        completedTarget =
            latest.weakReps >= rule.low && latest.weakReps < rule.high;
        final working =
            ex.sets.where((st) => st.kind == SetKind.normal).toList();
        final allTop = working.isNotEmpty &&
            working.every((st) =>
                st.done &&
                st.weakReps >= rule.high &&
                st.rpe != null &&
                st.rpe! <= 8);
        if (allTop) {
          final prior = fit.progressHistory(ex.id).take(2).toList();
          repeatedSuccess = HeartCoach.hasRepeatedSuccess(
            currentSets: [
              for (final st in working)
                (weight: st.weight, reps: st.weakReps, rpe: st.rpe),
            ],
            priorSessions: [
              for (final h in prior)
                [
                  for (final p in h.ex.workingSets)
                    if (p.kind == SetKind.normal)
                      (weight: p.weight, reps: p.reps, rpe: p.rpe),
                ],
            ],
            targetHighReps: rule.high,
          );
          completedTarget = repeatedSuccess;
        }
      }
    }
    final todayReadiness = fit.readinessFor(DateTime.now());
    final action = HeartCoach.assess(
      symptoms: _symptoms || todayReadiness?.symptoms == true,
      signalValid: active && bpm != null,
      cardio: cardio,
      bpm: bpm,
      personalCeiling: ceiling,
      rpe: rpe,
      completedTarget: completedTarget,
      repeatedSuccess: repeatedSuccess,
      deload: s.deload,
    );
    final serious = action == CoachAction.stop;
    final warn =
        serious || action == CoachAction.ease || action == CoachAction.rest;
    final drop = _recovery?['drop'] is num
        ? (_recovery!['drop'] as num).round()
        : null;
    final smart = SmartRestAdvisor.assess(
      restRemainingSec: s.restRemaining,
      signalValid: active && bpm != null,
      bpm: bpm,
      personalCeiling: ceiling,
      observedDropBpm: drop,
    );
    return (
      ex: ex,
      exIdx: exIdx,
      cardio: cardio,
      pending: pending,
      pendingIdx: pendingIdx,
      timed: timed,
      latest: latest,
      rpe: rpe,
      bpm: bpm,
      ceiling: ceiling,
      hrMax: hrMax,
      active: active,
      action: action,
      serious: serious,
      warn: warn,
      smart: smart,
      cautiousToday: todayReadiness?.cautious == true,
    );
  }

  void _openWorkoutSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => ListenableBuilder(
        listenable: Listenable.merge([fit, _sheetTick]),
        builder: (ctx, _) => SovereignLocaleBuilder(
          builder: (ctx) => _buildExpandedSheet(ctx),
        ),
      ),
    );
  }

  Widget _buildExpandedSheet(BuildContext ctx) {
    final gc = sovereignColors(ctx);
    final s = widget.session;
    final snap = _computeSnapshot(s);
    final locked = fit.sessionLocked && !s.manual;
    final ex = snap.ex;
    final pending = snap.pending;
    final canQuickAdjust = ex != null &&
        pending != null &&
        snap.exIdx >= 0 &&
        snap.pendingIdx >= 0 &&
        fit.modeOf(ex.id).isEmpty &&
        !locked;
    final isLb = ex != null && fit.isLbFor(ex.id);
    final step = isLb ? 5.0 : 2.5;
    final unitText = isLb ? 'lb' : fit.units;
    final zone = snap.bpm != null && snap.hrMax != null
        ? HeartZones.zone(snap.bpm!, snap.hrMax!)
        : null;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(ctx).height * 0.86,
      ),
      decoration: BoxDecoration(
        color: gc.bgRaised,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: gc.border.withValues(alpha: 0.75)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: gc.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.favorite_rounded,
                    size: 22,
                    color: snap.active ? gc.danger : gc.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      snap.active
                          ? SovereignCopy.recordingActive
                          : SovereignCopy.workoutMonitor,
                      style:
                          AppTheme.f(17, weight: FontWeight.w800, color: gc.text),
                    ),
                  ),
                  if (zone != null && zone > 0) ...[
                    SovereignBadge(text: 'Z$zone', color: gc.accent),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    snap.bpm == null ? '— bpm' : '${snap.bpm} bpm',
                    style: sovereignNumStyle(20, color: gc.text),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (snap.cautiousToday) ...[
                SovereignCard(
                  padding: const EdgeInsets.all(12),
                  borderColor: gc.warn,
                  color: gc.warn.withValues(alpha: 0.12),
                  child: Text(
                    SovereignIntelligenceCopy.cautionBanner,
                    style: AppTheme.s(13, weight: FontWeight.w600, color: gc.warn),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (!snap.active) ...[
                SovereignPillButton(
                  text: SovereignCopy.connectStart,
                  icon: Icons.bluetooth_searching_rounded,
                  primary: true,
                  onTap: _busy ? null : _start,
                ),
                const SizedBox(height: 12),
              ],
              if (canQuickAdjust) ...[
                SovereignCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              SovereignCopy.quickAdjustTitle,
                              style: AppTheme.f(
                                14,
                                weight: FontWeight.w800,
                                color: gc.text,
                              ),
                            ),
                          ),
                          if (pending.prescription != null &&
                              prescriptionLabel(pending.prescription!).isNotEmpty)
                            Flexible(
                              child: SovereignBadge(
                                text: prescriptionLabel(pending.prescription!),
                                color: gc.brass,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (!fit.isRepsOnly(ex.id)) ...[
                        Row(
                          children: [
                            SovereignPillButton(
                              text: '−$step',
                              compact: true,
                              onTap: () {
                                final shown = fit.toShownFor(ex.id, pending.weight);
                                fit.setSessionWeightShown(
                                  snap.exIdx,
                                  snap.pendingIdx,
                                  math.max(0, shown - step),
                                );
                              },
                            ),
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    SovereignCopy.weightLabel,
                                    style: AppTheme.s(12, color: gc.textSecondary),
                                  ),
                                  Text(
                                    '${fit.weightValueFor(ex.id, pending.weight)} $unitText',
                                    style: sovereignNumStyle(19, color: gc.text),
                                  ),
                                ],
                              ),
                            ),
                            SovereignPillButton(
                              text: '+$step',
                              compact: true,
                              onTap: () {
                                final shown = fit.toShownFor(ex.id, pending.weight);
                                fit.setSessionWeightShown(
                                  snap.exIdx,
                                  snap.pendingIdx,
                                  shown + step,
                                );
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                      Row(
                        children: [
                          SovereignPillButton(
                            text: '−1',
                            compact: true,
                            onTap: () => fit.setSessionReps(
                              snap.exIdx,
                              snap.pendingIdx,
                              math.max(0, pending.reps - 1),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  SovereignCopy.repsLabel,
                                  style: AppTheme.s(12, color: gc.textSecondary),
                                ),
                                Text(
                                  '${pending.reps}',
                                  style: sovereignNumStyle(19, color: gc.text),
                                ),
                              ],
                            ),
                          ),
                          SovereignPillButton(
                            text: '+1',
                            compact: true,
                            onTap: () => fit.setSessionReps(
                              snap.exIdx,
                              snap.pendingIdx,
                              pending.reps + 1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        SovereignCopy.rpeLabel,
                        style: AppTheme.f(
                          12,
                          weight: FontWeight.w700,
                          color: gc.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final v in const <double>[7, 7.5, 8, 8.5, 9, 9.5, 10])
                            SovereignPillButton(
                              text: v == v.roundToDouble()
                                  ? '${v.toInt()}'
                                  : '$v',
                              compact: true,
                              selected: pending.rpe == v,
                              onTap: () => fit.setSessionRpe(
                                snap.exIdx,
                                snap.pendingIdx,
                                pending.rpe == v ? null : v,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (snap.timed && ex != null && pending != null) ...[
                SovereignCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        pending.workSeconds == null
                            ? SovereignIntelligenceCopy.msg48
                            : SovereignIntelligenceCopy.recordedWork(
                                pending.workSeconds!,
                              ),
                        style: AppTheme.f(14, weight: FontWeight.w700, color: gc.text),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: SovereignPillButton(
                              text: _timedSet == null
                                  ? SovereignIntelligenceCopy.msg49
                                  : SovereignIntelligenceCopy.stopSetTimer(
                                      _workWatch.elapsed.inSeconds,
                                    ),
                              icon: _timedSet == null
                                  ? Icons.timer_outlined
                                  : Icons.stop_circle_outlined,
                              primary: _timedSet != null,
                              onTap: () => _toggleTiming(s, ex, pending),
                            ),
                          ),
                          if (_timedSet != null) ...[
                            const SizedBox(width: 8),
                            SovereignPillButton(
                              text: SovereignIntelligenceCopy.msg50,
                              compact: true,
                              onTap: () => setState(_cancelTiming),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        SovereignIntelligenceCopy.msg51,
                        style: AppTheme.s(12, color: gc.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (snap.active) ...[
                SovereignCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ex == null
                            ? SovereignCopy.activeSession
                            : ex.name +
                                (snap.cardio
                                    ? SovereignCopy.cardioLabel
                                    : SovereignCopy.strengthLabel),
                        style: AppTheme.f(14, weight: FontWeight.w700, color: gc.text),
                      ),
                      if (snap.latest != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${SovereignCopy.lastSet}${snap.latest!.weakReps} · ${fit.weightLabel(snap.latest!.weight)} · RPE ${snap.rpe?.toString() ?? '—'}',
                          style: AppTheme.s(12.5, color: gc.textSecondary),
                        ),
                      ],
                      if (_window != null &&
                          (_window!['count'] as num? ?? 0) > 0) ...[
                        const SizedBox(height: 6),
                        Text(
                          SovereignCopy.windowSummary(
                            (_window!['avg'] as num?)?.round().toString() ?? '—',
                            _window!['max']?.toString() ?? '—',
                            _window!['count'].toString(),
                            _window!['exercise']?.toString() ?? '',
                          ),
                          style: AppTheme.s(12.5, color: gc.textSecondary),
                        ),
                      ],
                      if (snap.bpm == null) ...[
                        const SizedBox(height: 6),
                        Text(
                          SovereignCopy.missingSignal,
                          style: AppTheme.s(12.5, color: gc.warn),
                        ),
                      ],
                      if (snap.smart.state != SmartRestState.none) ...[
                        const SizedBox(height: 8),
                        Text(
                          SovereignIntelligenceCopy.smartRestBanner(
                            stateName: snap.smart.state.name,
                            clock: SmartRestAdvisor.formatRest(
                              snap.smart.restRemainingSec ?? 0,
                            ),
                            bpm: snap.smart.bpm,
                            dropBpm: snap.smart.dropBpm,
                          ),
                          style: AppTheme.f(
                            13,
                            weight: FontWeight.w700,
                            color: snap.smart.state == SmartRestState.aboveCeiling
                                ? gc.danger
                                : gc.sage,
                          ),
                        ),
                      ],
                      if (snap.bpm != null &&
                          snap.ceiling != null &&
                          snap.bpm! >= snap.ceiling!) ...[
                        const SizedBox(height: 6),
                        Text(
                          SovereignIntelligenceCopy.msg52,
                          style: AppTheme.s(12.5, color: gc.danger),
                        ),
                      ],
                      if (_recovery != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          SovereignIntelligenceCopy.observedDropLine(
                            _recovery!['endBpm'],
                            _recovery!['afterBpm'],
                          ),
                          style: AppTheme.f(13, weight: FontWeight.w700, color: gc.sage),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          SovereignIntelligenceCopy.msg53,
                          style: AppTheme.s(12, color: gc.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (snap.active || snap.serious) ...[
                SovereignCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: snap.warn ? gc.danger : gc.border,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _advice(snap.action, snap.cardio),
                        style: AppTheme.s(
                          13.5,
                          weight: FontWeight.w600,
                          color: snap.warn ? gc.danger : gc.text,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        SovereignCopy.coachHelp,
                        style: AppTheme.s(12, color: gc.textSecondary),
                      ),
                      const SizedBox(height: 10),
                      SovereignPillButton(
                        text: _symptoms
                            ? SovereignCopy.symptomsActive
                            : SovereignCopy.symptoms,
                        icon: Icons.warning_amber_rounded,
                        danger: true,
                        selected: _symptoms,
                        onTap: () {
                          setState(() => _symptoms = true);
                          _bumpSheet();
                          unawaited(SovereignWorkoutLink.mark(s, 'symptoms'));
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              SovereignPillButton(
                text: SovereignCopy.openSensorSettings,
                icon: Icons.settings_bluetooth_rounded,
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SovereignHeartScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.session.manual || widget.session.complete) {
      return const SizedBox.shrink();
    }
    return SovereignLocaleBuilder(
      builder: (context) {
        final gc = sovereignColors(context);
        final s = widget.session;
        final snap = _computeSnapshot(s);
        final zone = snap.bpm != null && snap.hrMax != null
            ? HeartZones.zone(snap.bpm!, snap.hrMax!)
            : null;
        final aboveCeiling =
            snap.smart.state == SmartRestState.aboveCeiling ||
                (snap.bpm != null &&
                    snap.ceiling != null &&
                    snap.bpm! >= snap.ceiling!);
        final borderColor = snap.serious || aboveCeiling
            ? gc.danger
            : snap.warn || snap.cautiousToday
                ? gc.warn
                : snap.active
                    ? gc.sage.withValues(alpha: 0.7)
                    : gc.border.withValues(alpha: 0.8);

        final String middleText;
        final Color middleColor;
        if (snap.smart.state != SmartRestState.none) {
          middleText = SovereignIntelligenceCopy.smartRestCompact(
            stateName: snap.smart.state.name,
            clock: SmartRestAdvisor.formatRest(snap.smart.restRemainingSec ?? 0),
            bpm: snap.smart.bpm,
            dropBpm: snap.smart.dropBpm,
          );
          middleColor = aboveCeiling ? gc.danger : gc.accent;
        } else if (snap.pending?.prescription != null &&
            prescriptionLabel(snap.pending!.prescription!).isNotEmpty) {
          middleText = prescriptionLabel(snap.pending!.prescription!);
          middleColor = gc.brass;
        } else if (snap.cautiousToday) {
          middleText = SovereignIntelligenceCopy.cautionShort;
          middleColor = gc.warn;
        } else if (snap.active) {
          middleText = SovereignCopy.coachShortBadge(snap.action.name);
          middleColor = snap.warn ? gc.warn : gc.sage;
        } else {
          middleText = SovereignCopy.localBle;
          middleColor = gc.textSecondary;
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                button: true,
                label: snap.bpm == null
                    ? '${SovereignCopy.workoutMonitor}, $middleText'
                    : '${snap.bpm} bpm, $middleText',
                child: Material(
                  color: gc.bgRaised,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(
                      color: borderColor,
                      width: snap.serious || aboveCeiling ? 1.5 : 1.0,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _openWorkoutSheet,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.favorite_rounded,
                              size: 19,
                              color: snap.active
                                  ? (snap.bpm == null ? gc.warn : gc.danger)
                                  : gc.textTertiary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              snap.bpm == null ? 'Polar' : '${snap.bpm}',
                              style: sovereignNumStyle(
                                16,
                                weight: FontWeight.w800,
                                color: gc.text,
                              ),
                            ),
                            if (snap.bpm != null) ...[
                              const SizedBox(width: 3),
                              Text(
                                'bpm',
                                style: AppTheme.f(
                                  12,
                                  weight: FontWeight.w700,
                                  color: gc.textSecondary,
                                ),
                              ),
                            ],
                            if (zone != null && zone > 0) ...[
                              const SizedBox(width: 6),
                              SovereignBadge(text: 'Z$zone', color: gc.accent),
                            ],
                            const SizedBox(width: 10),
                            Container(
                              width: 1,
                              height: 22,
                              color: gc.border.withValues(alpha: 0.7),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                middleText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: sovereignNumStyle(
                                  12.5,
                                  weight: FontWeight.w700,
                                  color: middleColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (_timedSet != null &&
                                snap.ex != null &&
                                snap.pending != null)
                              SovereignPillButton(
                                text: SovereignIntelligenceCopy.stopSetTimer(
                                  _workWatch.elapsed.inSeconds,
                                ),
                                primary: true,
                                compact: true,
                                onTap: () => _toggleTiming(
                                  s,
                                  snap.ex!,
                                  snap.pending!,
                                ),
                              )
                            else if (!snap.active)
                              SovereignPillButton(
                                text: SovereignCopy.connectShort,
                                compact: true,
                                onTap: _busy ? null : _start,
                              )
                            else
                              SizedBox(
                                width: 36,
                                height: 48,
                                child: Icon(
                                  Icons.tune_rounded,
                                  size: 18,
                                  color: gc.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (snap.serious) ...[
                const SizedBox(height: 6),
                SovereignCard(
                  padding: const EdgeInsets.all(10),
                  borderColor: gc.danger,
                  color: gc.danger.withValues(alpha: 0.14),
                  child: Text(
                    SovereignCopy.adviceStop,
                    style: AppTheme.s(
                      12.5,
                      weight: FontWeight.w700,
                      color: gc.danger,
                    ),
                  ),
                ),
              ],
              if (_error != null && _error!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.s(12, color: gc.danger),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Compact 48dp live Polar heart-rate pill for HIIT / CircuitScreen runs.
class SovereignCircuitHeartPill extends StatefulWidget {
  const SovereignCircuitHeartPill({super.key});

  @override
  State<SovereignCircuitHeartPill> createState() =>
      _SovereignCircuitHeartPillState();
}

class _SovereignCircuitHeartPillState extends State<SovereignCircuitHeartPill>
    with WidgetsBindingObserver {
  Timer? _timer;
  late final _pulse = PolarPulse(() {
    if (mounted) setState(() {});
  });
  Map<dynamic, dynamic> _status = {};
  bool _polling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_poll());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_poll()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _pulse.stop();
      _timer?.cancel();
      _timer = null;
    } else if (mounted) {
      _timer ??=
          Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_poll()));
      unawaited(_poll());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulse.stop();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final status = await SovereignWorkoutLink.status();
      if (!mounted || _timer == null) return;
      _pulse.updateStatus(status);
      setState(() => _status = status);
    } catch (_) {
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) => SovereignLocaleBuilder(
        builder: (context) {
          final gc = sovereignColors(context);
          final bpm = _pulse.bpm;
          final rawMax = _status['hrMax'] is int ? _status['hrMax'] as int : null;
          final hrMax =
              rawMax != null && rawMax >= 100 && rawMax <= 250 ? rawMax : null;
          final zone =
              bpm != null && hrMax != null ? HeartZones.zone(bpm, hrMax) : null;
          final connected =
              _status['state'] == 'connected' || _status['recording'] == true;

          return Center(
            child: Semantics(
              button: true,
              label: bpm == null
                  ? SovereignCopy.connectStart
                  : '$bpm bpm${zone != null && zone > 0 ? ', Z$zone' : ''}',
              child: Material(
                color: gc.bgRaised,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                  side: BorderSide(
                    color: connected
                        ? gc.danger.withValues(alpha: 0.45)
                        : gc.border,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.of(context)
                        .push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SovereignHeartScreen(),
                          ),
                        )
                        .then((_) => _poll());
                  },
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minHeight: 48, minWidth: 120),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.favorite_rounded,
                            size: 17,
                            color: connected ? gc.danger : gc.textTertiary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            bpm != null
                                ? '$bpm bpm'
                                : (connected
                                    ? SovereignCopy.recordingActive
                                    : SovereignCopy.connectStart),
                            style: sovereignNumStyle(
                              13.5,
                              weight: FontWeight.w800,
                              color: gc.text,
                            ),
                          ),
                          if (zone != null && zone > 0) ...[
                            const SizedBox(width: 8),
                            SovereignBadge(text: 'Z$zone', color: gc.accent),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
