import 'sovereign_locale.dart';

/// Bilingual (RO / EN) copy for offline Polar Flow-equivalent analytics,
/// customizable HR zones, HRV trends, Cardio Load (TRIMP), and VO2 quick-setup.
class SovereignPolarCopy {
  static String _p(String ro, String en) => SovereignLocale.pick(ro, en);

  static String pulseInterval(int ms) {
    final seconds = (ms / 1000).toStringAsFixed(1);
    return _p(
      'Interval între citiri Bluetooth · ${seconds.replaceAll('.', ',')} s',
      'Time between Bluetooth readings · $seconds s',
    );
  }

  // --- HRV (RMSSD) ---
  static String get hrvTitle => _p('HRV · RMSSD de dimineață', 'HRV · Morning RMSSD');
  static String get saveRmssdToday => _p('Salvează RMSSD în Evaluarea de azi', 'Save RMSSD to today’s check-in');
  static String hrvSaved(double ms) => _p(
        'RMSSD ${ms.toStringAsFixed(1)} ms salvat în Evaluarea zilnică și Longevity.',
        'RMSSD ${ms.toStringAsFixed(1)} ms saved to Daily Readiness and Longevity.',
      );
  static String get hrvFieldOptional => _p('HRV RMSSD (ms, opțional)', 'HRV RMSSD (ms, optional)');
  static String get hrvEmpty => _p(
        'Fără valori RMSSD salvate. Fă o captură PPI de 60 s în repaus și salvează valoarea pentru baseline.',
        'No saved RMSSD values yet. Run a 60s resting PPI capture and save it to build your baseline.',
      );
  static String get hrvDisclaimer => _p(
        'Trend software descriptiv (7 zile vs. media pe 30 de zile), nu evaluare clinică.',
        'Descriptive software trend (7-day vs. 30-day rolling baseline), not a clinical assessment.',
      );
  static String hrvBandLabel(String bandName) => switch (bandName) {
        'belowBaseline' => _p('Sub baseline', 'Below baseline'),
        'aboveBaseline' => _p('Peste baseline', 'Above baseline'),
        'typical' => _p('În intervalul obișnuit', 'Within typical range'),
        _ => _p('Baseline în formare', 'Building baseline'),
      };
  static String hrvMetricsLine({
    required double latestMs,
    double? avg7dMs,
    double? baseline30dMs,
    double? deltaPct,
    required int count30d,
  }) {
    final parts = <String>[
      _p('Ultima: ${latestMs.toStringAsFixed(1)} ms', 'Latest: ${latestMs.toStringAsFixed(1)} ms'),
      if (avg7dMs != null) _p('Medie 7z: ${avg7dMs.toStringAsFixed(1)} ms', '7d avg: ${avg7dMs.toStringAsFixed(1)} ms'),
      if (baseline30dMs != null)
        _p('Baseline 30z: ${baseline30dMs.toStringAsFixed(1)} ms', '30d baseline: ${baseline30dMs.toStringAsFixed(1)} ms'),
      if (deltaPct != null) '${deltaPct >= 0 ? "+" : ""}${deltaPct.toStringAsFixed(0)}%',
    ];
    if (baseline30dMs == null) {
      parts.add(_p('$count30d/3 zile pentru baseline', '$count30d/3 days for baseline'));
    }
    return parts.join(' · ');
  }

