import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/l10n/sovereign_copy.dart';
import 'package:gymmane/l10n/sovereign_locale.dart';
import 'package:gymmane/l10n/sovereign_polar_copy.dart';
import 'package:gymmane/models/daily_readiness.dart';
import 'package:gymmane/screens/sovereign_heart_screen.dart';
import 'package:gymmane/screens/vo2_screen.dart';
import 'package:gymmane/services/heart_zones.dart';
import 'package:gymmane/services/local_store.dart';
import 'package:gymmane/services/vo2_coach.dart';
import 'package:gymmane/state/fit_state.dart';
import 'package:gymmane/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Z2 work bounds agree with recorded zones for every supported HRmax', () {
    for (var max = 100; max <= 250; max++) {
      final range = workTarget(Protocol.steady, max, null);
      expect(HeartZones.zone(range.low - 1, max), 1);
      expect(HeartZones.zone(range.low, max), 2);
      expect(HeartZones.zone(range.high, max), 2);
      expect(HeartZones.zone(range.high + 1, max), 3);
    }
    expect(workTarget(Protocol.steady, 180, 118), (low: 108, high: 117));
    expect(workTarget(Protocol.steady, 180, 108).high, lessThan(108));
  });

  test('steady cues wait for sustained low HR and never chase a dip or warm-up', () {
    for (final sport in Sport.values) {
      final s = AerobicSession(Protocol.steady, 15, 180, 118, null, sport: sport);
      while (s.phase.stage == Stage.warm) {
        expect(s.cue(104), Cue.settle);
        s.tick(104);
      }
      for (var i = 0; i < 19; i++) { s.tick(104); }
      expect(s.cue(104), Cue.settle);
      s.tick(104);
      expect(s.cue(104), Cue.build);
      expect(s.cue(104, cautious: true), Cue.settle);
      expect(s.cue(70), Cue.settle);
      s.interrupt();
      expect(s.cue(104), Cue.settle);
      for (final pulse in [108, 117]) {
        s.tick(pulse);
        expect(s.cue(pulse), Cue.hold);
      }
      expect(s.cue(118), Cue.ease);
      expect(s.target, 2);
      while (s.phase.stage == Stage.work) { s.tick(104); }
      expect(s.cue(104), Cue.settle);
      expect(s.target, 2);
    }
  });

  test('free sessions start immediately and retain only measured cardio metrics per sport', () {
    final now = DateTime(2026, 12, 18);
    for (final sport in [Sport.jumpRope, Sport.rowing, Sport.airBike]) {
      final s = AerobicSession(Protocol.monitor, 1, 180, 145, null, sport: sport, resistance: 7);
      expect(s.phase.stage, Stage.work);
      expect(s.averageBpm, isNull);
      for (final pulse in [90, 110, 120, 130]) {
        s.tick(pulse);
        expect(s.cue(pulse), Cue.hold);
      }
      expect(s.cue(145), Cue.ease);
      expect(s.averageBpm, 113);
      expect(s.peak, 130);
      final row = s.report(now, rpe: 4).json();
      final log = AerobicLog.decode([row]).single;
      expect(log.seconds, 4);
      expect(log.zones, [0, 1, 2, 1, 0, 0]);
      expect(log.cardio!.sport, sport);
      expect(log.cardio!.inTarget, 2);
      expect(log.cardio!.above, 1);
      expect(log.cardio!.average, 113);
      expect(log.cardio!.peak, 130);
      expect(log.cardio!.rpe, 4);
      expect(log.cardio!.resistance, isNull);
      expect(log.first, isNull);
      expect(log.second, isNull);
      expect(AerobicLog.decode([
        {...row, 'zones': [0, 1, 1, 2, 0, 0]},
        {...row, 'zones': [0, 901, 2, 1, 0, 0]},
        {...row, 'first': 20},
        {...row, 'cardio': null},
      ]), isEmpty);
    }
  });

  test('a two-hour recording completes once and fits the existing backup bounds', () {
    final s = AerobicSession(Protocol.monitor, 1, 180, null, 60, sport: Sport.rowing);
    for (var i = 0; i <= 7200; i++) { s.tick(120); }
    expect(s.done, isTrue);
    final log = AerobicLog.decode([s.report(DateTime(2026)).json()]).single;
    expect(log.seconds, 7200);
    expect(log.zones[2], 7200);
    expect(log.cardio!.work, 7200);
    expect(log.cardio!.recovery, 0);
  });

  test('4x4 has three recoveries and a 40 minute schedule', () {
    final phases = blocks(Protocol.four, 99);
    expect(phases.where((p) => p.stage == Stage.recover).length, 3);
    expect(phases.fold<int>(0, (a, b) => a + b.seconds), 2400);
    expect(blocks(Protocol.thirty, 3)[1].seconds, 30);
    expect(blocks(Protocol.sixty, 3)[1].seconds, 60);
    expect(blocks(Protocol.steady, 20)[1].seconds, 1200);
  });

  test('ceiling overrides guidance and short intervals never chase heart rate', () {
    final s = AerobicSession(Protocol.thirty, 2, 200, 165, 60);
    for (var i = 0; i < 600; i++) { s.tick(120); }
    expect(s.high, 164);
    expect(s.cue(165), Cue.ease);
    expect(s.cue(100), Cue.hold);
    for (var i = 0; i < 60; i++) { s.tick(145); }
    expect(s.phase.stage, Stage.recover);
    expect(s.extra, 30);
    for (var i = 0; i < 30; i++) { s.tick(120); }
    expect(s.phase.round, 2);
    expect(s.phase.stage, Stage.work);
  });

  test('recovery is relative to the final work pulse and excludes pauses', () {
    final s = AerobicSession(Protocol.progressive, 1, 200, null, null);
    for (var i = 0; i < 690; i++) { s.tick(160); }
    for (var i = 0; i < 60; i++) { s.tick(130); }
    expect(s.first, 30);
    s.interrupt();
    for (var i = 0; i < 240; i++) { s.tick(115); }
    expect(s.second, isNull);
    expect(s.done, isTrue);
    final log = s.report(DateTime(2026));
    expect(log.seconds, 990);
    expect(AerobicLog.decode([log.json(), {}, null]).single.first, 30);
    expect(nextDose([log, log], 2, true), 1);
  });

  test('Rockport uses pounds, fractional minutes and age bounds', () {
    double? score(int age, int seconds) => rockport(age: age, kg: 75, sex: 'male', seconds: seconds, finishBpm: 130);
    expect(score(40, 900), closeTo(41.62634, .001));
    expect(score(40, 930), closeTo(score(40, 900)! - 3.2649 / 2, .001));
    expect(score(29, 900), isNull);
    expect(score(70, 900), isNull);
  });

  test('full active recovery extension is limited to 90 seconds', () {
    final s = AerobicSession(Protocol.sixty, 2, 200, null, 60);
    for (var i = 0; i < 809; i++) { s.tick(150); }
    expect(s.extra, 90);
    expect(s.remaining, 1);
    expect(s.cue(150), Cue.extend);
    s.tick(150);
    expect(s.phase.stage, Stage.work);
    expect(s.phase.round, 2);
    expect(s.extra, 0);
  });

  test('recovery sampling and progressive history survive a round trip', () {
    final s = AerobicSession(Protocol.progressive, 3, 200, null, null);
    while (s.phase.stage != Stage.cool) { s.tick(130); }
    for (var i = 0; i < 300; i++) { s.tick(i < 60 ? 115 : 99); }
    final row = s.report(DateTime(2026)).json();
    final logs = AerobicLog.decode([row, row, {...row, 'zones': [-1]}, {...row, 'name': 'bad'}]);
    expect(logs.length, 2);
    expect(logs.first.first, 15);
    expect(logs.first.second, 31);
    expect(nextDose(logs, 2, false), 4);
    expect(nextDose(logs, 2, true), 1);
  });

  test('work metrics survive restore and suggestions stay specific to a sport', () {
    final now = DateTime(2026, 12, 18);
    AerobicLog run(int days, {bool pause = false}) {
      final s = AerobicSession(Protocol.steady, 15, 200, null, 60, sport: Sport.run);
      if (pause) s.interrupt();
      while (!s.done) {
        s.tick(s.phase.stage == Stage.work ? 130 : 110);
      }
      return s.report(now.subtract(Duration(days: days)), rpe: 4);
    }
    final logs = AerobicLog.decode([run(3).json(), run(1).json()]);
    expect(logs.first.cardio!.inTarget, 900);
    expect(logs.first.cardio!.average, 130);
    expect(logs.first.first, 20);
    Advice evaluate(List<AerobicLog> rows, Sport sport) =>
        cardioAdvice(rows, sport, Protocol.steady, 15, 200, null, false, now);
    expect(evaluate(logs, Sport.run), Advice.longer);
    expect(evaluate(logs, Sport.bike), Advice.baseline);
    expect(evaluate([run(0, pause: true), ...logs], Sport.run), Advice.easy);
    expect(AerobicLog.decode([{...logs.first.json(), 'cardio': {}}]).single.cardio, isNull);
  });

  test('extra recovery holds back interval progression', () {
    final s = AerobicSession(Protocol.thirty, 2, 200, null, 60, sport: Sport.bike);
    while (!s.done) {
      s.tick(s.phase.stage == Stage.cool ? 110 : 150);
    }
    final now = DateTime(2026);
    final log = AerobicLog.decode([s.report(now, rpe: 6).json()]).single;
    expect(log.cardio!.extension, 90);
    expect(log.cardio!.recovery, 120);
    expect(cardioAdvice([log], Sport.bike, Protocol.thirty, 2, 200, null, false, now), Advice.easy);
  });

  test('indoor cycling reports and progression are specific to the bike setting', () {
    final now = DateTime(2026, 12, 18);
    final s = AerobicSession(Protocol.steady, 15, 200, null, 60,
        sport: Sport.indoorBike, resistance: 3);
    while (!s.done) {
      s.tick(s.phase.stage == Stage.work ? 130 : 110);
    }
    final logs = AerobicLog.decode([
      for (final days in [1, 3]) s.report(now.subtract(Duration(days: days)), rpe: 4).json(),
    ]);
    expect(logs.first.seconds, 1800);
    expect(logs.first.cardio!.resistance, 3);
    expect(logs.first.cardio!.sport, Sport.indoorBike);
    Advice advice(Sport sport, int? resistance) => cardioAdvice(
        logs, sport, Protocol.steady, 15, 200, null, false, now, resistance: resistance);
    expect(advice(Sport.bike, null), Advice.baseline);
    expect(advice(Sport.indoorBike, 4), Advice.baseline);
    expect(advice(Sport.indoorBike, 3), Advice.longer);
  });

  for (final (sport, label) in [
    (Sport.jumpRope, 'Sărit coarda'),
    (Sport.rowing, 'Aparat de vâslit'),
    (Sport.airBike, 'AirBike'),
  ]) {
    testWidgets('$label shows live Polar metrics and saves only active seconds', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await Store.instance.init();
      fit.resetAllData();
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previous = SovereignLocale.mode;
      SovereignLocale.setMode('ro');
      addTearDown(() => SovereignLocale.setMode(previous));
      const channel = MethodChannel('gymmane/sovereign-heart');
      final messenger = tester.binding.defaultBinaryMessenger;
      final spoken = <String>[];
      var bpm = 114;
      var age = 100;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'speakCoach') spoken.add(call.arguments as String);
        if (call.method == 'status') {
          return {'state': 'connected', 'bpm': bpm, 'hrMax': 180, 'ceiling': 140, 'sampleAgeMs': age};
        }
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> advance(int seconds) async {
        await tester.pump(Duration(seconds: seconds));
        await tester.pump();
      }

      await tester.pumpWidget(const MaterialApp(home: Vo2Screen()));
      await tester.pump();
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Monitorizare liberă')).selected, isTrue);
      expect(find.text('Treaptă de efort · opțional'), findsNothing);
      await tester.scrollUntilVisible(find.text('Începe'), 270);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Începe'));
      // Paint the controls without advancing the recording clock.
      await tester.pump();
      await tester.tap(find.byTooltip('Voce offline'));
      await tester.pump();
      await tester.pump();
      expect(spoken.last, 'Zona 2');
      expect(find.text('63% HRmax'), findsOneWidget);
      expect(find.text('Puls mediu').hitTestable(), findsOneWidget);
      expect(find.text('Puls maxim').hitTestable(), findsOneWidget);
      expect(find.text('Rămas din etapă'), findsNothing);
      await advance(12);
      bpm = 132;
      await advance(4);
      expect(spoken.last, 'Zona 3');
      expect(find.text('119'), findsOneWidget);
      expect(find.text('132'), findsNWidgets(2));
      expect(find.text('0:16'), findsOneWidget);
      expect(find.text('0:12'), findsNWidgets(2));
      if (sport == Sport.jumpRope) {
        await tester.tap(find.text('Pauză'));
      } else if (sport == Sport.rowing) {
        age = 2501;
      } else {
        bpm = 140;
      }
      await advance(5);
      expect(find.text('În pauză'), findsOneWidget);
      expect(find.text('0:16'), findsOneWidget);
      if (sport != Sport.jumpRope) {
        expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
      }
      if (sport == Sport.airBike) {
        bpm = 120;
        await advance(3);
        expect(find.text('0:16'), findsOneWidget);
        await tester.tap(find.text('Reia'));
        await tester.pump();
        await advance(2);
        await tester.tap(find.text('Pauză'));
        await tester.pump();
      }
      final z2 = sport == Sport.airBike ? 14 : 12;
      await tester.tap(find.text('Încheie și salvează').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Timp în Z2 · 0:$z2'), findsWidgets);
      await tester.tap(find.text('Omite'));
      await tester.pumpAndSettle();
      final saved = fit.aerobicLogs.single;
      expect(saved.cardio!.sport, sport);
      expect(saved.cardio!.interrupted, sport != Sport.jumpRope);
      expect(saved.zones, [0, 0, z2, 4, 0, 0]);
      expect(saved.seconds, z2 + 4);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Polar disconnect suspends a session until manual resume', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const channel = MethodChannel('gymmane/sovereign-heart');
    final messenger = tester.binding.defaultBinaryMessenger;
    var state = 'connected';
    var age = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'reconnectCoach') state = 'connecting';
      if (call.method == 'status') {
        return {'state': state, 'bpm': 128, 'sampleAgeMs': age, 'hrMax': 190};
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: Vo2Screen()));
    await tester.pump();
    final start = find.byType(FilledButton).first;
    await tester.ensureVisible(start);
    await tester.pumpAndSettle();
    await tester.tap(start);
    await tester.pump();
    expect(find.text('10:00'), findsOneWidget);
    state = 'idle';
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed, isNull);
    await tester.tap(find.text('Reconnect Polar'));
    await tester.pumpAndSettle();
    expect(find.text('Reconnecting Polar…'), findsOneWidget);
    state = 'connected';
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('Signal lost. Slow down.'), findsNothing);
    await tester.tap(find.text('Resume'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('9:59'), findsOneWidget);
    age = 2501;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Signal lost. Slow down.'), findsOneWidget);
    expect(find.text('128'), findsNothing);
    expect(find.text('9:59'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('phone shows indoor bike target, work time, voice and manual ceiling recovery', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final previous = SovereignLocale.mode;
    SovereignLocale.setMode('ro');
    addTearDown(() => SovereignLocale.setMode(previous));
    const channel = MethodChannel('gymmane/sovereign-heart');
    final messenger = tester.binding.defaultBinaryMessenger;
    final spoken = <String>[];
    var bpm = 102;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'speakCoach') spoken.add(call.arguments as String);
      if (call.method == 'status') {
        return {'state': 'connected', 'bpm': bpm, 'hrMax': 180, 'ceiling': 130, 'sampleAgeMs': 100};
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<void> advance(int seconds) async {
      // Run each one-second sensor poll but paint only the frame being checked.
      await tester.pump(Duration(seconds: seconds));
      await tester.pump();
    }

    await tester.pumpWidget(const MaterialApp(home: Vo2Screen()));
    await tester.pump();
    await tester.tap(find.text('Bicicletă fitness'));
    await tester.pumpAndSettle();
    expect(find.text('Țintă de efort · 108–125 bpm'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Începe'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Începe'));
    await tester.pumpAndSettle();
    expect(find.text('102').hitTestable(), findsOneWidget);
    expect(find.text('Țintă · 108–125 bpm'), findsNothing);
    await tester.tap(find.byTooltip('Voce offline'));
    await tester.pumpAndSettle();
    await advance(600);
    expect(find.text('Țintă · 108–125 bpm'), findsOneWidget);
    expect(find.text('Sub țintă'), findsOneWidget);
    await advance(20);
    expect(spoken.last, contains('pedalează puțin mai repede'));
    bpm = 125;
    await advance(3);
    expect(find.text('În țintă'), findsOneWidget);
    expect(spoken.last, startsWith('În țintă.'));
    expect(find.text('0:03'), findsOneWidget);
    bpm = 126;
    await advance(1);
    expect(find.text('Peste țintă'), findsOneWidget);
    expect(spoken.last, contains('Redu rezistența'));
    bpm = 130;
    await advance(1);
    expect(find.text('În pauză'), findsOneWidget);
    expect(spoken.last, contains('Prag personal atins'));
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    bpm = 120;
    await advance(2);
    expect(find.text('În pauză'), findsOneWidget);
    expect(find.text('0:03'), findsOneWidget);
    expect(find.text('Reia').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final delayed in ['status', 'history']) {
    testWidgets('late Polar $delayed preserves HRmax input through save and Coach start', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await Store.instance.init();
      fit.resetAllData();
      tester.view.physicalSize = const Size(540, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previous = SovereignLocale.mode;
      SovereignLocale.setMode('ro');
      addTearDown(() => SovereignLocale.setMode(previous));

      const channel = MethodChannel('gymmane/sovereign-heart');
      final messenger = tester.binding.defaultBinaryMessenger;
      final pending = Completer<void>();
      int? maximum = delayed == 'status' ? 170 : null;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == delayed) await pending.future;
        if (call.method == 'status') {
          return {
            'state': 'connected', 'bpm': 111, 'sampleAgeMs': 100,
            'hrMax': maximum, 'ceiling': 145, 'permission': true, 'enabled': true, 'supported': true,
          };
        }
        if (call.method == 'setHrMax') maximum = call.arguments['value'] as int;
        if (call.method == 'checkins' || call.method == 'history') return [];
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> reveal(Finder target, double delta) async {
        await tester.scrollUntilVisible(target, delta, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: const SovereignHeartScreen()));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextField, SovereignPolarCopy.hrMaxCoachLabel);
      await reveal(field, 260);
      await tester.enterText(field, '182');
      pending.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, '182');
      expect(find.text(SovereignPolarCopy.unsavedHint), findsOneWidget);
      final save = find.text(SovereignCopy.saveHrMax);
      await reveal(save, 160);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(maximum, 182);
      expect(find.text(SovereignPolarCopy.unsavedHint), findsNothing);
      await reveal(find.text(vo2CoachTitle), -260);
      await tester.tap(find.text(vo2CoachTitle));
      await tester.pumpAndSettle();
      expect(find.textContaining('HRmax 182'), findsOneWidget);
      await reveal(find.text('Începe'), 260);
      await tester.tap(find.text('Începe'));
      await tester.pumpAndSettle();
      expect(find.text('Pauză').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('missing HRmax and ceiling conflict on Norwegian 4x4 can be resolved inline', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    fit.resetAllData();
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prev = SovereignLocale.mode;
    SovereignLocale.setMode('ro');
    addTearDown(() => SovereignLocale.setMode(prev));

    const channel = MethodChannel('gymmane/sovereign-heart');
    final messenger = tester.binding.defaultBinaryMessenger;
    int? hrMax;
    int? ceiling = 150;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setHrMax') {
        hrMax = (call.arguments as Map)['value'] as int;
        return null;
      }
      if (call.method == 'setCeiling') {
        final v = (call.arguments as Map)['value'] as int;
        ceiling = v > 0 ? v : null;
        return null;
      }
      if (call.method == 'status') {
        return {
          'state': 'connected',
          'bpm': 95,
          'hrMax': hrMax,
          'ceiling': ceiling,
          'sampleAgeMs': 100,
        };
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(home: Vo2Screen()));
    await tester.pumpAndSettle();

    // Start is disabled when HRmax is unset.
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.ensureVisible(find.text('Configurează HRmax / Prag'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configurează HRmax / Prag'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '180');
    await tester.tap(find.text('Salvează'));
    await tester.pumpAndSettle();
    expect(hrMax, 180);

    // Switch to Norwegian 4x4 (153-171 bpm) -> conflicts with ceiling 150 bpm.
    await tester.ensureVisible(find.text('4 × 4 norvegian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4 × 4 norvegian'));
    await tester.pumpAndSettle();
    expect(find.textContaining('153–171 bpm'), findsWidgets);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

    // Clear ceiling inline -> Start unlocks immediately.
    await tester.ensureVisible(find.text('Ajustează / elimină pragul'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajustează / elimină pragul'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fără prag'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvează'));
    await tester.pumpAndSettle();
    expect(ceiling, isNull);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('cautious check-in without symptoms allows explicit confirmation for Norwegian 4x4', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    fit.resetAllData();
    fit.saveDailyReadiness(DailyReadiness(
      DailyReadiness.dayKey(DateTime.now()),
      sleep: 2,
      energy: 3,
      recovery: 3,
      stress: 3,
      symptoms: false,
    ));
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prev = SovereignLocale.mode;
    SovereignLocale.setMode('ro');
    addTearDown(() => SovereignLocale.setMode(prev));

    const channel = MethodChannel('gymmane/sovereign-heart');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') {
        return {'state': 'connected', 'bpm': 95, 'hrMax': 185, 'sampleAgeMs': 100};
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(home: Vo2Screen()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('4 × 4 norvegian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4 × 4 norvegian'));
    await tester.pumpAndSettle();

    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('disconnected Polar allows timer-only guided workout without writing fake HR logs', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    fit.resetAllData();
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prev = SovereignLocale.mode;
    SovereignLocale.setMode('ro');
    addTearDown(() => SovereignLocale.setMode(prev));

    const channel = MethodChannel('gymmane/sovereign-heart');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') {
        return {'state': 'idle', 'bpm': null, 'hrMax': null, 'permission': true, 'enabled': true};
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(home: Vo2Screen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bicicletă fitness'));
    await tester.pumpAndSettle();

    // Primary Polar Start stays disabled, timer-only fallback works.
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.ensureVisible(find.text('Pornește doar cronometrul (fără Polar)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pornește doar cronometrul (fără Polar)'));
    await tester.pump();
    expect(find.text('10:00'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('9:58'), findsOneWidget);
    await tester.tap(find.text('Oprește fără salvare'));
    await tester.pumpAndSettle();
    expect(fit.aerobicLogs, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('BLE permission waits for native dialog completion and unlocks scan in one tap', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    fit.resetAllData();
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prev = SovereignLocale.mode;
    SovereignLocale.setMode('ro');
    addTearDown(() => SovereignLocale.setMode(prev));

    var granted = false;
    final dialog = Completer<bool>();
    const channel = MethodChannel('gymmane/sovereign-heart');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') {
        return {
          'state': 'idle',
          'bpm': null,
          'hrMax': 185,
          'permission': granted,
          'enabled': granted,
          'supported': true,
        };
      }
      if (call.method == 'permission') {
        final ok = await dialog.future;
        granted = ok;
        return ok;
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(home: Vo2Screen()));
    await tester.pumpAndSettle();

    expect(find.text(SovereignPolarCopy.allowBluetooth), findsOneWidget);
    expect(find.text(SovereignPolarCopy.scanSensors), findsNothing);

    await tester.ensureVisible(find.text(SovereignPolarCopy.allowBluetooth));
    await tester.pumpAndSettle();
    await tester.tap(find.text(SovereignPolarCopy.allowBluetooth));
    await tester.pump();
    // Dialog is still open; scan must not unlock prematurely.
    expect(find.text(SovereignPolarCopy.scanSensors), findsNothing);

    dialog.complete(true);
    await tester.pumpAndSettle();
    expect(find.text(SovereignPolarCopy.allowBluetooth), findsNothing);
    expect(find.text(SovereignPolarCopy.scanSensors), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}


