import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/biomarker_record.dart';

void main() {
  const a = BiomarkerRecord(id: '1', metric: 'ldl', day: '2026-10-01', value: 100,
    unit: 'mg/dL', source: 'Lab', reference: 'As reported');
  const b = BiomarkerRecord(id: '2', metric: 'ldl', day: '2026-11-01', value: 2.5, unit: 'mmol/L');
  const c = BiomarkerRecord(id: '3', metric: 'ldl', day: '2026-12-01', value: 95, unit: 'mg/dL');
  test('record round-trip retains source and laboratory reference', () {
    expect(BiomarkerRecord.fromJson(a.toJson())?.toJson(), a.toJson());
    expect(BiomarkerRecord.decode([a.toJson(), a.toJson(), null]).length, 1);
  });
  test('no conversion or comparison across units', () {
    expect(BiomarkerRecord.previousComparable(c, [a,b,c])?.id, '1');
    expect(BiomarkerRecord.previousComparable(c, [b,c]), isNull);
  });
  test('invalid date, nonfinite value and unknown unit rejected', () {
    expect(BiomarkerRecord.fromJson({...a.toJson(), 'day': '2026-02-31'}), isNull);
    expect(BiomarkerRecord.fromJson({...a.toJson(), 'value': double.nan}), isNull);
    expect(BiomarkerRecord.fromJson({...a.toJson(), 'unit': 'kg'}), isNull);
  });
}
