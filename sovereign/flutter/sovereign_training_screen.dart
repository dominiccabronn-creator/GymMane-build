import 'package:flutter/material.dart';
import '../state/fit_state.dart';
import '../models/workout.dart';
import '../services/training_intelligence.dart';

class SovereignTrainingScreen extends StatefulWidget {
  const SovereignTrainingScreen({super.key});

  @override
  State<SovereignTrainingScreen> createState() => _SovereignTrainingScreenState();
}

class _SovereignTrainingScreenState extends State<SovereignTrainingScreen> {
  String? _routine;
  bool _recovered = false;
  bool _symptoms = false;

  @override
  Widget build(BuildContext context) {
    final routines = fit.routines.where((r) => !r.archived).toList();
    Routine? selected;
    for (final r in routines) {
      if (r.id == _routine) selected = r;
    }
    final routine = selected ?? (routines.isEmpty ? null : routines.first);
    return Scaffold(
      appBar: AppBar(title: const Text('Training Intelligence')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Local advisory analysis. Existing routines and progression rules are never modified.'),
          const SizedBox(height: 12),
          if (routine == null)
            const Text('Create a routine and record working sets with RPE first.')
          else ...[
            DropdownButton<String>(
              isExpanded: true,
              value: routine.id,
              items: [
                for (final r in routines)
                  DropdownMenuItem(value: r.id, child: Text(r.name, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _routine = v),
            ),
            CheckboxListTile(
              value: _recovered,
              title: const Text('Recovery and technique confirmed today'),
              onChanged: (v) => setState(() => _recovered = v ?? false),
            ),
            CheckboxListTile(
              value: _symptoms,
              title: const Text('New pain or unusual symptoms'),
              onChanged: (v) => setState(() => _symptoms = v ?? false),
            ),
            const Text('These confirmations apply only to this screen visit. No sensor is required.'),
            for (final slot in routine.exerciseIds)
              _insight(routine, slot),
          ],
        ],
      ),
    );
  }

  Widget _insight(Routine routine, String slot) {
    final id = slotExercise(slot);
    String name = id;
    for (final session in fit.sessions.reversed) {
      final match = session.exercises.where((e) => e.id == id);
      if (match.isNotEmpty) {
        name = match.first.name;
        break;
      }
    }
    final insight = TrainingIntelligence.evaluate(routine: routine, slot: slot,
        history: fit.sessions, now: DateTime.now(), recovered: _recovered, symptoms: _symptoms);
    final label = switch (insight.action) {
      InsightAction.insufficient => 'Insufficient comparable data',
      InsightAction.hold => 'Hold',
      InsightAction.review => 'Review / do not intensify',
      InsightAction.considerIncrease => 'Review progression',
    };
    return Card(
      child: ListTile(
        title: Text(name),
        subtitle: Text('$label\n${insight.reason}'),
        isThreeLine: true,
      ),
    );
  }
}
