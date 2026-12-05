import 'dart:async';
import 'package:flutter/material.dart';
import '../models/live_session.dart';
import '../models/workout.dart';
import '../services/heart_coach.dart';
import '../services/sovereign_workout_link.dart';
import '../state/fit_state.dart';
import 'sovereign_heart_screen.dart';

/// Advisory-only panel; existing workout plans are never changed automatically.
class SovereignWorkoutPanel extends StatefulWidget {
  const SovereignWorkoutPanel({super.key, required this.session});
  final WorkoutSession session;

  @override
  State<SovereignWorkoutPanel> createState() => _SovereignWorkoutPanelState();
}

class _SovereignWorkoutPanelState extends State<SovereignWorkoutPanel> {
  Timer? _timer;
  Map<dynamic, dynamic> _status = {};
  Map<dynamic, dynamic>? _window;
  bool _polling = false;
  bool _busy = false;
  bool _symptoms = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_poll());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_poll()));
  }

  @override
  void didUpdateWidget(covariant SovereignWorkoutPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session)) {
      _symptoms = false;
      _window = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_polling || _busy) return;
    _polling = true;
    try {
      final status = await SovereignWorkoutLink.status();
      final window = await SovereignWorkoutLink.setWindow(widget.session);
      if (mounted) setState(() {
        _status = status;
        _window = window;
        _error = SovereignWorkoutLink.lastError;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally { _polling = false; }
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      if (_status['state'] != 'connected' && _status['recording'] != true) {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SovereignHeartScreen()));
      }
      if (!mounted) return;
      await SovereignWorkoutLink.startFor(widget.session);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        unawaited(_poll());
      }
    }
  }

  String _advice(CoachAction a, SessionExercise? ex, bool cardio) {
    switch (a) {
      case CoachAction.stop:
        return 'Oprește efortul. Dacă ai durere toracică, senzație de leșin sau lipsă severă/neobișnuită de aer, solicită ajutor medical urgent (112 dacă simptomele sunt severe).';
      case CoachAction.ease:
        return 'Redu ritmul sau întrerupe efortul și verifică simptomele și semnalul. Nu crește intensitatea.';
      case CoachAction.rest:
        return 'Prelungește pauza și verifică respirația, tehnica și recuperarea musculară. Nu crește greutatea acum.';
      case CoachAction.insufficient:
        return 'Date insuficiente: semnalul Polar sau RPE lipsesc. Urmează planul și nu crește sarcina doar pe baza pulsului.';
      case CoachAction.maintain:
        return cardio ? 'Menține ritmul planificat dacă te simți bine. Compară durata și distanța la același efort.' :
            'Menține încărcarea planificată; nu forța repetări suplimentare.';
      case CoachAction.considerReps:
        return 'Dacă tehnica rămâne bună și intervalul planificat permite, poți încerca o repetare în plus la aceeași greutate. Nu crește și greutatea simultan.';
      case CoachAction.reviewProgression:
        return 'Mai multe sesiuni comparabile au avut efort moderat. După încheiere, reevaluează progresia planului GymMane. Confirmă tu modificarea; nu se schimbă automat sarcina.';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.session.manual || widget.session.complete) return const SizedBox.shrink();
    final s = widget.session;
    final ex = s.exercises.isEmpty ? null : s.exercises[s.currentIndex.clamp(0, s.exercises.length - 1)];
    final cardio = ex != null && fit.modeOf(ex.id) == 'cardio';
    final completed = ex?.sets.where((st) => st.done && st.kind == SetKind.normal).toList() ?? <SessionSet>[];
    final latest = completed.isEmpty ? null : completed.last;
    final rpe = latest?.rpe;
    final bpm = _status['bpm'] is int ? _status['bpm'] as int : null;
    final ceiling = _status['ceiling'] is int ? _status['ceiling'] as int : null;
    final active = _status['recording'] == true && SovereignWorkoutLink.linked(s);
    var completedTarget = false;
    var repeatedSuccess = false;
    if (ex != null && latest != null && !cardio && fit.hasProgress(ex.id) && fit.modeOf(ex.id).isEmpty) {
      final rule = fit.progressRule(ex.id);
      if (rule.usesRange) {
        completedTarget = latest.weakReps >= rule.low && latest.weakReps < rule.high;
        final working = ex.sets.where((st) => st.kind == SetKind.normal).toList();
        final allTop = working.isNotEmpty && working.every((st) => st.done && st.weakReps >= rule.high
            && st.rpe != null && st.rpe! <= 8);
        if (allTop) {
          final prior = fit.progressHistory(ex.id).take(2).toList();
          repeatedSuccess = prior.length == 2 && prior.every((h) => working.every((st) =>
              h.ex.workingSets.any((p) => p.kind == SetKind.normal && (p.weight-st.weight).abs() < .01
                  && p.reps >= rule.high && p.rpe != null && p.rpe! <= 8)));
          completedTarget = repeatedSuccess;
        }
      }
    }
    final action = HeartCoach.assess(symptoms: _symptoms, signalValid: active && bpm != null,
        cardio: cardio, bpm: bpm, personalCeiling: ceiling, rpe: rpe,
        completedTarget: completedTarget, repeatedSuccess: repeatedSuccess, deload: s.deload);
    final serious = action == CoachAction.stop;
    final warn = serious || action == CoachAction.ease || action == CoachAction.rest;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.favorite, color: active ? Colors.red : Theme.of(context).colorScheme.outline),
            const SizedBox(width: 8),
            Expanded(child: Text(active ? 'Polar · înregistrare activă' : 'Polar · monitorizare antrenament',
                style: const TextStyle(fontWeight: FontWeight.bold))),
            Text(bpm == null ? '— bpm' : '$bpm bpm'),
          ]),
          if (!active)
            TextButton(onPressed: _busy ? null : _start, child: const Text('Conectează / pornește înregistrarea')),
          if (active) ...[
            Text(ex == null ? 'Sesiune activă' : ex.name + (cardio ? ' · cardio' : ' · forță / exercițiu')),
            if (latest != null)
              Text('Ultimul set: ' + latest.weakReps.toString() + ' rep. · ' + latest.weight.toString() + ' kg · RPE ' + (rpe?.toString() ?? '—')),
            if (_window != null && (_window!['count'] as num? ?? 0) > 0)
              Text('Puls observat în cele 20 s înainte de ultimul marcaj: ' +
                ((_window!['avg'] as num?)?.round().toString() ?? '—') + ' mediu / ' +
                (_window!['max']?.toString() ?? '—') + ' max bpm (' +
                _window!['count'].toString() + ' mostre). ' + (_window!['exercise']?.toString() ?? '')),
            if (bpm == null) const Text('Semnal absent sau vechi. Verifică senzorul.'),
          ],
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (active || serious) ...[
            const Divider(),
            Text(_advice(action, ex, cardio), style: TextStyle(
                color: warn ? Theme.of(context).colorScheme.error : null)),
            const Text('Sugestii orientative, nu evaluare medicală. Pulsul nu măsoară direct oboseala musculară.'),
            TextButton(
              onPressed: () {
                setState(() => _symptoms = true);
                unawaited(SovereignWorkoutLink.mark(s, 'symptoms'));
              },
              child: const Text('Am simptome neobișnuite'),
            ),
          ],
        ]),
      ),
    );
  }
}
