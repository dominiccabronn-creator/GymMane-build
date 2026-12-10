import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_intelligence_copy.dart';
import '../models/workout.dart';
import '../services/training_intelligence.dart';
import '../state/fit_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/sovereign_ui.dart';
import 'readiness_screen.dart';

class SovereignTrainingScreen extends StatefulWidget {
  const SovereignTrainingScreen({super.key});

  @override
  State<SovereignTrainingScreen> createState() =>
      _SovereignTrainingScreenState();
}

class _SovereignTrainingScreenState extends State<SovereignTrainingScreen> {
  String? _routine;
  bool _recovered = false;
  bool _symptoms = false;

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
  }

  @override
  Widget build(BuildContext context) => SovereignScaffold(
        title: SovereignIntelligenceCopy.msg14,
        bgPattern: fit.bgPattern,
        bgPhoto: fit.bgPhoto,
        body: Builder(
          builder: (context) {
            final gc = sovereignColors(context);
            final routines = fit.routines.where((r) => !r.archived).toList();
            Routine? selected;
            for (final r in routines) {
              if (r.id == _routine) selected = r;
            }
            final routine =
                selected ?? (routines.isEmpty ? null : routines.first);
            final todayReadiness = fit.readinessFor(DateTime.now());
            final readinessSubtitle = todayReadiness == null
                ? SovereignIntelligenceCopy.msg26
                : todayReadiness.cautious
                    ? SovereignIntelligenceCopy.msg27
                    : SovereignIntelligenceCopy.msg28;
            final readinessTone = todayReadiness == null
                ? gc.textTertiary
                : todayReadiness.cautious
                    ? gc.warn
                    : gc.sage;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Text(
                  SovereignIntelligenceCopy.msg16,
                  style: AppTheme.s(13, color: gc.textSecondary),
                ),
                const SizedBox(height: 12),
                SovereignNavTile(
                  icon: Icons.battery_charging_full_rounded,
                  title: SovereignIntelligenceCopy.msg25,
                  subtitle: readinessSubtitle,
                  accent: readinessTone,
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ReadinessScreen(),
                      ),
                    );
                    if (mounted) setState(_syncReadiness);
                  },
                ),
                const SizedBox(height: 14),
                if (routine == null)
                  SovereignCard(
                    child: Text(
                      SovereignIntelligenceCopy.msg17,
                      style: AppTheme.s(13.5, color: gc.textSecondary),
                    ),
                  )
                else ...[
                  SovereignCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        dropdownColor: gc.bgRaised,
                        value: routine.id,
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
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          setState(() => _routine = v);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SovereignCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        SwitchListTile(
                          value: _recovered,
                          activeThumbColor: gc.sage,
                          title: Text(
                            SovereignIntelligenceCopy.msg18,
                            style: AppTheme.f(
                              14,
                              weight: FontWeight.w700,
                              color: gc.text,
                            ),
                          ),
                          onChanged: (v) {
                            HapticFeedback.selectionClick();
                            setState(() => _recovered = v);
                          },
                        ),
                        Divider(height: 1, color: gc.border),
                        SwitchListTile(
                          value: _symptoms,
                          activeThumbColor: gc.danger,
                          title: Text(
                            SovereignIntelligenceCopy.msg19,
                            style: AppTheme.f(
                              14,
                              weight: FontWeight.w700,
                              color: gc.text,
                            ),
                          ),
                          onChanged: (v) {
                            HapticFeedback.selectionClick();
                            setState(() => _symptoms = v);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    SovereignIntelligenceCopy.msg20,
                    style: AppTheme.s(12, color: gc.textTertiary),
                  ),
                  const SizedBox(height: 14),
                  for (final slot in routine.exerciseIds) ...[
                    _insightCard(gc, routine, slot, todayReadiness?.cautious == true,
                        todayReadiness?.symptoms == true),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            );
          },
        ),
      );

  Widget _insightCard(
    GymColors gc,
    Routine routine,
    String slot,
    bool readinessCautious,
    bool readinessSymptoms,
  ) {
    final id = slotExercise(slot);
    final def = fit.exerciseById(id);
    String name = def?.name ?? id;
    for (final session in fit.sessions.reversed) {
      final match = session.exercises.where((e) => e.id == id);
      if (match.isNotEmpty) {
        name = match.first.name;
        break;
      }
    }
    final insight = TrainingIntelligence.evaluate(
      routine: routine,
      slot: slot,
      history: fit.sessions,
      now: DateTime.now(),
      recovered: _recovered && !readinessCautious,
      symptoms: _symptoms || readinessSymptoms,
    );
    final (label, tone) = switch (insight.action) {
      InsightAction.insufficient => (
          SovereignIntelligenceCopy.msg21,
          gc.textSecondary,
        ),
      InsightAction.hold => (SovereignIntelligenceCopy.msg22, gc.brass),
      InsightAction.review => (SovereignIntelligenceCopy.msg23, gc.danger),
      InsightAction.considerIncrease => (
          SovereignIntelligenceCopy.msg24,
          gc.sage,
        ),
    };
    return SovereignCard(
      borderColor: insight.action == InsightAction.considerIncrease
          ? gc.sage.withValues(alpha: 0.5)
          : insight.action == InsightAction.review
              ? gc.danger.withValues(alpha: 0.5)
              : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: AppTheme.f(15, weight: FontWeight.w800, color: gc.text),
                ),
              ),
              const SizedBox(width: 8),
              SovereignBadge(text: label, color: tone),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            insight.reason,
            style: AppTheme.s(13, color: gc.textSecondary),
          ),
        ],
      ),
    );
  }
}
