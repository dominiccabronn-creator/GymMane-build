import 'sovereign_locale.dart';

/// Bilingual (RO / EN) copy for Sovereign Training Intelligence, Readiness, Prescriptions & Smart Rest.
class SovereignIntelligenceCopy {
  static String _p(String ro, String en) => SovereignLocale.pick(ro, en);

  static String get msg1 => _p(
        'Ai raportat simptome. Nu intensifica efortul.',
        'Symptoms reported. Do not intensify.',
      );
  static String get msg2 => _p(
        'Recuperarea sau tehnica nu a fost confirmată.',
        'Recovery or technique not confirmed.',
      );
  static String get msg3 => _p(
        'Exercițiul repetat sau necunoscut nu poate fi comparat sigur.',
        'Repeated or unknown exercise slot cannot be matched safely.',
      );
  static String get msg4 => _p(
        'Configurează mai întâi un plan explicit pentru seriile de lucru.',
        'Set an explicit working-set plan first.',
      );
  static String get msg5 => _p(
        'Necesită serii uniforme, cu greutate pozitivă și interval de repetări. Celelalte planuri păstrează progresia existentă.',
        'Requires a uniform, positive-load repetition range; other plans retain existing progression.',
      );
  static String get msg6 => _p(
        'Sunt necesare două sesiuni recente și distincte ale aceleiași rutine.',
        'Need two recent, distinct sessions of this routine.',
      );
  static String get msg7 => _p(
        'Deload recent: păstrează planul existent.',
        'Recent deload: retain the existing plan.',
      );
  static String get msg8 => _p(
        'Exercițiul lipsește sau este repetat în istoricul recent.',
        'Exercise missing or repeated in recent history.',
      );
  static String get msg9 => _p(
        'Înclinația diferă între sesiuni.',
        'Incline differs between sessions.',
      );
  static String get msg10 => _p(
        'Seriile recente nu corespund planului actual.',
        'Recent sets do not match the current plan.',
      );
  static String get msg11 => _p(
        'Înregistrează RPE pentru fiecare serie de lucru.',
        'Record RPE on every working set.',
      );
  static String get msg12 => _p(
        'Menține greutatea și urmărește limita superioară a repetărilor cu efort controlat.',
        'Keep the load and work toward the upper repetition target with controlled effort.',
      );
  static String get msg13 => _p(
        'Ambele sesiuni recente au atins limita superioară în fiecare serie la RPE de cel mult 8. Evaluează cel mai mic increment disponibil (maximum 5%).',
        'Both recent sessions reached every upper target at RPE 8 or less. Review the smallest available load increment (at most 5%).',
      );
  static String get msg14 => 'Training Intelligence';
  static String get msg15 => _p(
        'Analiză locală a progresiei adaptive',
        'Local adaptive progression review',
      );
  static String get msg16 => _p(
        'Analiză locală consultativă. Rutinele și regulile de progresie nu sunt modificate automat.',
        'Local advisory analysis. Existing routines and progression rules are never modified automatically.',
      );
  static String get msg17 => _p(
        'Creează o rutină și înregistrează seriile de lucru cu RPE.',
        'Create a routine and record working sets with RPE first.',
      );
  static String get msg18 => _p(
        'Recuperare și tehnică confirmate astăzi',
        'Recovery and technique confirmed today',
      );
  static String get msg19 => _p(
        'Durere nouă sau simptome neobișnuite',
        'New pain or unusual symptoms',
      );
  static String get msg20 => _p(
        'Confirmările sunt valabile în această vizită. Nu este necesar un senzor.',
        'These confirmations apply to this screen visit. No sensor is required.',
      );
  static String get msg21 => _p('Date comparabile insuficiente', 'Insufficient comparable data');
  static String get msg22 => _p('Menține', 'Hold');
  static String get msg23 => _p('Reevaluează / nu intensifica', 'Review / do not intensify');
  static String get msg24 => _p('Evaluează progresia', 'Review progression');
  static String get msg25 => _p('Evaluare zilnică', 'Daily Readiness');
  static String get msg26 => _p('Fără evaluare astăzi', 'No check-in today');
  static String get msg27 => _p('Precauție raportată astăzi', 'Caution reported today');
  static String get msg28 => _p('Evaluare înregistrată astăzi', 'Check-in recorded today');
  static String get msg29 => _p(
        '1 = redus, 5 = ridicat. Stresul se evaluează separat. Autoevaluare orientativă, nu diagnostic medical.',
        '1 = low, 5 = high. Stress is rated separately. Self-report only, not a medical assessment.',
      );
  static String get msg30 => _p('Calitatea somnului', 'Sleep quality');
  static String get msg31 => _p('Energie', 'Energy');
  static String get msg32 => _p('Recuperare musculară', 'Muscular recovery');
  static String get msg33 => _p('Stres', 'Stress');
  static String get msg34 => _p('Salvează evaluarea', 'Save check-in');
  static String get msg35 => _p('Evaluări recente', 'Recent check-ins');
  static String get msg36 => _p('Șterge evaluarea', 'Delete check-in');
  static String get msg37 => _p('Ținte pentru seria de lucru', 'Working-set targets');
  static String get msg38 => _p(
        'Ținte opționale pentru rutine exacte. Câmp gol = fără țintă. Tempoul este prescris, nu măsurat automat.',
        'Optional targets for exact routines. Blank = no target. Tempo is prescribed, not automatically measured.',
      );
  static String get msg39 => _p('Tempo (ex. 3-1-1-0)', 'Tempo (e.g. 3-1-1-0)');
  static String get msg40 => _p(
        'Folosește patru cifre separate prin cratimă, cu sumă pozitivă.',
        'Use four digits separated by hyphens, total > 0.',
      );
  static String get msg41 => _p('RIR țintă (0–5)', 'Target RIR (0–5)');
  static String get msg42 => _p(
        'Introdu un număr întreg între 0 și 5.',
        'Enter an integer from 0 to 5.',
      );
  static String get msg43 => _p('Pauză în secunde (0–3600)', 'Rest seconds (0–3600)');
  static String get msg44 => _p('Introdu 0–3600.', 'Enter 0–3600.');
  static String get msg45 => _p('Anulează', 'Cancel');
  static String get msg46 => _p('Salvează', 'Save');
  static String get msg47 => _p('Configurează tempo / RIR / pauză', 'Set tempo / RIR / rest');
  static String get msg48 => _p('Cronometrare opțională a efortului', 'Optional measured work interval');
  static String get msg49 => _p('Pornește cronometrul seriei', 'Start set timer');
  static String get msg50 => _p('Anulează cronometrarea', 'Cancel timer');
  static String get msg51 => _p(
        'Oprește cronometrul înainte de validarea seriei. Cronometrarea este manuală; intervalele întrerupte sunt eliminate.',
        'Stop before marking the set complete. Timing is manual; interrupted timers are discarded.',
      );
  static String get msg52 => _p(
        'Smart Rest: pulsul a atins sau depășit pragul configurat. Ia în considerare o pauză suplimentară; aceasta nu este o autorizare medicală pentru efort.',
        'Smart Rest: pulse is at or above your configured ceiling. Consider extra rest; this is not a medical clearance to train.',
      );
  static String get msg53 => _p(
        'Interpretează doar dacă te-ai odihnit pe tot parcursul intervalului. Nu este un test clinic și nu stabilește recuperarea musculară.',
        'Interpret only if you rested throughout the interval. Not a clinical recovery test and cannot determine muscular readiness.',
      );

