import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/l10n/sovereign_locale.dart';
import 'package:gymmane/screens/vo2_screen.dart';
import 'package:gymmane/services/local_store.dart';
import 'package:gymmane/services/outdoor_gps.dart';
import 'package:gymmane/services/vo2_coach.dart';
import 'package:gymmane/state/fit_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> fix(int second, double north,
    {int accuracy = 4, int age = 0, double? speed}) => {
  'state': 'fix', 'time': second * 1000, 'age': age, 'accuracy': accuracy,
  'latitude': north / 111195, 'longitude': 0.0, 'speed': speed, 'satellites': 8,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = OutdoorGps.channel;
  const heart = MethodChannel('gymmane/sovereign-heart');
  final calls = <String>[];
  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(heart, null);
  });

  testWidgets('only two fresh, accurate, ordered satellite fixes unlock GPS', (tester) async {
    final gps = OutdoorGps();
    for (final sport in Sport.values.where((s) => !s.outdoor)) {
      gps.enable(sport);
      expect(gps.enabled, isFalse);
      expect(gps.canStart, isTrue);
    }
    expect(calls, isEmpty);
    gps.enable(Sport.run);
    for (final state in ['permission', 'disabled', 'unavailable', 'searching']) {
      gps.update({'state': state});
      expect(gps.state.name, state);
      expect(gps.canStart, isFalse);
    }
    gps.update(fix(1, 0, accuracy: 16));
    expect(gps.state, GpsState.weak);
    gps.update(fix(2, 0, age: 5000));
    gps.update(fix(3, 0));
    gps.update(fix(3, 20));
    expect(gps.ready, isFalse);
    gps.update(fix(4, 0, age: 100));
    expect(gps.ready, isTrue);
    expect(gps.satellites, 8);
    await tester.pump(const Duration(milliseconds: 4901));
    expect(gps.canStart, isFalse);
    expect(gps.state, GpsState.lost);
    gps.dispose();
    expect(calls, ['watch', 'stop']);
  });

  testWidgets('distance excludes preparation, drift, pauses, jumps and signal gaps', (tester) async {
    final gps = OutdoorGps()..enable(Sport.run);
    gps.update(fix(1, 0));
    gps.update(fix(2, 8));
    gps.startSegment();
    gps.update(fix(3, 12));
    gps.update(fix(4, 16, speed: 0));
    gps.update(fix(5, 17));
    expect(gps.meters, 0);
    gps.update(fix(6, 20));
    expect(gps.meters, 4);
    gps.pause();
    gps.update(fix(7, 27));
    gps.startSegment();
    gps.update(fix(8, 30));
    gps.update(fix(9, 36));
    expect(gps.meters, 10);
    expect(gps.partial, isFalse);
    gps.update(fix(10, 300));
    expect(gps.ready, isFalse);
    expect(gps.partial, isTrue);
    gps.update(fix(11, 40));
    gps.update(fix(12, 45));
    expect(gps.meters, 15);
    gps.update(fix(25, 100));
    gps.update(fix(26, 105));
    expect(gps.meters, 20);
    gps.update(fix(27, 180, accuracy: 50));
    gps.update(fix(28, 120));
    gps.update(fix(29, 124));
    expect(gps.meters, 24);
    gps.suspend();
    gps.update(fix(30, 134));
    gps.watch();
    gps.update(fix(35, 155));
    gps.update(fix(36, 159));
    expect(gps.meters, 24);
    gps.stop();
    expect(gps.enabled, isFalse);
    expect(gps.meters, 0);
    gps.dispose();
  });

  test('distance survives restore and rating without coordinates or changes to old records', () {
    for (final sport in Sport.values) {
      final s = AerobicSession(Protocol.monitor, 1, 180, null, null, sport: sport);
      for (var i = 0; i < 300; i++) {
        s.tick(115);
      }
      final at = DateTime(2026, 3, 1);
      final raw = s.report(at, rpe: 4, distanceMeters: 1350, distancePartial: true).json();
      final json = jsonEncode(raw);
      expect(json, isNot(contains('latitude')));
      expect(json, isNot(contains('longitude')));
      final report = AerobicLog.decode(jsonDecode('[$json]')).single.cardio!;
      expect(report.distanceMeters, sport.outdoor ? 1350 : null);
      expect(report.distancePartial, sport.outdoor);
      expect(report.rpe, 4);
      final old = s.report(at).json();
      expect(AerobicLog.decode([old]).single.json(), old);
      for (final v in [-1, 400000, 1.5, '2 km']) {
        (raw['cardio'] as Map)['distanceMeters'] = v;
        expect(AerobicLog.decode([raw]).single.cardio!.distanceMeters, isNull);
      }
    }
  });

  Future<void> launch(WidgetTester tester, {required bool connected}) async {
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    fit.resetAllData();
    final previous = SovereignLocale.mode;
    SovereignLocale.setMode('ro');
    addTearDown(() => SovereignLocale.setMode(previous));
    tester.view.physicalSize = const Size(540, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    messenger.setMockMethodCallHandler(heart, (call) async {
      if (call.method != 'status') return null;
      return {
        'state': connected ? 'connected' : 'idle', 'bpm': connected ? 115 : null,
        'hrMax': 180, 'sampleAgeMs': 100,
      };
    });
    await tester.pumpWidget(const MaterialApp(home: Vo2Screen()));
    await tester.pumpAndSettle();
  }

  Future<void> send(WidgetTester tester, Map<String, dynamic> data) async {
    await messenger.handlePlatformMessage(channel.name,
        channel.codec.encodeMethodCall(MethodCall('update', data)), null);
    await tester.pump();
  }

  testWidgets('outdoor run gates Start, displays GPS and keeps distance through RPE', (tester) async {
    await launch(tester, connected: true);
    expect(calls, isEmpty);
    await tester.tap(find.text('Monitorizare liberă'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exterior · GPS'));
    await tester.pumpAndSettle();
    final start = find.widgetWithText(FilledButton, 'Începe');
    expect(tester.widget<FilledButton>(start).onPressed, isNull);
    await send(tester, {'state': 'permission'});
    await tester.tap(find.text('Permite localizarea'));
    await tester.pump();
    expect(calls, ['watch', 'permission']);
    await send(tester, fix(1, 0));
    expect(tester.widget<FilledButton>(start).onPressed, isNull);
    await send(tester, fix(2, 0));
    expect(find.text('GPS pregătit'), findsWidgets);
    await tester.tap(start);
    await tester.pump();
    await send(tester, fix(3, 0));
    await send(tester, fix(4, 6));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('6 m'), findsOneWidget);
    await send(tester, {'state': 'disabled'});
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('0:02'), findsWidgets);
    await tester.tap(find.text('Pauză'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Încheie și salvează'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '4').last);
    await tester.pumpAndSettle();
    final report = fit.aerobicLogs.single.cardio!;
    expect(report.distanceMeters, 6);
    expect(report.distancePartial, isTrue);
    expect(report.rpe, 4);
    expect(calls.last, 'stop');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('road cycling waits for GPS, indoor and timer-only remain independent', (tester) async {
    await launch(tester, connected: false);
    await tester.tap(find.text('Bicicletă'));
    await tester.pumpAndSettle();
    expect(calls, ['watch']);
    final timer = find.text('Pornește doar cronometrul (fără Polar)');
    expect(tester.widget<OutlinedButton>(find.ancestor(of: timer,
        matching: find.byWidgetPredicate((w) => w is OutlinedButton))).onPressed, isNull);
    await send(tester, fix(1, 0));
    await send(tester, fix(2, 5));
    await tester.tap(timer);
    await tester.pump();
    await send(tester, fix(3, 10));
    await send(tester, fix(4, 25));
    expect(find.text('15 m'), findsOneWidget);
    await tester.tap(find.text('Oprește fără salvare'));
    await tester.pumpAndSettle();
    expect(fit.aerobicLogs, isEmpty);
    await tester.tap(find.text('Bicicletă fitness'));
    await tester.pumpAndSettle();
    expect(calls, ['watch', 'stop']);
    expect(find.text('Exterior · GPS'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
