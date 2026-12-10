import 'sovereign_locale.dart';

/// Bilingual (RO / EN) Sovereign cardio & workout monitor copy, independent of upstream ARBs.
class SovereignCopy {
  static String _p(String ro, String en) => SovereignLocale.pick(ro, en);

  static String get title => 'Sovereign · Cardio & Longevity';
  static String get localBle => _p('Polar / BLE · date locale', 'Polar / BLE · local data');
  static String get polarName => 'Polar Verity Sense / H10 · Bluetooth LE';
  static String get zoneDialog => _p('Timp în zone cardiace', 'Time in heart rate zones');
  static String get zoneGap => _p(
        'Pauzele fără semnal de peste 5 secunde nu sunt estimate. Zone descriptive, nu praguri medicale.',
        'Signal gaps over 5 seconds are not interpolated. Descriptive zones, not medical thresholds.',
      );
  static String get deleteTitle => _p('Ștergi această înregistrare?', 'Delete this recording?');
  static String get deleteBody => _p('Acțiunea este permanentă.', 'This action is permanent.');
  static String get cancel => _p('Anulează', 'Cancel');
  static String get delete => _p('Șterge', 'Delete');
  static String get close => _p('Închide', 'Close');
  static String get requiresAndroid => _p(
        'Conectarea directă necesită Android 12 sau mai nou și Bluetooth LE.',
        'Direct sensor connection requires Android 12 or newer and Bluetooth LE.',
      );
  static String get allowBluetooth => _p('Permite Bluetooth', 'Allow Bluetooth');
  static String get enableBluetooth => _p(
        'Activează Bluetooth din setările telefonului.',
        'Enable Bluetooth in your phone settings.',
      );
  static String get scan => _p('Caută senzori', 'Scan sensors');
  static String get disconnect => _p('Deconectează', 'Disconnect');
  static String get state => _p('Stare: ', 'State: ');
  static String get battery => _p('Baterie senzor: ', 'Sensor battery: ');
  static String get batteryUnknown => _p('indisponibilă', 'unavailable');
  static String get zone => _p('Zona ', 'Zone ');
  static String get underZone => _p('Sub zona 1', 'Below zone 1');
  static String get average => _p('Medie ', 'Avg ');
  static String get maximum => _p(' · Maxim ', ' · Max ');
  static String get maxShort => ' · Max ';
  static String get samples => _p(' mostre salvate', ' samples saved');
  static String get startSession => _p('Înregistrează sesiune', 'Record session');
  static String get stopSession => _p('Oprește și salvează', 'Stop & save');
  static String get history => _p('Istoric cardiac local', 'Local cardiac history');
  static String get historyHelp => _p(
        'Înregistrările pot include marcaje de seturi și exerciții din antrenamentul activ. Exportul este inițiat de tine.',
        'Recordings include set and exercise markers from active workouts. Exports are always initiated by you.',
      );
  static String get emptyHistory => _p('Nu există încă sesiuni.', 'No recorded sessions yet.');
  static String get zones => _p('Zone cardiace', 'HR zones');
  static String get exportEvents => _p('Export marcaje antrenament', 'Export workout markers');
  static String get exportCsv => 'Export CSV';
  static String get dailyCheckin => _p('Longevity · Check-in zilnic', 'Longevity · Daily check-in');
  static String get checkinHelp => _p(
        'Introdu somnul și energia. În repaus, poți prelua pulsul curent de la senzor.',
        'Enter sleep and energy. While resting, you can copy your current sensor reading.',
      );
  static String get sleepHours => _p('Somn (ore, 0–24)', 'Sleep (hours, 0–24)');
  static String get restingOptional => _p('Puls în repaus (bpm, opțional)', 'Resting heart rate (bpm, optional)');
  static String get workoutCsv => _p('Flux continuu în antrenament', 'Continuous workout stream');
  static String get workoutCsvHelp => _p('Alege un flux pentru antrenamentul curent sau următor. Aplicația scrie fișierul CSV în Descărcări/GymMane până la finalul înregistrării pulsului.', 'Choose a stream for the current or next workout. The app writes a CSV in Downloads/GymMane until heart-rate recording ends.');
  static String get hrOnly => _p('Doar puls', 'Heart rate only');
  static String get ambient => _p('Lumină ambientală', 'Ambient light');
  static String get intervalError => _p('Eroare estimată', 'Estimated error');
  static String get polarCapture => _p('Captură Polar · 60 s', 'Polar capture · 60 s');
  static String get ppiTitle => _p('Intervale între pulsații (PPI)', 'Pulse-to-pulse intervals (PPI)');
  static String get ppiPrompt => _p('Pentru PPI, stai în repaus și pune brățara în modul senzor. Pornirea PPI poate opri o înregistrare internă sau de înot de pe brățară. Pornești citirea?', 'For PPI, rest and use sensor mode. Starting PPI can stop an internal or swimming recording on the sensor. Start reading?');
  static String get startCapture => _p('Pornește citirea', 'Start reading');
  static String get stopCapture => _p('Oprește citirea', 'Stop reading');
  static String get useSensor => _p('Preia pulsul curent', 'Use current sensor reading');
  static String get signalMissing => _p('Așteaptă un puls valid de la senzor.', 'Waiting for a fresh sensor reading.');
  static String get saveCheckin => _p('Salvează check-in', 'Save check-in');
  static String get sleepAverage => _p('Somn mediu, ultimele 7 înregistrări: ', 'Average sleep, last 7 entries: ');
  static String get sleep => _p('Somn ', 'Sleep ');
  static String get energy => _p(' · Energie ', ' · Energy ');
  static String get resting => _p('/5 · Repaus ', '/5 · Resting ');
  static String get autoRecord => _p('Pornește pulsul cu antrenamentul', 'Auto-start HR with workouts');
  static String get autoRecordHelp => _p(
        'Opțional: înregistrarea pornește și dacă senzorul se conectează în timpul sesiunii. Înregistrarea se încheie cu sesiunea.',
        'Optional: recording also starts if the sensor connects during the session. Recording stops automatically when the session ends.',
      );
  static String get personalCeiling => _p('Prag personal de atenționare (bpm, opțional)', 'Personal HR ceiling alert (bpm, optional)');
  static String get saveCeiling => _p('Salvează pragul personal', 'Save personal ceiling');
  static String get ceilingHelp => _p(
        'Pragul este ales de tine; nu stabilește o limită medicală de siguranță.',
        'Chosen by you as an advisory alert; does not establish a medical safety limit.',
      );
  static String get hrMaxLabel => _p('HRmax personal (opțional, bpm)', 'Personal HRmax (optional, bpm)');
  static String get saveHrMax => _p('Salvează HRmax', 'Save HRmax');
  static String get invalidCeiling => _p(
        'Introdu 80–250 bpm sau lasă gol pentru dezactivare.',
        'Enter 80–250 bpm or leave blank to disable.',
      );
  static String get invalidCheckin => _p(
        'Verifică somnul (0–24 ore) și pulsul (20–250 bpm).',
        'Verify sleep (0–24 hours) and resting HR (20–250 bpm).',
      );
  static String get invalidHrmax => _p(
        'Introdu HRmax personal (100–250 bpm) pentru zone.',
        'Enter personal HRmax (100–250 bpm) to compute zones.',
      );
  static String get recordingHelp => _p(
        'Date locale. Înregistrarea activă continuă în timpul antrenamentului și cu ecranul stins; oprește-o explicit la final. Pornește senzorul în modul puls și acordă permisiunea Dispozitive din apropiere.',
        'Local data only. Active recording continues during workouts and with the screen off; stop explicitly when finished. Turn on your sensor and grant Nearby Devices permission.',
      );
  static String get storageHelp => _p(
        'Datele sunt stocate în baza locală privată Android și incluse în backup-ul ZIP. Nu utiliza pulsul ca instrument de diagnostic.',
        'Data is stored in Android private local storage and included in ZIP backups. Never use heart rate as a diagnostic tool.',
      );
  static String get recordingActive => _p('Polar · activ', 'Polar · live');
  static String get workoutMonitor => _p('Polar · monitor', 'Polar · monitor');
  static String get connectStart => _p('Conectează Polar', 'Connect Polar');
  static String get connectShort => _p('Conectează', 'Connect');
  static String get detailsShort => _p('Detalii', 'Details');
  static String get activeSession => _p('Sesiune activă', 'Active session');
  static String get cardioLabel => ' · cardio';
  static String get strengthLabel => _p(' · forță', ' · strength');
  static String get lastSet => _p('Ultimul set: ', 'Last set: ');
  static String get observedWindow => _p(
        'Puls observat (20 s înainte de ultimul marcaj): ',
        'Observed HR (20s before last marker): ',
      );
  static String get missingSignal => _p(
        'Semnal absent sau vechi. Verifică senzorul.',
        'Signal missing or stale. Check sensor contact.',
      );
  static String get coachHelp => _p(
        'Sugestii orientative, nu evaluare medicală. Pulsul nu măsoară direct oboseala musculară.',
        'Advisory cues only, not medical advice. Heart rate does not directly measure muscular fatigue.',
      );
  static String get symptoms => _p('Am simptome neobișnuite', 'Report unusual symptoms');
  static String get symptomsActive => _p('Simptome raportate', 'Symptoms reported');
  static String get openSensorSettings => _p('Setări senzor Polar', 'Polar sensor settings');
  static String get quickAdjustTitle => _p('Ajustare rapidă serie activă', 'Quick adjust active set');
  static String get weightLabel => _p('Greutate', 'Weight');
  static String get repsLabel => _p('Repetări', 'Reps');
  static String get rpeLabel => 'RPE';
  static String get clearRpe => _p('Fără', 'Clear');
  static String get adviceStop => _p(
        'Oprește efortul. Dacă ai durere toracică, senzație de leșin sau lipsă severă/neobișnuită de aer, solicită ajutor medical urgent (112 dacă simptomele sunt severe).',
        'Stop exercising immediately. If you experience chest pain, faintness, or severe/unusual shortness of breath, seek urgent medical care.',
      );
  static String get adviceEase => _p(
        'Redu ritmul sau întrerupe efortul și verifică simptomele și semnalul. Nu crește intensitatea.',
        'Ease off or pause effort and check your symptoms and sensor signal. Do not increase intensity.',
      );
  static String get adviceRest => _p(
        'Prelungește pauza și verifică respirația, tehnica și recuperarea musculară. Nu crește greutatea acum.',
        'Extend rest and check breathing, technique, and muscular recovery. Do not add load right now.',
      );
  static String get adviceInsufficient => _p(
        'Date insuficiente: semnalul Polar sau RPE lipsesc. Urmează planul și nu crește sarcina doar pe baza pulsului.',
        'Insufficient data: Polar signal or set RPE missing. Follow your plan and never add load from HR alone.',
      );
  static String get adviceCardioMaintain => _p(
        'Menține ritmul planificat dacă te simți bine. Compară durata și distanța la același efort.',
        'Maintain planned pace if you feel good. Compare duration and distance at matching effort.',
      );
  static String get adviceStrengthMaintain => _p(
        'Menține încărcarea planificată; nu forța repetări suplimentare.',
        'Maintain planned load; do not force extra repetitions.',
      );
  static String get adviceReps => _p(
        'Dacă tehnica rămâne bună și intervalul planificat permite, poți încerca o repetare în plus la aceeași greutate. Nu crește și greutatea simultan.',
        'If form stays crisp and your target range allows, consider +1 rep at the same weight. Do not raise load simultaneously.',
      );
  static String get adviceReview => _p(
        'Mai multe sesiuni comparabile au avut efort moderat. După încheiere, reevaluează progresia planului GymMane. Confirmă tu modificarea; nu se schimbă automat sarcina.',
        'Multiple comparable sessions met top reps at moderate effort. Review progression after finishing; loads never change automatically.',
      );

