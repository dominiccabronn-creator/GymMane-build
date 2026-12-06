/// User-reported check-in. No physiological or medical score.
class DailyReadiness {
  const DailyReadiness(this.day, {required this.sleep, required this.energy,
    required this.recovery, required this.stress, required this.symptoms});
  final String day;
  final int sleep, energy, recovery, stress;
  final bool symptoms;

  static String dayKey(DateTime time) {
    final d = time.toLocal();
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
  bool get valid => [sleep, energy, recovery, stress].every((v) => v >= 1 && v <= 5);
  bool get cautious => symptoms || sleep <= 2 || energy <= 2 || recovery <= 2 || stress >= 4;
  Map<String, Object> toJson() => {'day': day, 'sleep': sleep, 'energy': energy,
      'recovery': recovery, 'stress': stress, 'symptoms': symptoms};

  static DailyReadiness? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final day = raw['day'], sleep = raw['sleep'], energy = raw['energy'],
        recovery = raw['recovery'], stress = raw['stress'], symptoms = raw['symptoms'];
    if (day is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
        sleep is! int || energy is! int || recovery is! int || stress is! int || symptoms is! bool) return null;
    final date = DateTime.tryParse(day);
    if (date == null || dayKey(date) != day) return null;
    final entry = DailyReadiness(day, sleep: sleep, energy: energy, recovery: recovery,
        stress: stress, symptoms: symptoms);
    return entry.valid ? entry : null;
  }

  static List<DailyReadiness> decode(Object? raw) {
    if (raw is! List) return [];
    final days = <String, DailyReadiness>{};
    for (final item in raw) {
      final entry = fromJson(item);
      if (entry != null) days[entry.day] = entry;
    }
    final sorted = days.values.toList()..sort((a,b) => b.day.compareTo(a.day));
    return sorted.take(366).toList();
  }
}
