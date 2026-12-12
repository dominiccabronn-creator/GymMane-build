import 'package:flutter/material.dart';
import 'package:gymmane/theme/app_colors.dart';
import 'package:gymmane/widgets/exercise_motion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/widgets/exercise_art.dart';

void main() {
  test('three frames retain the original forward and return sequence', () {
    expect([0.0, .25, .5, .75, 1.0].map((t) => exerciseArtFrameAt(3, t).from),
        [0, 1, 2, 1, 0]);
  });
  test('two frames return safely and single frame is still', () {
    expect(exerciseArtFrameAt(1, .9), (from: 0, to: 0, blend: 0.0));
    expect(exerciseArtFrameAt(2, .5).from, 1);
    expect(exerciseArtFrameAt(2, .5).to, 0);
    expect(exerciseArtFrameAt(2, 1).from, 0);
  });
  test('dissolves are centred between original poses and last 120 ms', () {
    const halfFade = 60 / 2400;
    for (final n in [2, 3]) {
      final midpoint = .25 / (n - 1);
      expect(exerciseArtFrameAt(n, midpoint - halfFade).blend, closeTo(0, .001));
      expect(exerciseArtFrameAt(n, midpoint).blend, closeTo(.5, .01));
      expect(exerciseArtFrameAt(n, midpoint + halfFade + .001).from, 1);
      expect(exerciseArtFrameAt(n, midpoint + halfFade + .001).blend, 0);
    }
  });
  test('continuous motion reverses smoothly and loops at rest', () {
    for (final slug in ['push-up', 'deadlift']) {
      final peak = slug == 'deadlift' ? .4 : .54;
      expect(exerciseDepth(slug, 0), 0);
      expect(exerciseDepth(slug, peak / 2), closeTo(.5, .001));
      expect(exerciseDepth(slug, peak + .03), 1);
      expect(exerciseDepth(slug, 1), 0);
    }
    expect(hasExerciseMotion('bicep-curl'), isFalse);
  });
  testWidgets('live demos respect motion preference, holds and loop limits', (tester) async {
    Future<void> show(String slug, {bool reduce = false}) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [GymColors.dark]),
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: Center(child: ExerciseArt(slug: slug, live: true, loops: 1)),
        ),
      ));
    }

    Animation<double>? clock() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<ExerciseMotionPainter>()
        .single.clock;

    await show('plank');
    expect(clock(), isNull);
    await show('push-up', reduce: true);
    expect(clock(), isNull);
    await show('push-up');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(clock()!.value, closeTo(.25, .01));
    await tester.pump(const Duration(seconds: 3));
    expect(clock()!.isCompleted, isTrue);
    await show('squat');
    expect(clock()!.value, 0);
    await show('squat', reduce: true);
    expect(clock(), isNull);
  });
  test('all frames remain within source bounds', () {
    for (final n in [2, 3, 5]) {
      for (var i = 0; i <= 100; i++) {
        final f = exerciseArtFrameAt(n, i / 100);
        expect(f.from, inInclusiveRange(0, n - 1));
        expect(f.to, inInclusiveRange(0, n - 1));
        expect(f.blend, inInclusiveRange(0, 1));
      }
    }
  });
}
