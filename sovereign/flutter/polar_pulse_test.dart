import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/l10n/sovereign_locale.dart';
import 'package:gymmane/models/live_session.dart';
import 'package:gymmane/screens/sovereign_heart_screen.dart';
import 'package:gymmane/screens/sovereign_workout_panel.dart';
import 'package:gymmane/screens/vo2_screen.dart';
import 'package:gymmane/services/local_store.dart';
import 'package:gymmane/services/polar_pulse.dart';
import 'package:gymmane/services/sovereign_workout_link.dart';
import 'package:gymmane/state/fit_state.dart';
import 'package:gymmane/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const events = EventChannel('gymmane/sovereign-pulse');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <String>[];
  Map<String, dynamic> sample(int seq, int? bpm, {int age = 0}) => {
    'pulseSeq': seq,
    'bpm': bpm,
    'sampleAgeMs': age,
    'pulseIntervalMs': 1050,
  };

  Future<void> send(
    WidgetTester tester,
    int seq,
    int? bpm, {
    int age = 0,
  }) async {
    await messenger.handlePlatformMessage(
      events.name,
      events.codec.encodeSuccessEnvelope(sample(seq, bpm, age: age)),
      null,
    );
    await tester.pump(const Duration(milliseconds: 16));
  }

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(MethodChannel(events.name), (
      call,
    ) async {
      calls.add(call.method);
      return null;
    });
  });

  testWidgets(
    'one subscription, ordered samples, contact loss and expiry without polling',
    (tester) async {
      final live = PolarPulse(() {}, isCoaching: () => true);
      final setup = PolarPulse(() {});
      final status = {'state': 'connected', ...sample(1, 105)};
      live.updateStatus(status);
      setup.updateStatus(status);
      await send(tester, 2, 128);
      expect(calls, ['listen']);
      expect(live.bpm, 128);
      expect(setup.bpm, 128);
      expect(setup.intervalMs, 1050);
      live.updateStatus(status); // Delayed status from before packet 2.
      expect(live.bpm, 128);
      await send(tester, 3, null);
      expect(live.bpm, isNull);
      expect(setup.intervalMs, isNull);
      await send(tester, 2, 128);
      expect(live.bpm, isNull);
      await send(tester, 4, 115, age: 2600);
      expect(live.bpm, isNull);
      expect(setup.bpm, 115);
      await send(tester, 5, 110);
      await tester.pump(const Duration(milliseconds: 2000));
      final duplicate = {'state': 'connected', ...sample(5, 110)};
      live.updateStatus(duplicate);
      await tester.pump(const Duration(milliseconds: 510));
      expect(live.bpm, isNull);
      live.updateStatus(duplicate);
      expect(live.bpm, isNull);
      expect(setup.bpm, 110);
      live.stop();
      expect(calls, ['listen']);
      await tester.pump(const Duration(milliseconds: 2510));
      expect(setup.bpm, isNull);
      setup.stop();
      await tester.pump();
      expect(calls, ['listen', 'cancel']);
    },
  );

  Future<void> launch(WidgetTester tester, Widget home) async {
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    fit.resetAllData();
    SovereignWorkoutLink.androidOverride = true;
    addTearDown(SovereignWorkoutLink.resetForTest);
    final previous = SovereignLocale.mode;
    SovereignLocale.setMode('ro');
    addTearDown(() => SovereignLocale.setMode(previous));
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    messenger.setMockMethodCallHandler(SovereignWorkoutLink.channel, (
      call,
    ) async {
      if (call.method == 'status') {
        return {
          'state': 'connected',
          'permission': true,
          'enabled': true,
          'supported': true,
          'hrMax': 180,
          'ceiling': 150,
          ...sample(1, 110),
        };
      }
      if (call.method == 'history' || call.method == 'checkins') return [];
      return null;
    });
    if (home is SovereignWorkoutPanel) {
      fit.session = home.session;
      addTearDown(() => fit.session = null);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(body: home),
      ),
    );
    await tester.pump();
  }

  for (final (label, view, unit) in [
    ('Polar', const SovereignHeartScreen(), ' bpm'),
    ('Circuit', const SovereignCircuitHeartPill(), ' bpm'),
    ('Workout', SovereignWorkoutPanel(session: WorkoutSession()), ''),
  ]) {
    testWidgets('$label shows both edges before the next status poll', (
      tester,
    ) async {
      await launch(tester, view);
      expect(find.text('110$unit'), findsOneWidget);
      await send(tester, 2, 137);
      expect(find.text('137$unit'), findsOneWidget);
      if (view is SovereignHeartScreen) {
        expect(
          find.text('Interval între citiri Bluetooth · 1,1 s'),
          findsOneWidget,
        );
      }
      await send(tester, 3, 108);
      expect(find.text('108$unit'), findsOneWidget);
      await send(tester, 4, null);
      expect(find.text('108$unit'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'live Coach repaints before its clock tick and pauses immediately on an alert',
    (tester) async {
      await launch(tester, const Vo2Screen());
      for (final title in ['Monitorizare liberă', 'Începe']) {
        final item = find.text(title);
        await tester.scrollUntilVisible(
          item,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(item);
        await tester.pump();
      }
      await send(tester, 2, 137);
      expect(find.text('137'), findsOneWidget);
      expect(find.text('Zona 3'), findsOneWidget);
      await send(tester, 3, 109);
      expect(find.text('109'), findsOneWidget);
      expect(find.text('Zona 2'), findsOneWidget);
      expect(find.text('0:01'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('109'), findsWidgets);
      expect(find.text('0:01'), findsWidgets);
      await send(tester, 4, 150);
      expect(find.text('Reia'), findsOneWidget);
      expect(find.textContaining('Prag personal atins'), findsOneWidget);
      await send(tester, 5, 110);
      expect(find.text('Reia'), findsOneWidget);
      await tester.tap(find.text('Reia'));
      await tester.pump();
      expect(find.text('Pauză'), findsOneWidget);
      await send(tester, 6, null);
      expect(find.text('Reia'), findsOneWidget);
      expect(find.textContaining('Semnal absent'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
