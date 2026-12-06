import '../models/workout.dart';
import '../models/daily_readiness.dart';
import '../models/nutrition.dart';
import 'nutrition_intelligence.dart';

class WeeklyIntelligence {
  const WeeklyIntelligence({required this.sessions, required this.sets, required this.minutes,
    required this.volume, required this.checkins, required this.cautionDays,
    required this.confirmedFoodDays, this.meanKcal, this.meanProtein,
    required this.fasts, required this.planCompared, required this.planMet});
  final int sessions, sets, minutes, checkins, cautionDays, confirmedFoodDays, fasts,
      planCompared, planMet;
  final double volume;
  final double? meanKcal, meanProtein;

  /// Use the immutable prescription captured at workout opening, not today's routine.
  static bool? metPrescription(LoggedSet set) {
    final p = set.prescription;
    if (p == null || set.kind != SetKind.normal || p.kind != SetKind.normal ||
        p.reps == null || p.reps! <= 0 || p.weightKg == null || !p.weightKg!.isFinite ||
        p.weightKg! < 0 || !set.weight.isFinite || set.sided || p.sec != null || p.km != null) return null;
    final high = p.repsMax ?? p.reps!;
    if (high < p.reps!) return null;
    // Above-target reps are recorded, not treated as failure to meet the minimum.
    return (set.weight-p.weightKg!).abs() < .001 && set.reps >= p.reps!;
  }

  static WeeklyIntelligence compute({
    required DateTime now, required int weeksAgo, required Iterable<LoggedSession> history,
    required Iterable<DailyReadiness> readiness, required Iterable<NutritionDay> nutrition,
    required Iterable<FastRecord> fasting,
  }) {
    final all = NutritionReview.completedDays(now,7*(weeksAgo+1));
    final keys = all.take(7).map(DailyReadiness.dayKey).toSet();
    final work = history.where((s) => !s.date.isAfter(now) && keys.contains(DailyReadiness.dayKey(s.day))).toList();
    var sets=0, seconds=0, compared=0, met=0;
    var volume=0.0;
    for (final s in work) {
      sets += s.setCount;
      if (s.durationSec>0) seconds += s.durationSec;
      final v=s.volume;
      if (v.isFinite && v>=0) volume += v;
      for (final e in s.exercises) {
        for (final st in e.workingSets) {
          final result=metPrescription(st);
          if(result!=null) { compared++; if(result) met++; }
        }
      }
    }
    final checkins=<String,DailyReadiness>{};
    for(final r in readiness) { if(r.valid&&keys.contains(r.day)) checkins[r.day]=r; }
    final food=<String,NutritionDay>{};
    for(final n in nutrition) {
      if(keys.contains(n.day)&&n.complete&&n.kcal.isFinite&&n.kcal>0&&n.protein.isFinite&&n.protein>=0) food[n.day]=n;
    }
    double mean(Iterable<double> x)=>x.reduce((a,b)=>a+b)/x.length;
    return WeeklyIntelligence(sessions:work.length,sets:sets,minutes:seconds~/60,volume:volume,
      checkins:checkins.length,cautionDays:checkins.values.where((r)=>r.cautious).length,
      confirmedFoodDays:food.length,meanKcal:food.isEmpty?null:mean(food.values.map((n)=>n.kcal)),
      meanProtein:food.isEmpty?null:mean(food.values.map((n)=>n.protein)),
      fasts:fasting.where((f)=>f.end.isAfter(f.start)&&!f.end.isAfter(now)&&keys.contains(DailyReadiness.dayKey(f.end))).length,
      planCompared:compared,planMet:met);
  }
}
