import 'package:flutter/material.dart';
import '../l10n/sovereign_nutrition_intelligence_copy.dart';
import '../models/daily_readiness.dart';
import '../services/nutrition_intelligence.dart';
import '../state/fit_state.dart';

class NutritionIntelligenceScreen extends StatefulWidget {
  const NutritionIntelligenceScreen({super.key});
  @override
  State<NutritionIntelligenceScreen> createState() => _NutritionIntelligenceScreenState();
}

class _NutritionIntelligenceScreenState extends State<NutritionIntelligenceScreen> {
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = NutritionReview.completedDays(now, 28);
    final data = NutritionReview.compute(now, [
      for (final day in days) NutritionDay(DailyReadiness.dayKey(day),
        fit.totalOn(day).kcal, fit.totalOn(day).protein, fit.nutritionDayComplete(day)),
    ], [
      for (final w in fit.bodyweight) WeightDay(DailyReadiness.dayKey(w.date), w.kg),
    ]);
    final meals = <String,double>{};
    for (final e in fit.entriesOn(now)) {
      final label = fit.mealLabel(e.meal);
      meals[label] = (meals[label] ?? 0) + e.total.protein;
    }
    final recipes = fit.recipes.where((r) => !fit.archivedRecipes.contains(r.id)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text(NutritionIntelligenceCopy.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(NutritionIntelligenceCopy.help),
        const SizedBox(height: 12),
        Text('Zile confirmate: ${data.confirmed}/28'),
        if (data.meanKcal != null) Text('Aport mediu confirmat: ${data.meanKcal!.round()} kcal/zi'),
        if (data.meanProtein != null) Text('Proteine medii confirmate: ${data.meanProtein!.toStringAsFixed(1)} g/zi'),
        if (data.kgPerWeek != null) Text('Tendință greutate: ${data.kgPerWeek!.toStringAsFixed(2)} kg/săpt.'),
        if (data.estimatedMaintenance == null)
          const Text(NutritionIntelligenceCopy.insufficient)
        else ...[
          const Text(NutritionIntelligenceCopy.estimate),
          Text('≈ ${(data.estimatedMaintenance! / 50).round() * 50} kcal/zi',
            style: Theme.of(context).textTheme.headlineSmall),
          const Text(NutritionIntelligenceCopy.caveat),
        ],
        const Divider(),
        const Text(NutritionIntelligenceCopy.days, style: TextStyle(fontWeight: FontWeight.bold)),
        for (final day in days.reversed)
          CheckboxListTile(
            title: Text(DailyReadiness.dayKey(day)),
            subtitle: Text(fit.totalOn(day).kcal > 0 ? '${fit.totalOn(day).kcal.round()} kcal' : NutritionIntelligenceCopy.noLog),
            value: fit.nutritionDayComplete(day),
            onChanged: fit.totalOn(day).kcal <= 0 ? null : (v) => setState(() => fit.confirmNutritionDay(day, v ?? false)),
          ),
        const Divider(),
        const Text(NutritionIntelligenceCopy.protein, style: TextStyle(fontWeight: FontWeight.bold)),
        const Text(NutritionIntelligenceCopy.logged),
        if (meals.isEmpty) const Text(NutritionIntelligenceCopy.noMeals),
        for (final e in meals.entries) ListTile(title: Text(e.key), trailing: Text('${e.value.toStringAsFixed(1)} g')),
        const Divider(),
        const Text(NutritionIntelligenceCopy.recipes, style: TextStyle(fontWeight: FontWeight.bold)),
        const Text(NutritionIntelligenceCopy.recipeHelp),
        if (recipes.isEmpty) const Text(NutritionIntelligenceCopy.noRecipes),
        for (final r in recipes.take(30))
          ListTile(title: Text(r.name), subtitle: Text('${r.total.kcal.round()} kcal · P ${r.total.protein.toStringAsFixed(1)} g')),
      ]),
    );
  }
}
