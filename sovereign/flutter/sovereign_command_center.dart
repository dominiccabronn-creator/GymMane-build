import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_command_copy.dart';
import '../l10n/sovereign_locale.dart';
import '../models/daily_readiness.dart';
import '../models/workout.dart';
import '../services/nutrition_intelligence.dart';
import '../services/weekly_intelligence.dart';
import '../state/fit_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/sovereign_ui.dart';
import 'fasting_intelligence_screen.dart';
import 'longevity_screen.dart';
import 'nutrition_intelligence_screen.dart';
import 'readiness_screen.dart';
import 'sovereign_heart_screen.dart';
import 'sovereign_training_screen.dart';

class SovereignCommandCenter extends StatefulWidget {
  const SovereignCommandCenter({super.key});

  @override
  State<SovereignCommandCenter> createState() => _SovereignCommandCenterState();
}

class _SovereignCommandCenterState extends State<SovereignCommandCenter> {
  int? _cachedRev;
  String? _cachedDay;
  late WeeklyIntelligence _recent;
  late WeeklyIntelligence _previous;
  LoggedSession? _latest;

  void _ensureCache(DateTime now) {
    final dayKey = DailyReadiness.dayKey(now);
    final rev = fit.dataRev;
    if (_cachedRev == rev && _cachedDay == dayKey) return;
    final days = NutritionReview.completedDays(now, 14);
    final nutrition = [
      for (final d in days)
        NutritionDay(
          DailyReadiness.dayKey(d),
          fit.totalOn(d).kcal,
          fit.totalOn(d).protein,
          fit.nutritionDayComplete(d),
        ),
    ];
    WeeklyIntelligence report(int offset) => WeeklyIntelligence.compute(
          now: now,
          weeksAgo: offset,
          history: fit.sessions,
          readiness: fit.dailyReadiness,
          nutrition: nutrition,
          fasting: fit.fasts,
        );
    _recent = report(0);
    _previous = report(1);
    _latest = ([...fit.sessions]..sort((a, b) => b.date.compareTo(a.date)))
        .firstOrNull;
    _cachedRev = rev;
    _cachedDay = dayKey;
  }

