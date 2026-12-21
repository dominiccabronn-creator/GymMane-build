import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_copy.dart';
import '../models/biomarker_record.dart';
import '../models/daily_readiness.dart';
import '../services/file_share.dart';
import '../services/heart_zones.dart';
import '../state/fit_state.dart';
import '../theme/app_theme.dart';
import '../widgets/sovereign_ui.dart';

class SovereignHeartScreen extends StatefulWidget {
  const SovereignHeartScreen({super.key});
  @override
  State<SovereignHeartScreen> createState() => _SovereignHeartScreenState();
}

class _SovereignHeartScreenState extends State<SovereignHeartScreen>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('gymmane/sovereign-heart');
  Map<dynamic, dynamic> _status = {};
  List<dynamic> _history = [], _checkins = [];
  Timer? _timer;
  bool _busy = false, _polling = false;
  String? _message;
  final _sleep = TextEditingController(), _resting = TextEditingController();
  int _energy = 3;
  final _maxHr = TextEditingController();
  final _ceiling = TextEditingController();
  bool _settingsLoaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final today = fit.readinessFor(DateTime.now());
    if (today != null) {
      _energy = today.energy;
      if (today.sleepHours != null) {
        _sleep.text = today.sleepHours!.toStringAsFixed(1);
      }
      if (today.restingBpm != null) {
        _resting.text = '${today.restingBpm}';
      }
    }
    unawaited(_refresh(all: true));
    _startTimer();
  }

  void _startTimer() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      // The foreground coach polls the same BLE channel once per second.
      if (!_busy && ModalRoute.isCurrentOf(context) != false) unawaited(_refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _timer?.cancel();
      _timer = null;
    } else if (mounted) {
      _startTimer();
      unawaited(_refresh(all: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _maxHr.dispose();
    _ceiling.dispose();
    _sleep.dispose();
    _resting.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool all = false}) async {
    if (_polling) return;
    _polling = true;
    try {
      final status =
          await _channel.invokeMapMethod<dynamic, dynamic>('status') ?? {};
      final ended = _status['recording'] == true && status['recording'] != true;
      final history = all || ended
          ? await _channel.invokeListMethod<dynamic>('history') ?? []
          : _history;
      final checkins = all
          ? await _channel.invokeListMethod<dynamic>('checkins') ?? []
          : _checkins;
      if (mounted) {
        setState(() {
          _status = status;
          _history = history;
          _checkins = checkins;
          if (!_settingsLoaded) {
            _maxHr.text = status['hrMax']?.toString() ?? '';
            _ceiling.text = status['ceiling']?.toString() ?? '';
            _settingsLoaded = true;
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    } finally {
      _polling = false;
    }
  }

  Future<void> _action(String method, [Map<String, dynamic>? args]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _channel.invokeMethod<dynamic>(method, args);
      await _refresh(all: true);
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _date(dynamic value) {
    if (value is! num) return '—';
    return DateTime.fromMillisecondsSinceEpoch(value.toInt())
        .toLocal()
        .toString()
        .substring(0, 16);
  }

  Future<void> _export(dynamic id) async {
    try {
      final csv = await _channel.invokeMethod<String>('csv', {'id': id});
      if (csv == null || !mounted) return;
      await shareFile(
        'sovereign-heart-$id.csv',
        utf8Bytes(csv),
        mime: 'text/csv',
      );
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    }
  }

  Future<void> _exportEvents(dynamic id) async {
    try {
      final json = await _channel.invokeMethod<String>('events', {'id': id});
      if (json == null || !mounted) return;
      await shareFile(
        'sovereign-workout-events-$id.json',
        utf8Bytes(json),
        mime: 'application/json',
      );
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    }
  }

  int? get _hrMax {
    final value = int.tryParse(_maxHr.text);
    return value != null && value >= 100 && value <= 250 ? value : null;
  }

  Future<void> _zones(dynamic id) async {
    final maxHr = _hrMax;
    if (maxHr == null) {
      setState(() => _message = SovereignCopy.invalidHrmax);
      return;
    }
    try {
      final csv = await _channel.invokeMethod<String>('csv', {'id': id});
      if (csv == null || !mounted) return;
      final totals = HeartZones.durations(HeartZones.parseCsv(csv), maxHr);
      final total = totals.fold<int>(0, (a, b) => a + b);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(SovereignCopy.zoneDialog),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                SovereignCopy.zoneSummary(
                  maxHr,
                  (total / 60000).toStringAsFixed(1),
                ),
              ),
              for (var i = 0; i < totals.length; i++)
                ListTile(
                  dense: true,
                  title: Text(
                    i == 0 ? SovereignCopy.underZone : '${SovereignCopy.zone}$i',
                  ),
                  trailing: Text(
                    '${(totals[i] / 60000).toStringAsFixed(1)} min',
                  ),
                ),
              Text(SovereignCopy.zoneGap),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(SovereignCopy.close),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    }
  }

  Future<void> _delete(String method, dynamic id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(SovereignCopy.deleteTitle),
        content: Text(SovereignCopy.deleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(SovereignCopy.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(SovereignCopy.delete),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _action(method, {'id': id});
  }

  Future<void> _startStream(int type) async {
    if (type == 3) {
      final allow = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(SovereignCopy.ppiTitle),
          content: Text(SovereignCopy.ppiPrompt),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(SovereignCopy.cancel)),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(SovereignCopy.startCapture)),
          ],
        ),
      );
      if (!mounted || allow != true || fit.session?.complete == false) return;
    }
    await _action('startStream', {'type': type});
  }

  Future<void> _exportStream(String kind) async {
    try {
      final csv = await _channel.invokeMethod<String>('exportStream');
      if (csv != null && mounted) {
        await shareFile('polar-$kind.csv', utf8Bytes(csv), mime: 'text/csv');
      }
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    }
  }

  Future<void> _captureResting() async {
    try {
      final status = await _channel.invokeMapMethod<dynamic, dynamic>('status');
      if (!mounted) return;
      final bpm = status?['bpm'];
      if (status?['state'] == 'connected' && bpm is int) {
        setState(() => _resting.text = bpm.toString());
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(SovereignCopy.signalMissing)));
      }
    } on PlatformException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message ?? error.code)));
    }
  }

  Future<void> _saveCheckin() async {
    final sleep = double.tryParse(_sleep.text.replaceAll(',', '.'));
    final resting =
        _resting.text.trim().isEmpty ? null : int.tryParse(_resting.text);
    if (sleep == null ||
        !sleep.isFinite ||
        sleep < 0 ||
        sleep > 24 ||
        (_resting.text.trim().isNotEmpty &&
            (resting == null || resting < 20 || resting > 250))) {
      setState(() => _message = SovereignCopy.invalidCheckin);
      return;
    }
    final now = DateTime.now();
    final dayKey = DailyReadiness.dayKey(now);
    final existing = fit.readinessFor(now);
    final inferredSleepScore = sleep < 5
        ? 1
        : sleep < 6
            ? 2
            : sleep < 7
                ? 3
                : sleep <= 9
                    ? 4
                    : 5;
    fit.saveDailyReadiness(
      DailyReadiness(
        dayKey,
        sleep: existing?.sleep ?? inferredSleepScore,
        energy: _energy,
        recovery: existing?.recovery ?? 3,
        stress: existing?.stress ?? 3,
        symptoms: existing?.symptoms ?? false,
        sleepHours: sleep,
        restingBpm: resting ?? existing?.restingBpm,
      ),
    );
    if (resting != null) {
      fit.saveBiomarker(
        BiomarkerRecord(
          id: 'readiness-rhr-$dayKey',
          metric: 'restingHr',
          day: dayKey,
          value: resting.toDouble(),
          unit: 'bpm',
          source: 'Polar Check-in',
        ),
      );
    }
    await _action('checkin', {
      'sleep': sleep,
      'resting': resting,
      'energy': _energy,
    });
  }

  String _v(dynamic value) =>
      value is num ? value.toStringAsFixed(0) : (value?.toString() ?? '—');

  @override
  Widget build(BuildContext context) => SovereignScaffold(
        title: SovereignCopy.title,
        bgPattern: fit.bgPattern,
        bgPhoto: fit.bgPhoto,
        body: Builder(
          builder: (context) {
            final gc = sovereignColors(context);
            final connected = _status['state'] == 'connected';
            final recording = _status['recording'] == true;
            final stream = _status['stream'] as Map? ?? {};
            final values = stream['latest'] as List? ?? [];
            final streamActive = stream['active'] == true;
            const kinds = {1: 'PPG', 2: 'ACC', 3: 'PPI'};
            final streamKind = kinds[stream['type']];
            final devices = (_status['devices'] as List?) ?? [];
            final err = _message ?? _status['error']?.toString();
            final avgSleep = _checkins.isEmpty
                ? null
                : _checkins
                        .take(7)
                        .fold<double>(
                          0,
                          (a, v) => a + (v['sleep'] as num).toDouble(),
                        ) /
                    _checkins.take(7).length;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                SovereignCard(
                  borderColor: recording
                      ? gc.danger.withValues(alpha: 0.6)
                      : connected
                          ? gc.sage.withValues(alpha: 0.5)
                          : null,
                  child: Column(
                    children: [
                      Icon(
                        Icons.favorite_rounded,
                        color: connected || recording
                            ? gc.danger
                            : gc.textTertiary,
                        size: 32,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${_v(_status['bpm'])} bpm',
                        style: sovereignNumStyle(34, color: gc.text),
                      ),
                      if (_hrMax != null && _status['bpm'] is int) ...[
                        const SizedBox(height: 6),
                        SovereignBadge(
                          text:
                              '${SovereignCopy.zone}${HeartZones.zone(_status['bpm'] as int, _hrMax!)}',
                          color: gc.accent,
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        '${SovereignCopy.average}${_v(_status['avg'])}${SovereignCopy.maximum}${_v(_status['max'])}',
                        style: AppTheme.s(13, color: gc.textSecondary),
                      ),
                      Text(
                        '${_v(_status['count'])}${SovereignCopy.samples}',
                        style: AppTheme.s(12.5, color: gc.textTertiary),
                      ),
                      const SizedBox(height: 14),
                      SovereignPillButton(
                        text: recording
                            ? SovereignCopy.stopSession
                            : SovereignCopy.startSession,
                        icon: recording
                            ? Icons.stop_rounded
                            : Icons.fiber_manual_record_rounded,
                        primary: !recording,
                        danger: recording,
                        onTap: _busy || (!connected && !recording)
                            ? null
                            : () => _action(recording ? 'stop' : 'start'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SovereignCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        SovereignCopy.polarName,
                        style: AppTheme.f(
                          16,
                          weight: FontWeight.w800,
                          color: gc.text,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        SovereignCopy.recordingHelp,
                        style: AppTheme.s(12.5, color: gc.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      if (_status['supported'] == false)
                        Text(
                          SovereignCopy.requiresAndroid,
                          style: AppTheme.s(13, color: gc.warn),
                        ),
                      if (_status['permission'] != true) ...[
                        SovereignPillButton(
                          text: SovereignCopy.allowBluetooth,
                          icon: Icons.bluetooth_rounded,
                          primary: true,
                          onTap: _busy ? null : () => _action('permission'),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (_status['permission'] == true &&
                          _status['enabled'] != true)
                        Text(
                          SovereignCopy.enableBluetooth,
                          style: AppTheme.s(13, color: gc.warn),
                        ),
                      if (err != null && err.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          err,
                          style: AppTheme.s(12.5, color: gc.danger),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: SovereignPillButton(
                              text: SovereignCopy.scan,
                              icon: Icons.bluetooth_searching_rounded,
                              onTap: _busy ||
                                      recording ||
                                      _status['enabled'] != true
                                  ? null
                                  : () => _action('scan'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SovereignPillButton(
                              text: SovereignCopy.disconnect,
                              onTap:
                                  _busy ? null : () => _action('disconnect'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${SovereignCopy.state}${_v(_status['state'])}',
                              style: AppTheme.s(13, color: gc.textSecondary),
                            ),
                          ),
                          if (connected)
                            SovereignBadge(
                              text:
                                  '${SovereignCopy.battery}${_status['battery'] == null ? SovereignCopy.batteryUnknown : '${_v(_status['battery'])}%'}',
                              color: gc.sage,
                            ),
                        ],
                      ),
                      if (!connected && !recording && devices.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        for (final d in devices) ...[
                          SovereignNavTile(
                            icon: Icons.bluetooth_connected_rounded,
                            title: _v(d['name']),
                            subtitle: _v(d['id']),
                            onTap: _busy
                                ? () {}
                                : () => _action('connect', {'id': d['id']}),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SovereignCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: gc.accent,
                        title: Text(
                          SovereignCopy.autoRecord,
                          style: AppTheme.f(
                            14.5,
                            weight: FontWeight.w700,
                            color: gc.text,
                          ),
                        ),
                        subtitle: Text(
                          SovereignCopy.autoRecordHelp,
                          style: AppTheme.s(12.5, color: gc.textSecondary),
                        ),
                        value: _status['autoWorkout'] == true,
                        onChanged: _busy
                            ? null
                            : (value) =>
                                _action('setAutoWorkout', {'value': value}),
                      ),
                      Divider(color: gc.border),
                      TextField(
                        controller: _ceiling,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: SovereignCopy.personalCeiling,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SovereignPillButton(
                        text: SovereignCopy.saveCeiling,
                        onTap: _busy
                            ? null
                            : () {
                                final text = _ceiling.text.trim();
                                final value =
                                    text.isEmpty ? 0 : int.tryParse(text);
                                if (value == null ||
                                    (value != 0 &&
                                        (value < 80 || value > 250))) {
                                  setState(
                                    () => _message =
                                        SovereignCopy.invalidCeiling,
                                  );
                                } else {
                                  unawaited(
                                    _action('setCeiling', {'value': value}),
                                  );
                                }
                              },
                      ),
                      const SizedBox(height: 6),
                      Text(
                        SovereignCopy.ceilingHelp,
                        style: AppTheme.s(12, color: gc.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _maxHr,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: SovereignCopy.hrMaxLabel,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SovereignPillButton(
                        text: SovereignCopy.saveHrMax,
                        onTap: _busy || _hrMax == null
                            ? null
                            : () => _action('setHrMax', {'value': _hrMax}),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                SovereignSectionTitle(SovereignCopy.history),
                Text(
                  SovereignCopy.historyHelp,
                  style: AppTheme.s(12.5, color: gc.textSecondary),
                ),
                const SizedBox(height: 10),
                if (_history.isEmpty)
                  SovereignCard(
                    child: Text(
                      SovereignCopy.emptyHistory,
                      style: AppTheme.s(13, color: gc.textSecondary),
                    ),
                  ),
                for (final row in _history) ...[
                  SovereignCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _date(row['started']),
                          style: sovereignNumStyle(14.5, color: gc.text),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          SovereignCopy.historySubtitle(
                            _v(row['avg']),
                            _v(row['max']),
                            _v(row['count']),
                            row['complete'] == true,
                          ),
                          style: AppTheme.s(12.5, color: gc.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            SizedBox(
                              width: 48,
                              height: 48,
                              child: IconButton(
                                tooltip: SovereignCopy.zones,
                                icon: Icon(
                                  Icons.bar_chart_rounded,
                                  color: gc.accent,
                                ),
                                onPressed: () => _zones(row['id']),
                              ),
                            ),
                            SizedBox(
                              width: 48,
                              height: 48,
                              child: IconButton(
                                tooltip: SovereignCopy.exportEvents,
                                icon: Icon(
                                  Icons.timeline_rounded,
                                  color: gc.info,
                                ),
                                onPressed: () => _exportEvents(row['id']),
                              ),
                            ),
                            SizedBox(
                              width: 48,
                              height: 48,
                              child: IconButton(
                                tooltip: SovereignCopy.exportCsv,
                                icon: Icon(
                                  Icons.ios_share_rounded,
                                  color: gc.sage,
                                ),
                                onPressed: () => _export(row['id']),
                              ),
                            ),
                            SizedBox(
                              width: 48,
                              height: 48,
                              child: IconButton(
                                tooltip: SovereignCopy.delete,
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: gc.textTertiary,
                                ),
                                onPressed: () => _delete('delete', row['id']),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 20),
                if (_status['verityStreams'] == true || streamKind != null || (_status['plannedStream'] ?? 0) != 0) ...[
                  SovereignSectionTitle(SovereignCopy.workoutCsv),
                  Text(SovereignCopy.workoutCsvHelp),
                  Wrap(spacing: 8, children: [
                    for (final entry in {0: SovereignCopy.hrOnly, 1: 'PPG', 2: 'ACC'}.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: entry.key == ((_status['workoutStream'] as int? ?? 0) != 0
                            ? _status['workoutStream'] : _status['plannedStream']),
                        onSelected: _busy || (streamActive && entry.key != 0) ? null :
                            (_) => _action('workoutStream', {'type': entry.key}),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  SovereignSectionTitle(SovereignCopy.polarCapture),
                  Wrap(spacing: 8, children: [
                    for (final entry in kinds.entries)
                      OutlinedButton(
                        onPressed: _busy || streamActive || _status['workoutStream'] != 0 || _status['verityStreams'] != true ||
                            (entry.key == 3 && (recording || fit.session?.complete == false))
                            ? null : () => _startStream(entry.key),
                        child: Text(entry.value),
                      ),
                    if (streamActive && _status['workoutStream'] == 0)
                      TextButton(onPressed: stream['live'] == true ? () => _action('stopStream') : null,
                          child: Text(SovereignCopy.stopCapture)),
                  ]),
                  if (streamKind != null) Text('$streamKind · ${stream['rows']}${SovereignCopy.samples}'),
                  if (streamKind == 'ACC' && values.length == 3)
                    Text('X ${values[0]} · Y ${values[1]} · Z ${values[2]} mG'),
                  if (streamKind == 'PPG' && values.length == 4)
                    Text('PPG 1–3: ${values.take(3).join(' / ')} · ${SovereignCopy.ambient} ${values[3]}'),
                  if (streamKind == 'PPI' && values.length == 4)
                    Text('PPI ${values[0]} ms · ${SovereignCopy.intervalError} ${values[1]} ms'),
                  if (stream['rmssd'] is num)
                    Text('RMSSD (PPI) · ${(stream['rmssd'] as num).toStringAsFixed(1)} ms'),
                  if ((stream['error'] ?? '') != '') Text(stream['error'].toString()),
                  if (!streamActive && stream['exportable'] == true && (stream['rows'] as int? ?? 0) > 0 && streamKind != null)
                    TextButton(onPressed: () => _exportStream(streamKind), child: Text(SovereignCopy.exportCsv)),
                  const SizedBox(height: 14),
                ],
                SovereignSectionTitle(SovereignCopy.dailyCheckin),
                Text(
                  SovereignCopy.checkinHelp,
                  style: AppTheme.s(12.5, color: gc.textSecondary),
                ),
                const SizedBox(height: 10),
                SovereignCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _sleep,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: InputDecoration(
                                labelText: SovereignCopy.sleepHours,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _resting,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: SovereignCopy.restingOptional,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextButton.icon(
                        onPressed: connected && _status['bpm'] is int ? _captureResting : null,
                        icon: const Icon(Icons.monitor_heart_outlined),
                        label: Text(SovereignCopy.useSensor),
                      ),
                      SovereignRatingStrip(
                        title: SovereignCopy.subjectiveEnergy(_energy),
                        value: _energy,
                        onChanged: (v) => setState(() => _energy = v),
                      ),
                      const SizedBox(height: 14),
                      SovereignPillButton(
                        text: SovereignCopy.saveCheckin,
                        icon: Icons.check_rounded,
                        primary: true,
                        onTap: _busy ? null : _saveCheckin,
                      ),
                    ],
                  ),
                ),
                if (avgSleep != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    '${SovereignCopy.sleepAverage}${avgSleep.toStringAsFixed(1)} h',
                    style: AppTheme.f(
                      13.5,
                      weight: FontWeight.w700,
                      color: gc.sage,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                for (final row in _checkins) ...[
                  SovereignCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _date(row['at']),
                                style: sovereignNumStyle(14, color: gc.text),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${SovereignCopy.sleep}${_v(row['sleep'])} h${SovereignCopy.energy}${_v(row['energy'])}${SovereignCopy.resting}${_v(row['resting'])} bpm',
                                style: AppTheme.s(12.5, color: gc.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton(
                            tooltip: SovereignCopy.delete,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: gc.textTertiary,
                            ),
                            onPressed: () =>
                                _delete('deleteCheckin', row['id']),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 12),
                Text(
                  SovereignCopy.storageHelp,
                  style: AppTheme.s(12, color: gc.textTertiary),
                ),
              ],
            );
          },
        ),
      );
}
