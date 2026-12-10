import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/catalog/exercise_catalog.dart';
import 'package:gymmane/l10n/sovereign_locale.dart';
import 'package:gymmane/l10n/sovereign_motion_copy.dart';
import 'package:gymmane/services/sovereign_motion_catalog.dart';
import 'package:gymmane/services/sovereign_motion_engine.dart';
import 'package:gymmane/widgets/sovereign_motion_player.dart';

void main() {
  tearDown(() => SovereignLocale.setMode('auto'));

  group('Pilot 25 Motion Catalog & Biomechanics', () {
    test('all 25 Pilot IDs exist in canonical upstream exercise catalog', () {
      final catalogIds = kExercises.map((e) => e.id).toSet();
      expect(SovereignMotionCatalog.pilot25Ids.length, 25);
      expect(SovereignMotionCatalog.pilot25Ids.toSet().length, 25);
      expect(SovereignMotionCatalog.all.length, 25);

      for (final id in SovereignMotionCatalog.pilot25Ids) {
        expect(
          catalogIds.contains(id),
          isTrue,
          reason: 'Pilot ID "$id" must match an exact upstream kExercises ID',
        );
        final spec = SovereignMotionCatalog.byId(id);
        expect(spec, isNotNull, reason: 'Pilot ID "$id" must be publishable');
        expect(spec!.isPublishable, isTrue);
      }
    });

    test('all 25 rigs maintain valid joints and bone lengths across full cycle', () {
      for (final spec in SovereignMotionCatalog.all) {
        for (final angle in MotionAngle.values) {
          for (var step = 0; step <= 10; step++) {
            final u = step / 10.0;
            final pose = spec.poseAt(angle, u);
            expect(
              pose.valid,
              isTrue,
              reason: '${spec.id} $angle @ u=$u has degenerate bone or out-of-bounds joint',
            );
            if (spec.unilateral) {
              final mirrored = spec.poseAt(angle, u, rightSide: true);
              expect(
                mirrored.valid,
                isTrue,
                reason: '${spec.id} $angle mirrored @ u=$u invalid',
              );
            }
          }
        }
      }
    });

    test('tempo parser, phase evaluation, and speed clamping behave deterministically', () {
      const fallback = MotionTempo(3, 1, 1, 0);
      final parsed = MotionTempo.parse('4-2-1-1', fallback);
      expect(parsed.code, '4-2-1-1');
      expect(parsed.totalSeconds, 8);
      expect(MotionTempo.parse('0-0-0-0', fallback).code, '3-1-1-0');
      expect(MotionTempo.parse('invalid', fallback).code, '3-1-1-0');
      expect(MotionTempo.parse(null, fallback).code, '3-1-1-0');

      expect(parsed.cycleMilliseconds(MotionKind.dynamicRep, speed: 1.0), 8000);
      expect(parsed.cycleMilliseconds(MotionKind.dynamicRep, speed: 0.5), 16000);
      expect(parsed.cycleMilliseconds(MotionKind.dynamicRep, speed: 1.5), 5333);
      // Extreme speeds clamp to [0.5, 1.5].
      expect(parsed.cycleMilliseconds(MotionKind.dynamicRep, speed: 0.1), 16000);
      expect(parsed.cycleMilliseconds(MotionKind.dynamicRep, speed: 5.0), 5333);

      final bench = SovereignMotionCatalog.byId('EIeI8Vf')!;
      expect(bench.evaluate(0.10, tempoOverride: parsed).phase, MotionPhase.eccentric);
      expect(bench.evaluate(0.60, tempoOverride: parsed).phase, MotionPhase.bottomPause);
      expect(bench.evaluate(0.80, tempoOverride: parsed).phase, MotionPhase.concentric);
      expect(bench.evaluate(0.95, tempoOverride: parsed).phase, MotionPhase.topPause);

      final plank = SovereignMotionCatalog.byId('plank-hold')!;
      expect(plank.evaluate(0.5).phase, MotionPhase.isometric);

      final run = SovereignMotionCatalog.byId('running')!;
      expect(run.evaluate(0.3).phase, MotionPhase.cyclic);
    });

    test('stationary bike crank IK produces opposite-phase pedal positions', () {
      final bike = SovereignMotionCatalog.byId('cycling')!;
      final p0 = bike.poseAt(MotionAngle.side, 0.0);
      final pQuarter = bike.poseAt(MotionAngle.side, 0.25);
      expect(p0.anL.distanceTo(p0.anR), greaterThan(0.14));
      expect(p0.anL.distanceTo(pQuarter.anL), greaterThan(0.08));
      expect(pQuarter.valid, isTrue);
    });

    test('unilateral front view mirrors horizontal coordinates across x = 0.5', () {
      final bss = SovereignMotionCatalog.byId('bulgarian-split-squat')!;
      expect(bss.unilateral, isTrue);
      final left = bss.poseAt(MotionAngle.front, 0.5, rightSide: false);
      final right = bss.poseAt(MotionAngle.front, 0.5, rightSide: true);
      expect(left.anR.x, closeTo(1.0 - right.anL.x, 1e-6));
      expect(left.knL.x, closeTo(1.0 - right.knR.x, 1e-6));
    });

    test('fallback rules preserve non-pilot built-in art and support custom templates', () {
      // Built-in non-pilot exercise with existing vector art stays on ExerciseArt (returns null).
      final nonPilot = kExercises.firstWhere(
        (e) => e.art.isNotEmpty && !SovereignMotionCatalog.pilot25Ids.contains(e.id),
      );
      expect(
        SovereignMotionCatalog.resolveForExercise(
          id: nonPilot.id,
          art: nonPilot.art,
          primary: nonPilot.primary,
          equipment: nonPilot.equipment,
          hasSportIcon: false,
        ),
        isNull,
      );

      // Built-in sport icon stays on sport icon (returns null).
      expect(
        SovereignMotionCatalog.resolveForExercise(
          id: 'swimming',
          art: '',
          primary: 'back',
          equipment: 'Bodyweight',
          hasSportIcon: true,
        ),
        isNull,
      );

      // User-created custom exercise with no art gets an archetype template.
      final customSpec = SovereignMotionCatalog.resolveForExercise(
        id: 'u-custom-1',
        art: '',
        primary: 'chest',
        equipment: 'Dumbbell',
        hasSportIcon: false,
      );
      expect(customSpec, isNotNull);
      expect(customSpec!.id, 'SpYC0Kp');
    });

    test('publication gate rejects unreviewed MotionSpec', () {
      final bench = SovereignMotionCatalog.byId('EIeI8Vf')!;
      final draft = MotionSpec(
        id: 'draft-1',
        name: 'Draft Exercise',
        kind: MotionKind.dynamicRep,
        defaultTempo: bench.defaultTempo,
        primaryMuscles: bench.primaryMuscles,
        secondaryMuscles: bench.secondaryMuscles,
        side: bench.side,
        front: bench.front,
        reviewed: false,
      );
      expect(draft.isPublishable, isFalse);
    });

    test('bilingual RO/EN copy switches cleanly via SovereignLocale', () {
      SovereignLocale.setMode('ro');
      expect(SovereignMotionCopy.angleSide, 'Lateral');
      expect(SovereignMotionCopy.angleFront, 'Frontal');
      expect(SovereignMotionCopy.phaseLabel(MotionPhase.eccentric), 'Excentric');

      SovereignLocale.setMode('en');
      expect(SovereignMotionCopy.angleSide, 'Side');
      expect(SovereignMotionCopy.angleFront, 'Front');
      expect(SovereignMotionCopy.phaseLabel(MotionPhase.eccentric), 'Eccentric');
    });
  });

  group('SovereignMotionPlayer Widget', () {
    testWidgets('interactive controls switch angle, speed, play/pause, and scrub', (tester) async {
      SovereignLocale.setMode('en');
      final bench = SovereignMotionCatalog.byId('EIeI8Vf')!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SovereignMotionPlayer(
                spec: bench,
                height: 220,
                live: true,
                interactive: true,
                prescribedTempo: '4-1-1-0',
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining('4-1-1-0'), findsOneWidget);
      expect(find.byKey(const Key('sovereign_motion_angle_front')), findsOneWidget);
      expect(find.byKey(const Key('sovereign_motion_speed_0.5')), findsOneWidget);
      expect(find.byKey(const Key('sovereign_motion_speed_1.5')), findsOneWidget);
      expect(find.byKey(const Key('sovereign_motion_scrubber')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sovereign_motion_angle_front')));
      await tester.pump(const Duration(milliseconds: 30));

      await tester.tap(find.byKey(const Key('sovereign_motion_speed_1.5')));
      await tester.pump(const Duration(milliseconds: 30));

      await tester.tap(find.byKey(const Key('sovereign_motion_play_pause')));
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.text(SovereignMotionCopy.play), findsOneWidget);

      // Dragging scrubber updates position cleanly.
      final slider = tester.widget<Slider>(find.byKey(const Key('sovereign_motion_scrubber')));
      slider.onChanged?.call(0.5);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('unilateral exercise shows Left/Right toggle', (tester) async {
      SovereignLocale.setMode('ro');
      final bss = SovereignMotionCatalog.byId('bulgarian-split-squat')!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SovereignMotionPlayer(
                spec: bss,
                height: 220,
                live: false,
                interactive: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('sovereign_motion_side_left')), findsOneWidget);
      expect(find.byKey(const Key('sovereign_motion_side_right')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sovereign_motion_side_right')));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('respects disableAnimations and renders without overflow at 2.0x text scale', (tester) async {
      SovereignLocale.setMode('ro');
      final bench = SovereignMotionCatalog.byId('EIeI8Vf')!;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              disableAnimations: true,
              textScaler: TextScaler.linear(2.0),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: SovereignMotionPlayer(
                  spec: bench,
                  height: 200,
                  live: true,
                  interactive: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text(SovereignMotionCopy.reducedMotionBadge), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('live playback uses bounded cycles and settles cleanly for pumpAndSettle', (tester) async {
      SovereignLocale.setMode('en');
      final bench = SovereignMotionCatalog.byId('EIeI8Vf')!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SovereignMotionPlayer(
                spec: bench,
                height: 200,
                live: true,
                interactive: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(SovereignMotionCopy.play), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
