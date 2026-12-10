import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/live_session.dart';
import 'package:gymmane/services/sovereign_workout_link.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SovereignWorkoutLink.channel, null);
    SovereignWorkoutLink.resetForTest();
  });

  test('A04: finish during in-flight auto-start stops orphan sensor recording', () async {
    SovereignWorkoutLink.androidOverride = true;
    var recording = false;
    var recordingId = 42;
    final startGate = Completer<void>();
    final calls = <String>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SovereignWorkoutLink.channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'status':
          return {
            'state': 'connected',
            'autoWorkout': true,
            'recording': recording,
            'recordingId': recording ? recordingId : null,
          };
        case 'start':
          await startGate.future;
          recording = true;
          return null;
        case 'finishWorkout':
          recording = false;
          return {'count': 0};
        default:
          return null;
      }
    });

    final s = WorkoutSession();
    final startFuture = SovereignWorkoutLink.startFor(s, startSensor: false);
    // Let startFor reach the suspended 'start' invokeMethod call.
    await Future<void>.delayed(const Duration(milliseconds: 10));
    s.complete = true;
    final finishFuture = SovereignWorkoutLink.finish(s, complete: false);
    startGate.complete();
    await Future.wait([startFuture, finishFuture]);

    expect(recording, isFalse);
    expect(SovereignWorkoutLink.linked(s), isFalse);
    expect(calls, contains('finishWorkout'));
  });

  test('late sensor connection starts one opted-in workout recording', () async {
    SovereignWorkoutLink.androidOverride = true;
    final session = WorkoutSession();
    var recording = false;
    var starts = 0;
    var connected = false;
    var measuringPpi = false;
    Map<String, dynamic> status() => {
      'state': connected ? 'connected' : 'idle',
      'stream': {'type': 3, 'active': measuringPpi},
      'autoWorkout': true,
      'recording': recording,
      'recordingId': recording ? 5 : null,
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SovereignWorkoutLink.channel, (call) async {
      if (call.method == 'status') return status();
      if (call.method == 'start') {
        starts++;
        recording = true;
      }
      return null;
    });
    await SovereignWorkoutLink.startFor(session, startSensor: false);
    expect(starts, 0);
    connected = true;
    measuringPpi = true;
    await SovereignWorkoutLink.onSensorStatus(session, status());
    expect(starts, 0);
    measuringPpi = false;
    await SovereignWorkoutLink.onSensorStatus(session, status());
    expect(SovereignWorkoutLink.linked(session), isTrue);
    recording = false;
    SovereignWorkoutLink.reconcileStatus(status());
    await SovereignWorkoutLink.onSensorStatus(session, status());
    expect(starts, 1);
  });

  test('W03 & lifecycle: setEvent ignores out-of-bounds indices and reconciles native stop/reconnect', () async {
    SovereignWorkoutLink.androidOverride = true;
    var recording = false;
    var state = 'connected';
    final events = <Map<dynamic, dynamic>>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SovereignWorkoutLink.channel, (call) async {
      switch (call.method) {
        case 'status':
          return {
            'state': state,
            'reconnecting': state == 'reconnecting',
            'recording': recording,
            'recordingId': recording ? 7 : null,
          };
        case 'start':
          recording = true;
          return null;
        case 'event':
          events.add((call.arguments as Map).cast<dynamic, dynamic>());
          return 7;
        case 'finishWorkout':
          recording = false;
          return {'count': 10, 'avg': 132.4, 'max': 164};
        default:
          return null;
      }
    });

    final s = WorkoutSession()
      ..exercises = [
        SessionExercise('bench', 'Bench Press', 'chest', [SessionSet(10, 60, true)]),
      ];

    await SovereignWorkoutLink.startFor(s, startSensor: true);
    expect(SovereignWorkoutLink.linked(s), isTrue);

    // Out-of-bounds indices must not throw (W03).
    await SovereignWorkoutLink.setEvent(s, -1, 0, 'set_done');
    await SovereignWorkoutLink.setEvent(s, 5, 0, 'set_done');
    await SovereignWorkoutLink.setEvent(s, 0, 9, 'set_done');
    await SovereignWorkoutLink.setEvent(s, 0, 0, 'set_done');
    expect(events.where((e) => e['kind'] == 'set_done'), hasLength(1));

    // Bounded BLE auto-reconnect preserves workout linkage.
    state = 'reconnecting';
    await SovereignWorkoutLink.status();
    expect(SovereignWorkoutLink.linked(s), isTrue);

    // Final native disconnect clears stale Dart linkage.
    state = 'idle';
    recording = false;
    await SovereignWorkoutLink.status();
    expect(SovereignWorkoutLink.linked(s), isFalse);
  });
}
