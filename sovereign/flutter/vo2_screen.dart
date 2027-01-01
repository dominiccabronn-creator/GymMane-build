import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_locale.dart';
import '../l10n/sovereign_polar_copy.dart';
import '../services/file_share.dart';
import '../services/heart_zones.dart';
import '../services/outdoor_gps.dart';
import '../services/polar_analytics.dart';
import '../services/polar_pulse.dart';
import '../services/screen_awake.dart';
import '../services/vo2_coach.dart';
import '../state/fit_state.dart';
import '../widgets/sovereign_hr_chart.dart';
import '../widgets/sovereign_ui.dart';
import 'readiness_screen.dart';

enum _Vo2Blocker {
  noSensor,
  noHrMax,
  ceilingConflict,
  aboveCeiling,
  symptoms,
  cautious,
  waitingRecovery,
  settingsChanged,
}

class _TimerOnlySession {
  _TimerOnlySession(this.plan, this.dose, this.sport, {this.resistance})
      : phases = blocks(plan, dose);
  final Protocol plan;
  final int dose;
  final Sport sport;
  final int? resistance;
  final List<Block> phases;
  int index = 0, elapsed = 0;
  bool paused = false;
  bool get done => index >= phases.length;
  Block get phase => phases[index];
  int get remaining => phase.seconds - elapsed;

  void tick() {
    if (done) return;
    elapsed++;
    if (elapsed >= phase.seconds) {
      index++;
      elapsed = 0;
    }
  }
}

String _p(String ro, String en) => SovereignLocale.pick(ro, en);
String _distance(int meters, bool partial) {
  final km = (meters / 1000).toStringAsFixed(2);
  final value = meters < 1000 ? '$meters m' : '${SovereignLocale.isRo ? km.replaceAll(".", ",") : km} km';
  return partial ? '$value · ${_p("parțial", "partial")}' : value;
}

