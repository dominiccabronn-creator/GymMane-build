import '../models/nutrition.dart';
import '../models/workout.dart';

class FastScheduleDay {
  const FastScheduleDay(this.weekday, this.startMinute, this.hours);
  final int weekday, startMinute, hours;
  bool get valid => weekday >= 1 && weekday <= 7 && startMinute >= 0 &&
    startMinute < 1440 && hours >= 1 && hours <= 24;
  Map<String,int> toJson() => {'day':weekday,'minute':startMinute,'hours':hours};
  static FastScheduleDay? fromJson(Object? raw) {
    if (raw is! Map || raw['day'] is! int || raw['minute'] is! int || raw['hours'] is! int) return null;
    final d = FastScheduleDay(raw['day'] as int, raw['minute'] as int, raw['hours'] as int);
    return d.valid ? d : null;
  }
  static Map<int,FastScheduleDay> decode(Object? raw) {
    final out = <int,FastScheduleDay>{};
    if (raw is List) {
      for (final item in raw) {
        final d = fromJson(item);
        if (d != null) out[d.weekday] = d;
      }
    }
    return out;
  }
}

class FastingIntelligence {
  /// Old entries without explicitTime are frequently stamped at noon when only
  /// the day is known. Accept entries with explicitTime even at 12:00:00.
  static bool timedCaloric(FoodEntry e, DateTime now) {
    final local = e.at.toLocal();
    final hasClock = e.explicitTime || !(local.hour == 12 && local.minute == 0 && local.second == 0);
    return !e.at.isAfter(now) && e.total.kcal.isFinite && e.total.kcal > 0 && hasClock;
  }
  static FoodEntry? latestMeal(Iterable<FoodEntry> entries, DateTime now) {
    final valid = entries.where((e) => timedCaloric(e, now) &&
      !e.at.isBefore(now.subtract(const Duration(hours:48)))).toList()
      ..sort((a,b) => b.at.compareTo(a.at));
    return valid.isEmpty ? null : valid.first;
  }
  static FoodEntry? firstMealDuring(Iterable<FoodEntry> entries, DateTime start, DateTime now) {
    final valid = entries.where((e) => timedCaloric(e, now) && e.at.isAfter(start)).toList()
      ..sort((a,b) => a.at.compareTo(b.at));
    return valid.isEmpty ? null : valid.first;
  }

  static ({int count, double? meanHours}) history(Iterable<FastRecord> records, DateTime now, int days) {
    final recent = records.where((r) => !r.end.isAfter(now) && r.end.isAfter(now.subtract(Duration(days:days))) &&
      r.end.isAfter(r.start)).toList();
    return (count: recent.length, meanHours: recent.isEmpty ? null :
      recent.map((r) => r.length.inMinutes / 60).reduce((a,b) => a+b) / recent.length);
  }

  /// Descriptive classification only; no causal conclusions.
  static ({int during, int afterMeal, int unknown}) compareStarts({
    required String routineId, required Iterable<LoggedSession> sessions,
    required Iterable<FastRecord> fasts, required Iterable<FoodEntry> foods,
    required DateTime now,
  }) {
    var during=0, after=0, unknown=0;
    final meals = foods.where((e) => timedCaloric(e, now)).map((e) => e.at).toList();
    for (final s in sessions) {
      if (s.routineId != routineId || s.deload || s.durationSec <= 0 ||
          s.date.isAfter(now) || s.day.isBefore(now.subtract(const Duration(days:90)))) continue;
      final at = s.day;
      final matches = fasts.where((f) => !at.isBefore(f.start) && at.isBefore(f.end) && !f.end.isAfter(now));
      if (matches.isNotEmpty) {
        if (meals.any((m) => !m.isBefore(matches.first.start) && !m.isAfter(at))) {
          unknown++;
        } else {
          during++;
        }
      } else if (meals.any((m) => !m.isAfter(at) && at.difference(m) <= const Duration(hours:4))) {
        after++;
      } else {
        unknown++;
      }
    }
    return (during:during,afterMeal:after,unknown:unknown);
  }
}