  // --- Cardio Load (Edwards TRIMP) ---
  static String get cardioLoadTitle => _p('Cardio Load · TRIMP (7z / 28z)', 'Cardio Load · TRIMP (7d / 28d)');
  static String get cardioLoadHelp => _p(
        'Încărcare cardio calculată local din minutele în Z1–Z5 (Edwards TRIMP): Efort 7 zile vs. Toleranță 28 zile. Estimare descriptivă, neclinică.',
        'Computed locally from observed Z1–Z5 minutes (Edwards TRIMP): 7-day Strain vs. 28-day Tolerance. Descriptive, non-clinical.',
      );
  static String cardioLoadStatusLabel(String name) => switch (name) {
        'detraining' => _p('Scădere volum', 'Detraining'),
        'maintaining' => _p('Menținere', 'Maintaining'),
        'productive' => _p('Productiv', 'Productive'),
        'overreaching' => _p('Supraîncărcare', 'Overreaching'),
        _ => _p('Calibrare (<3 sesiuni)', 'Calibrating (<3 sessions)'),
      };
  static String cardioLoadMetrics({
    required double strain,
    required double tolerance,
    required double total7d,
    double? ratio,
  }) =>
      _p(
        'Efort 7z: ${strain.toStringAsFixed(1)}/zi (${total7d.round()} total) · Toleranță 28z: ${tolerance.toStringAsFixed(1)}/zi${ratio != null ? ' · Raport ${ratio.toStringAsFixed(2)}' : ''}',
        '7d Strain: ${strain.toStringAsFixed(1)}/day (${total7d.round()} total) · 28d Tolerance: ${tolerance.toStringAsFixed(1)}/day${ratio != null ? ' · Ratio ${ratio.toStringAsFixed(2)}' : ''}',
      );
  static String trimpBadge(double trimp) => 'TRIMP ${trimp.round()}';

  // --- Customizable HR Zones & Session HR Curve ---
  static String get zoneConfigButton => _p('Personalizează zonele HR', 'Customize HR zones');
  static String get zoneConfigTitle => _p('Model zone cardiace', 'Heart rate zone model');
  static String get zoneModePercent => _p('% din HRmax (standard)', '% of HRmax (standard)');
  static String get zoneModeKarvonen => _p('Karvonen · rezervă puls (HRR%)', 'Karvonen · HR reserve (HRR%)');
  static String get zoneModeCustom => _p('Praguri personalizate (bpm)', 'Custom thresholds (bpm)');
  static String get restingHrField => _p('Puls de repaus pentru Karvonen (30–120 bpm)', 'Resting HR for Karvonen (30–120 bpm)');
  static String customZoneStart(int z) => _p('Start Zona $z (bpm)', 'Zone $z start (bpm)');
  static String get invalidZoneConfig => _p(
        'Verifică valorile: RHR 30–120 bpm sau 5 praguri strict crescătoare între 40 și HRmax.',
        'Check values: RHR 30–120 bpm or 5 strictly ascending thresholds between 40 and HRmax.',
      );
  static String get saveZones => _p('Salvează zonele', 'Save zones');
  static String get resetZones => _p('Resetează la %HRmax', 'Reset to %HRmax');
  static String zoneModelActive(String modeName, int? rhr) => switch (modeName) {
        'karvonen' => _p('Model activ: Karvonen HRR (RHR ${rhr ?? "—"} bpm)', 'Active model: Karvonen HRR (RHR ${rhr ?? "—"} bpm)'),
        'custom' => _p('Model activ: Praguri personalizate (bpm)', 'Active model: Custom thresholds (bpm)'),
        _ => _p('Model activ: % HRmax (50/60/70/80/90%)', 'Active model: % HRmax (50/60/70/80/90%)'),
      };
  static String get hrCurveTitle => _p('Curba pulsului în sesiune', 'Session heart-rate curve');
  static String hrStatsLine(int minBpm, int avgBpm, int maxBpm, double trimp) => _p(
        'Min $minBpm · Mediu $avgBpm · Maxim $maxBpm bpm · TRIMP ${trimp.round()}',
        'Min $minBpm · Avg $avgBpm · Peak $maxBpm bpm · TRIMP ${trimp.round()}',
      );
  static String get unsavedHint => _p('Modificat — apasă Salvează', 'Modified — tap Save');
  static String get hrMaxCoachLabel => _p('HRmax personal (necesar pentru Zone & VO₂max, bpm)', 'Personal HRmax (required for Zones & VO₂max, bpm)');

  // --- Polar Flow Import ---
  static String get importPolarFlow => _p('Import Polar Flow (.csv / .tcx)', 'Import Polar Flow (.csv / .tcx)');
  static String get importNeedHrMax => _p(
        'Setează mai întâi HRmax pentru a calcula zonele din fișierul importat.',
        'Set HRmax first to compute zones for the imported session.',
      );
  static String importSuccess(String format, int minutes, int samples) => _p(
        'Import Polar Flow ($format) salvat: $minutes min · $samples mostre.',
        'Polar Flow import ($format) saved: $minutes min · $samples samples.',
      );
  static String get importFailed => _p(
        'Fișierul nu conține un export valid Polar Flow (.tcx / .csv, max 2 MB) cu mostre de puls.',
        'File is not a valid Polar Flow (.tcx / .csv, max 2 MB) export with heart-rate samples.',
      );

