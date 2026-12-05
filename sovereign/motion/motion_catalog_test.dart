import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/motion_catalog.dart';

void main() {
  const valid = {'angle':'side','video':'assets/sovereign_motion/bench-side.mp4',
    'poster':'assets/sovereign_motion/bench-side.webp'};
  String index(Map<String,dynamic> exercises) => jsonEncode({'schema':1,'exercises':exercises});
  test('empty or invalid manifest safely falls back', () {
    expect(MotionCatalog.parse(index({})), isEmpty);
    expect(MotionCatalog.parse('broken json'), isEmpty);
  });
  test('only reviewed 30 fps clips are accepted', () {
    final catalog = MotionCatalog.parse(index({
      'bench': {'reviewed':true,'fps':30,'clips':[valid]},
      'other': {'reviewed':false,'fps':30,'clips':[valid]},
      'slow': {'reviewed':true,'fps':24,'clips':[valid]},
    }));
    expect(catalog.keys, ['bench']);
    expect(catalog['bench']!.single.angle, 'side');
  });
  test('remote and traversal paths and duplicate angles are rejected', () {
    final catalog = MotionCatalog.parse(index({
      'bench': {'reviewed':true,'fps':30,'clips':[
        {...valid, 'video':'https://example.com/bench.mp4'},
        {...valid, 'poster':'assets/sovereign_motion/../private.webp'},
        valid, valid,
      ]},
    }));
    expect(catalog['bench']!.length, 1);
  });
}
