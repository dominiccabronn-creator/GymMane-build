import 'package:flutter/material.dart';
import '../l10n/sovereign_longevity_copy.dart';
import '../models/biomarker_record.dart';
import '../models/daily_readiness.dart';
import '../state/fit_state.dart';

class LongevityScreen extends StatelessWidget {
  const LongevityScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: fit,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text(LongevityCopy.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(LongevityCopy.disclaimer),
        const SizedBox(height: 12),
        const Text(LongevityCopy.body, style: TextStyle(fontWeight: FontWeight.bold)),
        if (fit.trackedMeasures.isEmpty) const Text(LongevityCopy.noBody),
        for (final key in fit.trackedMeasures)
          ListTile(title: Text(fit.measureTitle(key)), subtitle: Text(fit.measureEntryLabel(fit.latestMeasure(key)!))),
        const Divider(),
        const Text(LongevityCopy.journal, style: TextStyle(fontWeight: FontWeight.bold)),
        const Text(LongevityCopy.functional),
        FilledButton.icon(icon: const Icon(Icons.add), label: const Text(LongevityCopy.add),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _BiomarkerEditor()))),
        if (fit.biomarkerRecords.isEmpty) const Text(LongevityCopy.empty),
        for (final e in fit.biomarkerRecords) _record(context, e),
      ]),
    ),
  );

  Widget _record(BuildContext context, BiomarkerRecord e) {
    final prior = BiomarkerRecord.previousComparable(e, fit.biomarkerRecords);
    final delta = prior == null ? null : e.value - prior.value;
    return Card(child: ListTile(
      title: Text('${biomarkerSpecs[e.metric]!.label} · ${e.value} ${e.unit}'),
      subtitle: Text([
        e.day,
        if (prior != null) 'Anterior: ${prior.value} ${prior.unit} (${prior.day}); Δ ${delta!.toStringAsFixed(2)}',
        if (e.source.isNotEmpty) e.source,
        if (e.reference.isNotEmpty) 'Referință consemnată: ${e.reference}',
      ].join('\n')),
      trailing: IconButton(icon: const Icon(Icons.delete_outline), tooltip: LongevityCopy.delete,
        onPressed: () async {
          final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
            title: const Text(LongevityCopy.deleteConfirm),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text(LongevityCopy.cancel)),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text(LongevityCopy.delete)),
            ],
          ));
          if (yes == true) fit.deleteBiomarker(e.id);
        }),
    ));
  }
}

class _BiomarkerEditor extends StatefulWidget {
  const _BiomarkerEditor();
  @override
  State<_BiomarkerEditor> createState() => _BiomarkerEditorState();
}
class _BiomarkerEditorState extends State<_BiomarkerEditor> {
  final _form = GlobalKey<FormState>();
  String _metric = biomarkerSpecs.keys.first;
  String _unit = biomarkerSpecs.values.first.units.first;
  String _value = '', _source = '', _reference = '';
  DateTime _date = DateTime.now();
  double? _number(String? raw) {
    final n = double.tryParse((raw ?? '').trim().replaceAll(',', '.'));
    return n != null && n.isFinite && n >= 0 ? n : null;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(LongevityCopy.add)),
    body: Form(key: _form, child: ListView(padding: const EdgeInsets.all(16), children: [
      const Text(LongevityCopy.metric),
      DropdownButton<String>(isExpanded: true, value: _metric,
        items: [for (final entry in biomarkerSpecs.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value.label, overflow: TextOverflow.ellipsis))],
        onChanged: (v) { if (v != null) setState(() { _metric = v; _unit = biomarkerSpecs[v]!.units.first; }); }),
      const Text(LongevityCopy.unit),
      DropdownButton<String>(isExpanded: true, value: _unit,
        items: [for (final u in biomarkerSpecs[_metric]!.units) DropdownMenuItem(value: u, child: Text(u))],
        onChanged: (v) { if (v != null) setState(() => _unit = v); }),
      TextFormField(keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: LongevityCopy.value),
        onChanged: (v) => _value = v,
        validator: (v) => _number(v) == null ? LongevityCopy.invalid : null),
      TextFormField(maxLength: 200, decoration: const InputDecoration(labelText: LongevityCopy.source),
        onChanged: (v) => _source = v),
      TextFormField(maxLength: 200, decoration: const InputDecoration(labelText: LongevityCopy.reference),
        onChanged: (v) => _reference = v),
      ListTile(title: const Text(LongevityCopy.date), subtitle: Text(DailyReadiness.dayKey(_date)),
        trailing: const Icon(Icons.calendar_today), onTap: () async {
          final picked = await showDatePicker(context: context, initialDate: _date,
            firstDate: DateTime(1900), lastDate: DateTime.now());
          if (picked != null && mounted) setState(() => _date = picked);
        }),
      FilledButton(onPressed: () {
        if (_form.currentState?.validate() != true) return;
        final e = BiomarkerRecord(id: DateTime.now().microsecondsSinceEpoch.toString(),
          metric: _metric, day: DailyReadiness.dayKey(_date), value: _number(_value)!,
          unit: _unit, source: _source.trim(), reference: _reference.trim());
        if (fit.saveBiomarker(e)) Navigator.pop(context);
      }, child: const Text(LongevityCopy.save)),
    ])),
  );
}
