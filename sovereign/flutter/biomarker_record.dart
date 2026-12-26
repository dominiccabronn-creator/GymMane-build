import '../l10n/sovereign_locale.dart';
import 'daily_readiness.dart';

class BiomarkerSpec {
  const BiomarkerSpec(this.label, this.units, {this.labelEn});
  final String label;
  final String? labelEn;
  final List<String> units;

  String get localizedLabel => SovereignLocale.pick(label, labelEn ?? label);
}

const biomarkerSpecs = <String, BiomarkerSpec>{
  'restingHr': BiomarkerSpec('Puls în repaus', ['bpm'], labelEn: 'Resting heart rate'),
  'hrvRmssd': BiomarkerSpec('HRV (RMSSD repaus)', ['ms'], labelEn: 'HRV (resting RMSSD)'),
  'glucose': BiomarkerSpec('Glicemie', ['mg/dL', 'mmol/L'], labelEn: 'Fasting glucose'),
  'hba1c': BiomarkerSpec('HbA1c', ['%', 'mmol/mol'], labelEn: 'HbA1c'),
  'ldl': BiomarkerSpec('LDL-C', ['mg/dL', 'mmol/L'], labelEn: 'LDL-C'),
  'hdl': BiomarkerSpec('HDL-C', ['mg/dL', 'mmol/L'], labelEn: 'HDL-C'),
  'triglycerides': BiomarkerSpec('Trigliceride', ['mg/dL', 'mmol/L'], labelEn: 'Triglycerides'),
  'apob': BiomarkerSpec('ApoB', ['mg/dL', 'g/L'], labelEn: 'ApoB'),
  'lpa': BiomarkerSpec('Lp(a)', ['mg/dL', 'nmol/L'], labelEn: 'Lp(a)'),
  'hscrp': BiomarkerSpec('hs-CRP', ['mg/L'], labelEn: 'hs-CRP'),
  'creatinine': BiomarkerSpec('Creatinină', ['mg/dL', 'µmol/L'], labelEn: 'Creatinine'),
  'egfr': BiomarkerSpec('eGFR', ['mL/min/1.73m²'], labelEn: 'eGFR'),
  'alt': BiomarkerSpec('ALT', ['U/L'], labelEn: 'ALT'),
  'ast': BiomarkerSpec('AST', ['U/L'], labelEn: 'AST'),
  'ggt': BiomarkerSpec('GGT', ['U/L'], labelEn: 'GGT'),
  'vitD': BiomarkerSpec('Vitamina D', ['ng/mL', 'nmol/L'], labelEn: 'Vitamin D'),
  'b12': BiomarkerSpec('Vitamina B12', ['pg/mL', 'pmol/L'], labelEn: 'Vitamin B12'),
  'ferritin': BiomarkerSpec('Feritină', ['ng/mL', 'µg/L'], labelEn: 'Ferritin'),
  'chair30': BiomarkerSpec('Ridicări de pe scaun / 30 s', ['rep'], labelEn: '30s chair stands'),
  'balanceLeft': BiomarkerSpec('Echilibru stânga', ['s'], labelEn: 'Single-leg balance (left)'),
  'balanceRight': BiomarkerSpec('Echilibru dreapta', ['s'], labelEn: 'Single-leg balance (right)'),
  'gripLeft': BiomarkerSpec('Forță prindere stânga', ['kg'], labelEn: 'Grip strength (left)'),
  'gripRight': BiomarkerSpec('Forță prindere dreapta', ['kg'], labelEn: 'Grip strength (right)'),
  'walk6': BiomarkerSpec('Distanță mers / 6 min', ['m'], labelEn: '6-minute walk distance'),
};

class BiomarkerRecord {
  const BiomarkerRecord({
    required this.id,
    required this.metric,
    required this.day,
    required this.value,
    required this.unit,
    this.source = '',
    this.reference = '',
  });
  final String id, metric, day, unit, source, reference;
  final double value;

  bool get valid {
    final date = DateTime.tryParse(day);
    return id.isNotEmpty &&
        id.length <= 64 &&
        date != null &&
        DailyReadiness.dayKey(date) == day &&
        value.isFinite &&
        value >= 0 &&
        (biomarkerSpecs[metric]?.units.contains(unit) ?? false) &&
        source.length <= 200 &&
        reference.length <= 200;
  }

  Map<String, Object> toJson() => {
        'id': id,
        'metric': metric,
        'day': day,
        'value': value,
        'unit': unit,
        'source': source,
        'reference': reference,
      };

  static BiomarkerRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'],
        metric = raw['metric'],
        day = raw['day'],
        value = raw['value'],
        unit = raw['unit'],
        source = raw['source'],
        reference = raw['reference'];
    if (id is! String ||
        metric is! String ||
        day is! String ||
        value is! num ||
        unit is! String ||
        (source != null && source is! String) ||
        (reference != null && reference is! String)) {
      return null;
    }
    final e = BiomarkerRecord(
      id: id,
      metric: metric,
      day: day,
      value: value.toDouble(),
      unit: unit,
      source: source as String? ?? '',
      reference: reference as String? ?? '',
    );
    return e.valid ? e : null;
  }

  static List<BiomarkerRecord> decode(Object? raw) {
    if (raw is! List) return [];
    final records = <String, BiomarkerRecord>{};
    for (final item in raw) {
      final e = fromJson(item);
      if (e != null) records[e.id] = e;
    }
    return records.values.toList()
      ..sort((a, b) {
        final d = b.day.compareTo(a.day);
        return d == 0 ? b.id.compareTo(a.id) : d;
      });
  }

  static BiomarkerRecord? previousComparable(
    BiomarkerRecord current,
    Iterable<BiomarkerRecord> history,
  ) {
    final sorted = history
        .where((e) =>
            e.valid &&
            e.metric == current.metric &&
            e.unit == current.unit &&
            e.day.compareTo(current.day) < 0)
        .toList()
      ..sort((a, b) => b.day.compareTo(a.day));
    return sorted.isEmpty ? null : sorted.first;
  }
}
