import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/l10n/sovereign_locale.dart';
import 'package:gymmane/screens/vo2_screen.dart';
import 'package:gymmane/services/heart_zones.dart';
import 'package:gymmane/services/vo2_coach.dart';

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
    for (final sport in [Sport.run, Sport.indoorBike]) {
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
}