  static String coachShortBadge(String actionName) => switch (actionName) {
        'stop' => _p('OPREȘTE', 'STOP'),
        'ease' => _p('Redu ritmul', 'Ease pace'),
        'rest' => _p('Pauză +', 'Extend rest'),
        'reviewProgression' => _p('Progresie ✓', 'Review +'),
        'considerReps' => _p('+1 rep?', '+1 rep?'),
        'maintain' => _p('Stabil', 'Steady'),
        _ => _p('Monitor', 'Monitor'),
      };

  static String windowSummary(String avg, String max, String count, String exercise) => _p(
        '$observedWindow$avg mediu / $max max bpm ($count mostre). $exercise',
        '$observedWindow$avg avg / $max max bpm ($count samples). $exercise',
      );

  static String historySubtitle(String avg, String max, String count, bool complete) => _p(
        '$average$avg$maxShort$max bpm · $count mostre${complete ? '' : ' · întreruptă'}',
        '$average$avg$maxShort$max bpm · $count samples${complete ? '' : ' · interrupted'}',
      );

  static String zoneSummary(int maxHr, String mins) => _p(
        'HRmax configurat: $maxHr bpm · Interval observat: $mins min.',
        'Configured HRmax: $maxHr bpm · Observed span: $mins min.',
      );

  static String subjectiveEnergy(int energy) =>
      _p('Energie subiectivă: $energy / 5', 'Subjective energy: $energy / 5');
}