  List<String> _lines(WeeklyIntelligence r) => CommandCenterCopy.weeklyLines(
        sessions: r.sessions,
        sets: r.sets,
        minutes: r.minutes,
        volumeLabel: fit.weightLabel(r.volume),
        planMet: r.planMet,
        planCompared: r.planCompared,
        checkins: r.checkins,
        cautionDays: r.cautionDays,
        confirmedFoodDays: r.confirmedFoodDays,
        meanKcal: r.meanKcal,
        meanProtein: r.meanProtein,
        fasts: r.fasts,
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: fit,
        builder: (context, _) => SovereignScaffold(
          title: CommandCenterCopy.title,
          bgPattern: fit.bgPattern,
          bgPhoto: fit.bgPhoto,
          actions: [
            Tooltip(
              message: CommandCenterCopy.languageToggleTooltip,
              child: SovereignPillButton(
                text: SovereignLocale.isRo ? 'RO' : 'EN',
                icon: Icons.translate_rounded,
                compact: true,
                onTap: () {
                  final next = SovereignLocale.toggleExplicit();
                  fit.setSovereignLanguage(next);
                },
              ),
            ),
          ],
          body: Builder(
            builder: (context) {
              final gc = sovereignColors(context);
              final now = DateTime.now();
              _ensureCache(now);
              final recent = _recent, previous = _previous, latest = _latest;
              final readiness = fit.readinessFor(now);
              final today = fit.totalOn(now);
              final active = fit.fastStart;
              final biomarker = fit.biomarkerRecords.firstOrNull;

              final readinessText = readiness == null
                  ? CommandCenterCopy.noReadiness
                  : readiness.cautious
                      ? CommandCenterCopy.cautious
                      : CommandCenterCopy.recorded;
              final readinessTone = readiness == null
                  ? gc.textTertiary
                  : readiness.cautious
                      ? gc.warn
                      : gc.sage;

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  SovereignCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    color: gc.bgRaised2.withValues(alpha: 0.65),
                    child: Row(
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 18,
                          color: gc.sage,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            CommandCenterCopy.privacy,
                            style: AppTheme.s(
                              12.5,
                              weight: FontWeight.w600,
                              color: gc.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SovereignNavTile(
                    icon: Icons.insights_rounded,
                    title: CommandCenterCopy.training,
                    subtitle: CommandCenterCopy.sessionsHistoryCount(
                      fit.sessions.length,
                    ),
                    accent: gc.accent,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SovereignTrainingScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SovereignNavTile(
                    icon: Icons.battery_charging_full_rounded,
                    title: CommandCenterCopy.readiness,
                    subtitle: readinessText,
                    accent: readinessTone,
                    badge: readiness == null
                        ? null
                        : SovereignBadge(
                            text: readiness.cautious ? '!' : '✓',
                            color: readinessTone,
                          ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ReadinessScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SovereignNavTile(
                    icon: Icons.restaurant_rounded,
                    title: CommandCenterCopy.nutrition,
                    subtitle: CommandCenterCopy.todayNutritionSummary(
                      today.kcal.round(),
                      today.protein.toStringAsFixed(1),
                    ),
                    accent: gc.brass,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const NutritionIntelligenceScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SovereignNavTile(
                    icon: Icons.hourglass_bottom_rounded,
                    title: CommandCenterCopy.fasting,
                    subtitle: active == null
                        ? null
                        : CommandCenterCopy.activeFastSince(
                            active.toLocal().toString().substring(0, 16),
                          ),
                    accent: gc.info,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const FastingIntelligenceScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SovereignNavTile(
                    icon: Icons.monitor_heart_outlined,
                    title: CommandCenterCopy.longevity,
                    subtitle: biomarker == null
                        ? null
                        : CommandCenterCopy.latestBiomarkerDay(biomarker.day),
                    accent: gc.sage,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LongevityScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SovereignNavTile(
                    icon: Icons.favorite_rounded,
                    title: CommandCenterCopy.polar,
                    accent: gc.danger,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SovereignHeartScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  SovereignSectionTitle(CommandCenterCopy.weekly),
                  Text(
                    CommandCenterCopy.reportHelp,
                    style: AppTheme.s(12.5, color: gc.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  _reportCard(gc, CommandCenterCopy.current, recent, primary: true),
                  const SizedBox(height: 10),
                  _reportCard(gc, CommandCenterCopy.previous, previous),
                  const SizedBox(height: 10),
                  SovereignPillButton(
                    text: CommandCenterCopy.copy,
                    icon: Icons.copy_rounded,
                    onTap: () async {
                      final content = [
                        CommandCenterCopy.weekly,
                        CommandCenterCopy.current,
                        ..._lines(recent),
                        CommandCenterCopy.previous,
                        ..._lines(previous),
                        CommandCenterCopy.reportHelp,
                      ].join('\n');
                      await Clipboard.setData(ClipboardData(text: content));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(CommandCenterCopy.copied)),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 22),
                  SovereignSectionTitle(CommandCenterCopy.latest),
                  Text(
                    CommandCenterCopy.planHelp,
                    style: AppTheme.s(12.5, color: gc.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  if (latest == null)
                    SovereignCard(
                      child: Text(
                        CommandCenterCopy.noSession,
                        style: AppTheme.s(13.5, color: gc.textSecondary),
                      ),
                    )
                  else ...[
                    SovereignBadge(
                      text: latest.name ??
                          latest.date.toLocal().toString().substring(0, 10),
                      color: gc.accent,
                    ),
                    const SizedBox(height: 10),
                    if (!latest.exercises
                        .any((e) => e.sets.any((s) => s.prescription != null)))
                      SovereignCard(
                        child: Text(
                          CommandCenterCopy.noPlan,
                          style: AppTheme.s(13, color: gc.textSecondary),
                        ),
                      ),
                    for (final e in latest.exercises)
                      for (final s in e.workingSets)
                        if (s.prescription != null) ...[
                          _setCard(gc, e, s),
                          const SizedBox(height: 8),
                        ],
                  ],
                ],
              );
            },
          ),
        ),
      );

  Widget _reportCard(
    GymColors gc,
    String title,
    WeeklyIntelligence r, {
    bool primary = false,
  }) {
    final lines = _lines(r);
    return SovereignCard(
      borderColor: primary ? gc.accent.withValues(alpha: 0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTheme.f(15, weight: FontWeight.w800, color: gc.text),
                ),
              ),
              SovereignBadge(
                text: fit.weightLabel(r.volume),
                color: primary ? gc.accent : gc.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: 8),
          SovereignProgressBar(
            fraction: r.checkins / 7.0,
            color: r.cautionDays > 0 ? gc.warn : gc.sage,
            height: 6,
          ),
          const SizedBox(height: 10),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                line,
                style: AppTheme.s(13, color: gc.textSecondary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _setCard(GymColors gc, LoggedExercise ex, LoggedSet s) {
    final p = s.prescription!;
    final met = (p.reps == null || s.reps >= p.reps!) &&
        (p.weightKg == null || s.weight >= p.weightKg!);
    return SovereignCard(
      padding: const EdgeInsets.all(14),
      borderColor: met ? gc.sage.withValues(alpha: 0.45) : gc.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  ex.name,
                  style: AppTheme.f(14.5, weight: FontWeight.w700, color: gc.text),
                ),
              ),
              SovereignBadge(
                text: met ? '✓' : '•',
                color: met ? gc.sage : gc.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            CommandCenterCopy.setComparisonSubtitle(
              planWeight: p.weightKg == null ? '—' : fit.weightLabel(p.weightKg!),
              planReps: p.repsLabel ?? '—',
              planRir: '${p.rirTarget ?? '—'}',
              doneWeight: fit.weightLabel(s.weight),
              doneReps: s.reps,
              doneRir: '${s.rir ?? '—'}',
              tempo: p.tempo,
              restSec: p.restTargetSec,
              workSec: s.workSeconds,
            ),
            style: AppTheme.s(12.5, color: gc.textSecondary),
          ),
        ],
      ),
    );
  }
}
