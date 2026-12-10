import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/l10n/sovereign_command_copy.dart';
import 'package:gymmane/l10n/sovereign_copy.dart';
import 'package:gymmane/l10n/sovereign_fasting_intelligence_copy.dart';
import 'package:gymmane/l10n/sovereign_intelligence_copy.dart';
import 'package:gymmane/l10n/sovereign_locale.dart';
import 'package:gymmane/l10n/sovereign_longevity_copy.dart';
import 'package:gymmane/l10n/sovereign_nutrition_intelligence_copy.dart';
import 'package:gymmane/l10n/sovereign_routine_copy.dart';
import 'package:gymmane/models/biomarker_record.dart';
import 'package:gymmane/models/daily_readiness.dart';
import 'package:gymmane/models/workout.dart';
import 'package:gymmane/screens/readiness_screen.dart';
import 'package:gymmane/screens/sovereign_workout_panel.dart';
import 'package:gymmane/services/local_store.dart';
import 'package:gymmane/services/sovereign_fast_clock.dart';
import 'package:gymmane/services/sovereign_workout_link.dart';
import 'package:gymmane/state/fit_state.dart';
import 'package:gymmane/theme/app_theme.dart';
import 'package:gymmane/widgets/set_prescription_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    fit.resetAllData();
    SovereignLocale.deviceLanguageReader = () => 'en';
    SovereignLocale.setMode('auto');
    SovereignWorkoutLink.resetForTest();
  });

  tearDown(() {
    SovereignLocale.deviceLanguageReader = () => 'en';
    SovereignLocale.setMode('auto');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SovereignWorkoutLink.channel, null);
    SovereignWorkoutLink.resetForTest();
  });

  test('SovereignLocale switches all Sovereign catalogs between EN and RO and persists in FitState', () {
    expect(SovereignLocale.isRo, isFalse);
    expect(SovereignCopy.scan, 'Scan sensors');
    expect(SovereignIntelligenceCopy.msg25, 'Daily Readiness');
    expect(CommandCenterCopy.weekly, 'Weekly intelligence report');
    expect(LongevityCopy.add, 'Add measurement');
    expect(NutritionIntelligenceCopy.days, 'Confirm completely logged days');
    expect(FastingIntelligenceCopy.weekdays.first, 'Monday');
    expect(SovereignRoutineCopy.exactPlan, 'Follow exact plan');
    expect(biomarkerSpecs['restingHr']!.localizedLabel, 'Resting heart rate');
    expect(SovereignFastClock.startRangeHint, contains('48 hours'));

    SovereignLocale.deviceLanguageReader = () => 'ro-RO';
    expect(SovereignLocale.isRo, isTrue);
    expect(SovereignCopy.scan, 'Caută senzori');
    expect(SovereignIntelligenceCopy.msg25, 'Evaluare zilnică');
    expect(FastingIntelligenceCopy.weekdays.first, 'Luni');
    expect(biomarkerSpecs['restingHr']!.localizedLabel, 'Puls în repaus');

    fit.setSovereignLanguage('en');
    expect(SovereignLocale.isRo, isFalse);
    fit.persistNow();
    fit.loadFromStore();
    expect(fit.sovereignLanguage, 'en');
    expect(SovereignLocale.isRo, isFalse);

    fit.setSovereignLanguage('ro');
    fit.persistNow();
    fit.loadFromStore();
    expect(fit.sovereignLanguage, 'ro');
    expect(SovereignLocale.isRo, isTrue);
  });

  test('DailyReadiness validates optional sleepHours and restingBpm without breaking 6-key format', () {
    const base = DailyReadiness(
      '2026-12-09',
      sleep: 4,
      energy: 4,
      recovery: 4,
      stress: 2,
      symptoms: false,
    );
    expect(base.toJson().keys, unorderedEquals(['day', 'sleep', 'energy', 'recovery', 'stress', 'symptoms']));

    const full = DailyReadiness(
      '2026-12-09',
      sleep: 4,
      energy: 4,
      recovery: 4,
      stress: 2,
      symptoms: false,
      sleepHours: 7.5,
      restingBpm: 54,
    );
    final decoded = DailyReadiness.fromJson(full.toJson());
    expect(decoded?.sleepHours, 7.5);
    expect(decoded?.restingBpm, 54);

    expect(DailyReadiness.fromJson({...full.toJson(), 'sleepHours': 25.0}), isNull);
    expect(DailyReadiness.fromJson({...full.toJson(), 'sleepHours': -0.5}), isNull);
    expect(DailyReadiness.fromJson({...full.toJson(), 'restingBpm': 15}), isNull);
    expect(DailyReadiness.fromJson({...full.toJson(), 'restingBpm': 260}), isNull);
    expect(DailyReadiness.fromJson({...full.toJson(), 'restingBpm': '54'}), isNull);
  });

  testWidgets('SovereignWorkoutPanel renders compact 56dp pill, survives 2.0x font scale, and quick-adjusts active set', (tester) async {
    SovereignWorkoutLink.androidOverride = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SovereignWorkoutLink.channel, (call) async {
      if (call.method == 'status') {
        return <String, Object?>{
          'supported': true,
          'permission': true,
          'enabled': true,
          'state': 'connected',
          'recording': false,
          'bpm': 132,
          'hrMax': 190,
        };
      }
      return null;
    });

    final id = fit.createRoutine('Push');
    fit.toggleRoutineExercise(id, 'EIeI8Vf');
    fit.startRoutine(fit.routines.firstWhere((r) => r.id == id));
    final session = fit.session!;
    final initialWeight = session.exercises.first.sets.first.weight;
    final initialReps = session.exercises.first.sets.first.reps;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2.0),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: SovereignWorkoutPanel(session: session),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('132'), findsOneWidget);

    // Open expanded 1-handed gym sheet by tapping the sticky pill
    await tester.tap(find.text('132'));
    await tester.pumpAndSettle();

    expect(find.text('Quick adjust active set'), findsOneWidget);
    await tester.ensureVisible(find.text('+2.5'));
    await tester.tap(find.text('+2.5'));
    await tester.pump();
    expect(session.exercises.first.sets.first.weight, closeTo(initialWeight + 2.5, 0.01));

    await tester.ensureVisible(find.text('+1'));
    await tester.tap(find.text('+1'));
    await tester.pump();
    expect(session.exercises.first.sets.first.reps, initialReps + 1);

    await tester.ensureVisible(find.text('8.5'));
    await tester.tap(find.text('8.5'));
    await tester.pump();
    expect(session.exercises.first.sets.first.rpe, 8.5);

    fit.saveAndExit();
  });

  testWidgets('editSetPrescription 1-tap presets and Apply to all working sets leave warmups untouched', (tester) async {
    var plan = <PlannedSet>[
      const PlannedSet(reps: 10, weightKg: 20, kind: SetKind.warmup),
      const PlannedSet(reps: 8, weightKg: 60, kind: SetKind.normal),
      const PlannedSet(reps: 8, weightKg: 60, kind: SetKind.normal),
      const PlannedSet(reps: 8, weightKg: 60, kind: SetKind.normal),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                editSetPrescription(
                  context,
                  plan[1],
                  onApplyToAllWorkingSets: (all) {
                    plan = [
                      for (final p in plan)
                        p.kind == SetKind.normal
                            ? p.copyWith(
                                tempo: all.tempo,
                                clearTempo: all.tempo == null,
                                rirTarget: all.rirTarget,
                                clearRir: all.rirTarget == null,
                                restTargetSec: all.restTargetSec,
                                clearRest: all.restTargetSec == null,
                              )
                            : p,
                    ];
                  },
                );
              },
              child: const Text('OpenEditor'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenEditor'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('3-1-1-0'));
    await tester.pump();
    await tester.tap(find.text('RIR 2'));
    await tester.pump();
    await tester.tap(find.text('120s'));
    await tester.pump();

    await tester.ensureVisible(find.text('Apply to all working sets'));
    await tester.tap(find.text('Apply to all working sets'));
    await tester.pumpAndSettle();

    expect(plan[0].tempo, isNull, reason: 'warm-up set must remain untouched');
    for (var i = 1; i <= 3; i++) {
      expect(plan[i].tempo, '3-1-1-0');
      expect(plan[i].rirTarget, 2);
      expect(plan[i].restTargetSec, 120);
    }
  });

  testWidgets('ReadinessScreen 48dp rating pills save unified sleepHours, restingBpm and restingHr biomarker', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const ReadinessScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '7.5');
    await tester.enterText(find.byType(TextField).at(1), '52');
    // The screen is a lazy ListView: the button is not built until scrolled to.
    await tester.scrollUntilVisible(
      find.text('Save check-in'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Save check-in'));
    await tester.pumpAndSettle();

    final saved = fit.readinessFor(DateTime.now());
    expect(saved, isNotNull);
    expect(saved!.sleepHours, 7.5);
    expect(saved.restingBpm, 52);
    expect(
      fit.biomarkerRecords.any((b) => b.metric == 'restingHr' && b.value == 52),
      isTrue,
    );
  });

  testWidgets('SovereignCircuitHeartPill enforces >=48dp touch target', (tester) async {
    SovereignWorkoutLink.androidOverride = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SovereignWorkoutLink.channel, (call) async => <String, Object?>{
              'state': 'connected',
              'recording': true,
              'bpm': 154,
              'hrMax': 190,
            });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: SovereignCircuitHeartPill()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('154 bpm'), findsOneWidget);
    final size = tester.getSize(find.byType(SovereignCircuitHeartPill));
    expect(size.height, greaterThanOrEqualTo(48));
  });
}
