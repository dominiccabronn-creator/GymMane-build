import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/live_session.dart';
import '../models/workout.dart';
import 'host.dart';

/// Explicitly started recordings only. Workout data stays on the device.
class SovereignWorkoutLink {
  static const channel = MethodChannel('gymmane/sovereign-heart');
  static WorkoutSession? _linked;
  static WorkoutSession? _awaitingSensor;
  static int? _recordingId;
  static String? _workoutKey;
  static Future<void> _opTail = Future<void>.value();
  static final Set<WorkoutSession> _finishedEarly = Set<WorkoutSession>.identity();
  static String? lastError;

  @visibleForTesting
  static bool? androidOverride;

  static bool get _enabled => androidOverride ?? onAndroid;

  static bool linked(WorkoutSession s) => identical(_linked, s) && _recordingId != null;

  @visibleForTesting
  static void resetForTest() {
    _linked = null;
    _recordingId = null;
    _workoutKey = null;
    _opTail = Future<void>.value();
    _awaitingSensor = null;
    _finishedEarly.clear();
    lastError = null;
    androidOverride = null;
  }

  static Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _opTail = _opTail.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  static void _clearLink() {
    _linked = null;
    _recordingId = null;
    _workoutKey = null;
  }

  /// Reconcile local linkage with native recorder state. Keep linkage while
  /// native BLE is actively attempting bounded auto-reconnect for the same ID.
  static void reconcileStatus(Map<dynamic, dynamic> st) {
    if (_linked == null) return;
    final rec = st['recording'] == true;
    final reconnecting = st['state'] == 'reconnecting' || st['reconnecting'] == true;
    final id = st['recordingId'];
    if ((!rec && !reconnecting) || (rec && id != _recordingId)) {
      _clearLink();
    }
  }

  static Future<Map<dynamic, dynamic>> status() async {
    if (!_enabled) return {};
    final st = await channel.invokeMapMethod<dynamic, dynamic>('status') ?? {};
    reconcileStatus(st);
    return st;
  }

  static Future<void> startFor(WorkoutSession s, {bool startSensor = true}) async {
    if (!_enabled || s.manual || s.complete) return;
    return _serialized(() async {
      if (s.complete || _finishedEarly.remove(s)) return;
      lastError = null;
      var startedHere = false;
      try {
        var st = await status();
        if (s.complete || _finishedEarly.remove(s)) return;
        if (linked(s) && st['recordingId'] == _recordingId) return;
        if (_linked != null && !identical(_linked, s)) return;
        if (st['recording'] != true) {
          if (!startSensor && st['autoWorkout'] != true) return;
          if (!startSensor && !_readyForWorkout(st)) {
            _awaitingSensor = s;
            return;
          }
          if (st['state'] != 'connected') {
            throw StateError('Conectează mai întâi senzorul Bluetooth.');
          }
          await channel.invokeMethod<void>('start');
          startedHere = true;
          st = await status();
        }
        final id = st['recordingId'];
        if (id is! int) throw StateError('Înregistrarea nu a pornit.');
        if (s.complete || _finishedEarly.remove(s)) {
          if (startedHere) {
            await channel.invokeMapMethod<dynamic, dynamic>(
                'finishWorkout', {'id': id, 'complete': false});
          }
          return;
        }
        _awaitingSensor = null;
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
      }
    });
  }

  static bool _readyForWorkout(Map<dynamic, dynamic> st) {
    final stream = st['stream'];
    final measuringPpi = stream is Map && stream['active'] == true && stream['type'] == 3;
    return st['state'] == 'connected' && !measuringPpi;
  }

  static Future<void> onSensorStatus(WorkoutSession s, Map<dynamic, dynamic> st) async {
    if (!identical(_awaitingSensor, s)) return;
    if (s.complete || st['autoWorkout'] != true) {
      _awaitingSensor = null;
    } else if (_readyForWorkout(st)) {
      _awaitingSensor = null;
      await startFor(s, startSensor: false);
    }
  }

  static Future<void> mark(WorkoutSession s, String kind, [Map<String, dynamic> data = const {}]) async {
    if (!_enabled || !linked(s)) return;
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
    if (!_enabled) return null;
    if (identical(_awaitingSensor, s)) _awaitingSensor = null;
    if (!linked(s)) _finishedEarly.add(s);
    return _serialized(() async {
      _finishedEarly.remove(s);
      if (!linked(s)) return null;
      final id = _recordingId;
      final key = _workoutKey;
      await mark(s, 'workout_end', {'complete': complete});
      _clearLink();
      try {
        return await channel.invokeMapMethod<dynamic, dynamic>(
            'finishWorkout', {'id': id, 'key': key, 'complete': complete});
      } catch (e) {
        lastError = e.toString();
        return null;
      }
    });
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
