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
  test('crossfade only occurs late in a transition', () {
    expect(exerciseArtFrameAt(3, .20).blend, 0);
    final blend = exerciseArtFrameAt(3, .24).blend;
    expect(blend, greaterThan(0));
    expect(blend, lessThan(1));
  });
  test('two and three pose exercises spend the same time dissolving', () {
    const halfFade = 60 / 2400;
    final two = exerciseArtFrameAt(2, .5 - halfFade);
    final three = exerciseArtFrameAt(3, .25 - halfFade);
    expect(two.blend, closeTo(three.blend, .001));
    expect(two.blend, closeTo(.5, .01));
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
