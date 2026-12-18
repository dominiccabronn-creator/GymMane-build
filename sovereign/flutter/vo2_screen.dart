import 'dart:async';
import 'dart:convert';

import '../services/file_share.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_locale.dart';
import '../services/heart_zones.dart';
import '../services/vo2_coach.dart';
import '../services/screen_awake.dart';
import '../state/fit_state.dart';

String _p(String ro, String en) => SovereignLocale.pick(ro, en);
String get vo2CoachTitle => _p('Antrenor VO₂max', 'VO₂max Coach');
String _sport(Sport sport) => switch (sport) {
  Sport.run => _p('Alergare', 'Running'),
  Sport.bike => _p('Bicicletă', 'Cycling'),
  Sport.indoorBike => _p('Bicicletă magnetică', 'Indoor magnetic bike'),
};
String _time(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
String _name(Protocol p) => switch (p) {
  Protocol.four => _p('4 × 4 norvegian', 'Norwegian 4 × 4'),
  Protocol.thirty => '30 / 30',
  Protocol.sixty => '60 / 60',
  Protocol.steady => _p('Zona 2', 'Zone 2'),
  Protocol.progressive => _p('Progresiv 90 / 90', 'Progressive 90 / 90'),
};
String _stage(Stage s) => switch (s) {
  Stage.warm => _p('Încălzire', 'Warm-up'),
  Stage.work => _p('Efort', 'Work'),
  Stage.recover => _p('Pauză activă', 'Active recovery'),
  Stage.cool => _p('Revenire', 'Cool-down'),
};

String _cue(Cue c) => switch (c) {
  Cue.ease => _p('Redu intensitatea.', 'Ease off.'),
  Cue.settle => _p('Păstrează un ritm ușor.', 'Keep an easy pace.'),
  Cue.hold => _p('Menține un efort controlat.', 'Keep the effort controlled.'),
  Cue.build => _p('Dacă te simți bine, crește treptat ritmul.', 'If comfortable, increase pace gradually.'),
  Cue.extend => _p('Continuă recuperarea. Pulsul este încă ridicat.', 'Keep recovering. Heart rate is still elevated.'),
};

class Vo2Screen extends StatefulWidget {
  const Vo2Screen({super.key});
  @override
  State<Vo2Screen> createState() => _Vo2State();
}

class _Vo2State extends State<Vo2Screen> with WidgetsBindingObserver {
  static const channel = MethodChannel('gymmane/sovereign-heart');
  Timer? timer;
  final clock = Stopwatch()..start();
  int last = 0, generation = 0;
  int? waitingFor;
  bool polling = false, foreground = true, voice = false, preparing = false;
  int? bpm, maximum, ceiling;
  Sport sport = Sport.run;
  int? resistance;
  bool get indoor => sport == Sport.indoorBike;

  String _guidance(AerobicSession s, Cue cue) {
    if (!indoor || cue == Cue.extend) return _cue(cue);
    if (cue == Cue.ease) return _p('Redu rezistența și încetinește.', 'Reduce resistance and slow down.');
    if (s.phase.stage != Stage.work) {
      return _p('Pedalează ușor, cu rezistență mică.', 'Pedal easily with low resistance.');
    }
    if (s.plan != Protocol.steady) return _cue(cue);
    return _p('Pedalează constant, la un ritm la care poți conversa.',
        'Pedal steadily at a conversational pace.');
  }

  AerobicLog? latest;
  Protocol plan = Protocol.steady;
  int level = 0, visible = 10;
  int? manualDose;
  AerobicSession? session;
  String? pauseReason;
  Cue? lastCue;
  int lastSpeech = -30;
  bool get running => session != null && pauseReason == null;
  bool get tired => fit.readinessFor(DateTime.now())?.cautious ?? false;
  bool get symptoms => fit.readinessFor(DateTime.now())?.symptoms ?? false;
  int get dose => manualDose ?? switch (plan) {
    Protocol.four => 4,
    Protocol.steady => [15, 25, 40][level],
    Protocol.progressive => [2, 4, 6][level],
    _ => [4, 6, 8][level],
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_poll());
    timer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_poll()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    generation++;
    if (!foreground) {
      bpm = null;
      if (running) _pause(_p('Aplicație în fundal', 'App in background'));
      unawaited(_native('silenceCoach'));
    } else {
      unawaited(_poll());
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    if (running) _releaseScreen();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_native('closeCoach'));
    super.dispose();
  }

  Future<bool> _native(String method, [String? text]) async {
    try {
      return await channel.invokeMethod<bool>(method, text).timeout(const Duration(seconds: 6)) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _toggle(bool enabled) async {
    if (!enabled) {
      setState(() => voice = false);
      await _native('closeCoach');
      return;
    }
    setState(() => preparing = true);
    final ok = await _native('prepareCoach', SovereignLocale.isRo ? 'ro' : 'en');
    if (!mounted) return;
    setState(() { voice = ok; preparing = false; });
    if (!ok) _notice(_p('Instalează o voce offline în limba selectată.', 'Install an offline voice for this language.'));
    if (ok) _say(_p('Ghidare activă.', 'Voice guidance on.'));
  }

  void _notice(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  void _say(String text) {
    if (!voice || !foreground) return;
    unawaited(_native('speakCoach', text).then((ok) {
      if (!ok && mounted && voice && foreground) {
        setState(() => voice = false);
        _notice(_p('Voce indisponibilă. Urmărește ecranul.', 'Voice unavailable. Follow the screen.'));
      }
    }));
  }

  void _releaseScreen() {
    if (!fit.keepScreenOn || !fit.isSessionActive) unawaited(ScreenAwake.keepOn(false));
  }

  void _pause(String reason) {
    _releaseScreen();
    session?.interrupt();
    pauseReason = reason;
    _say(reason);
  }

  String get lost => _p('Semnal absent. Redu ritmul.', 'Signal lost. Slow down.');
  String get alert => _p('Prag personal atins. Redu intensitatea.', 'Personal ceiling reached. Ease off.');

  Future<void> _poll() async {
    if (polling || !foreground) return;
    polling = true;
    final token = generation;
    Map<dynamic, dynamic>? data;
    try {
      data = await channel.invokeMapMethod<dynamic, dynamic>('status').timeout(const Duration(milliseconds: 1500));
    } catch (_) {
      data = null;
    } finally {
      polling = false;
    }
    if (!mounted || token != generation || !foreground) return;
    final pulse = data?['bpm'], max = data?['hrMax'], limit = data?['ceiling'];
    bpm = data?['state'] == 'connected' && pulse is int && pulse >= 20 && pulse <= 250 ? pulse : null;
    maximum = max is int && max >= 100 && max <= 250 ? max : null;
    ceiling = limit is int && limit > 0 ? limit : null;
    final s = session;
    if (s != null && running) {
      final now = clock.elapsed.inSeconds;
      if (bpm == null || maximum != s.maxHr || ceiling != s.ceiling || now - last > 2) {
        _pause(lost);
      } else if (ceiling != null && bpm! >= ceiling!) {
        _pause(alert);
      } else {
        final before = s.index, extra = s.extra;
        final threshold = s.recoveryLimit;
        while (last < now && !s.done) {
          last++;
          s.tick(bpm!);
          if (before != s.index) break;
        }
        if (s.done) {
          _releaseScreen();
          session = null;
          final entry = s.report(DateTime.now());
          latest = entry;
          fit.saveAerobicLog(entry);
          unawaited(_rate(s, entry));
          _say(_p('Sesiune terminată.', 'Session complete.'));
          _notice(_p('Raport salvat în istoric.', 'Report saved to history.'));
        } else if (before != s.index && extra == 90 && bpm! > threshold) {
          waitingFor = threshold;
          _pause(_p('Mai ai nevoie de recuperare. Reia manual când ești pregătit.', 'More recovery needed. Resume manually when ready.'));
        } else {
          final cue = s.cue(bpm!);
          if (before != s.index || (cue != lastCue && (cue == Cue.ease || now - lastSpeech >= 12))) {
            _say('${_stage(s.phase.stage)}. ${_guidance(s, cue)}');
            lastCue = cue;
            lastSpeech = now;
          }
        }
      }
    }
    setState(() {});
  }

  void _start() {
    unawaited(ScreenAwake.keepOn(true));
    final s = session ?? AerobicSession(plan, dose, maximum!, ceiling, fit.readinessFor(DateTime.now())?.restingBpm,
        sport: sport, resistance: indoor ? resistance : null);
    setState(() {
      session = s;
      waitingFor = null;
      last = clock.elapsed.inSeconds;
      lastSpeech = last;
      lastCue = s.cue(bpm!);
      pauseReason = null;
    });
    _say('${_stage(s.phase.stage)}. ${_guidance(s, lastCue!)}');
  }

  void _stop() {
    _releaseScreen();
    unawaited(_native('silenceCoach'));
    setState(() { session = null; pauseReason = null; waitingFor = null; });
  }

  Widget _card(List<Widget> children) => Card(child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final w in children) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: w),
    ]),
  ));

  Widget _title(String label) => Text(label, style: Theme.of(context).textTheme.titleMedium);

  Future<void> _rate(AerobicSession finished, AerobicLog entry) async {
    final rating = await showDialog<int>(context: context, builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(_p('Cum a fost efortul?', 'How hard did it feel?')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        _summary(entry),
        Text(_p('RPE · 1 foarte ușor, 10 maxim', 'RPE · 1 very easy, 10 maximal')),
        Wrap(children: [for (var i = 1; i <= 10; i++)
          TextButton(onPressed: () => Navigator.pop(ctx, i), child: Text('$i'))]),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_p('Omite','Skip')))],
    ));
    if (!mounted || rating == null) return;
    final rated = finished.report(entry.at, rpe: rating);
    if (fit.rateAerobicLog(entry, rated)) setState(() => latest = rated);
  }

  Widget _summary(AerobicLog entry) {
    final c = entry.cardio!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${_sport(c.sport)} · ${_name(Protocol.values.byName(entry.name))} · ${_time(entry.seconds)}'),
      Text(_p('Puls în efort · mediu / maxim', 'Work HR · average / peak') + '  ${c.average} / ${c.peak} bpm'),
      Text(_p('În țintă / efort total', 'In target / total work') + '  ${_time(c.inTarget)} / ${_time(c.work)}'),
      Text(_p('Peste țintă', 'Above target') + '  ${_time(c.above)}'),
      if (c.recovery > 0) Text(_p('Recuperare activă', 'Active recovery') + '  ${_time(c.recovery)} (+${c.extension} s)'),
      Text(_p('Scădere la 60 / 120 s', 'Drop at 60 / 120 s') + '  ${entry.first ?? "—"} / ${entry.second ?? "—"} bpm'),
      if (c.resting != null) Text(_p('Puls de repaus', 'Resting pulse') + '  ${c.resting} bpm'),
      if (c.resistance != null) Text(_p('Rezistență planificată', 'Planned resistance') + ' · ${c.resistance}'),
      if (c.rpe != null) Text('RPE ${c.rpe}/10'),
      if (c.interrupted) Text(_p('Sesiune cu întreruperi', 'Interrupted session')),
    ]);
  }

  Future<void> _export() async {
    final records = fit.aerobicLogs.where((r) => r.cardio != null).map((r) => r.json()).toList();
    try {
      await shareFile('cardio-coach.json', utf8Bytes(jsonEncode({
        'version': 1, 'timestampUnit': 'epoch_ms', 'zoneUnit': 'seconds',
        'first': 'cooldown_drop_60s_bpm', 'second': 'cooldown_drop_120s_bpm',
        'sessions': records,
      })), mime: 'application/json');
    } catch (_) {
      if (mounted) _notice(_p('Export indisponibil.', 'Export unavailable.'));
    }
  }

  Widget _suggestion() {
    final advice = cardioAdvice(fit.aerobicLogs, sport, plan, dose, maximum, ceiling, tired, DateTime.now(),
        resistance: indoor ? resistance : null);
    final message = switch (advice) {
      Advice.baseline => _p('Comparăm două sesiuni recente de același tip, cu aceeași durată sau aceleași runde și aceleași praguri.', 'Comparison needs two recent matching sessions with the same duration or rounds and HR settings.'),
      Advice.easy => _p('Verifică starea de azi, întreruperile, efortul și pauzele prelungite. Amână progresia.', 'Review readiness, interruptions, effort and extended recoveries. Defer progression.'),
      Advice.repeat => _p('Menține programul. Verifică RPE, timpul în țintă și recuperarea.', 'Keep the programme. Review RPE, time in target and recovery.'),
      Advice.fixed => _p('Păstrează structura 4 × 4 și urmărește recuperarea.', 'Keep the 4 × 4 structure and monitor recovery.'),
      Advice.longer => _p('Două sesiuni controlate. Poți testa încă 5 minute la același ritm.', 'Two controlled sessions. Consider five more minutes at the same pace.'),
      Advice.anotherRound => _p('Două sesiuni fără pauze prelungite. Poți încerca o rundă în plus.', 'Two sessions without extended recovery. Consider one more round.'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(message),
      if (advice == Advice.longer || advice == Advice.anotherRound)
        OutlinedButton(onPressed: () => setState(() => manualDose = dose + (advice == Advice.longer ? 5 : 1)),
            child: Text(_p('Aplică sugestia', 'Apply suggestion'))),
    ]);
  }

  Widget _setup() {
    final phases = blocks(plan, dose);
    final minutes = plan == Protocol.steady;
    final work = phases[1].seconds;
    final total = phases.fold<int>(0, (a, b) => a + b.seconds);
    return _card([
      Wrap(spacing: 8, children: [
        for (final mode in Sport.values) ChoiceChip(label: Text(_sport(mode)), selected: sport == mode,
            onSelected: (selected) {
              if (!selected) return;
              setState(() {
                sport = mode;
                manualDose = null;
                if (indoor) {
                  plan = Protocol.steady;
                  level = 0;
                }
              });
            }),
      ]),
      if (indoor) ...[
        _title(_p('Controlul greutății · pedalat constant', 'Weight management · steady cycling')),
        Text(_p('Alege Zona 2. Reglează manual rezistența. Începe și termină cu pedalat ușor.',
            'Choose Zone 2. Adjust resistance manually. Start and finish with easy pedalling.')),
        Row(children: [
          Expanded(child: Text(_p('Treaptă de efort · opțional', 'Work resistance · optional'))),
          IconButton(onPressed: resistance == null ? null : () => setState(() {
            resistance = resistance == 1 ? null : resistance! - 1;
          }), icon: const Icon(Icons.remove)),
          Text(resistance?.toString() ?? '—'),
          IconButton(onPressed: resistance == 100 ? null : () => setState(() {
            resistance = (resistance ?? 0) + 1;
          }), icon: const Icon(Icons.add)),
        ]),
      ],
      _title(_p('Program', 'Programme')),
      Wrap(spacing: 6, children: [
        for (final p in Protocol.values) ChoiceChip(label: Text(_name(p)), selected: p == plan,
          onSelected: (_) => setState(() { plan = p; manualDose = null; })),
      ]),
      if (plan != Protocol.four) ...[
        _title(_p('Nivel', 'Level')),
        Wrap(spacing: 6, children: [
          for (final (i, label) in [_p('Începător','Beginner'), _p('Mediu','Intermediate'), _p('Avansat','Advanced')].indexed)
            ChoiceChip(label: Text(label), selected: level == i, onSelected: (_) => setState(() { level = i; manualDose = null; })),
        ]),
        Row(children: [
          Expanded(child: Text(minutes ? _p('Minute','Minutes') : _p('Runde','Rounds'))),
          IconButton(onPressed: dose <= (minutes ? 10 : 1) ? null : () => setState(() => manualDose = dose - (minutes ? 5 : 1)), icon: const Icon(Icons.remove)),
          Text('$dose'),
          IconButton(onPressed: dose >= (minutes ? 60 : 16) ? null : () => setState(() => manualDose = dose + (minutes ? 5 : 1)), icon: const Icon(Icons.add)),
        ]),
      ],
      _title('${_time(total)} · ${minutes ? _name(plan) : "$dose × ${_time(work)}"}'),
      Text(_p('10 min încălzire · 5 min revenire', '10 min warm-up · 5 min cool-down')),
      if (phases.length > 3) Text(_p('Pauză activă', 'Active recovery') + ' · ' + _time(phases[2].seconds)),
      Text(_p('Țintă de efort', 'Work target') + ' · ' + (minutes ? '60–70%' : plan == Protocol.four ? '85–95%' : '75–85%') + ' HRmax'),
      if (!minutes) Text(_p('Pauzele se pot prelungi cu 30–90 s în funcție de puls. Nu forța atingerea țintei la intervale scurte.',
          'Recovery may extend by 30–90 s based on pulse. Do not chase the target in short intervals.')),
      if (minutes) Text(_p('Pentru rezistență și controlul greutății, alege un ritm la care poți conversa. Urmărește minutele acumulate săptămânal.',
          'For endurance and weight management, choose a conversational pace. Track weekly minutes.')),
      _suggestion(),
      if (tired) Text(_p('Verifică starea de azi. Evită efortul intens.', 'Review today’s check-in. Avoid hard efforts.')),
      Text(_p('Alege un efort potrivit pregătirii tale. Oprește-te dacă apar simptome. Ține ecranul deschis.',
          'Choose an effort suited to your fitness. Stop if symptoms occur. Keep this screen open.')),
    ]);
  }

  Widget _live(AerobicSession s) => _card([
    _title('${_name(plan)} · ${_stage(s.phase.stage)} ${s.phase.round == 0 ? "" : s.phase.round}'),
    if (indoor && s.phase.stage == Stage.work && s.resistance != null)
      Text(_p('Rezistență planificată', 'Planned resistance') + ' · ${s.resistance}'),
    Text(_time(s.remaining), textAlign: TextAlign.center, style: Theme.of(context).textTheme.displayMedium),
    LinearProgressIndicator(value: s.elapsed / (s.phase.seconds + s.extra)),
    if (s.extra > 0) Text('+ ${s.extra} s · ${_stage(Stage.recover)}'),
    if (!s.incompatible) Text('${_p("Țintă", "Target")} · ${s.low}–${s.high} bpm'),
    Text(pauseReason ?? (bpm == null ? lost : _guidance(s, s.cue(bpm!))), style: Theme.of(context).textTheme.titleLarge),
  ]);

  @override
  Widget build(BuildContext context) {
    final s = session;
    final limit = ceiling;
    final max = maximum;
    final pulse = bpm;
    final blocked = symptoms || (tired && plan != Protocol.steady);
    final conflict = max != null && limit != null &&
        limit <= (max * (plan == Protocol.four ? .85 : plan == Protocol.steady ? .60 : .75)).ceil();
    final changed = s != null && max != null && (max != s.maxHr || limit != s.ceiling);
    final warning = changed ? _p('Setările s-au schimbat. Oprește și începe o sesiune nouă.', 'Settings changed. Stop and start a new session.')
        : blocked ? _p('Verifică starea de azi înainte de a continua.', 'Review today’s check-in before continuing.')
        : max == null || pulse == null ? _p('Conectează Polar și salvează HRmax pe ecranul anterior.', 'Connect Polar and save HRmax on the previous screen.')
        : conflict ? _p('Ținta depășește pragul personal. Alege un efort mai ușor.', 'Target conflicts with your ceiling. Choose an easier effort.')
        : limit != null && pulse >= limit ? alert
        : waitingFor != null && pulse > waitingFor!
            ? _p('Așteaptă până la cel mult $waitingFor bpm.', 'Wait until at or below $waitingFor bpm.') : null;
    return PopScope(
      canPop: s == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && running) setState(() => _pause(_p('Pauză', 'Paused')));
      },
      child: Scaffold(
        appBar: AppBar(title: Text(vo2CoachTitle)),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          _card([
            _title('Polar  ·  ${pulse ?? "—"} bpm  ${pulse != null && max != null ? "Z${HeartZones.zone(pulse, max)}" : ""}'),
            Text('HRmax ${max ?? "—"}   ·   ${_p("Prag", "Ceiling")} ${limit ?? "—"}'),
            if (warning != null) Text(warning),
          ]),
          if (s == null && latest != null) _card([_title(_p('Ultima sesiune', 'Latest session')), _summary(latest!)]),
          if (s != null) _live(s) else _setup(),
          if (!running) FilledButton(onPressed: warning == null ? _start : null,
            child: Text(s == null ? _p('Începe', 'Start') : _p('Reia', 'Resume'))),
          if (running) FilledButton(onPressed: () => setState(() => _pause(_p('Pauză', 'Paused'))),
            child: Text(_p('Pauză', 'Pause'))),
          if (s != null) TextButton(onPressed: _stop, child: Text(_p('Oprește fără salvare', 'Stop without saving'))),
          SwitchListTile(title: Text(_p('Voce offline', 'Offline voice')), value: voice, onChanged: preparing ? null : _toggle),
          if (s == null) ...[
            OutlinedButton(onPressed: _walk, child: Text(_p('Test Rockport · estimare VO₂max', 'Rockport walk · VO₂max estimate'))),
            _history(),
          ],
        ]),
      ),
    );
  }

  Future<void> _walk() async {
    final result = await showDialog<double>(context: context, builder: (_) => const _Walk());
    if (!mounted || result == null) return;
    fit.saveAerobicLog(AerobicLog(DateTime.now(), 'rockport', List.filled(6, 0), score: result));
    setState(() {});
  }

  Widget _history() {
    final logs = fit.aerobicLogs;
    final now = DateTime.now();
    int minutes(int start, int end) => logs.where((r) {
      final age = now.difference(r.at);
      return age >= Duration(days: start) && age < Duration(days: end);
    }).fold<int>(0, (a, r) => a + r.seconds) ~/ 60;
    final weekly = logs.where((r) => r.cardio?.sport == sport && !r.at.isAfter(now) &&
        now.difference(r.at) < const Duration(days: 7));
    final zoneTwo = weekly.fold<int>(0, (total, r) => total + r.zones[2]);
    final tests = logs.where((r) => r.score != null).toList();
    String number(double value) => value.toStringAsFixed(1);
    return _card([
      _title('${_sport(sport)} · ${_p("ultimele 7 zile", "last 7 days")}'),
      Text('${weekly.length} ${_p("sesiuni", "sessions")} · Z2 ${_time(zoneTwo)}'),
      if (logs.any((r) => r.cardio != null))
        OutlinedButton.icon(onPressed: _export, icon: const Icon(Icons.share_outlined),
            label: Text(_p('Export cardio · JSON', 'Export cardio · JSON'))),
      _title(_p('Progres · minute înregistrate', 'Progress · recorded minutes')),
      Text(_p('Ultimele 7 zile', 'Last 7 days') + ' · ${minutes(0,7)} vs ${minutes(7,14)}'),
      Text(_p('Ultimele 30 de zile', 'Last 30 days') + ' · ${minutes(0,30)} vs ${minutes(30,60)}'),
      Text(_p('Comparație cu perioada precedentă. Valori doar din Coach.', 'Compared with the preceding period. Coach sessions only.')),
      if (tests.isNotEmpty) _title('VO₂max ≈ ${number(tests.first.score!)} mL/kg/min'),
      if (tests.length >= 2) Text('Δ Rockport  ${number(tests.first.score! - tests[1].score!)} mL/kg/min'),
      _title(_p('Istoric local', 'Local history')),
      if (logs.isEmpty) Text(_p('Nicio sesiune finalizată.', 'No completed sessions.')),
      for (final r in logs.take(visible)) ExpansionTile(
        key: ObjectKey(r),
        title: Text(r.score == null ? _name(Protocol.values.byName(r.name)) : 'Rockport ≈ ${number(r.score!)} mL/kg/min'),
        subtitle: Text('${r.cardio == null ? "" : "${_sport(r.cardio!.sport)} · "}${MaterialLocalizations.of(context).formatShortDate(r.at)}'),
        children: [
          if (r.cardio != null) _summary(r),
          if (r.score == null) ...[
            Text('${_time(r.seconds)} · ${r.rounds} ${_p("runde", "rounds")}'),
            Wrap(spacing: 12, children: [for (var i = 0; i < 6; i++) Text('Z$i  ${_time(r.zones[i])}')]),
            if (r.cardio == null) Text(_p('Scădere puls la 60 / 120 s', 'Pulse drop at 60 / 120 s') + ' · ${r.first ?? "—"} / ${r.second ?? "—"} bpm'),
          ],
          TextButton(onPressed: () => setState(() { fit.removeAerobicLog(r); if (identical(latest, r)) latest = null; }), child: Text(_p('Șterge', 'Delete'))),
        ],
      ),
      if (logs.length > visible) TextButton(
        onPressed: () => setState(() => visible += 10),
        child: Text(_p('Mai multe', 'Load more')),
      ),
    ]);
  }
}

