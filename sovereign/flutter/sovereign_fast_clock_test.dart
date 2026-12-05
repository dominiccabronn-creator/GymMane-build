import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/sovereign_fast_clock.dart';

void main() {
  final start = DateTime.utc(2026, 12, 5, 20);
  test('elapsed, remaining and over-16 are independent of goal', () {
    final a = SovereignFastClock.at(start, start.add(const Duration(hours: 15, minutes: 30)), 16);
    expect(a.elapsed, const Duration(hours: 15, minutes: 30));
    expect(a.remaining, const Duration(minutes: 30));
    expect(a.over16, Duration.zero);
    final b = SovereignFastClock.at(start, start.add(const Duration(hours: 17)), 18);
    expect(b.remaining, const Duration(hours: 1));
    expect(b.over16, const Duration(hours: 1));
    expect(b.overGoal, Duration.zero);
  });
  test('exact boundary and negative clocks never show negative duration', () {
    final a = SovereignFastClock.at(start, start.add(const Duration(hours: 16)), 16);
    expect(a.remaining, Duration.zero);
    expect(a.over16, Duration.zero);
    expect(SovereignFastClock.at(start, start.subtract(const Duration(seconds: 1)), 16).elapsed, Duration.zero);
    expect(SovereignFastClock.format(const Duration(hours: 27, minutes: 4, seconds: 5)), '27:04:05');
  });
  test('start validation rejects future and too-old instants', () {
    expect(SovereignFastClock.validStart(start, start), true);
    expect(SovereignFastClock.validStart(start.add(const Duration(seconds: 1)), start), false);
    expect(SovereignFastClock.validStart(start.subtract(const Duration(hours: 49)), start), false);
    expect(SovereignFastClock.validStart(start.subtract(const Duration(hours: 48)), start), true);
  });
}
