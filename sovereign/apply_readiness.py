#!/usr/bin/env python3
from pathlib import Path
import shutil
import sys
root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent
def replace(path, old, new):
    p = root / path
    s = p.read_text(encoding="utf-8")
    assert s.count(old) == 1, (path, old)
    p.write_text(s.replace(old, new, 1), encoding="utf-8")
for src, dst in [
    ("flutter/daily_readiness.dart", "lib/models/daily_readiness.dart"),
    ("flutter/readiness_screen.dart", "lib/screens/readiness_screen.dart"),
    ("flutter/daily_readiness_test.dart", "test/daily_readiness_test.dart"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)
state = "lib/state/fit_state.dart"
replace(state, "import '../models/workout.dart';", "import '../models/workout.dart';\nimport '../models/daily_readiness.dart';")
replace(state, "  final Map<SoundGroup, String> notifSoundNames = {};", """  final List<DailyReadiness> _dailyReadiness = [];
  List<DailyReadiness> get dailyReadiness => List.unmodifiable(_dailyReadiness);
  DailyReadiness? readinessFor(DateTime day) {
    final key = DailyReadiness.dayKey(day);
    for (final e in _dailyReadiness) {
      if (e.day == key) return e;
    }
    return null;
  }
  void _loadReadiness(Object? raw) {
    _dailyReadiness..clear()..addAll(DailyReadiness.decode(raw));
  }
  void saveDailyReadiness(DailyReadiness entry) {
    if (DailyReadiness.fromJson(entry.toJson()) == null ||
        entry.day.compareTo(DailyReadiness.dayKey(DateTime.now())) > 0) return;
    _loadReadiness([for (final e in _dailyReadiness) e.toJson(), entry.toJson()]);
    persistNow();
    notifyListeners();
  }
  void deleteDailyReadiness(String day) {
    _dailyReadiness.removeWhere((e) => e.day == day);
    persistNow();
    notifyListeners();
  }

  final Map<SoundGroup, String> notifSoundNames = {};""")
replace(state, "    final data = withMergedExercises(Store.instance.load());", "    final data = withMergedExercises(Store.instance.load());\n    _loadReadiness(data['sovereignReadiness']);")
replace(state, "        'nutrition': nutritionJson(),", "        'nutrition': nutritionJson(),\n        if (_dailyReadiness.isNotEmpty) 'sovereignReadiness': _dailyReadiness.map((e) => e.toJson()).toList(),")
replace(state, "    loadNutrition(null);", "    _loadReadiness(null);\n    loadNutrition(null);")
replace(state, "    final map = withMergedExercises(backup);", "    final map = withMergedExercises(backup);\n    _loadReadiness(map['sovereignReadiness']);")
screen = "lib/screens/sovereign_training_screen.dart"
replace(screen, "import '../services/training_intelligence.dart';", "import '../services/training_intelligence.dart';\nimport 'readiness_screen.dart';")
replace(screen, "  bool _symptoms = false;", """  bool _symptoms = false;

  void _syncReadiness() {
    final readiness = fit.readinessFor(DateTime.now());
    if (readiness != null) {
      _recovered = !readiness.cautious;
      _symptoms = readiness.symptoms;
    }
  }

  @override
  void initState() {
    super.initState();
    _syncReadiness();
  }""")
replace(screen, "          const SizedBox(height: 12),", """          const SizedBox(height: 12),
          ListTile(
            title: const Text('Daily Readiness'),
            subtitle: Text(fit.readinessFor(DateTime.now()) == null ? 'No check-in today' :
              fit.readinessFor(DateTime.now())!.cautious ? 'Caution reported today' : 'Check-in recorded today'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReadinessScreen()));
              if (mounted) setState(_syncReadiness);
            },
          ),""")
replace(screen, "    final insight = TrainingIntelligence.evaluate", "    final readiness = fit.readinessFor(DateTime.now());\n    final insight = TrainingIntelligence.evaluate")
replace(screen, "recovered: _recovered, symptoms: _symptoms);", "recovered: _recovered && readiness?.cautious != true,\n        symptoms: _symptoms || readiness?.symptoms == true);")
panel = "lib/screens/sovereign_workout_panel.dart"
replace(panel, "    final action = HeartCoach.assess(symptoms: _symptoms,", """    final todayReadiness = fit.readinessFor(DateTime.now());
    final action = HeartCoach.assess(symptoms: _symptoms || todayReadiness?.symptoms == true,""")
replace(panel, "          if (!active)\n", """          if (todayReadiness?.cautious == true)
            Text(
              Localizations.localeOf(context).languageCode == 'ro'
                  ? 'Evaluare zilnică: precauție raportată astăzi (auto-raport, neclinic).'
                  : 'Daily check-in: caution reported today (self-report, non-clinical).',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (!active)\n""")
