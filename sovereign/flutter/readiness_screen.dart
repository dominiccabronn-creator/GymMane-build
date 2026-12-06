import 'package:flutter/material.dart';
import '../models/daily_readiness.dart';
import '../state/fit_state.dart';

class ReadinessScreen extends StatefulWidget {
  const ReadinessScreen({super.key});
  @override
  State<ReadinessScreen> createState() => _ReadinessScreenState();
}

class _ReadinessScreenState extends State<ReadinessScreen> {
  late final String _day;
  late int _sleep, _energy, _recovery, _stress;
  late bool _symptoms;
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
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Daily Readiness')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Daily check-in: $_day'),
        const Text('1 = low, 5 = high. Stress is rated separately. This is self-report, not a medical assessment.'),
        _rating('Sleep quality', _sleep, (v) => _sleep = v),
        _rating('Energy', _energy, (v) => _energy = v),
        _rating('Muscular recovery', _recovery, (v) => _recovery = v),
        _rating('Stress', _stress, (v) => _stress = v),
        CheckboxListTile(value: _symptoms, title: const Text('New pain or unusual symptoms'),
          onChanged: (v) => setState(() => _symptoms = v ?? false)),
        FilledButton(onPressed: () {
          if (_day != DailyReadiness.dayKey(DateTime.now())) {
            Navigator.pop(context);
            return;
          }
          fit.saveDailyReadiness(DailyReadiness(_day, sleep: _sleep, energy: _energy,
            recovery: _recovery, stress: _stress, symptoms: _symptoms));
          Navigator.pop(context);
        }, child: const Text('Save check-in')),
        const Divider(),
        const Text('Recent check-ins'),
        for (final e in fit.dailyReadiness.take(14))
          ListTile(title: Text(e.day),
            subtitle: Text('Sleep ${e.sleep} · Energy ${e.energy} · Recovery ${e.recovery} · Stress ${e.stress}${e.symptoms ? ' · Symptoms' : ''}'),
            trailing: IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Delete check-in',
              onPressed: () => setState(() => fit.deleteDailyReadiness(e.day)))),
      ]),
    );
  }

  Widget _rating(String label, int value, void Function(int) change) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('$label: $value/5'),
      Slider(value: value.toDouble(), min: 1, max: 5, divisions: 4,
        label: '$value', onChanged: (v) => setState(() => change(v.round()))),
    ]);
}
