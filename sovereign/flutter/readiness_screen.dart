import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_intelligence_copy.dart';
import '../models/biomarker_record.dart';
import '../models/daily_readiness.dart';
import '../state/fit_state.dart';
import '../theme/app_theme.dart';
import '../widgets/sovereign_ui.dart';

class ReadinessScreen extends StatefulWidget {
  const ReadinessScreen({super.key});
  @override
  State<ReadinessScreen> createState() => _ReadinessScreenState();
}

class _ReadinessScreenState extends State<ReadinessScreen> {
  late final String _day;
  late int _sleep, _energy, _recovery, _stress;
  late bool _symptoms;
  late final TextEditingController _sleepHours;
  late final TextEditingController _restingHr;
  String? _error;

  @override
  void initState() {
    super.initState();
    _day = DailyReadiness.dayKey(DateTime.now());
    final old = fit.readinessFor(DateTime.now());
    _sleep = old?.sleep ?? 3;
    _energy = old?.energy ?? 3;
    _recovery = old?.recovery ?? 3;
    _stress = old?.stress ?? 3;
    _symptoms = old?.symptoms ?? false;
    final todayRestingBiomarker = fit.biomarkerRecords
        .where((b) => b.metric == 'restingHr' && b.day == _day)
        .firstOrNull;
    _sleepHours = TextEditingController(
      text: old?.sleepHours?.toStringAsFixed(1) ?? '',
    );
    _restingHr = TextEditingController(
      text: old?.restingBpm?.toString() ??
          (todayRestingBiomarker != null
              ? todayRestingBiomarker.value.round().toString()
              : ''),
    );
  }

  @override
  void dispose() {
    _sleepHours.dispose();
    _restingHr.dispose();
    super.dispose();
  }

  void _save() {
    if (_day != DailyReadiness.dayKey(DateTime.now())) {
      Navigator.pop(context);
      return;
    }
    final hoursText = _sleepHours.text.trim().replaceAll(',', '.');
    final bpmText = _restingHr.text.trim();
    double? hours;
    int? bpm;
    if (hoursText.isNotEmpty) {
      hours = double.tryParse(hoursText);
      if (hours == null || !hours.isFinite || hours < 0 || hours > 24) {
        setState(() => _error = SovereignIntelligenceCopy.invalidOptionalMetrics);
        return;
      }
    }
    if (bpmText.isNotEmpty) {
      bpm = int.tryParse(bpmText);
      if (bpm == null || bpm < 20 || bpm > 250) {
        setState(() => _error = SovereignIntelligenceCopy.invalidOptionalMetrics);
        return;
      }
    }
    setState(() => _error = null);
    fit.saveDailyReadiness(
      DailyReadiness(
        _day,
        sleep: _sleep,
        energy: _energy,
        recovery: _recovery,
        stress: _stress,
        symptoms: _symptoms,
        sleepHours: hours,
        restingBpm: bpm,
      ),
    );
    if (bpm != null) {
      fit.saveBiomarker(
        BiomarkerRecord(
          id: 'readiness-rhr-$_day',
          metric: 'restingHr',
          day: _day,
          value: bpm.toDouble(),
          unit: 'bpm',
          source: 'Daily Readiness',
        ),
      );
    }
    HapticFeedback.lightImpact();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => SovereignScaffold(
        title: SovereignIntelligenceCopy.msg25,
        bgPattern: fit.bgPattern,
        bgPhoto: fit.bgPhoto,
        body: Builder(
          builder: (context) {
            final gc = sovereignColors(context);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                SovereignCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        SovereignIntelligenceCopy.readinessDayHeader(_day),
                        style:
                            AppTheme.f(16, weight: FontWeight.w800, color: gc.text),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        SovereignIntelligenceCopy.msg29,
                        style: AppTheme.s(12.5, color: gc.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SovereignCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SovereignRatingStrip(
                        title: SovereignIntelligenceCopy.msg30,
                        value: _sleep,
                        onChanged: (v) => setState(() => _sleep = v),
                      ),
                      const SizedBox(height: 14),
                      SovereignRatingStrip(
                        title: SovereignIntelligenceCopy.msg31,
                        value: _energy,
                        onChanged: (v) => setState(() => _energy = v),
                      ),
                      const SizedBox(height: 14),
                      SovereignRatingStrip(
                        title: SovereignIntelligenceCopy.msg32,
                        value: _recovery,
                        onChanged: (v) => setState(() => _recovery = v),
                      ),
                      const SizedBox(height: 14),
                      SovereignRatingStrip(
                        title: SovereignIntelligenceCopy.msg33,
                        value: _stress,
                        invertCaution: true,
                        onChanged: (v) => setState(() => _stress = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SovereignCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _sleepHours,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: InputDecoration(
                                labelText:
                                    SovereignIntelligenceCopy.sleepHoursOptional,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _restingHr,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText:
                                    SovereignIntelligenceCopy.restingHrOptional,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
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
                      if (_error != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _error!,
                          style: AppTheme.s(12.5, color: gc.danger),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SovereignPillButton(
                  text: SovereignIntelligenceCopy.msg34,
                  icon: Icons.check_rounded,
                  primary: true,
                  onTap: _save,
                ),
                const SizedBox(height: 22),
                SovereignSectionTitle(SovereignIntelligenceCopy.msg35),
                for (final e in fit.dailyReadiness.take(14)) ...[
                  SovereignCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    borderColor:
                        e.cautious ? gc.warn.withValues(alpha: 0.45) : null,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    e.day,
                                    style: sovereignNumStyle(14.5, color: gc.text),
                                  ),
                                  const SizedBox(width: 8),
                                  SovereignBadge(
                                    text: e.cautious ? '!' : '✓',
                                    color: e.cautious ? gc.warn : gc.sage,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                SovereignIntelligenceCopy.readinessRowSummary(
                                  sleep: e.sleep,
                                  energy: e.energy,
                                  recovery: e.recovery,
                                  stress: e.stress,
                                  symptoms: e.symptoms,
                                  sleepHours: e.sleepHours,
                                  restingBpm: e.restingBpm,
                                ),
                                style: AppTheme.s(12.5, color: gc.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton(
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: gc.textTertiary,
                            ),
                            tooltip: SovereignIntelligenceCopy.msg36,
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() => fit.deleteDailyReadiness(e.day));
                            },
                          ),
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
