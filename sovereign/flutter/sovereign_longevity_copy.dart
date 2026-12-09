import 'sovereign_locale.dart';

class LongevityCopy {
  static String _p(String ro, String en) => SovereignLocale.pick(ro, en);

  static String get title => 'Longevity Intelligence';
  static String get disclaimer => _p(
        'Jurnal manual și tendințe descriptive. Valorile nu sunt diagnostice. Comparăm doar același parametru și aceeași unitate; păstrează intervalul laboratorului.',
        'Manual journal and descriptive trends. Values are non-diagnostic. Only identical metrics and units are compared; retain your laboratory reference range.',
      );
  static String get body => _p('Măsurători corporale existente', 'Tracked body measurements');
  static String get noBody => _p('Nu există măsurători înregistrate.', 'No body measurements recorded.');
  static String get journal => _p('Biomarkeri și teste funcționale', 'Biomarkers & functional tests');
  static String get add => _p('Adaugă măsurătoare', 'Add measurement');
  static String get metric => _p('Parametru', 'Metric');
  static String get unit => _p('Unitate', 'Unit');
  static String get value => _p('Valoare măsurată', 'Measured value');
  static String get source => _p('Sursă / laborator / protocol (opțional)', 'Source / laboratory / protocol (optional)');
  static String get reference => _p('Interval de referință consemnat (opțional)', 'Recorded reference range (optional)');
  static String get date => _p('Data măsurării', 'Measurement date');
  static String get invalid => _p(
        'Introdu o valoare numerică finită, nenegativă.',
        'Enter a finite, non-negative numeric value.',
      );
  static String get save => _p('Salvează', 'Save');
  static String get cancel => _p('Anulează', 'Cancel');
  static String get delete => _p('Șterge', 'Delete');
  static String get deleteConfirm => _p('Ștergi această măsurătoare?', 'Delete this measurement?');
  static String get empty => _p(
        'Nu există încă înregistrări în acest jurnal.',
        'No entries recorded in this journal yet.',
      );
  static String get functional => _p(
        'Pentru testele funcționale introdu rezultate măsurate în condiții comparabile; nu efectua teste nesigure sau maximal solicitante doar pentru a completa jurnalul.',
        'For functional tests, log results measured under comparable conditions; never perform unsafe or maximal tests solely to fill the journal.',
      );

  static String priorComparison(double priorVal, String unit, String priorDay, double delta) {
    final sign = delta >= 0 ? '+' : '';
    return _p(
      'Anterior: $priorVal $unit ($priorDay) · Δ $sign${delta.toStringAsFixed(2)}',
      'Prior: $priorVal $unit ($priorDay) · Δ $sign${delta.toStringAsFixed(2)}',
    );
  }

  static String recordedReference(String ref) =>
      _p('Referință consemnată: $ref', 'Recorded reference: $ref');
}
