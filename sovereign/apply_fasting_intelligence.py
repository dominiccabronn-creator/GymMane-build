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
    ("flutter/fasting_intelligence.dart", "lib/services/fasting_intelligence.dart"),
    ("flutter/sovereign_fasting_intelligence_copy.dart", "lib/l10n/sovereign_fasting_intelligence_copy.dart"),
    ("flutter/fasting_intelligence_screen.dart", "lib/screens/fasting_intelligence_screen.dart"),
    ("flutter/fasting_intelligence_test.dart", "test/fasting_intelligence_test.dart"),
]:
    assert not (root / dst).exists()
    shutil.copyfile(source / src, root / dst)
state = "lib/state/fit_state.dart"
replace(state, "import '../models/daily_readiness.dart';", "import '../models/daily_readiness.dart';\nimport '../services/fasting_intelligence.dart';")
replace(state, "  final Map<String, String> _nutritionConfirmations = {};", """  final Map<int, FastScheduleDay> _fastingSchedule = {};
  Map<int, FastScheduleDay> get fastingSchedule => Map.unmodifiable(_fastingSchedule);
  void _loadFastingSchedule(Object? raw) {
    _fastingSchedule..clear()..addAll(FastScheduleDay.decode(raw));
  }
  void saveFastingSchedule(int day, FastScheduleDay? plan) {
    if (day < 1 || day > 7 || (plan != null && (!plan.valid || plan.weekday != day))) return;
    if (plan == null) { _fastingSchedule.remove(day); } else { _fastingSchedule[day] = plan; }
    persistNow();
    notifyListeners();
  }
  bool startFastAtLoggedMeal(String id) {
    if (fasting || ramadan) return false;
    final meal = FastingIntelligence.latestMeal(foodLog, DateTime.now());
    if (meal == null || meal.id != id || fasts.any((r) => r.end.isAfter(meal.at))) return false;
    startFast(at: meal.at);
    return true;
  }
  bool endFastAtLoggedMeal(String id, DateTime? expectedStart) {
    final start = fastStart;
    if (start == null || start != expectedStart || ramadan) return false;
    final meal = FastingIntelligence.firstMealDuring(foodLog, start, DateTime.now());
    if (meal == null || meal.id != id || meal.at.difference(start).inMinutes < 10 ||
        fasts.any((r) => start.isBefore(r.end) && meal.at.isAfter(r.start))) return false;
    _keepFast(FastRecord(start, meal.at, fastGoalHours));
    fastStart = null;
    _syncFast();
    persistNow();
    notifyListeners();
    return true;
  }

  final Map<String, String> _nutritionConfirmations = {};""")
replace(state, "    _loadNutritionConfirmations(data['sovereignNutritionComplete']);", "    _loadNutritionConfirmations(data['sovereignNutritionComplete']);\n    _loadFastingSchedule(data['sovereignFastingSchedule']);")
replace(state, "        if (_nutritionConfirmations.isNotEmpty) 'sovereignNutritionComplete': Map.of(_nutritionConfirmations),",
  "        if (_nutritionConfirmations.isNotEmpty) 'sovereignNutritionComplete': Map.of(_nutritionConfirmations),\n        if (_fastingSchedule.isNotEmpty) 'sovereignFastingSchedule': _fastingSchedule.values.map((e) => e.toJson()).toList(),")
replace(state, "    _loadNutritionConfirmations(null);", "    _loadNutritionConfirmations(null);\n    _loadFastingSchedule(null);")
replace(state, "    _loadNutritionConfirmations(map['sovereignNutritionComplete']);", "    _loadNutritionConfirmations(map['sovereignNutritionComplete']);\n    _loadFastingSchedule(map['sovereignFastingSchedule']);")
screen = "lib/screens/sovereign_training_screen.dart"
replace(screen, "import 'nutrition_intelligence_screen.dart';", "import 'nutrition_intelligence_screen.dart';\nimport 'fasting_intelligence_screen.dart';\nimport '../l10n/sovereign_fasting_intelligence_copy.dart';")
replace(screen, "          if (routine == null)", """          ListTile(title: const Text(FastingIntelligenceCopy.title),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FastingIntelligenceScreen()))),
          if (routine == null)""")

nut_model = "lib/models/nutrition.dart"
replace(nut_model, "    this.water = 0,\n  });", "    this.water = 0,\n    this.explicitTime = false,\n  });")
replace(nut_model, "  final int water;\n\n  Macros get total", "  final int water;\n  final bool explicitTime;\n\n  Macros get total")
replace(nut_model, "  FoodEntry copyWith({String? id, DateTime? at, double? servings, Meal? meal, String? name, Macros? per, String? foodId}) => FoodEntry(",
        "  FoodEntry copyWith({String? id, DateTime? at, double? servings, Meal? meal, String? name, Macros? per, String? foodId, bool? explicitTime}) => FoodEntry(")
replace(nut_model, "        water: water,\n      );", "        water: water,\n        explicitTime: explicitTime ?? this.explicitTime,\n      );")
replace(nut_model, "        if (water > 0) 'w': water,\n        'm': per.toJson(),", "        if (water > 0) 'w': water,\n        if (explicitTime) 'et': true,\n        'm': per.toJson(),")
replace(nut_model, "        water: _waterMl(j['w']),\n      );", "        water: _waterMl(j['w']),\n        explicitTime: j['et'] as bool? ?? false,\n      );")

nut_state = "lib/state/nutrition_state.dart"
replace(nut_state, "        per: food.macros,\n        water: food.water,\n      );",
        "        per: food.macros,\n        water: food.water,\n        explicitTime: _dayKey(nutritionDay) == _dayKey(DateTime.now()),\n      );")
replace(nut_state, "      name: name.trim(),\n      per: macros,\n    );",
        "      name: name.trim(),\n      per: macros,\n      explicitTime: _dayKey(nutritionDay) == _dayKey(DateTime.now()),\n    );")
replace(nut_state, "      grams: 100,\n      per: b.per100,\n    );",
        "      grams: 100,\n      per: b.per100,\n      explicitTime: _dayKey(on) == _dayKey(DateTime.now()),\n    );")
replace(nut_state, "for (final e in items) e.copyWith(id: _newId('e'), at: at, meal: meal, servings: e.servings * factor),",
        "for (final e in items) e.copyWith(id: _newId('e'), at: at, meal: meal, servings: e.servings * factor, explicitTime: _dayKey(nutritionDay) == _dayKey(DateTime.now())),")
