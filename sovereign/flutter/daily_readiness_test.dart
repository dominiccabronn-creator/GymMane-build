import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/daily_readiness.dart';

void main() {
  test('readiness round-trips and does not invent a numeric score', () {
    const e = DailyReadiness('2026-12-06', sleep: 4, energy: 3, recovery: 4, stress: 2, symptoms: false);
    expect(DailyReadiness.fromJson(e.toJson())?.toJson(), e.toJson());
    expect(e.cautious, false);
  });
  test('symptoms, poor recovery or high stress require caution', () {
    const a = DailyReadiness('2026-12-06', sleep: 4, energy: 4, recovery: 2, stress: 2, symptoms: false);
    const b = DailyReadiness('2026-12-06', sleep: 4, energy: 4, recovery: 4, stress: 2, symptoms: true);
    const c = DailyReadiness('2026-12-06', sleep: 4, energy: 4, recovery: 4, stress: 5, symptoms: false);
    expect([a,b,c].every((e) => e.cautious), true);
  });
  test('invalid and duplicate records are handled without guessing', () {
    const e = DailyReadiness('2026-12-06', sleep: 4, energy: 3, recovery: 4, stress: 2, symptoms: false);
    expect(DailyReadiness.fromJson({...e.toJson(), 'sleep': 0}), isNull);
    expect(DailyReadiness.fromJson({...e.toJson(), 'day': '2026-02-31'}), isNull);
    expect(DailyReadiness.decode([null, {}, e.toJson(), e.toJson()]).length, 1);
    expect(DailyReadiness.decode(null), isEmpty);
  });
}
