import 'package:flutter/services.dart';
import '../models/live_session.dart';
import '../models/workout.dart';
import 'host.dart';

/// Explicitly started recordings only. Workout data stays on the device.
class SovereignWorkoutLink {
  static const channel = MethodChannel('gymmane/sovereign-heart');
  static WorkoutSession? _linked;
  static int? _recordingId;
  static String? _workoutKey;
  static bool _starting = false;
  static String? lastError;

  static bool linked(WorkoutSession s) => identical(_linked, s) && _recordingId != null;

  static Future<Map<dynamic, dynamic>> status() async {
    if (!onAndroid) return {};
    return await channel.invokeMapMethod<dynamic, dynamic>('status') ?? {};
  }

  static Future<void> startFor(WorkoutSession s, {bool startSensor = true}) async {
    if (!onAndroid || s.manual || s.complete || _starting) return;
    _starting = true;
    lastError = null;
    try {
      var st = await status();
      if (s.complete) return;
      if (linked(s) && st['recordingId'] == _recordingId) return;
      if (_linked != null && !identical(_linked, s)) return;
      if (st['recording'] != true) {
        if (!startSensor && st['autoWorkout'] != true) return;
        if (!startSensor && st['state'] != 'connected') return;
        if (st['state'] != 'connected') {
          throw StateError('Conectează mai întâi senzorul Bluetooth.');
        }
        await channel.invokeMethod<void>('start');
        st = await status();
      }
      final id = st['recordingId'];
      if (id is! int) throw StateError('Înregistrarea nu a pornit.');
      if (s.complete) {
        if (startSensor) {
          await channel.invokeMapMethod<dynamic, dynamic>('finishWorkout', {'id': id, 'complete': false});
        }
        return;
      }
      _linked = s;
      _recordingId = id;
      _workoutKey = DateTime.now().microsecondsSinceEpoch.toString();
      await mark(s, 'workout_start', {
        'name': s.name, 'routineId': s.routineId,
        'exercises': s.exercises.map((e) => {'id': e.id, 'name': e.name, 'primary': e.primary}).toList(),
      });
    } catch (e) {
      lastError = e.toString();
      if (startSensor) rethrow;
    } finally {
      _starting = false;
    }
  }

  static Future<void> mark(WorkoutSession s, String kind, [Map<String, dynamic> data = const {}]) async {
    if (!onAndroid || !linked(s)) return;
    try {
      await channel.invokeMethod<int>('event', {
        'recordingId': _recordingId, 'workoutKey': _workoutKey,
        'kind': kind, ...data,
      });
    } catch (e) {
      lastError = e.toString();
    }
  }

  static Future<void> setEvent(WorkoutSession s, int exIdx, int setIdx, String kind) async {
    if (!linked(s) || exIdx < 0 || exIdx >= s.exercises.length) return;
    final ex = s.exercises[exIdx];
    if (setIdx < 0 || setIdx >= ex.sets.length) return;
    final st = ex.sets[setIdx];
    await mark(s, kind, {
      'exerciseId': ex.id, 'exerciseName': ex.name, 'muscle': ex.primary,
      'exerciseIndex': exIdx, 'setIndex': setIdx, 'routineSlot': ex.routineSlot,
      'setKind': st.kind.name, 'reps': st.weakReps, 'repsLeft': st.reps,
      'repsRight': st.repsR, 'weightKg': st.weight,
      'rpe': st.rpe, 'seconds': st.sec, 'distanceKm': st.km,
      'plannedRestSec': st.rest, 'done': st.done,
    });
  }

  /// A separately saved recording remains accessible even if the workout
  /// was discarded. Never stop a different recording.
  static Future<Map<dynamic, dynamic>?> finish(WorkoutSession s, {required bool complete}) async {
    if (!onAndroid || !linked(s)) return null;
    final id = _recordingId;
    final key = _workoutKey;
    await mark(s, 'workout_end', {'complete': complete});
    _linked = null;
    _recordingId = null;
    _workoutKey = null;
    try {
      return await channel.invokeMapMethod<dynamic, dynamic>('finishWorkout', {'id': id, 'key': key, 'complete': complete});
    } catch (e) {
      lastError = e.toString();
      return null;
    }
  }

  static Future<Map<dynamic, dynamic>?> setWindow(WorkoutSession s) async {
    if (!linked(s)) return null;
    return await channel.invokeMapMethod<dynamic, dynamic>('setWindow', {
      'id': _recordingId, 'key': _workoutKey,
    });
  }

  static void applySummary(LoggedSession entry, Map<dynamic, dynamic> summary) {
    final avg = summary['avg'], max = summary['max'], count = summary['count'];
    if (count is! num || count <= 0 || avg is! num || max is! num) return;
    entry.hrAvg = avg.round();
    entry.hrMax = max.round();
  }
}