String get vo2CoachTitle => _p('Antrenor VO₂max', 'VO₂max Coach');
String _sport(Sport sport) => switch (sport) {
  Sport.run => _p('Alergare', 'Running'),
  Sport.bike => _p('Bicicletă', 'Cycling'),
  Sport.indoorBike => _p('Bicicletă fitness', 'Indoor bike'),
  Sport.jumpRope => _p('Sărit coarda', 'Jump rope'),
  Sport.rowing => _p('Aparat de vâslit', 'Rowing machine'),
  Sport.airBike => 'AirBike',
};
String _time(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
String _name(Protocol p) => switch (p) {
  Protocol.four => _p('4 × 4 norvegian', 'Norwegian 4 × 4'),
  Protocol.thirty => '30 / 30',
  Protocol.sixty => '60 / 60',
  Protocol.steady => _p('Zona 2', 'Zone 2'),
  Protocol.progressive => _p('Progresiv 90 / 90', 'Progressive 90 / 90'),
  Protocol.monitor => _p('Monitorizare liberă', 'Free monitoring'),
};

String _zoneName(int zone) => zone == 0 ? _p('Sub zona 1', 'Below zone 1') : _p('Zona $zone', 'Zone $zone');

String _technique(Sport sport) => switch (sport) {
  Sport.jumpRope => _p('Fă sărituri joase și aterizează ușor.', 'Keep jumps low and land softly.'),
  Sport.rowing => _p('Împinge cu picioarele și revino controlat.', 'Drive with your legs and recover smoothly.'),
  Sport.airBike => _p('Coordonează împingerea și tragerea brațelor cu pedalatul.',
      'Coordinate the push and pull of your arms with your pedalling.'),
  Sport.run => _p('Ține umerii relaxați și pasul natural.', 'Relax your shoulders and keep a natural stride.'),
  Sport.bike || Sport.indoorBike => _p('Pedalează fluid, cu umerii relaxați.', 'Pedal smoothly and relax your shoulders.'),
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
  late Timer timer;
  int last = 0, generation = 0;
  int? waitingFor;
  bool polling = false, foreground = true, voice = false, preparing = false;
  String? sensorState;
  bool reconnecting = false;
  bool btPermission = true, btEnabled = true, hasLastDevice = false;
  String? lastDeviceName;
  List<Map<String, String>> scannedDevices = const [];
  bool cautionConfirmed = false;
  final List<int> liveTrace = [];
  _TimerOnlySession? timerSession;
  int? maximum, ceiling;
  late final _pulse = PolarPulse(_onPulse, isCoaching: () => session != null);
  final _gps = OutdoorGps();
  int? get bpm => _pulse.bpm;
  Sport sport = Sport.run;
  int? resistance;
  bool get indoor => sport == Sport.indoorBike;

  String _position(AerobicSession s, int pulse) {
    if (pulse > s.high) return _p('Peste țintă', 'Above target');
    if (pulse < s.low) return _p('Sub țintă', 'Below target');
    return _p('În țintă', 'On target');
  }

  void _announce(AerobicSession s, int pulse, Cue cue) {
    if (s.monitoring) {
      lastZone = HeartZones.zone(pulse, s.maxHr);
      _say(_zoneName(lastZone!));
      lastSpeech = timer.tick;
      return;
    }
    final label = s.plan == Protocol.steady && s.phase.stage == Stage.work
        ? _position(s, pulse) : _stage(s.phase.stage);
    _say('$label. ${_guidance(s, cue)}');
    lastCue = cue;
    lastSpeech = timer.tick;
  }

  String _guidance(AerobicSession s, Cue cue) {
    if (s.monitoring) return _technique(sport);
    if (cue == Cue.extend) return _cue(cue);
    if (cue == Cue.ease) {
      return switch (sport) {
        Sport.jumpRope => _p('Oprește săriturile și mergi pe loc.', 'Stop jumping and march in place.'),
        Sport.rowing => _p('Împinge mai ușor și rărește tragerile.', 'Ease the drive and slow your stroke rate.'),
        Sport.airBike => _p('Redu efortul brațelor și încetinește pedalatul.',
            'Ease the arm effort and slow your pedalling.'),
        Sport.run => _p('Încetinește sau treci la mers.', 'Slow down or walk.'),
        Sport.indoorBike => _p('Redu rezistența și pedalează mai ușor.', 'Turn down resistance and pedal more easily.'),
        Sport.bike => _p('Treci într-o treaptă mai ușoară.', 'Shift to an easier gear.'),
      };
    }
    if (s.phase.stage != Stage.work) {
      return switch (sport) {
        Sport.jumpRope => _p('Mergi pe loc fără coardă.', 'March in place without the rope.'),
        Sport.rowing => _p('Vâslește ușor, cu revenire lentă.', 'Row easily with a slow recovery.'),
        Sport.airBike => _p('Pedalează ușor, cu brațele relaxate.', 'Pedal lightly with relaxed arms.'),
        Sport.indoorBike => _p('Pedalează ușor, cu rezistență mică.', 'Pedal easily with low resistance.'),
        _ => _cue(cue),
      };
    }
    if (cue == Cue.build) {
      return switch (sport) {
        Sport.jumpRope => _p('Dacă te simți bine, crește puțin ritmul săriturilor.',
            'If comfortable, slightly increase your skipping rhythm.'),
        Sport.rowing => _p('Dacă te simți bine, împinge puțin mai ferm cu picioarele.',
            'If comfortable, drive a little harder with your legs.'),
        Sport.airBike => _p('Dacă te simți bine, crește puțin ritmul brațelor și picioarelor.',
            'If comfortable, move your arms and legs a little faster.'),
        _ when s.plan != Protocol.steady => _cue(cue),
        Sport.run => _p('Dacă poți vorbi ușor, accelerează puțin.', 'If talking feels easy, pick up the pace slightly.'),
        _ => _p('Dacă poți vorbi ușor, pedalează puțin mai repede.', 'If talking feels easy, pedal a little faster.'),
      };
    }
    if (s.plan == Protocol.steady) {
      if (cue == Cue.settle) {
        return _p('Păstrează efortul ușor. Lasă pulsul să se stabilizeze.', 'Keep it easy. Let your heart rate settle.');
      }
      return switch (sport) {
        Sport.run => _p('Menține ritmul. Ar trebui să poți conversa.', 'Hold your pace. You should be able to talk.'),
        Sport.indoorBike || Sport.bike => _p('Pedalează constant, la un ritm la care poți conversa.',
            'Pedal steadily at a conversational pace.'),
        _ => '${_p("Menține ritmul.", "Keep this pace.")} ${_technique(sport)}',
      };
    }
    return _cue(cue);
  }

  AerobicLog? latest;
  Protocol plan = Protocol.steady;
  int level = 0, visible = 10;
  int? manualDose;
  AerobicSession? session;
  bool paused = false;
  Cue? lastCue;
  int? lastZone;
  int lastSpeech = -30;
  bool get running => session != null && !paused;

  // Repaint BPM, zone and guidance on each change. Only the session timer
  // advances elapsed time, summaries and the one-sample-per-second trace.
  void _onPulse() {
    if (!mounted || !foreground) return;
    if (running) {
      final warning = _warning();
      if (warning != null) _pause(warning);
    }
    setState(() {});
  }

  bool get tired => fit.readinessFor(DateTime.now())?.cautious ?? false;
  bool get symptoms => fit.readinessFor(DateTime.now())?.symptoms ?? false;
  int get dose => manualDose ?? switch (plan) {
    Protocol.monitor => 1,
    Protocol.four => 4,
    Protocol.steady => [15, 25, 40][level],
    Protocol.progressive => [2, 4, 6][level],
    _ => [4, 6, 8][level],
  };

  @override
  void initState() {
    super.initState();
    _gps.addListener(_onGps);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_poll());
    timer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_poll()));
  }

  void _onGps() {
    if (mounted && foreground) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    generation++;
    if (!foreground) {
      _gps.suspend();
      _pulse.stop();
      if (running) _pause(_p('Aplicație în fundal', 'App in background'));
      if (timerSession != null && !timerSession!.paused) {
        _releaseScreen();
        timerSession!.paused = true;
      }
      unawaited(_native('silenceCoach'));
    } else {
      _gps.watch();
      unawaited(_poll());
    }
  }

  @override
  void dispose() {
    _gps.dispose();
    _pulse.stop();
    timer.cancel();
    if (running || (timerSession != null && !timerSession!.paused)) _releaseScreen();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_native('closeCoach'));
    super.dispose();
  }

  Future<bool> _native(String method, [Object? args]) async {
    try {
      return await channel.invokeMethod<bool>(method, args).timeout(const Duration(seconds: 6)) ?? false;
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
    if (ok && running && bpm != null) {
      _announce(session!, bpm!, session!.cue(bpm!, cautious: tired));
    } else if (ok) {
      _say(_p('Ghidare activă.', 'Voice guidance on.'));
    }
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

  void _pause(String reason, {bool manual = false}) {
    _gps.pause();
    _releaseScreen();
    // Pausing just to finish a free recording is not an interruption.
    if (!manual || session?.monitoring != true) session?.interrupt();
    paused = true;
    _say(reason);
  }

  String get lost => _p('Semnal absent. Redu ritmul.', 'Signal lost. Slow down.');
  String get alert => _p('Prag personal atins. Redu intensitatea.', 'Personal ceiling reached. Ease off.');
  String get settingsChanged => _p('Setările s-au schimbat. Oprește și începe o sesiune nouă.',
      'Settings changed. Stop and start a new session.');

  Future<void> _reconnect() async {
    setState(() => reconnecting = true);
    final ok = await _native('reconnectCoach');
    if (!mounted) return;
    setState(() => reconnecting = false);
    if (!ok) {
      _notice(_p('Verifică Bluetooth și permisiunea pentru dispozitive din apropiere.',
          'Check Bluetooth and Nearby Devices permission.'));
    }
    await _poll();
  }

  Future<void> _requestPermission() async {
    try {
      await channel.invokeMethod<dynamic>('permission');
    } catch (_) {}
    await _poll();
  }

  Future<void> _scanSensors() async {
    setState(() => reconnecting = true);
    try {
      await channel.invokeMethod<dynamic>('scan');
    } catch (e) {
      if (mounted) _notice(e.toString());
    } finally {
      if (mounted) setState(() => reconnecting = false);
    }
    await _poll();
  }

  Future<void> _connectSensor(String id) async {
    setState(() => reconnecting = true);
    try {
      await channel.invokeMethod<dynamic>('connect', {'id': id});
    } catch (e) {
      if (mounted) _notice(e.toString());
    } finally {
      if (mounted) setState(() => reconnecting = false);
    }
    await _poll();
  }

  Future<void> _editHrSettings() async {
    final age = fit.profile.age.clamp(15, 95);
    final est = (220 - age).clamp(100, 250);
    final saved = await showDialog<({int hrMax, int ceiling})>(
      context: context,
      builder: (_) => _HrSettingsDialog(
        age: age,
        estimate: est,
        initialMax: maximum ?? est,
        initialCeiling: ceiling,
      ),
    );
    if (saved == null || !mounted) return;
    try {
      await channel.invokeMethod<dynamic>('setHrMax', {'value': saved.hrMax});
      await channel.invokeMethod<dynamic>('setCeiling', {'value': saved.ceiling});
      setState(() {
        maximum = saved.hrMax;
        ceiling = saved.ceiling > 0 ? saved.ceiling : null;
      });
    } catch (e) {
      if (mounted) _notice(e.toString());
    }
    await _poll();
  }

  Future<void> _openReadiness() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ReadinessScreen()),
    );
    if (mounted) setState(() => cautionConfirmed = false);
  }

  Future<void> _importPolarFlow() async {
    final hrMax = maximum;
    if (hrMax == null) {
      _notice(SovereignPolarCopy.importNeedHrMax);
      await _editHrSettings();
      if (maximum == null || !mounted) return;
    }
    final activeMax = maximum!;
    try {
      final res = await FilePicker.platform.pickFiles(withData: true);
      if (res == null || res.files.isEmpty || !mounted) return;
      final picked = res.files.single;
      var bytes = picked.bytes;
      if (bytes == null && picked.path != null) {
        final file = File(picked.path!);
        if (await file.length() > polarFlowImportMaxBytes) {
          if (mounted) _notice(SovereignPolarCopy.importFailed);
          return;
        }
        bytes = await file.readAsBytes();
      }
      if (bytes == null || bytes.length > polarFlowImportMaxBytes) {
        if (mounted) _notice(SovereignPolarCopy.importFailed);
        return;
      }
      final text = utf8.decode(bytes, allowMalformed: true);
      final parsed = parsePolarFlowExport(
        text,
        hrMax: activeMax,
        fallbackSport: sport,
      );
      if (parsed == null) {
        if (mounted) _notice(SovereignPolarCopy.importFailed);
        return;
      }
      fit.saveAerobicLog(parsed.log);
      if (mounted) {
        setState(() => latest = parsed.log);
        _notice(
          SovereignPolarCopy.importSuccess(
            parsed.format.toUpperCase(),
            (parsed.log.seconds / 60).round(),
            parsed.sampleCount,
          ),
        );
      }
    } catch (_) {
      if (mounted) _notice(SovereignPolarCopy.importFailed);
    }
  }

  void _startTimerOnly() {
    if (!foreground || symptoms || !_gps.canStart) return;
    if (plan == Protocol.monitor) return;
    _gps.startSegment();
    unawaited(ScreenAwake.keepOn(true));
    final ts = _TimerOnlySession(plan, dose, sport, resistance: indoor ? resistance : null);
    setState(() {
      timerSession = ts;
      timer.cancel();
      timer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_poll()));
      last = 0;
    });
    _say(_stage(ts.phase.stage));
  }

  void _toggleTimerPause() {
    final ts = timerSession;
    if (ts == null || (ts.paused && (!foreground || !_gps.canStart))) return;
    setState(() {
      ts.paused = !ts.paused;
      if (ts.paused) {
        _gps.pause();
        _releaseScreen();
        _say(_p('Pauză', 'Paused'));
      } else {
        _gps.startSegment();
        unawaited(ScreenAwake.keepOn(true));
        timer.cancel();
        timer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_poll()));
        last = 0;
        _say(_stage(ts.phase.stage));
      }
    });
  }

  void _stopTimerOnly() {
    _gps.stop();
    _releaseScreen();
    unawaited(_native('silenceCoach'));
    setState(() => timerSession = null);
  }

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
    final max = data?['hrMax'], limit = data?['ceiling'];
    sensorState = data?['state']?.toString();
    btPermission = data?['permission'] != false;
    btEnabled = data?['enabled'] != false;
    hasLastDevice = data?['hasLastDevice'] == true;
    lastDeviceName = data?['lastDeviceName']?.toString();
    final rawDevices = data?['devices'];
    if (rawDevices is List) {
      scannedDevices = [
        for (final item in rawDevices)
          if (item is Map && item['id'] != null)
            {
              'id': item['id'].toString(),
              'name': (item['name'] ?? 'Polar').toString(),
            },
      ];
    }
    _pulse.updateStatus(data);
    maximum = max is int && max >= 100 && max <= 250 ? max : null;
    ceiling = limit is int && limit > 0 ? limit : null;

    final ts = timerSession;
    if (ts != null && !ts.paused) {
      final now = timer.tick;
      final before = ts.index;
      while (last < now && !ts.done) {
        last++;
        ts.tick();
        if (before != ts.index) break;
      }
      if (ts.done) {
        _releaseScreen();
        final distance = _gps.enabled ? ' · GPS ${_distance(_gps.meters, _gps.partial)}' : '';
        _gps.stop();
        setState(() => timerSession = null);
        _say(SovereignPolarCopy.timerOnlyComplete);
        _notice('${SovereignPolarCopy.timerOnlyComplete}$distance');
        return;
      } else if (before != ts.index) {
        _say(_stage(ts.phase.stage));
      }
    }

    final s = session;
    if (s != null && running) {
      final now = timer.tick;
      final warning = _warning();
      if (warning != null || now - last > 2) {
        _pause(warning ?? lost);
      } else {
        final before = s.index, extra = s.extra;
        final threshold = s.recoveryLimit;
        while (last < now && !s.done) {
          last++;
          s.tick(bpm!);
          liveTrace.add(bpm!);
          if (liveTrace.length > 120) liveTrace.removeAt(0);
          if (before != s.index) break;
        }
        if (s.done) {
          _finish(s);
          return;
        } else if (s.monitoring) {
          if (now - lastSpeech >= 12 && HeartZones.zone(bpm!, s.maxHr) != lastZone) {
            _announce(s, bpm!, Cue.hold);
          }
        } else if (before != s.index && extra == 90 && bpm! > threshold) {
          waitingFor = threshold;
          _pause(_p('Mai ai nevoie de recuperare. Reia manual când ești pregătit.', 'More recovery needed. Resume manually when ready.'));
        } else {
          final cue = s.cue(bpm!, cautious: tired);
          // Don't leave the runner following an increase cue once back on target.
          final urgent = cue == Cue.ease || (lastCue == Cue.build && cue == Cue.hold);
          if (before != s.index || (cue != lastCue && (urgent || now - lastSpeech >= 12))) {
            _announce(s, bpm!, cue);
          }
        }
      }
    }
    setState(() {});
  }

  void _start() {
    if (!foreground || !_gps.canStart || _warning() != null) return;
    _gps.startSegment();
    unawaited(ScreenAwake.keepOn(true));
    final freshStart = session == null;
    final s = session ?? AerobicSession(plan, dose, maximum!, ceiling, fit.readinessFor(DateTime.now())?.restingBpm,
        sport: sport, resistance: indoor ? resistance : null);
    setState(() {
      if (freshStart) {
        liveTrace.clear();
        if (bpm != null) liveTrace.add(bpm!);
      }
      if (s.monitoring && paused) s.interrupt();
      session = s;
      timerSession = null;
      waitingFor = null;
      timer.cancel();
      timer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_poll()));
      last = 0;
      paused = false;
    });
    _announce(s, bpm!, s.cue(bpm!, cautious: tired));
  }

  void _stop() {
    _gps.stop();
    _releaseScreen();
    unawaited(_native('silenceCoach'));
    setState(() {
      session = null;
      paused = false;
      waitingFor = null;
      liveTrace.clear();
    });
  }

  void _finish(AerobicSession s) {
    if (session != s || s.work == 0 || (!s.monitoring && !s.done)) return;
    _releaseScreen();
    final entry = s.report(DateTime.now(),
        distanceMeters: _gps.enabled ? _gps.meters : null, distancePartial: _gps.partial);
    _gps.stop();
    setState(() {
      session = null;
      paused = false;
      waitingFor = null;
      liveTrace.clear();
      latest = entry;
    });
    fit.saveAerobicLog(entry);
    unawaited(_rate(s, entry));
    _say(_p('Sesiune terminată.', 'Session complete.'));
    _notice(_p('Raport salvat în istoric.', 'Report saved to history.'));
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
    final rated = finished.report(entry.at, rpe: rating,
        distanceMeters: entry.cardio?.distanceMeters, distancePartial: entry.cardio!.distancePartial);
    if (fit.rateAerobicLog(entry, rated)) setState(() => latest = rated);
  }

  Widget _summary(AerobicLog entry) {
    final c = entry.cardio!;
    final monitor = entry.name == Protocol.monitor.name;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${_sport(c.sport)} · ${_name(Protocol.values.byName(entry.name))} · ${_time(entry.seconds)}'),
      if (c.distanceMeters != null)
        Text('${_p("Distanță GPS", "GPS distance")} · ${_distance(c.distanceMeters!, c.distancePartial)}'),
      Text('${_p('Puls în efort · mediu / maxim', 'Work HR · average / peak')}  ${c.average} / ${c.peak} bpm'),
      if (monitor)
        Text('${_p("Timp în Z2", "Time in Z2")} · ${_time(c.inTarget)}')
      else ...[
        Text('${_p("În țintă / efort total", "In target / total work")}  ${_time(c.inTarget)} / ${_time(c.work)}'),
        Text('${_p("Peste țintă", "Above target")}  ${_time(c.above)}'),
        if (c.recovery > 0) Text('${_p("Recuperare activă", "Active recovery")}  ${_time(c.recovery)} (+${c.extension} s)'),
        Text('${_p("Scădere la 60 / 120 s", "Drop at 60 / 120 s")}  ${entry.first ?? "—"} / ${entry.second ?? "—"} bpm'),
      ],
      if (c.resting != null) Text('${_p('Puls de repaus', 'Resting pulse')}  ${c.resting} bpm'),
      if (c.resistance != null) Text('${_p('Rezistență planificată', 'Planned resistance')} · ${c.resistance}'),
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

  String get _gpsLabel => switch (_gps.state) {
    GpsState.searching => _p('Se caută sateliții GPS…', 'Searching for GPS satellites…'),
    GpsState.ready => _p('GPS pregătit', 'GPS ready'),
    GpsState.weak => _p('Semnal GPS slab', 'Weak GPS signal'),
    GpsState.lost => _p('Semnal GPS pierdut', 'GPS signal lost'),
    GpsState.permission => _p('Este necesară localizarea precisă', 'Precise location required'),
    GpsState.disabled => _p('Localizarea telefonului este oprită', 'Phone location is off'),
    GpsState.unavailable => _p('GPS indisponibil', 'GPS unavailable'),
  };

  Widget _gpsStatus({bool live = false}) {
    final gc = sovereignColors(context);
    final ready = _gps.ready;
    final tone = ready ? gc.sage : gc.warn;
    final permission = _gps.state == GpsState.permission;
    final settings = permission || _gps.state == GpsState.disabled;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: tone.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        if (live) ...[
          Text(_p('Distanță GPS', 'GPS distance'), style: TextStyle(color: gc.textSecondary)),
          Text(_distance(_gps.meters, false), style: sovereignNumStyle(34, color: gc.text)),
        ],
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(ready ? Icons.gps_fixed : Icons.gps_not_fixed, color: tone, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Semantics(liveRegion: true, child: Text(_gpsLabel,
              style: TextStyle(color: tone, fontWeight: FontWeight.w800)))),
        ]),
        if (ready)
          Text([
            '±${_gps.accuracy} m',
            if (_gps.satellites != null) '${_gps.satellites} ${_p("sateliți utilizați", "satellites used")}',
          ].join(' · ')),
        if (live && _gps.partial)
          Text(_p('Distanță parțială. Se numără doar segmentele cu semnal bun.',
              'Partial distance. Only segments with a good signal count.'), textAlign: TextAlign.center),
        if (!ready && !settings && _gps.state != GpsState.unavailable)
          Text(_p('Ieși sub cer liber și așteaptă o precizie de 15 m sau mai bună.',
              'Move into open sky and wait for accuracy of 15 m or better.'), textAlign: TextAlign.center),
        if (settings || !ready)
          Wrap(alignment: WrapAlignment.center, children: [
            if (permission)
              OutlinedButton(onPressed: _gps.requestPermission, child: Text(_p('Permite localizarea', 'Allow location'))),
            if (settings)
              TextButton(onPressed: _gps.settings, child: Text(_p('Deschide setările', 'Open settings')))
            else
              TextButton(onPressed: _gps.watch, child: Text(_p('Reîncearcă GPS', 'Retry GPS'))),
          ]),
      ]),
    );
  }

  Widget _setup() {
    return _card([
      _title(_p('Activitate', 'Activity')),
      Wrap(spacing: 8, children: [
        for (final mode in Sport.values) ChoiceChip(label: Text(_sport(mode)), selected: sport == mode,
            onSelected: (selected) {
              if (!selected) return;
              if (sport != mode) {
                final keepGps = _gps.enabled && mode.outdoor;
                _gps.stop();
                if (keepGps || mode == Sport.bike) _gps.enable(mode);
              }
              setState(() {
                sport = mode;
                manualDose = null;
                if (mode == Sport.jumpRope || mode == Sport.rowing || mode == Sport.airBike) {
                  plan = Protocol.monitor;
                  level = 0;
                } else if (indoor || plan == Protocol.monitor) {
                  plan = Protocol.steady;
                  level = 0;
                }
              });
            }),
      ]),
      if (sport.outdoor) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(_p('Exterior · GPS', 'Outdoors · GPS')),
          subtitle: Text(_gps.enabled
              ? _p('Se salvează distanța, fără traseu. Ține telefonul la tine.',
                  'Only distance is saved. Carry your phone with you.')
              : _p('Activează pentru distanță în aer liber. Lasă oprit pentru interior.',
                  'Enable to measure distance outside. Leave off indoors.')),
          value: _gps.enabled,
          onChanged: (enabled) {
            if (enabled) {
              _gps.enable(sport);
            } else {
              setState(_gps.stop);
            }
          },
        ),
        if (_gps.enabled) _gpsStatus(),
      ],
      if (indoor) ...[
        Text(_p('Reglează manual rezistența. Treapta se salvează în raport.',
            'Adjust resistance manually. The planned level is saved in your report.')),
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
      if (plan == Protocol.monitor) ...[
        Text(_p('Măsurarea începe imediat. Pentru a încheia, apasă Pauză și apoi Încheie și salvează. La două ore, sesiunea se salvează automat.',
            'Tracking starts immediately. Tap Pause, then Finish and save. The session saves automatically after two hours.')),
        Text(_p('Polar măsoară pulsul. Numărul de sărituri, cadența și puterea necesită date separate.',
            'Polar measures heart rate. Jump count, cadence and power require separate data.')),
      ] else ..._programSettings(),
      if (tired) Text(_p('Verifică starea de azi. Evită efortul intens.', 'Review today’s check-in. Avoid hard efforts.')),
      Text(_p('Alege un efort potrivit pregătirii tale. Oprește-te dacă apar simptome. Ține ecranul deschis.',
          'Choose an effort suited to your fitness. Stop if symptoms occur. Keep this screen open.')),
    ]);
  }

  List<Widget> _programSettings() {
    final phases = blocks(plan, dose);
    final minutes = plan == Protocol.steady;
    final target = maximum == null ? null : workTarget(plan, maximum!, ceiling);
    final work = phases[1].seconds;
    final total = phases.fold<int>(0, (a, b) => a + b.seconds);
    return [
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
      if (phases.length > 3) Text('${_p('Pauză activă', 'Active recovery')} · ${_time(phases[2].seconds)}'),
      if (target != null && target.high >= target.low)
        _title('${_p("Țintă de efort", "Work target")} · ${target.low}–${target.high} bpm'),
      Text(minutes
          ? _p('Zona 2 începe la 60% din HRmax și se termină înainte de 70%.',
              'Zone 2 starts at 60% of HRmax and ends just below 70%.')
          : '${plan == Protocol.four ? "85–95%" : "75–85%"} HRmax'),
      if (target != null && target.high >= target.low && target.high < workTarget(plan, maximum!, null).high)
        Text(_p('Interval redus pentru a rămâne sub pragul personal.',
            'Target reduced to stay below your personal ceiling.')),
      if (!minutes) Text(_p('Pauzele se pot prelungi cu 30–90 s în funcție de puls. Nu forța atingerea țintei la intervale scurte.',
          'Recovery may extend by 30–90 s based on pulse. Do not chase the target in short intervals.')),
      if (minutes) Text(_p('Alege un ritm la care poți conversa. Pentru controlul greutății contează consecvența și balanța energetică.',
          'Choose a conversational pace. Consistency and energy balance matter for weight management.')),
      _suggestion(),
    ];
  }

  Widget _meter(AerobicSession s, int pulse) {
    final gc = sovereignColors(context);
    // The middle half represents the target. Boundaries lie half a beat
    // outside the inclusive limits, even for a single-bpm target.
    final width = s.high - s.low + 1;
    final x = ((pulse - s.low + 0.5) / width - 0.5).clamp(-1.0, 1.0);
    return ExcludeSemantics(child: SizedBox(height: 22, child: Stack(
      alignment: Alignment.center,
      children: [
        ClipRRect(borderRadius: BorderRadius.circular(5), child: Row(children: [
          Expanded(child: Container(height: 9, color: gc.info.withValues(alpha: 0.5))),
          Expanded(flex: 2, child: Container(height: 9, color: gc.sage)),
          Expanded(child: Container(height: 9, color: gc.warn.withValues(alpha: 0.6))),
        ])),
        Align(alignment: Alignment(x, 0), child: Container(
          width: 10, height: 22,
          decoration: BoxDecoration(color: gc.text, borderRadius: BorderRadius.circular(6),
              border: Border.all(width: 2, color: gc.bgRaised)),
        )),
      ],
    )));
  }

  Widget _live(AerobicSession s, String? warning) {
    final gc = sovereignColors(context);
    final pulse = bpm;
    final work = s.phase.stage == Stage.work;
    final steady = s.plan == Protocol.steady;
    final monitor = s.monitoring;
    final active = running && warning == null && pulse != null;
    final zone = pulse == null ? null : HeartZones.zone(pulse, s.maxHr);
    final inWork = active && work && !monitor;
    final above = active && !monitor && pulse > s.high;
    final below = inWork && pulse < s.low;
    final color = warning != null ? gc.danger : !active ? gc.textSecondary
        : monitor ? (zone! <= 1 ? gc.info : zone == 2 ? gc.sage : gc.warn)
        : above ? gc.warn : below || !work ? gc.info : gc.sage;
    final status = !active ? _p('În pauză', 'Paused')
        : monitor ? _zoneName(zone!)
        : work ? _position(s, pulse)
        : above ? _p('Redu efortul', 'Ease off') : _p('Efort ușor', 'Easy effort');
    final message = warning ?? (!active
        ? _p('Reia când ești pregătit.', 'Resume when ready.')
        : _guidance(s, s.cue(pulse, cautious: tired)));
    final round = !monitor && !steady && s.phase.round != 0 ? ' ${s.phase.round}/$dose' : '';
    final canRetry = !running && sensorState == 'idle';
    Widget metric(String label, String value) => Expanded(child: Column(children: [
      Text(label, textAlign: TextAlign.center, style: TextStyle(color: gc.textSecondary)),
      FittedBox(fit: BoxFit.scaleDown, child: Text(value,
          style: sovereignNumStyle(34, color: gc.text))),
    ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SovereignCard(child: Column(children: [
        Row(children: [
          Expanded(child: Text(monitor ? _name(s.plan) : '${_name(s.plan)} · ${_stage(s.phase.stage)}$round',
              style: const TextStyle(fontWeight: FontWeight.w800))),
          Icon(Icons.monitor_heart_outlined, size: 20, color: pulse == null ? gc.textSecondary : gc.sage),
          const SizedBox(width: 6),
          Text(_p('Puls Polar', 'Polar HR'), style: TextStyle(color: gc.textSecondary)),
        ]),
        const SizedBox(height: 10),
        FittedBox(fit: BoxFit.scaleDown, child: Row(children: [
          Text('${pulse ?? "—"}', style: sovereignNumStyle(88, weight: FontWeight.w900, color: gc.text)),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('bpm', style: TextStyle(color: gc.textSecondary, fontSize: 17)),
            if (pulse != null)
              Text(monitor ? '${(pulse * 100 ~/ s.maxHr)}% HRmax' : 'Z$zone',
                  style: sovereignNumStyle(monitor ? 18 : 24, color: gc.text)),
          ]),
        ])),
        if (_gps.enabled) _gpsStatus(live: true),
        if (inWork) ...[
          _meter(s, pulse),
          const SizedBox(height: 6),
          Text('${_p("Țintă", "Target")} · ${s.low}–${s.high} bpm',
              style: sovereignNumStyle(18, color: gc.text)),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          width: double.infinity,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Text(status, textAlign: TextAlign.center,
                style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(message, textAlign: TextAlign.center,
                style: TextStyle(color: gc.text, fontSize: 18, fontWeight: FontWeight.w600)),
            if (canRetry)
              OutlinedButton.icon(onPressed: reconnecting ? null : _reconnect,
                  icon: const Icon(Icons.bluetooth_searching),
                  label: Text(_p('Reconectează Polar', 'Reconnect Polar'))),
          ]),
        ),
      ])),
      const SizedBox(height: 12),
      SovereignCard(child: Column(children: [
        Row(children: [
          if (monitor) metric(_p('Durată activă', 'Active time'), _time(s.work))
          else metric(_p('Rămas din etapă', 'Phase time left'), _time(s.remaining)),
          if (s.work > 0 || work) ...[
            SizedBox(height: 42, child: VerticalDivider(color: gc.border)),
            if (monitor) metric(_p('Timp în Z2', 'Time in Z2'), _time(s.zones[2]))
            else metric(_p('Timp în țintă', 'Time on target'), _time(s.target)),
          ],
        ]),
        if (monitor || s.work > 0) ...[
          const SizedBox(height: 10),
          Row(children: [
            metric(monitor ? _p('Puls mediu', 'Average HR') : _p('Mediu în efort', 'Work avg HR'),
                '${s.averageBpm ?? "—"}'),
            SizedBox(height: 42, child: VerticalDivider(color: gc.border)),
            metric(monitor ? _p('Puls maxim', 'Peak HR') : _p('Maxim în efort', 'Work peak HR'),
                s.work == 0 ? '—' : '${s.peak}'),
          ]),
        ],
        if (monitor) ...[
          Divider(height: 24, color: gc.border),
          Row(children: [
            for (var i = 0; i < s.zones.length; i++)
              Expanded(child: Column(children: [
                Text('Z$i', style: TextStyle(color: active && zone == i
                    ? color : gc.textSecondary, fontWeight: FontWeight.w800)),
                FittedBox(fit: BoxFit.scaleDown, child: Text(_time(s.zones[i]),
                    style: sovereignNumStyle(15, color: gc.text))),
              ])),
          ]),
        ] else ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(value: s.elapsed / (s.phase.seconds + s.extra),
              minHeight: 6, borderRadius: BorderRadius.circular(4),
              backgroundColor: gc.mutedFill, color: gc.accent),
        ],
        if (s.extra > 0) Text('+ ${s.extra} s · ${_stage(Stage.recover)}'),
        if (indoor && work && s.resistance != null) ...[
          const SizedBox(height: 12),
          Text('${_p("Rezistență planificată", "Planned resistance")} · ${s.resistance}'),
        ],
      ])),
      const SizedBox(height: 14),
      Text('HRmax ${s.maxHr}   ·   ${_p("Prag de alertă", "Ceiling")} ${s.ceiling ?? "—"}',
          style: TextStyle(color: gc.textSecondary), textAlign: TextAlign.center),
      if (liveTrace.length >= 2) ...[
        const SizedBox(height: 12),
        SovereignCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                SovereignPolarCopy.liveSparklineLabel,
                style: TextStyle(color: gc.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 6),
              SovereignLiveHrSparkline(
                values: liveTrace,
                targetLow: monitor ? null : s.low,
                targetHigh: monitor ? null : s.high,
                ceiling: s.ceiling,
              ),
            ],
          ),
        ),
      ],
    ]);
  }

  Widget _timerLive(_TimerOnlySession ts) {
    final gc = sovereignColors(context);
    final round = ts.plan != Protocol.steady && ts.phase.round != 0 ? ' ${ts.phase.round}/${ts.dose}' : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SovereignCard(
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_name(ts.plan)} · ${_stage(ts.phase.stage)}$round',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                SovereignBadge(
                  text: SovereignPolarCopy.timerOnlyBadge,
                  color: gc.info,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              _time(ts.remaining),
              style: sovereignNumStyle(76, weight: FontWeight.w900, color: gc.text),
            ),
            if (_gps.enabled) _gpsStatus(live: true),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: ts.elapsed / ts.phase.seconds,
              minHeight: 6,
              borderRadius: BorderRadius.circular(4),
              backgroundColor: gc.mutedFill,
              color: gc.accent,
            ),
            const SizedBox(height: 12),
            Text(
              ts.paused ? _p('În pauză', 'Paused') : _technique(ts.sport),
              textAlign: TextAlign.center,
              style: TextStyle(color: gc.textSecondary, fontSize: 15),
            ),
            if (ts.sport == Sport.indoorBike && ts.resistance != null) ...[
              const SizedBox(height: 8),
              Text('${_p("Rezistență planificată", "Planned resistance")} · ${ts.resistance}'),
            ],
            const SizedBox(height: 10),
            Text(
              SovereignPolarCopy.timerOnlyNote,
              textAlign: TextAlign.center,
              style: TextStyle(color: gc.textTertiary, fontSize: 12),
            ),
          ],
        ),
      ),
    ]);
  }

  ({_Vo2Blocker kind, String text})? _diagnose() {
    final s = session;
    final limit = ceiling;
    final max = maximum;
    final pulse = bpm;
    if (s != null && max != null && (max != s.maxHr || limit != s.ceiling)) {
      return (kind: _Vo2Blocker.settingsChanged, text: settingsChanged);
    }
    if (pulse == null) {
      if (s != null) {
        if (sensorState == 'connecting' || sensorState == 'reconnecting') {
          return (
            kind: _Vo2Blocker.noSensor,
            text: _p('Se reconectează Polar…', 'Reconnecting Polar…'),
          );
        }
        return (kind: _Vo2Blocker.noSensor, text: lost);
      }
      if (!btPermission) {
        return (kind: _Vo2Blocker.noSensor, text: SovereignPolarCopy.allowBluetooth);
      }
      if (!btEnabled) {
        return (kind: _Vo2Blocker.noSensor, text: SovereignPolarCopy.enableBluetooth);
      }
      if (sensorState == 'connecting' || sensorState == 'reconnecting') {
        return (
          kind: _Vo2Blocker.noSensor,
          text: _p('Se reconectează Polar…', 'Reconnecting Polar…'),
        );
      }
      if (sensorState == 'connected') {
        return (kind: _Vo2Blocker.noSensor, text: SovereignPolarCopy.polarConnectedWaiting);
      }
      return (kind: _Vo2Blocker.noSensor, text: SovereignPolarCopy.polarNotConnected);
    }
    if (max == null) {
      return (kind: _Vo2Blocker.noHrMax, text: SovereignPolarCopy.missingHrMax);
    }
    if (limit != null && pulse >= limit) {
      return (
        kind: _Vo2Blocker.aboveCeiling,
        text: s != null ? alert : '$alert ($pulse ≥ $limit bpm)',
      );
    }
    if (symptoms) {
      return (kind: _Vo2Blocker.symptoms, text: SovereignPolarCopy.symptomsBlocked);
    }
    if (tired && !cautionConfirmed && plan != Protocol.steady && plan != Protocol.monitor) {
      return (kind: _Vo2Blocker.cautious, text: SovereignPolarCopy.cautiousCheckinNotice);
    }
    final target = workTarget(plan, max, limit);
    if (plan != Protocol.monitor && target.high < target.low) {
      final raw = workTarget(plan, max, null);
      return (
        kind: _Vo2Blocker.ceilingConflict,
        text: SovereignPolarCopy.ceilingConflictDetail(raw.low, raw.high, limit ?? 0),
      );
    }
    if (waitingFor != null && pulse > waitingFor!) {
      return (
        kind: _Vo2Blocker.waitingRecovery,
        text: _p('Așteaptă până la cel mult $waitingFor bpm.', 'Wait until at or below $waitingFor bpm.'),
      );
    }
    return null;
  }

  String? _warning() => _diagnose()?.text;

  Widget _blockerCard(({_Vo2Blocker kind, String text}) diag) {
    final gc = sovereignColors(context);
    final isDanger = diag.kind == _Vo2Blocker.symptoms || diag.kind == _Vo2Blocker.aboveCeiling;
    final tone = isDanger ? gc.danger : gc.warn;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tone.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 20, color: tone),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  diag.text,
                  style: TextStyle(color: gc.text, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (diag.kind == _Vo2Blocker.noSensor) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (!btPermission)
                  OutlinedButton.icon(
                    onPressed: _requestPermission,
                    icon: const Icon(Icons.bluetooth_rounded),
                    label: Text(SovereignPolarCopy.allowBluetooth),
                  ),
                if (btPermission && btEnabled && hasLastDevice && sensorState == 'idle')
                  OutlinedButton.icon(
                    onPressed: reconnecting ? null : _reconnect,
                    icon: const Icon(Icons.bluetooth_connected_rounded),
                    label: Text(_p('Reconectează Polar', 'Reconnect Polar')),
                  ),
                if (btPermission && btEnabled && sensorState != 'connected')
                  OutlinedButton.icon(
                    onPressed: reconnecting ? null : _scanSensors,
                    icon: const Icon(Icons.bluetooth_searching_rounded),
                    label: Text(SovereignPolarCopy.scanSensors),
                  ),
              ],
            ),
            if (sensorState != 'connected' && scannedDevices.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final d in scannedDevices)
                    ActionChip(
                      avatar: const Icon(Icons.sensors_rounded, size: 16),
                      label: Text(d['name'] ?? 'Polar'),
                      onPressed: reconnecting ? null : () => _connectSensor(d['id']!),
                    ),
                ],
              ),
            ],
          ],
          if (diag.kind == _Vo2Blocker.noHrMax ||
              diag.kind == _Vo2Blocker.ceilingConflict ||
              diag.kind == _Vo2Blocker.aboveCeiling) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _editHrSettings,
              icon: const Icon(Icons.tune_rounded),
              label: Text(
                diag.kind == _Vo2Blocker.noHrMax
                    ? SovereignPolarCopy.setHrMaxAction
                    : SovereignPolarCopy.adjustCeilingAction,
              ),
            ),
          ],
          if (diag.kind == _Vo2Blocker.symptoms) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _openReadiness,
              icon: const Icon(Icons.battery_charging_full_rounded),
              label: Text(SovereignPolarCopy.openReadinessAction),
            ),
          ],
          if (diag.kind == _Vo2Blocker.cautious) ...[
            const SizedBox(height: 4),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: cautionConfirmed,
              title: Text(SovereignPolarCopy.confirmCautionToggle),
              onChanged: (v) => setState(() => cautionConfirmed = v == true),
            ),
            OutlinedButton.icon(
              onPressed: _openReadiness,
              icon: const Icon(Icons.battery_charging_full_rounded),
              label: Text(SovereignPolarCopy.openReadinessAction),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    final ts = timerSession;
    final limit = ceiling;
    final max = maximum;
    final pulse = bpm;
    final diag = _diagnose();
    final warning = diag?.text;
    final activeAny = s != null || ts != null;
    final canStartTimerOnly = s == null &&
        ts == null &&
        pulse == null &&
        plan != Protocol.monitor &&
        !symptoms &&
        !(tired && !cautionConfirmed && plan != Protocol.steady);
    return PopScope(
      canPop: !activeAny,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && running) setState(() => _pause(_p('Pauză', 'Paused'), manual: true));
        if (!popped && ts != null && !ts.paused) _toggleTimerPause();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(!activeAny ? vo2CoachTitle : _sport(sport)),
          actions: [
            if (activeAny) IconButton(
              tooltip: _p('Voce offline', 'Offline voice'),
              isSelected: voice,
              onPressed: preparing ? null : () => _toggle(!voice),
              icon: const Icon(Icons.volume_off_outlined),
              selectedIcon: const Icon(Icons.volume_up_rounded),
            ),
          ],
        ),
        bottomNavigationBar: !activeAny ? null : SafeArea(
          minimum: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: s != null
              ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (!running && s.monitoring)
                    OutlinedButton.icon(onPressed: s.work > 0 ? () => _finish(s) : null,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(_p('Încheie și salvează', 'Finish and save'))),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 56),
                        disabledForegroundColor: sovereignColors(context).textSecondary),
                    onPressed: running ? () => setState(() => _pause(_p('Pauză', 'Paused'), manual: true))
                        : warning == null && _gps.canStart ? _start : null,
                    icon: Icon(running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    label: Text(running ? _p('Pauză', 'Pause') : _p('Reia', 'Resume'),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                ])
              : FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  onPressed: !ts!.paused || _gps.canStart ? _toggleTimerPause : null,
                  icon: Icon(ts.paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                  label: Text(ts.paused ? _p('Reia', 'Resume') : _p('Pauză', 'Pause'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ),
        ),
        body: ListView(key: ValueKey(activeAny), padding: const EdgeInsets.all(12), children: [
          if (s != null) ...[
            _live(s, warning),
            if (!running)
              TextButton(onPressed: _stop, child: Text(_p('Oprește fără salvare', 'Stop without saving'))),
          ] else if (ts != null) ...[
            _timerLive(ts),
            TextButton(onPressed: _stopTimerOnly, child: Text(_p('Oprește fără salvare', 'Stop without saving'))),
          ] else ...[
            _card([
              _title('Polar  ·  ${pulse ?? "—"} bpm  ${pulse != null && max != null ? "Z${HeartZones.zone(pulse, max)}" : ""}'),
              Row(
                children: [
                  Expanded(child: Text('HRmax ${max ?? "—"}   ·   ${_p("Prag", "Ceiling")} ${limit ?? "—"}')),
                  IconButton(
                    tooltip: SovereignPolarCopy.setHrMaxAction,
                    onPressed: _editHrSettings,
                    icon: const Icon(Icons.tune_rounded),
                  ),
                ],
              ),
              if (warning != null) Text(warning),
            ]),
            if (latest != null) _card([_title(_p('Ultima sesiune', 'Latest session')), _summary(latest!)]),
            _setup(),
            SwitchListTile(title: Text(_p('Voce offline', 'Offline voice')), value: voice, onChanged: preparing ? null : _toggle),
            if (diag != null) _blockerCard(diag),
            if (_gps.enabled)
              Center(child: Text(_gps.ready ? _gpsLabel : _p(
                  'Începe după confirmarea GPS. Verifică semnalul la Activitate.',
                  'Wait for GPS before starting. Check the signal under Activity.'))),
            FilledButton(onPressed: warning == null && _gps.canStart ? _start : null, child: Text(_p('Începe', 'Start'))),
            if (canStartTimerOnly)
              OutlinedButton.icon(
                onPressed: _gps.canStart ? _startTimerOnly : null,
                icon: const Icon(Icons.timer_outlined),
                label: Text(SovereignPolarCopy.startTimerOnly),
              ),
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
    final gc = sovereignColors(context);
    final logs = fit.aerobicLogs;
    final now = DateTime.now();
    final load = CardioLoadSummary.compute(logs, now);
    final loadColor = switch (load.status) {
      CardioLoadStatus.productive => gc.sage,
      CardioLoadStatus.overreaching => gc.danger,
      CardioLoadStatus.detraining => gc.warn,
      CardioLoadStatus.maintaining => gc.info,
      CardioLoadStatus.insufficient => gc.textSecondary,
    };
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
      Row(
        children: [
          Expanded(child: _title(SovereignPolarCopy.cardioLoadTitle)),
          SovereignBadge(
            text: SovereignPolarCopy.cardioLoadStatusLabel(load.status.name),
            color: loadColor,
          ),
        ],
      ),
      Text(
        SovereignPolarCopy.cardioLoadMetrics(
          strain: load.strain7d,
          tolerance: load.tolerance28d,
          total7d: load.totalTrimp7d,
          ratio: load.ratio,
        ),
      ),
      if (load.sessions28d > 0)
        SovereignMiniBarStrip(values: load.dailyLoads14d, color: loadColor),
      Text(
        SovereignPolarCopy.cardioLoadHelp,
        style: TextStyle(color: gc.textSecondary, fontSize: 12),
      ),
      const Divider(),
      _title('${_sport(sport)} · ${_p("ultimele 7 zile", "last 7 days")}'),
      Text('${weekly.length} ${_p("sesiuni", "sessions")} · Z2 ${_time(zoneTwo)}'),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          if (logs.any((r) => r.cardio != null))
            OutlinedButton.icon(onPressed: _export, icon: const Icon(Icons.share_outlined),
                label: Text(_p('Export cardio · JSON', 'Export cardio · JSON'))),
          OutlinedButton.icon(
            onPressed: _importPolarFlow,
            icon: const Icon(Icons.file_upload_outlined),
            label: Text(SovereignPolarCopy.importPolarFlow),
          ),
        ],
      ),
      _title(_p('Progres · minute înregistrate', 'Progress · recorded minutes')),
      Text('${_p('Ultimele 7 zile', 'Last 7 days')} · ${minutes(0,7)} vs ${minutes(7,14)}'),
      Text('${_p('Ultimele 30 de zile', 'Last 30 days')} · ${minutes(0,30)} vs ${minutes(30,60)}'),
      Text(_p('Comparație cu perioada precedentă. Valori doar din Coach.', 'Compared with the preceding period. Coach sessions only.')),
      if (tests.isNotEmpty) _title('VO₂max ≈ ${number(tests.first.score!)} mL/kg/min'),
      if (tests.length >= 2) Text('Δ Rockport  ${number(tests.first.score! - tests[1].score!)} mL/kg/min'),
      _title(_p('Istoric local', 'Local history')),
      if (logs.isEmpty) Text(_p('Nicio sesiune finalizată.', 'No completed sessions.')),
      for (final r in logs.take(visible)) ExpansionTile(
        key: ObjectKey(r),
        title: Text(r.score == null ? _name(Protocol.values.byName(r.name)) : 'Rockport ≈ ${number(r.score!)} mL/kg/min'),
        subtitle: Text(
          '${r.cardio == null ? "" : "${_sport(r.cardio!.sport)} · "}${MaterialLocalizations.of(context).formatShortDate(r.at)}${r.score == null && r.seconds > 0 ? " · ${SovereignPolarCopy.trimpBadge(edwardsTrimp(r.zones))}" : ""}',
        ),
        children: [
          if (r.cardio != null) _summary(r),
          if (r.score == null) ...[
            if (r.seconds > 0) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: SovereignZoneBar(zones: r.zones, height: 8),
              ),
            ],
            if (r.name != Protocol.monitor.name)
              Text('${_time(r.seconds)} · ${r.rounds} ${_p("runde", "rounds")}'),
            Wrap(spacing: 12, children: [for (var i = 0; i < 6; i++) Text('Z$i  ${_time(r.zones[i])}')]),
            if (r.cardio == null) Text('${_p('Scădere puls la 60 / 120 s', 'Pulse drop at 60 / 120 s')} · ${r.first ?? "—"} / ${r.second ?? "—"} bpm'),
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

class _HrSettingsDialog extends StatefulWidget {
  const _HrSettingsDialog({
    required this.age,
    required this.estimate,
    required this.initialMax,
    required this.initialCeiling,
  });

  final int age;
  final int estimate;
  final int initialMax;
  final int? initialCeiling;

  @override
  State<_HrSettingsDialog> createState() => _HrSettingsDialogState();
}

class _HrSettingsDialogState extends State<_HrSettingsDialog> {
  late final TextEditingController _maxCtrl;
  late final TextEditingController _ceilCtrl;
  String? _err;

  @override
  void initState() {
    super.initState();
    _maxCtrl = TextEditingController(text: '${widget.initialMax}');
    _ceilCtrl = TextEditingController(text: widget.initialCeiling?.toString() ?? '');
  }

  @override
  void dispose() {
    _maxCtrl.dispose();
    _ceilCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(SovereignPolarCopy.hrSettingsDialogTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(SovereignPolarCopy.hrEstimateHint(widget.age, widget.estimate)),
            const SizedBox(height: 10),
            TextField(
              controller: _maxCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: SovereignPolarCopy.hrMaxCoachLabel),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ceilCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: _p(
                  'Prag personal de alertă (opțional, 80–250 bpm)',
                  'Personal alert ceiling (optional, 80–250 bpm)',
                ),
              ),
            ),
            if (_ceilCtrl.text.trim().isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _ceilCtrl.clear()),
                  child: Text(SovereignPolarCopy.clearCeilingAction),
                ),
              ),
            if (_err != null) ...[
              const SizedBox(height: 6),
              Text(_err!, style: TextStyle(color: sovereignColors(context).danger)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(SovereignPolarCopy.cancelAction),
          ),
          FilledButton(
            onPressed: () {
              final m = int.tryParse(_maxCtrl.text.trim());
              final cText = _ceilCtrl.text.trim();
              final c = cText.isEmpty ? 0 : int.tryParse(cText);
              if (m == null || m < 100 || m > 250) {
                setState(() => _err = _p('Introdu HRmax între 100 și 250 bpm.', 'Enter HRmax between 100 and 250 bpm.'));
                return;
              }
              if (c == null || (c != 0 && (c < 80 || c > 250))) {
                setState(() => _err = _p('Introdu prag 80–250 bpm sau lasă gol.', 'Enter ceiling 80–250 bpm or leave blank.'));
                return;
              }
              Navigator.pop(context, (hrMax: m, ceiling: c));
            },
            child: Text(SovereignPolarCopy.saveAction),
          ),
        ],
      );
}

