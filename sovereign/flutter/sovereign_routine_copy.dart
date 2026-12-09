import 'sovereign_locale.dart';

/// Bilingual (RO / EN) strings for the routine editor enhancements.
class SovereignRoutineCopy {
  static String _p(String ro, String en) => SovereignLocale.pick(ro, en);

  static String get weightHint => _p(
        '0 = greutate explicită. Apasă lung pe greutate pentru modul automat.',
        '0 = explicit weight. Long-press weight to restore automatic progression.',
      );
  static String get copyNormal => _p(
        'Copiază prima serie normală',
        'Copy first working set to all',
      );
  static String get copyConfirm => _p(
        'Aplică repetările, greutatea și durata primei serii normale tuturor seriilor normale. Încălzirea și seriile speciale rămân neschimbate.',
        'Applies the first working set\'s reps, weight, and duration to all normal sets. Warm-ups and special sets stay unchanged.',
      );
  static String get exactPlan => _p('Respectă planul exact', 'Follow exact plan');
  static String get exactHelp => _p(
        'Valorile și seriile configurate explicit au prioritate față de progresia automată. Câmpurile automate rămân adaptabile; deload-ul ales rămâne activ.',
        'Explicitly configured values and set counts take precedence over auto-progression. Auto fields remain adaptive; chosen deloads still apply.',
      );
}
