/// User-reported check-in. No physiological or medical score.
class DailyReadiness {
  const DailyReadiness(
    this.day, {
    required this.sleep,
    required this.energy,
    required this.recovery,
    required this.stress,
    required this.symptoms,
    this.sleepHours,
    this.restingBpm,
    this.hrvRmssd,
  });

  final String day;
  final int sleep, energy, recovery, stress;
  final bool symptoms;
  final double? sleepHours;
  final int? restingBpm;
  final double? hrvRmssd;

  static String dayKey(DateTime time) {
    final d = time.toLocal();
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  bool get valid =>
      [sleep, energy, recovery, stress].every((v) => v >= 1 && v <= 5) &&
      (sleepHours == null || (sleepHours!.isFinite && sleepHours! >= 0 && sleepHours! <= 24)) &&
      (restingBpm == null || (restingBpm! >= 20 && restingBpm! <= 250)) &&
      (hrvRmssd == null || (hrvRmssd!.isFinite && hrvRmssd! >= 5 && hrvRmssd! <= 300));

  bool get cautious => symptoms || sleep <= 2 || energy <= 2 || recovery <= 2 || stress >= 4;

  Map<String, Object> toJson() => {
        'day': day,
        'sleep': sleep,
        'energy': energy,
        'recovery': recovery,
        'stress': stress,
        'symptoms': symptoms,
        if (sleepHours != null) 'sleepHours': sleepHours!,
        if (restingBpm != null) 'restingBpm': restingBpm!,
        if (hrvRmssd != null) 'hrvRmssd': hrvRmssd!,
      };

  static DailyReadiness? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final day = raw['day'],
        sleep = raw['sleep'],
        energy = raw['energy'],
        recovery = raw['recovery'],
        stress = raw['stress'],
        symptoms = raw['symptoms'],
        rawHours = raw['sleepHours'],
        rawBpm = raw['restingBpm'],
        rawHrv = raw['hrvRmssd'];
    if (day is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
        sleep is! int ||
        energy is! int ||
        recovery is! int ||
        stress is! int ||
        symptoms is! bool) {
      return null;
    }
    if (rawHours != null && rawHours is! num) return null;
    if (rawBpm != null && rawBpm is! int) return null;
    if (rawHrv != null && rawHrv is! num) return null;
    final date = DateTime.tryParse(day);
    if (date == null || dayKey(date) != day) return null;
    final entry = DailyReadiness(
      day,
      sleep: sleep,
      energy: energy,
      recovery: recovery,
      stress: stress,
      symptoms: symptoms,
      sleepHours: (rawHours as num?)?.toDouble(),
      restingBpm: rawBpm as int?,
      hrvRmssd: (rawHrv as num?)?.toDouble(),
    );
    return entry.valid ? entry : null;
  }

  static List<DailyReadiness> decode(Object? raw) {
    if (raw is! List) return [];
    final days = <String, DailyReadiness>{};
    for (final item in raw) {
      final entry = fromJson(item);
      if (entry != null) days[entry.day] = entry;
    }
    final sorted = days.values.toList()..sort((a, b) => b.day.compareTo(a.day));
    return sorted.take(366).toList();
  }
}
