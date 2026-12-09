import 'sovereign_locale.dart';

class NutritionIntelligenceCopy {
  static String _p(String ro, String en) => SovereignLocale.pick(ro, en);

  static String get title => 'Nutrition Intelligence';
  static String get help => _p(
        'Estimare locală pe 28 de zile încheiate. Confirmă doar zilele înregistrate complet. Modificările jurnalului invalidează confirmarea. Nu se modifică obiectivele calorice.',
        'Local 28-day maintenance review over completed days. Confirm only fully logged days. Edits automatically invalidate confirmation. Calorie targets are never changed automatically.',
      );
  static String get insufficient => _p(
        'Date insuficiente pentru o estimare de menținere: sunt necesare minimum 24 de zile confirmate, cel puțin cinci în fiecare săptămână și măsurători ale greutății în prima și ultima săptămână. Variațiile rapide sau valorile neplauzibile sunt excluse.',
        'Insufficient data for maintenance estimation: requires at least 24 confirmed days (≥5 per week) plus bodyweight entries in week 1 and week 4. Rapid shifts or implausible values are excluded.',
      );
  static String get estimate => _p('Estimare orientativă de menținere', 'Advisory maintenance estimate');
  static String get caveat => _p(
        'Model simplificat de bilanț energetic (aproximativ 7.700 kcal/kg); apa, glicogenul și erorile de jurnal pot distorsiona rezultatul. Nu este necesarul măsurat și nu prescrie restricții.',
        'Simplified energy-balance model (~7,700 kcal/kg); water, glycogen, and logging errors can skew results. Not a measured metabolic rate and prescribes no restrictions.',
      );
  static String get days => _p('Confirmă zilele înregistrate complet', 'Confirm completely logged days');
  static String get autoConfirm3Meals => _p(
        'Confirmă zilele cu ≥3 mese',
        'Confirm days with ≥3 meals',
      );
  static String get protein => _p('Distribuția proteinelor din jurnalul de astăzi', 'Today\'s logged protein distribution');
  static String get noMeals => _p('Nu sunt înregistrate mese astăzi.', 'No meals logged today.');
  static String get noLog => _p('Fără aport înregistrat; zi neconfirmabilă', 'No intake logged; cannot confirm');
  static String get logged => _p('Valori consemnate, nu diagnostic al aportului real', 'Logged values only, non-diagnostic');
  static String get recipes => _p('Rețete locale salvate', 'Saved local recipes');
  static String get recipeHelp => _p(
        'Compară porțiile după valorile introduse de tine. Cantitatea rețetei poate reprezenta mai multe porții.',
        'Compare portions using your entered values. Recipe totals may represent multiple servings.',
      );
  static String get noRecipes => _p('Nu există rețete salvate.', 'No saved recipes.');

  static String confirmedCount(int confirmed) =>
      _p('Zile confirmate: $confirmed/28', 'Confirmed days: $confirmed/28');

  static String meanKcalLine(int kcal) => _p(
        'Aport mediu confirmat: $kcal kcal/zi',
        'Confirmed mean intake: $kcal kcal/day',
      );

  static String meanProteinLine(String g) => _p(
        'Proteine medii confirmate: $g g/zi',
        'Confirmed mean protein: $g g/day',
      );

  static String weightTrendLine(String kgPerWeek) => _p(
        'Tendință greutate: $kgPerWeek kg/săpt.',
        'Weight trend: $kgPerWeek kg/wk',
      );

  static String maintenanceValue(int kcal) =>
      _p('≈ $kcal kcal/zi', '≈ $kcal kcal/day');

  static String dayMealBadge(int kcal, int meals) => _p(
        '$kcal kcal · $meals mese',
        '$kcal kcal · $meals meals',
      );
}
