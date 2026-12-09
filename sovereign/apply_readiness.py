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
replace(state, "import '../models/workout.dart';", "import '../models/workout.dart';\nimport '../models/daily_readiness.dart';\nimport '../l10n/sovereign_locale.dart';")
replace(state, "  final Map<SoundGroup, String> notifSoundNames = {};", """  String sovereignLanguage = 'auto';
  void _syncSovereignLanguage(Object? raw) {
    SovereignLocale.deviceLanguageReader ??= () => PlatformDispatcher.instance.locale.languageCode;
    sovereignLanguage = SovereignLocale.normalizeMode(raw);
    SovereignLocale.setMode(sovereignLanguage);
  }
  void setSovereignLanguage(String mode) {
    final clean = SovereignLocale.normalizeMode(mode);
    SovereignLocale.deviceLanguageReader ??= () => PlatformDispatcher.instance.locale.languageCode;
    SovereignLocale.setMode(clean);
    if (sovereignLanguage == clean) return;
    sovereignLanguage = clean;
    persistNow();
    notifyListeners();
  }

  final List<DailyReadiness> _dailyReadiness = [];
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
replace(state, "    final data = withMergedExercises(Store.instance.load());", "    final data = withMergedExercises(Store.instance.load());\n    _syncSovereignLanguage(data['sovereignLang']);\n    _loadReadiness(data['sovereignReadiness']);")
replace(state, "        'nutrition': nutritionJson(),", "        'nutrition': nutritionJson(),\n        if (sovereignLanguage != 'auto') 'sovereignLang': sovereignLanguage,\n        if (_dailyReadiness.isNotEmpty) 'sovereignReadiness': _dailyReadiness.map((e) => e.toJson()).toList(),")
replace(state, "    loadNutrition(null);", "    _syncSovereignLanguage('auto');\n    _loadReadiness(null);\n    loadNutrition(null);")
replace(state, "    final map = withMergedExercises(backup);", "    final map = withMergedExercises(backup);\n    _syncSovereignLanguage(map['sovereignLang'] ?? sovereignLanguage);\n    _loadReadiness(map['sovereignReadiness']);")
