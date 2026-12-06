import '../models/daily_readiness.dart';

class NutritionDay {
  const NutritionDay(this.day, this.kcal, this.protein, this.complete);
  final String day;
  final double kcal, protein;
  final bool complete;
}
class WeightDay {
  const WeightDay(this.day, this.kg);
  final String day;
  final double kg;
}
class NutritionReview {
  const NutritionReview({required this.confirmed, this.meanKcal, this.meanProtein,
      this.kgPerWeek, this.estimatedMaintenance});
  final int confirmed;
  final double? meanKcal, meanProtein, kgPerWeek, estimatedMaintenance;

  static List<DateTime> completedDays(DateTime now, int count) {
    final local = now.toLocal();
    return [for (var i = count; i >= 1; i--) DateTime(local.year, local.month, local.day - i)];
  }
  static NutritionReview compute(DateTime now, Iterable<NutritionDay> nutrition, Iterable<WeightDay> weights) {
    final keys = completedDays(now, 28).map(DailyReadiness.dayKey).toList();
    final index = {for (var i = 0; i < keys.length; i++) keys[i]: i};
    final valid = <String,NutritionDay>{};
    for (final n in nutrition) {
      if (index.containsKey(n.day) && n.complete && n.kcal.isFinite && n.kcal > 0 &&
          n.protein.isFinite && n.protein >= 0) valid[n.day] = n;
    }
    double mean(Iterable<double> x) => x.reduce((a,b) => a+b) / x.length;
    final kcal = valid.isEmpty ? null : mean(valid.values.map((n) => n.kcal));
    final protein = valid.isEmpty ? null : mean(valid.values.map((n) => n.protein));
    final points = <int,List<double>>{};
    for (final w in weights) {
      final i = index[w.day];
      if (i != null && w.kg.isFinite && w.kg > 0) (points[i] ??= []).add(w.kg);
    }
    final daily = points.map((i, v) => MapEntry(i, mean(v)));
    final first = daily.entries.where((e) => e.key < 7).toList();
    final last = daily.entries.where((e) => e.key >= 21).toList();
    double? rate;
    double? maintenance;
    if (first.length >= 4 && last.length >= 4) {
      final initial = mean(first.map((e) => e.value));
      final finalWeight = mean(last.map((e) => e.value));
      final span = mean(last.map((e) => e.key.toDouble())) - mean(first.map((e) => e.key.toDouble()));
      rate = (finalWeight - initial) / span * 7;
      final eachWeek = List.generate(4, (w) =>
        valid.keys.where((k) => index[k]! ~/ 7 == w).length);
      // A crude energy balance approximation, not a prescription. Withhold on sparse
      // or rapid-change data. No calorie goals are changed.
      if (kcal != null && valid.length >= 24 && eachWeek.every((n) => n >= 5) &&
          rate.abs() <= initial * .01) {
        final estimate = kcal - rate / 7 * 7700;
        if (estimate.isFinite && estimate >= 1000 && estimate <= 6000) maintenance = estimate;
      }
    }
    return NutritionReview(confirmed: valid.length, meanKcal: kcal, meanProtein: protein,
      kgPerWeek: rate, estimatedMaintenance: maintenance);
  }
}
