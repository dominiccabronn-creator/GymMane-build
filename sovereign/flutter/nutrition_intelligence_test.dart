import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/daily_readiness.dart';
import 'package:gymmane/services/nutrition_intelligence.dart';

void main() {
  final now = DateTime(2026,12,6);
  final keys = NutritionReview.completedDays(now,28).map(DailyReadiness.dayKey).toList();
  final intake = keys.map((k) => NutritionDay(k, 2400, 130, true)).toList();
  final stable = keys.map((k) => WeightDay(k,80)).toList();
  test('complete stable weight data permits an approximate maintenance estimate', () {
    final r = NutritionReview.compute(now, intake, stable);
    expect(r.confirmed, 28);
    expect(r.estimatedMaintenance, closeTo(2400,.01));
    expect(r.kgPerWeek, 0);
  });
  test('incomplete logs, missing weights and extreme changes withhold estimate', () {
    expect(NutritionReview.compute(now, intake.take(20), stable).estimatedMaintenance, isNull);
    expect(NutritionReview.compute(now, intake, stable.take(7)).estimatedMaintenance, isNull);
    final rapid = [for (var i=0;i<keys.length;i++) WeightDay(keys[i],80-i*.5)];
    expect(NutritionReview.compute(now, intake, rapid).estimatedMaintenance, isNull);
    expect(NutritionReview.compute(now, intake.map((n) => NutritionDay(n.day,n.kcal,n.protein,false)), stable).confirmed, 0);
  });
  test('days are distinct completed local calendar days', () {
    expect(keys.toSet().length, 28);
    expect(keys.last, '2026-12-05');
    expect(keys.contains('2026-12-06'), false);
  });
}
