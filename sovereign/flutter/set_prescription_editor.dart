import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_intelligence_copy.dart';
import '../models/workout.dart';
import '../theme/app_theme.dart';
import 'sovereign_ui.dart';

String prescriptionLabel(PlannedSet p) => [
      if (p.tempo != null) 'Tempo ${p.tempo}',
      if (p.rirTarget != null) 'RIR ${p.rirTarget}',
      if (p.restTargetSec != null)
        SovereignIntelligenceCopy.restChipLabel(p.restTargetSec!),
    ].join(' · ');

/// Opens the Obsidian Sovereign set-prescription editor with 1-tap presets
/// (48dp chips) and an optional 1-tap "Apply to all working sets" shortcut.
Future<PlannedSet?> editSetPrescription(
  BuildContext context,
  PlannedSet plan, {
  ValueChanged<PlannedSet>? onApplyToAllWorkingSets,
}) {
  return showModalBottomSheet<PlannedSet>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _SetPrescriptionSheet(
      plan: plan,
      onApplyToAllWorkingSets: onApplyToAllWorkingSets,
    ),
  );
}

class _SetPrescriptionSheet extends StatefulWidget {
  const _SetPrescriptionSheet({
    required this.plan,
    this.onApplyToAllWorkingSets,
  });

  final PlannedSet plan;
  final ValueChanged<PlannedSet>? onApplyToAllWorkingSets;

  @override
  State<_SetPrescriptionSheet> createState() => _SetPrescriptionSheetState();
}

class _SetPrescriptionSheetState extends State<_SetPrescriptionSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _tempo;
  late final TextEditingController _rir;
  late final TextEditingController _rest;

  static const _tempoPresets = <String>['2-0-1-0', '3-0-1-0', '3-1-1-0', '4-1-1-0'];
  static const _rirPresets = <int>[0, 1, 2, 3, 4];
  static const _restPresets = <int>[60, 90, 120, 180, 240];

  @override
  void initState() {
    super.initState();
    _tempo = TextEditingController(text: widget.plan.tempo ?? '');
    _rir = TextEditingController(text: widget.plan.rirTarget?.toString() ?? '');
    _rest = TextEditingController(text: widget.plan.restTargetSec?.toString() ?? '');
  }

  @override
  void dispose() {
    _tempo.dispose();
    _rir.dispose();
    _rest.dispose();
    super.dispose();
  }

  PlannedSet? _buildUpdated() {
    if (_form.currentState?.validate() != true) return null;
    final tRaw = _tempo.text.trim();
    final rirRaw = _rir.text.trim();
    final restRaw = _rest.text.trim();
    return widget.plan.copyWith(
      tempo: PlannedSet.validTempo(tRaw),
      clearTempo: tRaw.isEmpty,
      rirTarget: int.tryParse(rirRaw),
      clearRir: rirRaw.isEmpty,
      restTargetSec: int.tryParse(restRaw),
      clearRest: restRaw.isEmpty,
    );
  }

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: BoxDecoration(
          color: gc.bgRaised,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border.all(color: gc.border.withValues(alpha: 0.7)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: gc.border,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    SovereignIntelligenceCopy.msg37,
                    style: AppTheme.f(18, weight: FontWeight.w800, color: gc.text),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    SovereignIntelligenceCopy.msg38,
                    style: AppTheme.s(12.5, color: gc.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in _tempoPresets)
                        SovereignPillButton(
                          text: preset,
                          compact: true,
                          selected: _tempo.text.trim() == preset,
                          onTap: () => setState(() {
                            _tempo.text = _tempo.text.trim() == preset ? '' : preset;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _tempo,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: SovereignIntelligenceCopy.msg39,
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ||
                                PlannedSet.validTempo(v?.trim()) != null
                            ? null
                            : SovereignIntelligenceCopy.msg40,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in _rirPresets)
                        SovereignPillButton(
                          text: 'RIR $preset',
                          compact: true,
                          selected: _rir.text.trim() == '$preset',
                          onTap: () => setState(() {
                            _rir.text = _rir.text.trim() == '$preset' ? '' : '$preset';
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _rir,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: SovereignIntelligenceCopy.msg41,
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ||
                                PlannedSet.validRir(int.tryParse(v!.trim())) != null
                            ? null
                            : SovereignIntelligenceCopy.msg42,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final sec in _restPresets)
                        SovereignPillButton(
                          text: '${sec}s',
                          compact: true,
                          selected: _rest.text.trim() == '$sec',
                          onTap: () => setState(() {
                            _rest.text = _rest.text.trim() == '$sec' ? '' : '$sec';
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _rest,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: SovereignIntelligenceCopy.msg43,
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ||
                                PlannedSet.validRest(int.tryParse(v!.trim())) != null
                            ? null
                            : SovereignIntelligenceCopy.msg44,
                  ),
                  const SizedBox(height: 18),
                  if (widget.onApplyToAllWorkingSets != null) ...[
                    SovereignPillButton(
                      text: SovereignIntelligenceCopy.applyAllSets,
                      icon: Icons.copy_all_rounded,
                      onTap: () {
                        final updated = _buildUpdated();
                        if (updated == null) return;
                        HapticFeedback.mediumImpact();
                        widget.onApplyToAllWorkingSets!(updated);
                        Navigator.pop(context);
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: SovereignPillButton(
                          text: SovereignIntelligenceCopy.msg45,
                          onTap: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SovereignPillButton(
                          text: SovereignIntelligenceCopy.msg46,
                          primary: true,
                          onTap: () {
                            final updated = _buildUpdated();
                            if (updated == null) return;
                            HapticFeedback.lightImpact();
                            Navigator.pop(context, updated);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
