import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_fasting_intelligence_copy.dart';
import '../models/nutrition.dart';
import '../services/fasting_intelligence.dart';
import '../state/fit_state.dart';
import '../theme/app_theme.dart';
import '../widgets/sovereign_ui.dart';

class FastingIntelligenceScreen extends StatefulWidget {
  const FastingIntelligenceScreen({super.key});
  @override
  State<FastingIntelligenceScreen> createState() =>
      _FastingIntelligenceScreenState();
}

class _FastingIntelligenceScreenState extends State<FastingIntelligenceScreen> {
  String? _routine;
  String _stamp(DateTime value) => value.toLocal().toString().substring(0, 16);
  String _clock(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

  Future<void> _meal(FoodEntry entry, bool ending) async {
    final start = fit.fastStart;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(FastingIntelligenceCopy.confirm),
        content: Text('${entry.name} · ${_stamp(entry.at)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(FastingIntelligenceCopy.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(FastingIntelligenceCopy.yes),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final ok = ending
        ? fit.endFastAtLoggedMeal(entry.id, start)
        : fit.startFastAtLoggedMeal(entry.id);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(FastingIntelligenceCopy.conflict)),
      );
    }
    setState(() {});
  }

  Future<void> _schedule(int day) async {
    final old = fit.fastingSchedule[day];
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: (old?.startMinute ?? 1200) ~/ 60,
        minute: (old?.startMinute ?? 1200) % 60,
      ),
    );
    if (selected == null || !mounted) return;
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) {
        var hours = (old?.hours ?? 16).clamp(1, 24);
        return StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: Text(FastingIntelligenceCopy.duration),
            content: DropdownButton<int>(
              value: hours,
              isExpanded: true,
              items: [
                for (var i = 1; i <= 24; i++)
                  DropdownMenuItem(value: i, child: Text('$i h')),
              ],
              onChanged: (v) {
                if (v != null) update(() => hours = v);
              },
            ),
            actions: [
              if (old != null)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 0),
                  child: Text(FastingIntelligenceCopy.remove),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(FastingIntelligenceCopy.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, hours),
                child: Text(FastingIntelligenceCopy.save),
              ),
            ],
          ),
        );
      },
    );
    if (value == null || !mounted) return;
    HapticFeedback.lightImpact();
    setState(
      () => fit.saveFastingSchedule(
        day,
        value == 0
            ? null
            : FastScheduleDay(
                day,
                selected.hour * 60 + selected.minute,
                value,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SovereignScaffold(
        title: FastingIntelligenceCopy.title,
        bgPattern: fit.bgPattern,
        bgPhoto: fit.bgPhoto,
        body: Builder(
          builder: (context) {
            final gc = sovereignColors(context);
            final now = DateTime.now();
            final start = fit.fastStart;
            final candidate = start == null
                ? FastingIntelligence.latestMeal(fit.foodLog, now)
                : FastingIntelligence.firstMealDuring(fit.foodLog, start, now);
            final routines = fit.routines.where((r) => !r.archived).toList();
            final selected = routines
                    .where((r) => r.id == _routine)
                    .firstOrNull ??
                routines.firstOrNull;
            final comparison = selected == null
                ? null
                : FastingIntelligence.compareStarts(
                    routineId: selected.id,
                    sessions: fit.sessions,
                    fasts: fit.fasts,
                    foods: fit.foodLog,
                    now: now,
                  );
            final weekdays = FastingIntelligenceCopy.weekdays;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Text(
                  FastingIntelligenceCopy.help,
                  style: AppTheme.s(12.5, color: gc.textSecondary),
                ),
                const SizedBox(height: 12),
                SovereignCard(
                  borderColor:
                      start != null ? gc.info.withValues(alpha: 0.5) : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.hourglass_bottom_rounded,
                            color: start != null ? gc.info : gc.textTertiary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              start == null
                                  ? FastingIntelligenceCopy.inactive
                                  : '${FastingIntelligenceCopy.active}: ${_stamp(start)}',
                              style: AppTheme.f(
                                15,
                                weight: FontWeight.w800,
                                color: gc.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        FastingIntelligenceCopy.mealHelp,
                        style: AppTheme.s(12.5, color: gc.textSecondary),
                      ),
                      const SizedBox(height: 10),
                      if (fit.ramadan)
                        Text(
                          FastingIntelligenceCopy.ramadan,
                          style: AppTheme.s(13, color: gc.warn),
                        )
                      else if (candidate == null)
                        Text(
                          FastingIntelligenceCopy.noMeal,
                          style: AppTheme.s(13, color: gc.textSecondary),
                        )
                      else ...[
                        SovereignBadge(
                          text: '${candidate.name} · ${_stamp(candidate.at)}',
                          color: gc.accent,
                        ),
                        const SizedBox(height: 10),
                        SovereignPillButton(
                          text: start == null
                              ? FastingIntelligenceCopy.start
                              : FastingIntelligenceCopy.end,
                          icon: Icons.schedule_rounded,
                          primary: true,
                          onTap: () => _meal(candidate, start != null),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SovereignSectionTitle(FastingIntelligenceCopy.schedule),
                for (var d = 1; d <= 7; d++) ...[
                  SovereignNavTile(
                    icon: Icons.calendar_view_day_rounded,
                    title: weekdays[d - 1],
                    subtitle: fit.fastingSchedule[d] == null
                        ? FastingIntelligenceCopy.noSchedule
                        : '${_clock(fit.fastingSchedule[d]!.startMinute)} · ${fit.fastingSchedule[d]!.hours} h',
                    accent: fit.fastingSchedule[d] == null
                        ? gc.textTertiary
                        : gc.info,
                    onTap: () => _schedule(d),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 14),
                SovereignSectionTitle(FastingIntelligenceCopy.history),
                SovereignCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final d in const <int>[7, 30, 90])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Builder(
                            builder: (_) {
                              final stats = FastingIntelligence.history(
                                fit.fasts,
                                now,
                                d,
                              );
                              return Text(
                                FastingIntelligenceCopy.historySpanLine(
                                  d,
                                  stats.count,
                                  stats.meanHours?.toStringAsFixed(1) ?? '—',
                                ),
                                style: AppTheme.s(13.5, color: gc.text),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SovereignSectionTitle(FastingIntelligenceCopy.comparison),
                Text(
                  FastingIntelligenceCopy.comparisonHelp,
                  style: AppTheme.s(12.5, color: gc.textSecondary),
                ),
                const SizedBox(height: 10),
                if (selected == null)
                  SovereignCard(
                    child: Text(
                      FastingIntelligenceCopy.noRoutine,
                      style: AppTheme.s(13, color: gc.textSecondary),
                    ),
                  )
                else
                  SovereignCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            dropdownColor: gc.bgRaised,
                            value: selected.id,
                            style: AppTheme.f(
                              15,
                              weight: FontWeight.w700,
                              color: gc.text,
                            ),
                            items: [
                              for (final r in routines)
                                DropdownMenuItem(
                                  value: r.id,
                                  child: Text(
                                    r.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(() => _routine = v),
                          ),
                        ),
                        Divider(color: gc.border),
                        Text(
                          FastingIntelligenceCopy.startedDuringFast(
                            comparison!.during,
                          ),
                          style: AppTheme.s(13, color: gc.text),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          FastingIntelligenceCopy.startedAfterMeal(
                            comparison.afterMeal,
                          ),
                          style: AppTheme.s(13, color: gc.text),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          FastingIntelligenceCopy.startedUnknown(
                            comparison.unknown,
                          ),
                          style: AppTheme.s(13, color: gc.textSecondary),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      );
}