  static String get applyAllSets => _p(
        'Aplică tuturor seriilor de lucru',
        'Apply to all working sets',
      );
  static String get clearTarget => _p('Golește', 'Clear');
  static String get sleepHoursOptional => _p('Durata somnului (ore, opțional)', 'Sleep duration (hours, optional)');
  static String get restingHrOptional => _p('Puls în repaus (bpm, opțional)', 'Resting HR (bpm, optional)');
  static String get invalidOptionalMetrics => _p(
        'Verifică somnul (0–24 h), pulsul în repaus (20–250 bpm) și HRV RMSSD (5–300 ms).',
        'Verify sleep (0–24 h), resting HR (20–250 bpm), and HRV RMSSD (5–300 ms).',
      );
  static String get cautionBanner => _p(
        'Evaluare zilnică: precauție raportată astăzi (auto-raport, neclinic).',
        'Daily check-in: caution reported today (self-report, non-clinical).',
      );
  static String get cautionShort => _p('Precauție azi', 'Caution today');

  static String readinessDayHeader(String day) =>
      _p('Evaluare zilnică: $day', 'Daily check-in: $day');

  static String readinessRowSummary({
    required int sleep,
    required int energy,
    required int recovery,
    required int stress,
    required bool symptoms,
    double? sleepHours,
    int? restingBpm,
    double? hrvRmssd,
  }) {
    final base = _p(
      'Somn $sleep · Energie $energy · Recuperare $recovery · Stres $stress',
      'Sleep $sleep · Energy $energy · Recovery $recovery · Stress $stress',
    );
    final extras = <String>[
      if (sleepHours != null) '${sleepHours.toStringAsFixed(1)} h',
      if (restingBpm != null) '$restingBpm bpm',
      if (hrvRmssd != null) 'HRV ${hrvRmssd.toStringAsFixed(1)} ms',
      if (symptoms) _p('Simptome', 'Symptoms'),
    ];
    return extras.isEmpty ? base : '$base · ${extras.join(' · ')}';
  }

