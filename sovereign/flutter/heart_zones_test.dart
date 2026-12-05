import 'package:flutter_test/flutter_test.dart';
import '../lib/services/heart_zones.dart';

void main() {
  test('zones use configured HRmax and exact boundaries', () {
    expect([99, 100, 120, 140, 160, 180, 200].map((v) => HeartZones.zone(v, 200)), [0, 1, 2, 3, 4, 5, 5]);
    expect(() => HeartZones.zone(100, 0), throwsArgumentError);
  });
  test('duration ignores gaps, duplicates and the last sample', () {
    final samples = HeartZones.parseCsv('timestamp_ms,elapsed_ms,bpm\n'
        '1000,0,110\n2000,1000,130\n3000,2000,150\n'
        '13000,12000,170\n13000,12000,180\n14000,13000,190\n');
    expect(HeartZones.durations(samples, 200), [0, 1000, 1000, 0, 0, 1000]);
  });
  test('invalid rows ignored and empty data yields no exposure', () {
    expect(HeartZones.parseCsv('header\n1,-1,90\n2,10,0\n3,foo,99\n4,20,100\n'), [(elapsedMs: 20, bpm: 100)]);
    expect(HeartZones.durations([], 200), [0,0,0,0,0,0]);
  });
}
