import '../services/sovereign_motion_engine.dart';
import 'sovereign_locale.dart';

/// Bilingual (RO / EN) UI copy for the Sovereign 2D Exercise Animation Engine.
/// Kept in `lib/l10n/` so widgets stay free of hardcoded English literals and
/// pass upstream `test/i18n_test.dart` cleanly.
class SovereignMotionCopy {
  static String _p(String ro, String en) => SovereignLocale.pick(ro, en);

  static String get angleSide => _p('Lateral', 'Side');
  static String get angleFront => _p('Frontal', 'Front');
  static String get play => _p('Pornește', 'Play');
  static String get pause => _p('Pauză', 'Pause');
  static String get pilotBadge => _p('Pilot 2D · 60 FPS', '2D Pilot · 60 FPS');
  static String get leftSide => _p('Stânga', 'Left');
  static String get rightSide => _p('Dreapta', 'Right');
  static String get primaryLabel => _p('Principal', 'Primary');
  static String get secondaryLabel => _p('Secundar', 'Secondary');
  static String get scrubLabel => _p('Poziție execuție', 'Repetition progress');
  static String get startMark => _p('Start', 'Start');
  static String get peakMark => _p('Vârf', 'Peak');
  static String get endMark => _p('Final', 'Return');
  static String get reducedMotionBadge => _p('Mișcare redusă', 'Reduced motion');

  static String speedLabel(double speed) {
    final formatted = speed == 1.0 ? '1.0' : speed.toStringAsFixed(1);
    return '$formatted×';
  }

  static String tempoChip(String code) => _p('Tempo $code', 'Tempo $code');

  static String phaseLabel(MotionPhase phase) => switch (phase) {
        MotionPhase.eccentric => _p('Excentric', 'Eccentric'),
        MotionPhase.bottomPause => _p('Pauză jos', 'Bottom pause'),
        MotionPhase.concentric => _p('Concentric', 'Concentric'),
        MotionPhase.topPause => _p('Pauză sus', 'Top pause'),
        MotionPhase.isometric => _p('Izometric', 'Isometric'),
        MotionPhase.cyclic => _p('Ciclic', 'Cyclic'),
      };

  static String muscleName(String id) => switch (id) {
        'chest' => _p('Piept', 'Chest'),
        'back' => _p('Spate', 'Back'),
        'shoulders' => _p('Umeri', 'Shoulders'),
        'biceps' => _p('Biceps', 'Biceps'),
        'triceps' => _p('Triceps', 'Triceps'),
        'forearm' => _p('Antebrațe', 'Forearms'),
        'quads' => _p('Cvadriceps', 'Quads'),
        'hamstrings' => _p('Ischiogambieri', 'Hamstrings'),
        'glutes' => _p('Fesieri', 'Glutes'),
        'calves' => _p('Gambe', 'Calves'),
        'abdomen' => _p('Abdomen', 'Core'),
        'lowerback' => _p('Lombar', 'Lower back'),
        'trapezius' => _p('Trapez', 'Traps'),
        _ => id,
      };
}
