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
    ("flutter/nutrition_intelligence.dart", "lib/services/nutrition_intelligence.dart"),
    ("flutter/sovereign_nutrition_intelligence_copy.dart", "lib/l10n/sovereign_nutrition_intelligence_copy.dart"),
    ("flutter/nutrition_intelligence_screen.dart", "lib/screens/nutrition_intelligence_screen.dart"),
    ("flutter/nutrition_intelligence_test.dart", "test/nutrition_intelligence_test.dart"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)
state = "lib/state/fit_state.dart"
replace(state, "  final List<BiomarkerRecord> _biomarkerRecords = [];", """  final Map<String, String> _nutritionConfirmations = {};
  String? _nutritionSignature(DateTime day) {
    final entries = [...entriesOn(day)]..sort((a,b) => a.id.compareTo(b.id));
    if (entries.isEmpty || entries.any((e) => !e.total.kcal.isFinite || e.total.kcal < 0 ||
        !e.total.protein.isFinite || e.total.protein < 0) || totalOn(day).kcal <= 0) return null;
    return jsonEncode([for (final e in entries) [e.id, e.at.toIso8601String(), e.foodId,
      e.servings, e.total.toJson()]]);
  }
  bool nutritionDayComplete(DateTime day) {
    final key = DailyReadiness.dayKey(day);
    final current = _nutritionSignature(day);
    return key.compareTo(DailyReadiness.dayKey(DateTime.now())) < 0 &&
        current != null && _nutritionConfirmations[key] == current;
  }
  void confirmNutritionDay(DateTime day, bool confirmed) {
    final key = DailyReadiness.dayKey(day);
    if (key.compareTo(DailyReadiness.dayKey(DateTime.now())) >= 0) return;
    if (!confirmed) {
      _nutritionConfirmations.remove(key);
    } else {
      final signature = _nutritionSignature(day);
      if (signature == null) return;
      _nutritionConfirmations[key] = signature;
    }
    final keys = _nutritionConfirmations.keys.toList()..sort();
    for (final k in keys.take(keys.length > 90 ? keys.length - 90 : 0)) {
      _nutritionConfirmations.remove(k);
    }
    persistNow();
    notifyListeners();
  }
  void _loadNutritionConfirmations(Object? raw) {
    _nutritionConfirmations.clear();
    if (raw is! Map) return;
    final keys = raw.keys.whereType<String>().toList()..sort((a,b) => b.compareTo(a));
    for (final key in keys.take(90)) {
      final value = raw[key];
      final date = DateTime.tryParse(key);
      if (date != null && DailyReadiness.dayKey(date) == key && value is String &&
          value.length <= 100000) _nutritionConfirmations[key] = value;
    }
  }

  final List<BiomarkerRecord> _biomarkerRecords = [];""")
replace(state, "    _loadBiomarkers(data['sovereignBiomarkers']);", "    _loadBiomarkers(data['sovereignBiomarkers']);\n    _loadNutritionConfirmations(data['sovereignNutritionComplete']);")
replace(state, "        if (_biomarkerRecords.isNotEmpty) 'sovereignBiomarkers': _biomarkerRecords.map((e) => e.toJson()).toList(),",
  "        if (_biomarkerRecords.isNotEmpty) 'sovereignBiomarkers': _biomarkerRecords.map((e) => e.toJson()).toList(),\n        if (_nutritionConfirmations.isNotEmpty) 'sovereignNutritionComplete': Map.of(_nutritionConfirmations),")
replace(state, "    _loadBiomarkers(null);", "    _loadBiomarkers(null);\n    _loadNutritionConfirmations(null);")
replace(state, "    _loadBiomarkers(map['sovereignBiomarkers']);", "    _loadBiomarkers(map['sovereignBiomarkers']);\n    _loadNutritionConfirmations(map['sovereignNutritionComplete']);")
screen = "lib/screens/sovereign_training_screen.dart"
replace(screen, "import 'longevity_screen.dart';", "import 'longevity_screen.dart';\nimport 'nutrition_intelligence_screen.dart';\nimport '../l10n/sovereign_nutrition_intelligence_copy.dart';")
replace(screen, "          if (routine == null)", """          ListTile(title: const Text(NutritionIntelligenceCopy.title),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NutritionIntelligenceScreen()))),
          if (routine == null)""")
