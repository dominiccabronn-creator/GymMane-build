import 'daily_readiness.dart';

class BiomarkerSpec {
  const BiomarkerSpec(this.label, this.units);
  final String label;
  final List<String> units;
}
const biomarkerSpecs = <String, BiomarkerSpec>{
  'restingHr': BiomarkerSpec('Puls în repaus', ['bpm']),
  'glucose': BiomarkerSpec('Glicemie', ['mg/dL', 'mmol/L']),
  'hba1c': BiomarkerSpec('HbA1c', ['%', 'mmol/mol']),
  'ldl': BiomarkerSpec('LDL-C', ['mg/dL', 'mmol/L']),
  'hdl': BiomarkerSpec('HDL-C', ['mg/dL', 'mmol/L']),
  'triglycerides': BiomarkerSpec('Trigliceride', ['mg/dL', 'mmol/L']),
  'apob': BiomarkerSpec('ApoB', ['mg/dL', 'g/L']),
  'lpa': BiomarkerSpec('Lp(a)', ['mg/dL', 'nmol/L']),
  'hscrp': BiomarkerSpec('hs-CRP', ['mg/L']),
  'creatinine': BiomarkerSpec('Creatinină', ['mg/dL', 'µmol/L']),
  'egfr': BiomarkerSpec('eGFR', ['mL/min/1.73m²']),
  'alt': BiomarkerSpec('ALT', ['U/L']),
  'ast': BiomarkerSpec('AST', ['U/L']),
  'ggt': BiomarkerSpec('GGT', ['U/L']),
  'vitD': BiomarkerSpec('Vitamina D', ['ng/mL', 'nmol/L']),
  'b12': BiomarkerSpec('Vitamina B12', ['pg/mL', 'pmol/L']),
  'ferritin': BiomarkerSpec('Feritină', ['ng/mL', 'µg/L']),
  'chair30': BiomarkerSpec('Ridicări de pe scaun / 30 s', ['rep']),
  'balanceLeft': BiomarkerSpec('Echilibru stânga', ['s']),
  'balanceRight': BiomarkerSpec('Echilibru dreapta', ['s']),
  'gripLeft': BiomarkerSpec('Forță prindere stânga', ['kg']),
  'gripRight': BiomarkerSpec('Forță prindere dreapta', ['kg']),
  'walk6': BiomarkerSpec('Distanță mers / 6 min', ['m']),
};

class BiomarkerRecord {
  const BiomarkerRecord({required this.id, required this.metric, required this.day,
    required this.value, required this.unit, this.source = '', this.reference = ''});
  final String id, metric, day, unit, source, reference;
  final double value;
  bool get valid {
    final date = DateTime.tryParse(day);
    return id.isNotEmpty && id.length <= 64 && date != null &&
      DailyReadiness.dayKey(date) == day && value.isFinite && value >= 0 &&
      (biomarkerSpecs[metric]?.units.contains(unit) ?? false) &&
      source.length <= 200 && reference.length <= 200;
  }
  Map<String, Object> toJson() => {'id': id, 'metric': metric, 'day': day, 'value': value,
    'unit': unit, 'source': source, 'reference': reference};

  static BiomarkerRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], metric = raw['metric'], day = raw['day'], value = raw['value'],
      unit = raw['unit'], source = raw['source'], reference = raw['reference'];
    if (id is! String || metric is! String || day is! String || value is! num || unit is! String ||
        (source != null && source is! String) || (reference != null && reference is! String)) return null;
    final e = BiomarkerRecord(id: id, metric: metric, day: day, value: value.toDouble(), unit: unit,
      source: source as String? ?? '', reference: reference as String? ?? '');
    return e.valid ? e : null;
  }

  static List<BiomarkerRecord> decode(Object? raw) {
    if (raw is! List) return [];
    final records = <String, BiomarkerRecord>{};
    for (final item in raw) {
      final e = fromJson(item);
      if (e != null) records[e.id] = e;
    }
    return records.values.toList()..sort((a,b) {
      final d = b.day.compareTo(a.day);
      return d == 0 ? b.id.compareTo(a.id) : d;
    });
  }

  static BiomarkerRecord? previousComparable(BiomarkerRecord current, Iterable<BiomarkerRecord> history) {
    final sorted = history.where((e) => e.valid && e.metric == current.metric &&
      e.unit == current.unit && e.day.compareTo(current.day) < 0).toList()
      ..sort((a,b) => b.day.compareTo(a.day));
    return sorted.isEmpty ? null : sorted.first;
  }
}
