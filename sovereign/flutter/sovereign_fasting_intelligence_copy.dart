import 'sovereign_locale.dart';

class FastingIntelligenceCopy {
  static String _p(String ro, String en) => SovereignLocale.pick(ro, en);

  static String get title => 'Fasting Intelligence';
  static String get help => _p(
        'Planificare flexibilă, fără obiectiv de a prelungi postul. Programul este orientativ și nu pornește sau încheie automat cronometrul.',
        'Flexible planning without pushing longer fasts. Schedules are advisory and never auto-start or auto-end your timer.',
      );
  static String get active => _p('Post activ', 'Active fast');
  static String get inactive => _p('Niciun post activ', 'No active fast');
  static String get mealHelp => _p(
        'Ora mesei provine din jurnal; confirmă dacă este ora reală. Înregistrările fără oră explicită nu sunt folosite automat.',
        'Meal time comes from your food log; confirm it reflects actual meal time. Entries without explicit timestamps are ignored.',
      );
  static String get start => _p('Propune începutul la ultima masă', 'Propose fast start at last meal');
  static String get end => _p('Propune încheierea la prima masă din post', 'Propose fast end at first meal');
  static String get noMeal => _p('Nu există o masă cu oră utilizabilă.', 'No meal with an explicit timestamp available.');
  static String get confirm => _p('Confirmă ora reală a mesei', 'Confirm actual meal time');
  static String get cancel => _p('Anulează', 'Cancel');
  static String get yes => _p('Confirmă', 'Confirm');
  static String get conflict => _p(
        'Ora nu poate fi aplicată: verifică postul activ, suprapunerea istoricului și durata minimă.',
        'Timestamp cannot be applied: check active fast state, history overlap, and minimum duration.',
      );
  static String get schedule => _p('Program săptămânal orientativ', 'Advisory weekly schedule');
  static String get startTime => _p('Ora de începere', 'Start time');
  static String get duration => _p('Durată în ore', 'Duration in hours');
  static String get noSchedule => _p('Fără program', 'Unscheduled');
  static String get save => _p('Salvează', 'Save');
  static String get remove => _p('Elimină programul', 'Clear schedule');
  static String get history => _p('Istoric descriptiv', 'Descriptive history');
  static String get comparison => _p('Antrenament și fereastră alimentară', 'Training & feeding window');
  static String get comparisonHelp => _p(
        'Număr de sesiuni ale aceleiași rutine în ultimele 90 de zile. Clasificarea folosește doar orele înregistrate; nu dovedește efectul postului asupra performanței.',
        'Session count for the selected routine over the last 90 days. Classification uses logged timestamps only and does not prove causal performance effects.',
      );
  static String get noRoutine => _p('Nu există rutine pentru comparație.', 'No routines available for comparison.');
  static String get ramadan => _p(
        'Sincronizarea postului obișnuit este indisponibilă în modul Ramadan.',
        'Standard fasting meal sync is unavailable while Ramadan mode is active.',
      );

  static List<String> get weekdays => SovereignLocale.isRo
      ? const ['Luni', 'Marți', 'Miercuri', 'Joi', 'Vineri', 'Sâmbătă', 'Duminică']
      : const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  static String historySpanLine(int days, int count, String meanHours) => _p(
        '$days zile: $count înregistrări · medie $meanHours h',
        '$days days: $count fasts · mean $meanHours h',
      );

  static String startedDuringFast(int n) =>
      _p('Începute în post înregistrat: $n', 'Started during logged fast: $n');

  static String startedAfterMeal(int n) =>
      _p('Începute la ≤4 h de la o masă: $n', 'Started ≤4 h after a logged meal: $n');

  static String startedUnknown(int n) =>
      _p('Context necunoscut: $n', 'Unclassified window: $n');
}
