import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/sovereign_command_copy.dart';
import '../models/daily_readiness.dart';
import '../models/workout.dart';
import '../services/nutrition_intelligence.dart';
import '../services/weekly_intelligence.dart';
import '../state/fit_state.dart';
import 'sovereign_training_screen.dart';
import 'readiness_screen.dart';
import 'longevity_screen.dart';
import 'nutrition_intelligence_screen.dart';
import 'fasting_intelligence_screen.dart';
import 'sovereign_heart_screen.dart';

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
        NutritionDay(DailyReadiness.dayKey(d), fit.totalOn(d).kcal,
            fit.totalOn(d).protein, fit.nutritionDayComplete(d)),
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
    _latest = ([...fit.sessions]..sort((a, b) => b.date.compareTo(a.date))).firstOrNull;
    _cachedRev = rev;
    _cachedDay = dayKey;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: fit,
    builder: (context, _) {
      final now = DateTime.now();
      _ensureCache(now);
      final recent = _recent, previous = _previous, latest = _latest;
      final readiness = fit.readinessFor(now);
      final today = fit.totalOn(now);
      final active = fit.fastStart;
      final biomarker = fit.biomarkerRecords.firstOrNull;
      return Scaffold(
        appBar: AppBar(title: const Text(CommandCenterCopy.title)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text(CommandCenterCopy.privacy),
          _link(context, Icons.insights, CommandCenterCopy.training, const SovereignTrainingScreen(),
            subtitle: '${fit.sessions.length} sesiuni în istoric'),
          _link(context, Icons.battery_charging_full, CommandCenterCopy.readiness, const ReadinessScreen(),
            subtitle: readiness == null ? CommandCenterCopy.noReadiness : readiness.cautious ? CommandCenterCopy.cautious : CommandCenterCopy.recorded),
          _link(context, Icons.restaurant, CommandCenterCopy.nutrition, const NutritionIntelligenceScreen(),
            subtitle: 'Astăzi consemnat: ${today.kcal.round()} kcal · P ${today.protein.toStringAsFixed(1)} g'),
          _link(context, Icons.timer, CommandCenterCopy.fasting, const FastingIntelligenceScreen(),
            subtitle: active == null ? null : 'Activ din ${active.toLocal().toString().substring(0, 16)}'),
          _link(context, Icons.monitor_heart, CommandCenterCopy.longevity, const LongevityScreen(),
            subtitle: biomarker == null ? null : 'Ultima măsurătoare: ${biomarker.day}'),
          _link(context, Icons.favorite_border, CommandCenterCopy.polar, const SovereignHeartScreen()),
          const Divider(),
          Text(CommandCenterCopy.weekly, style: Theme.of(context).textTheme.titleLarge),
          const Text(CommandCenterCopy.reportHelp),
          _report(CommandCenterCopy.current, recent),
          _report(CommandCenterCopy.previous, previous),
          OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text(CommandCenterCopy.copy),
            onPressed: () async {
              final content = [CommandCenterCopy.weekly, CommandCenterCopy.current, ..._lines(recent),
                CommandCenterCopy.previous, ..._lines(previous), CommandCenterCopy.reportHelp].join('\n');
              await Clipboard.setData(ClipboardData(text: content));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(CommandCenterCopy.copied)));
            }),
          const Divider(),
          Text(CommandCenterCopy.latest, style: Theme.of(context).textTheme.titleLarge),
          const Text(CommandCenterCopy.planHelp),
          if (latest == null) const Text(CommandCenterCopy.noSession)
          else ...[
            Text('${latest.name ?? latest.date.toLocal().toString().substring(0, 10)}'),
            if (!latest.exercises.any((e) => e.sets.any((s) => s.prescription != null))) const Text(CommandCenterCopy.noPlan),
            for (final e in latest.exercises)
              for (final s in e.workingSets)
                if (s.prescription != null) _set(e, s),
          ],
        ]),
      );
    },
  );

  Widget _link(BuildContext context, IconData icon, String name, Widget destination, {String? subtitle}) => Card(
    child: ListTile(leading: Icon(icon), title: Text(name), subtitle: subtitle == null ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => destination))));

  List<String> _lines(WeeklyIntelligence r) => [
    '${r.sessions} sesiuni · ${r.sets} serii · ${r.minutes} min',
    'Volum consemnat: ${fit.weightLabel(r.volume)}',
    'Ținte minime îndeplinite: ${r.planMet}/${r.planCompared} serii comparabile',
    'Evaluări: ${r.checkins}/7 zile · precauție: ${r.cautionDays}',
    'Nutriție: ${r.confirmedFoodDays}/7 zile confirmate',
    if (r.meanKcal != null) 'Medie confirmată: ${r.meanKcal!.round()} kcal · P ${r.meanProtein!.toStringAsFixed(1)} g',
    'Posturi încheiate înregistrate: ${r.fasts}',
  ];
  Widget _report(String title, WeeklyIntelligence r) => Card(child: Padding(padding: const EdgeInsets.all(12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      for (final line in _lines(r)) Text(line),
    ])));
  Widget _set(LoggedExercise ex, LoggedSet s) {
    final p = s.prescription!;
    return Card(child: ListTile(title: Text(ex.name),
      subtitle: Text([
        'Plan: ${p.weightKg == null ? "—" : fit.weightLabel(p.weightKg!)} · ${p.repsLabel ?? "—"} rep. · RIR ${p.rirTarget ?? "—"}',
        'Executat: ${fit.weightLabel(s.weight)} · ${s.reps} rep. · RIR ${s.rir ?? "—"}',
        if (p.tempo != null) 'Tempo țintă: ${p.tempo}',
        if (p.restTargetSec != null) 'Pauză țintă: ${p.restTargetSec}s',
        if (s.workSeconds != null) 'Interval cronometrat: ${s.workSeconds}s',
      ].join('\n'))));
  }
}
