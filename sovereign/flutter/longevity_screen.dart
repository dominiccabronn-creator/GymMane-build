import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_longevity_copy.dart';
import '../models/biomarker_record.dart';
import '../models/daily_readiness.dart';
import '../state/fit_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/sovereign_ui.dart';

class LongevityScreen extends StatelessWidget {
  const LongevityScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: fit,
        builder: (context, _) => SovereignScaffold(
          title: LongevityCopy.title,
          bgPattern: fit.bgPattern,
          bgPhoto: fit.bgPhoto,
          body: Builder(
            builder: (context) {
              final gc = sovereignColors(context);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  Text(
                    LongevityCopy.disclaimer,
                    style: AppTheme.s(12.5, color: gc.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  SovereignSectionTitle(LongevityCopy.body),
                  if (fit.trackedMeasures.isEmpty)
                    SovereignCard(
                      child: Text(
                        LongevityCopy.noBody,
                        style: AppTheme.s(13, color: gc.textSecondary),
                      ),
                    )
                  else
                    SovereignCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < fit.trackedMeasures.length; i++) ...[
                            if (i > 0) Divider(height: 14, color: gc.border),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    fit.measureTitle(fit.trackedMeasures[i]),
                                    style: AppTheme.f(
                                      14,
                                      weight: FontWeight.w700,
                                      color: gc.text,
                                    ),
                                  ),
                                ),
                                Text(
                                  fit.measureEntryLabel(
                                    fit.latestMeasure(fit.trackedMeasures[i])!,
                                  ),
                                  style: sovereignNumStyle(14, color: gc.accent),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                  SovereignSectionTitle(LongevityCopy.journal),
                  Text(
                    LongevityCopy.functional,
                    style: AppTheme.s(12.5, color: gc.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  SovereignPillButton(
                    text: LongevityCopy.add,
                    icon: Icons.add_rounded,
                    primary: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const _BiomarkerEditor(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (fit.biomarkerRecords.isEmpty)
                    SovereignCard(
                      child: Text(
                        LongevityCopy.empty,
                        style: AppTheme.s(13, color: gc.textSecondary),
                      ),
                    ),
                  for (final e in fit.biomarkerRecords) ...[
                    _record(context, gc, e),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ),
      );

  Widget _record(BuildContext context, GymColors gc, BiomarkerRecord e) {
    final prior = BiomarkerRecord.previousComparable(e, fit.biomarkerRecords);
    final delta = prior == null ? null : e.value - prior.value;
    final spec = biomarkerSpecs[e.metric];
    final title = spec?.localizedLabel ?? e.metric;
    return SovereignCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: AppTheme.f(
                          15,
                          weight: FontWeight.w800,
                          color: gc.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SovereignBadge(
                      text: '${e.value} ${e.unit}',
                      color: gc.accent,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  [
                    e.day,
                    if (prior != null && delta != null)
                      LongevityCopy.priorComparison(
                        prior.value,
                        prior.unit,
                        prior.day,
                        delta,
                      ),
                    if (e.source.isNotEmpty) e.source,
                    if (e.reference.isNotEmpty)
                      LongevityCopy.recordedReference(e.reference),
                  ].join('\n'),
                  style: AppTheme.s(12.5, color: gc.textSecondary),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: gc.textTertiary),
              tooltip: LongevityCopy.delete,
              onPressed: () async {
                final yes = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(LongevityCopy.deleteConfirm),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(LongevityCopy.cancel),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(LongevityCopy.delete),
                      ),
                    ],
                  ),
                );
                if (yes == true) fit.deleteBiomarker(e.id);
              },
            ),
          ),
        ],
      ),
    );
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
  Widget build(BuildContext context) => SovereignScaffold(
        title: LongevityCopy.add,
        bgPattern: fit.bgPattern,
        bgPhoto: fit.bgPhoto,
        body: Builder(
          builder: (context) {
            final gc = sovereignColors(context);
            return Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  SovereignCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          LongevityCopy.metric,
                          style: AppTheme.f(
                            12.5,
                            weight: FontWeight.w700,
                            color: gc.textSecondary,
                          ),
                        ),
                        DropdownButton<String>(
                          isExpanded: true,
                          dropdownColor: gc.bgRaised,
                          value: _metric,
                          items: [
                            for (final entry in biomarkerSpecs.entries)
                              DropdownMenuItem(
                                value: entry.key,
                                child: Text(
                                  entry.value.localizedLabel,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _metric = v;
                                _unit = biomarkerSpecs[v]!.units.first;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 10),
                        Text(
                          LongevityCopy.unit,
                          style: AppTheme.f(
                            12.5,
                            weight: FontWeight.w700,
                            color: gc.textSecondary,
                          ),
                        ),
                        DropdownButton<String>(
                          isExpanded: true,
                          dropdownColor: gc.bgRaised,
                          value: _unit,
                          items: [
                            for (final u in biomarkerSpecs[_metric]!.units)
                              DropdownMenuItem(value: u, child: Text(u)),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _unit = v);
                          },
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: LongevityCopy.value,
                          ),
                          onChanged: (v) => _value = v,
                          validator: (v) =>
                              _number(v) == null ? LongevityCopy.invalid : null,
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          maxLength: 200,
                          decoration: InputDecoration(
                            labelText: LongevityCopy.source,
                          ),
                          onChanged: (v) => _source = v,
                        ),
                        TextFormField(
                          maxLength: 200,
                          decoration: InputDecoration(
                            labelText: LongevityCopy.reference,
                          ),
                          onChanged: (v) => _reference = v,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SovereignNavTile(
                    icon: Icons.calendar_today_rounded,
                    title: LongevityCopy.date,
                    subtitle: DailyReadiness.dayKey(_date),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(1900),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null && mounted) {
                        setState(() => _date = picked);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  SovereignPillButton(
                    text: LongevityCopy.save,
                    icon: Icons.check_rounded,
                    primary: true,
                    onTap: () {
                      if (_form.currentState?.validate() != true) return;
                      final e = BiomarkerRecord(
                        id: DateTime.now().microsecondsSinceEpoch.toString(),
                        metric: _metric,
                        day: DailyReadiness.dayKey(_date),
                        value: _number(_value)!,
                        unit: _unit,
                        source: _source.trim(),
                        reference: _reference.trim(),
                      );
                      if (fit.saveBiomarker(e)) {
                        HapticFeedback.lightImpact();
                        Navigator.pop(context);
                      }
                    },
                  ),
                ],
              ),
            );
          },
        ),
      );
}
