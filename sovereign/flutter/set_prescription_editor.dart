import 'package:flutter/material.dart';
import '../models/workout.dart';

String prescriptionLabel(PlannedSet p) => [
  if (p.tempo != null) 'Tempo ${p.tempo}',
  if (p.rirTarget != null) 'RIR ${p.rirTarget}',
  if (p.restTargetSec != null) 'Rest ${p.restTargetSec}s',
].join(' · ');

Future<PlannedSet?> editSetPrescription(BuildContext context, PlannedSet plan) {
  var tempo = plan.tempo ?? '';
  var rir = plan.rirTarget?.toString() ?? '';
  var rest = plan.restTargetSec?.toString() ?? '';
  final form = GlobalKey<FormState>();
  return showDialog<PlannedSet>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Working-set targets'),
      content: SingleChildScrollView(child: Form(key: form, child: Column(
        mainAxisSize: MainAxisSize.min, children: [
          const Text('Optional targets for exact routines. Blank = no target. Tempo is prescribed, not automatically measured.'),
          TextFormField(initialValue: tempo, onChanged: (v) => tempo = v,
            decoration: const InputDecoration(labelText: 'Tempo (e.g. 3-1-1-0)'),
            validator: (v) => (v ?? '').trim().isEmpty || PlannedSet.validTempo(v?.trim()) != null ? null : 'Use four digits separated by hyphens, total > 0.'),
          TextFormField(initialValue: rir, onChanged: (v) => rir = v, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Target RIR (0–5)'),
            validator: (v) => (v ?? '').trim().isEmpty || PlannedSet.validRir(int.tryParse(v!.trim())) != null ? null : 'Enter an integer from 0 to 5.'),
          TextFormField(initialValue: rest, onChanged: (v) => rest = v, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Rest seconds (0–3600)'),
            validator: (v) => (v ?? '').trim().isEmpty || PlannedSet.validRest(int.tryParse(v!.trim())) != null ? null : 'Enter 0–3600.'),
        ],
      ))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () {
          if (form.currentState?.validate() != true) return;
          Navigator.pop(ctx, plan.copyWith(
            tempo: PlannedSet.validTempo(tempo.trim()), clearTempo: tempo.trim().isEmpty,
            rirTarget: int.tryParse(rir.trim()), clearRir: rir.trim().isEmpty,
            restTargetSec: int.tryParse(rest.trim()), clearRest: rest.trim().isEmpty,
          ));
        }, child: const Text('Save')),
      ],
    ),
  );
}