  static String restChipLabel(int sec) => _p('Pauză ${sec}s', 'Rest ${sec}s');

  static String recordedWork(int sec) =>
      _p('Efort cronometrat: ${sec}s', 'Recorded work: ${sec}s');

  static String stopSetTimer(int sec) =>
      _p('Oprește (${sec}s)', 'Stop (${sec}s)');

  static String observedDropLine(Object? endBpm, Object? afterBpm) => _p(
        'Puls observat: $endBpm → $afterBpm BPM (~60 s după cronometrul explicit al seriei).',
        'Observed pulse: $endBpm → $afterBpm BPM (~60s after explicit set timer).',
      );

  static String smartRestCompact({
    required String stateName,
    required String clock,
    int? bpm,
    int? dropBpm,
  }) =>
      switch (stateName) {
        'aboveCeiling' => _p('Pauză $clock · Plafon!', 'Rest $clock · Ceiling!'),
        'observedDrop' => _p('Pauză $clock · −$dropBpm bpm', 'Rest $clock · −$dropBpm bpm'),
        'settling' => _p('Pauză $clock · $bpm bpm', 'Rest $clock · $bpm bpm'),
        _ => _p('Pauză $clock', 'Rest $clock'),
      };

  static String smartRestBanner({
    required String stateName,
    required String clock,
    int? bpm,
    int? dropBpm,
  }) =>
      switch (stateName) {
        'aboveCeiling' => _p(
            'Pauză $clock · $bpm bpm (la/peste plafon — ia pauză suplimentară)',
            'Rest $clock · $bpm bpm (at/above ceiling — consider extra rest)',
          ),
        'observedDrop' => _p(
            'Pauză $clock · $bpm bpm (scădere observată −$dropBpm bpm)',
            'Rest $clock · $bpm bpm (observed drop −$dropBpm bpm)',
          ),
        'settling' => _p(
            'Pauză $clock · $bpm bpm (puls monitorizat)',
            'Rest $clock · $bpm bpm (pulse settling)',
          ),
        _ => '',
      };
}
