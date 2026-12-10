import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_nutrition_intelligence_copy.dart';
import '../models/daily_readiness.dart';
import '../services/nutrition_intelligence.dart';
import '../state/fit_state.dart';
import '../theme/app_theme.dart';
import '../widgets/sovereign_ui.dart';

class NutritionIntelligenceScreen extends StatefulWidget {
  const NutritionIntelligenceScreen({super.key});
  @override
  State<NutritionIntelligenceScreen> createState() =>
      _NutritionIntelligenceScreenState();
}

class _NutritionIntelligenceScreenState
    extends State<NutritionIntelligenceScreen> {
  @override
  Widget build(BuildContext context) => SovereignScaffold(
        title: NutritionIntelligenceCopy.title,
        bgPattern: fit.bgPattern,
        bgPhoto: fit.bgPhoto,
        body: Builder(
          builder: (context) {
            final gc = sovereignColors(context);
            final now = DateTime.now();
            final days = NutritionReview.completedDays(now, 28);
            final data = NutritionReview.compute(
              now,
              [
                for (final day in days)
                  NutritionDay(
                    DailyReadiness.dayKey(day),
                    fit.totalOn(day).kcal,
                    fit.totalOn(day).protein,
                    fit.nutritionDayComplete(day),
                  ),
              ],
              [
                for (final w in fit.bodyweight)
                  WeightDay(DailyReadiness.dayKey(w.date), w.kg),
              ],
            );
            final meals = <String, double>{};
            var maxMealProtein = 0.0;
            for (final e in fit.entriesOn(now)) {
              final label = fit.mealLabel(e.meal);
              final next = (meals[label] ?? 0) + e.total.protein;
              meals[label] = next;
              if (next > maxMealProtein) maxMealProtein = next;
            }
            final recipes = fit.recipes
                .where((r) => !fit.archivedRecipes.contains(r.id))
                .toList();
            final eligibleAutoConfirm = days
                .where((d) =>
                    !fit.nutritionDayComplete(d) &&
                    fit.totalOn(d).kcal > 0 &&
                    fit.entriesOn(d).length >= 3)
                .toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Text(
                  NutritionIntelligenceCopy.help,
                  style: AppTheme.s(12.5, color: gc.textSecondary),
                ),
                const SizedBox(height: 12),
                SovereignCard(
                  borderColor: data.estimatedMaintenance != null
                      ? gc.sage.withValues(alpha: 0.5)
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              NutritionIntelligenceCopy.confirmedCount(
                                data.confirmed,
                              ),
                              style: AppTheme.f(
                                15,
                                weight: FontWeight.w800,
                                color: gc.text,
                              ),
                            ),
                          ),
                          SovereignBadge(
                            text: '${data.confirmed}/28',
                            color: data.confirmed >= 24 ? gc.sage : gc.accent,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SovereignProgressBar(
                        fraction: data.confirmed / 28.0,
                        color: data.confirmed >= 24 ? gc.sage : gc.accent,
                      ),
                      const SizedBox(height: 10),
                      if (data.meanKcal != null)
                        Text(
                          NutritionIntelligenceCopy.meanKcalLine(
                            data.meanKcal!.round(),
                          ),
                          style: AppTheme.s(13, color: gc.textSecondary),
                        ),
                      if (data.meanProtein != null)
                        Text(
                          NutritionIntelligenceCopy.meanProteinLine(
                            data.meanProtein!.toStringAsFixed(1),
                          ),
                          style: AppTheme.s(13, color: gc.textSecondary),
                        ),
                      if (data.kgPerWeek != null)
                        Text(
                          NutritionIntelligenceCopy.weightTrendLine(
                            data.kgPerWeek!.toStringAsFixed(2),
                          ),
                          style: AppTheme.s(13, color: gc.textSecondary),
                        ),
                      const SizedBox(height: 10),
                      if (data.estimatedMaintenance == null)
                        Text(
                          NutritionIntelligenceCopy.insufficient,
                          style: AppTheme.s(12.5, color: gc.textSecondary),
                        )
                      else ...[
                        Text(
                          NutritionIntelligenceCopy.estimate,
                          style: AppTheme.f(
                            12.5,
                            weight: FontWeight.w700,
                            color: gc.sage,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          NutritionIntelligenceCopy.maintenanceValue(
                            (data.estimatedMaintenance! / 50).round() * 50,
                          ),
                          style: sovereignNumStyle(24, color: gc.text),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          NutritionIntelligenceCopy.caveat,
                          style: AppTheme.s(12, color: gc.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SovereignSectionTitle(
                  NutritionIntelligenceCopy.days,
                  trailing: eligibleAutoConfirm.isEmpty
                      ? null
                      : SovereignPillButton(
                          text: NutritionIntelligenceCopy.autoConfirm3Meals,
                          icon: Icons.done_all_rounded,
                          compact: true,
                          onTap: () {
                            HapticFeedback.mediumImpact();
                            setState(() {
                              for (final d in eligibleAutoConfirm) {
                                fit.confirmNutritionDay(d, true);
                              }
                            });
                          },
                        ),
                ),
                for (final day in days.reversed) ...[
                  Builder(
                    builder: (_) {
                      final kcal = fit.totalOn(day).kcal;
                      final count = fit.entriesOn(day).length;
                      final done = fit.nutritionDayComplete(day);
                      return SovereignCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        borderColor:
                            done ? gc.sage.withValues(alpha: 0.45) : null,
                        child: CheckboxListTile(
                          activeColor: gc.sage,
                          title: Text(
                            DailyReadiness.dayKey(day),
                            style: sovereignNumStyle(14, color: gc.text),
                          ),
                          subtitle: Text(
                            kcal > 0
                                ? NutritionIntelligenceCopy.dayMealBadge(
                                    kcal.round(),
                                    count,
                                  )
                                : NutritionIntelligenceCopy.noLog,
                            style: AppTheme.s(12.5, color: gc.textSecondary),
                          ),
                          value: done,
                          onChanged: kcal <= 0
                              ? null
                              : (v) {
                                  HapticFeedback.selectionClick();
                                  setState(
                                    () => fit.confirmNutritionDay(
                                      day,
                                      v ?? false,
                                    ),
                                  );
                                },
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                ],
                const SizedBox(height: 16),
                SovereignSectionTitle(NutritionIntelligenceCopy.protein),
                Text(
                  NutritionIntelligenceCopy.logged,
                  style: AppTheme.s(12.5, color: gc.textSecondary),
                ),
                const SizedBox(height: 8),
                if (meals.isEmpty)
                  SovereignCard(
                    child: Text(
                      NutritionIntelligenceCopy.noMeals,
                      style: AppTheme.s(13, color: gc.textSecondary),
                    ),
                  )
                else
                  SovereignCard(
                    child: Column(
                      children: [
                        for (final e in meals.entries) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  e.key,
                                  style: AppTheme.f(
                                    14,
                                    weight: FontWeight.w700,
                                    color: gc.text,
                                  ),
                                ),
                              ),
                              Text(
                                '${e.value.toStringAsFixed(1)} g',
                                style: sovereignNumStyle(14, color: gc.accent),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SovereignProgressBar(
                            fraction:
                                e.value / math.max(maxMealProtein, 1.0),
                            color: gc.brass,
                            height: 6,
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                SovereignSectionTitle(NutritionIntelligenceCopy.recipes),
                Text(
                  NutritionIntelligenceCopy.recipeHelp,
                  style: AppTheme.s(12.5, color: gc.textSecondary),
                ),
                const SizedBox(height: 8),
                if (recipes.isEmpty)
                  SovereignCard(
                    child: Text(
                      NutritionIntelligenceCopy.noRecipes,
                      style: AppTheme.s(13, color: gc.textSecondary),
                    ),
                  ),
                for (final r in recipes.take(30)) ...[
                  SovereignCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.name,
                            style: AppTheme.f(
                              14.5,
                              weight: FontWeight.w700,
                              color: gc.text,
                            ),
                          ),
                        ),
                        SovereignBadge(
                          text:
                              '${r.total.kcal.round()} kcal · P ${r.total.protein.toStringAsFixed(1)} g',
                          color: gc.brass,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            );
          },
        ),
      );
}