  // --- VO2max Coach Quick Setup & Blocker Resolution ---
  static String get vo2TileSubtitle => _p('4×4, Zona 2, Bicicletă fitness, AirBike · Polar', '4×4, Zone 2, Indoor bike, AirBike · Polar');
  static String get scanSensors => _p('Caută senzori Polar', 'Scan Polar sensors');
  static String get allowBluetooth => _p('Permite Bluetooth', 'Allow Bluetooth');
  static String get enableBluetooth => _p('Activează Bluetooth din setările telefonului.', 'Enable Bluetooth in phone settings.');
  static String get polarConnectedWaiting => _p(
        'Polar conectat — așteaptă primul puls (verifică contactul senzorului pe piele).',
        'Polar connected — waiting for first pulse (check sensor skin contact).',
      );
  static String get polarNotConnected => _p(
        'Conectează senzorul Polar pentru ghidare live pe puls.',
        'Connect your Polar sensor for live heart-rate coaching.',
      );
  static String get missingHrMax => _p(
        'Setează și salvează HRmax pentru calculul țintelor de puls.',
        'Set and save HRmax to calculate heart-rate targets.',
      );
  static String get setHrMaxAction => _p('Configurează HRmax / Prag', 'Configure HRmax / Ceiling');
  static String get adjustCeilingAction => _p('Ajustează / elimină pragul', 'Adjust / clear ceiling');
  static String get clearCeilingAction => _p('Fără prag', 'Clear ceiling');
  static String get hrSettingsDialogTitle => _p('Setări HR · Antrenor VO₂max', 'HR settings · VO₂max Coach');
  static String hrEstimateHint(int age, int est) => _p(
        'Sugestie după vârstă ($age ani): $est bpm (220 − vârstă). Ajustează dacă știi HRmax real.',
        'Age estimate ($age yr): $est bpm (220 − age). Adjust if you know your real HRmax.',
      );
  static String get saveAction => _p('Salvează', 'Save');
  static String get cancelAction => _p('Anulează', 'Cancel');
  static String ceilingConflictDetail(int low, int high, int limit) => _p(
        'Ținta programului ($low–$high bpm) depășește pragul personal ($limit bpm). Ajustează/elimină pragul sau alege un program mai ușor.',
        'Target ($low–$high bpm) conflicts with your ceiling ($limit bpm). Raise/clear your ceiling or choose an easier effort.',
      );
  static String get symptomsBlocked => _p(
        'Ai raportat simptome în evaluarea de azi. Nu intensifica; actualizează evaluarea dacă au trecut.',
        'Symptoms are marked in today’s check-in. Do not intensify; update check-in once cleared.',
      );
  static String get openReadinessAction => _p('Deschide Evaluarea zilnică', 'Open Daily Readiness');
  static String get cautiousCheckinNotice => _p(
        'Evaluarea de azi indică precauție (somn/energie/recuperare scăzută sau stres ridicat). Pentru efort intens, confirmă explicit mai jos sau alege Zona 2.',
        'Today’s check-in shows caution (low sleep/energy/recovery or high stress). Confirm below for hard intervals or choose Zone 2.',
      );
  static String get confirmCautionToggle => _p(
        'Am verificat starea de azi și vreau să pornesc sesiunea',
        'I reviewed today’s check-in and want to start anyway',
      );
  static String get startTimerOnly => _p('Pornește doar cronometrul (fără Polar)', 'Start timer only (no Polar)');
  static String get timerOnlyBadge => _p('Doar cronometru · fără date HR', 'Timer only · no HR data');
  static String get timerOnlyNote => _p(
        'Rulează etapele și ghidarea vocală fără senzor Polar. Nu salvează date de puls false în istoric.',
        'Runs phases and voice cues without Polar. Does not save fabricated HR data to history.',
      );
  static String get timerOnlyComplete => _p('Cronometru finalizat.', 'Timer session finished.');
  static String get liveSparklineLabel => _p('Evoluție puls (ultimele 2 min)', 'Live HR trace (last 2 min)');
}
