import '../l10n/sovereign_locale.dart';

/// Pure fasting clock: derives elapsed time from persisted instants, not ticks.
class SovereignFastClock {
  static String get startRangeHint => SovereignLocale.pick(
        'Alege o oră din ultimele 48 h, nu din viitor.',
        'Choose a timestamp within the last 48 hours, not in the future.',
      );

  static ({Duration elapsed, Duration remaining, Duration over16, Duration overGoal}) at(
      DateTime start, DateTime now, int goalHours) {
    final raw = now.difference(start);
    final elapsed = raw.isNegative ? Duration.zero : raw;
    final goal = Duration(hours: goalHours.clamp(1, 72));
    final sixteen = const Duration(hours: 16);
    return (
      elapsed: elapsed,
      remaining: elapsed >= goal ? Duration.zero : goal - elapsed,
      over16: elapsed > sixteen ? elapsed - sixteen : Duration.zero,
      overGoal: elapsed > goal ? elapsed - goal : Duration.zero,
    );
  }

  static String format(Duration duration) {
    final seconds = duration.isNegative ? 0 : duration.inSeconds;
    String pad(int n) => n.toString().padLeft(2, '0');
    return pad(seconds ~/ 3600) + ':' + pad(seconds ~/ 60 % 60) + ':' + pad(seconds % 60);
  }

  static bool validStart(DateTime start, DateTime now) =>
      !start.isAfter(now) && !start.isBefore(now.subtract(const Duration(hours: 48)));
}