class _Walk extends StatefulWidget {
  const _Walk();
  @override
  State<_Walk> createState() => _WalkState();
}

class _WalkState extends State<_Walk> {
  String duration = '', pulse = '';
  bool confirmed = false;
  @override
  Widget build(BuildContext context) {
    final p = fit.profile;
    final match = RegExp(r'^(\d{1,2}):([0-5]\d)$').firstMatch(duration.trim());
    final secs = match == null ? 0 : int.parse(match[1]!) * 60 + int.parse(match[2]!);
    final estimate = rockport(age: p.age, kg: p.weightKg, sex: p.sex, seconds: secs, finishBpm: int.tryParse(pulse.trim()) ?? 0);
    return AlertDialog(
      scrollable: true,
      title: Text(_p('Rockport · 1,609 km', 'Rockport · 1 mile')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_p('Doar pentru un test de mers rapid de o milă pe teren plat, fără alergare. Adulți sănătoși de 30–69 ani. Estimare orientativă, nu măsurare directă.',
            'Only for a brisk one-mile walk on level ground without running. Healthy adults aged 30–69. Estimate only, not a direct measurement.')),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: confirmed,
          title: Text('${_p("Confirm profilul", "Confirm profile")} · ${p.age} · ${p.weightKg} kg · ${p.sex == 'male' ? _p('masculin','male') : _p('feminin','female')}'),
          onChanged: (v) => setState(() => confirmed = v == true)),
        TextField(decoration: InputDecoration(labelText: _p('Timp mm:ss', 'Time mm:ss')), onChanged: (v) => setState(() => duration = v)),
        TextField(decoration: InputDecoration(labelText: _p('Puls la final (bpm)', 'Finishing HR (bpm)')),
          keyboardType: TextInputType.number, onChanged: (v) => setState(() => pulse = v)),
        if (confirmed && estimate != null) Text('≈ ${estimate.toStringAsFixed(1)} mL/kg/min')
        else if (confirmed) Text(_p('Verifică profilul, timpul și pulsul.', 'Check profile, time and pulse.')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(_p('Închide','Close'))),
        FilledButton(onPressed: !confirmed || estimate == null ? null : () => Navigator.pop(context, estimate),
          child: Text(_p('Salvează','Save'))),
      ],
    );
  }
}
