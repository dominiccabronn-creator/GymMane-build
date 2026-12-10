import 'sovereign_locale.dart';

class CommandCenterCopy {
  static String _p(String ro, String en) => SovereignLocale.pick(ro, en);

  static String get title => 'Sovereign Command Center';
  static String get subtitle => _p(
        'Antrenament, recuperare, nutriție și longevitate',
        'Training, recovery, nutrition & longevity intelligence',
      );
  static String get privacy => _p(
        'Analiză locală · fără cloud · fără modificări automate ale planurilor',
        '100% local · zero cloud · never mutates your plans automatically',
      );
  static String get training => 'Training Intelligence';
  static String get readiness => _p('Evaluare zilnică', 'Daily Readiness');
  static String get noReadiness => _p('Fără evaluare astăzi', 'No check-in today');
  static String get cautious => _p('Precauție raportată', 'Caution reported');
  static String get recorded => _p('Evaluare înregistrată', 'Check-in recorded');
  static String get nutrition => 'Nutrition Intelligence';
  static String get fasting => 'Fasting Intelligence';
  static String get longevity => 'Longevity Intelligence';
  static String get polar => _p('Polar · monitorizare cardiacă', 'Polar · heart rate monitor');
  static String get weekly => _p('Raport săptămânal', 'Weekly intelligence report');
  static String get current => _p('Ultimele 7 zile încheiate', 'Last 7 completed days');
  static String get previous => _p('Cele 7 zile anterioare', 'Prior 7 days');
  static String get reportHelp => _p(
        'Volumul și numărul seriilor sunt descriptive, nu un scor de recuperare. Aportul alimentar include numai zilele confirmate; zilele lipsă nu sunt zero.',
        'Volume and set counts are descriptive, not a recovery score. Nutrition averages include confirmed days only; unlogged days are never treated as zero.',
      );
  static String get latest => _p(
        'Ultima sesiune · planul salvat vs. execuție',
        'Latest session · saved plan vs. execution',
      );
  static String get noSession => _p('Nu există încă sesiuni.', 'No sessions logged yet.');
  static String get noPlan => _p(
        'Sesiunea nu are ținte istorice salvate. Folosește o rutină exactă cu noile ținte.',
        'This session has no saved prescription snapshot. Use an exact-plan routine with set targets.',
      );
  static String get planHelp => _p(
        'Comparația folosește țintele salvate la pornirea rutinei exacte. Tempoul și pauza prescrise nu reprezintă măsurători automate.',
        'Comparison uses targets snapshotted when starting an exact routine. Prescribed tempo and rest are not automatic measurements.',
      );
  static String get copy => _p('Copiază raportul local', 'Copy local report');
  static String get copied => _p('Raport copiat.', 'Report copied.');
  static String get languageToggleTooltip => _p('Comută limba Sovereign (RO/EN)', 'Switch Sovereign language (RO/EN)');

  static String sessionsHistoryCount(int count) =>
      _p('$count sesiuni în istoric', '$count sessions in history');

  static String todayNutritionSummary(int kcal, String proteinG) => _p(
        'Astăzi consemnat: $kcal kcal · P $proteinG g',
        'Logged today: $kcal kcal · P $proteinG g',
      );

  static String activeFastSince(String stamp) =>
      _p('Activ din $stamp', 'Active since $stamp');

  static String latestBiomarkerDay(String day) =>
      _p('Ultima măsurătoare: $day', 'Latest entry: $day');

  static List<String> weeklyLines({
    required int sessions,
    required int sets,
    required int minutes,
    required String volumeLabel,
    required int planMet,
    required int planCompared,
    required int checkins,
    required int cautionDays,
    required int confirmedFoodDays,
    double? meanKcal,
    double? meanProtein,
    required int fasts,
  }) =>
      [
        _p(
          '$sessions sesiuni · $sets serii · $minutes min',
          '$sessions sessions · $sets sets · $minutes min',
        ),
        _p('Volum consemnat: $volumeLabel', 'Logged volume: $volumeLabel'),
        _p(
          'Ținte minime îndeplinite: $planMet/$planCompared serii comparabile',
          'Minimum targets met: $planMet/$planCompared comparable sets',
        ),
        _p(
          'Evaluări: $checkins/7 zile · precauție: $cautionDays',
          'Check-ins: $checkins/7 days · caution: $cautionDays',
        ),
        _p(
          'Nutriție: $confirmedFoodDays/7 zile confirmate',
          'Nutrition: $confirmedFoodDays/7 confirmed days',
        ),
        if (meanKcal != null && meanProtein != null)
          _p(
            'Medie confirmată: ${meanKcal.round()} kcal · P ${meanProtein.toStringAsFixed(1)} g',
            'Confirmed mean: ${meanKcal.round()} kcal · P ${meanProtein.toStringAsFixed(1)} g',
          ),
        _p('Posturi încheiate înregistrate: $fasts', 'Completed fasts logged: $fasts'),
      ];

  static String setComparisonSubtitle({
    required String planWeight,
    required String planReps,
    required String planRir,
    required String doneWeight,
    required int doneReps,
    required String doneRir,
    String? tempo,
    int? restSec,
    int? workSec,
  }) =>
      [
        _p(
          'Plan: $planWeight · $planReps rep. · RIR $planRir',
          'Plan: $planWeight · $planReps reps · RIR $planRir',
        ),
        _p(
          'Executat: $doneWeight · $doneReps rep. · RIR $doneRir',
          'Done: $doneWeight · $doneReps reps · RIR $doneRir',
        ),
        if (tempo != null) _p('Tempo țintă: $tempo', 'Target tempo: $tempo'),
        if (restSec != null) _p('Pauză țintă: ${restSec}s', 'Target rest: ${restSec}s'),
        if (workSec != null) _p('Interval cronometrat: ${workSec}s', 'Timed work: ${workSec}s'),
      ].join('\n');
}
