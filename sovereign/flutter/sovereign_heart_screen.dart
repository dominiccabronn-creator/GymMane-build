import 'dart:async';
import 'package:flutter/material.dart';
import '../l10n/sovereign_copy.dart';
import 'package:flutter/services.dart';
import '../services/file_share.dart';
import '../services/heart_zones.dart';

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
    unawaited(_refresh(all: true));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_busy) unawaited(_refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh(all: true));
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
      final status = await _channel.invokeMapMethod<dynamic, dynamic>('status') ?? {};
      final ended = _status['recording'] == true && status['recording'] != true;
      final history = all || ended ? await _channel.invokeListMethod<dynamic>('history') ?? [] : _history;
      final checkins = all ? await _channel.invokeListMethod<dynamic>('checkins') ?? [] : _checkins;
      if (mounted) setState(() {
        _status = status; _history = history; _checkins = checkins;
        if (!_settingsLoaded) {
          _maxHr.text = status['hrMax']?.toString() ?? '';
          _ceiling.text = status['ceiling']?.toString() ?? '';
          _settingsLoaded = true;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    } finally { _polling = false; }
  }

  Future<void> _action(String method, [Map<String, dynamic>? args]) async {
    if (_busy) return;
    setState(() { _busy = true; _message = null; });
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
    return DateTime.fromMillisecondsSinceEpoch(value.toInt()).toLocal().toString().substring(0, 16);
  }

  Future<void> _export(dynamic id) async {
    try {
      final csv = await _channel.invokeMethod<String>('csv', {'id': id});
      if (csv == null || !mounted) return;
      await shareFile('sovereign-heart-$id.csv', utf8Bytes(csv), mime: 'text/csv');
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    }
  }

  Future<void> _exportEvents(dynamic id) async {
    try {
      final json = await _channel.invokeMethod<String>('events', {'id': id});
      if (json == null || !mounted) return;
      await shareFile('sovereign-workout-events-$id.json', utf8Bytes(json), mime: 'application/json');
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
          title: const Text(SovereignCopy.zoneDialog),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('HRmax configurat: $maxHr bpm. Interval observat: ' + (total / 60000).toStringAsFixed(1) + ' min.'),
            for (var i = 0; i < totals.length; i++)
              ListTile(
                dense: true,
                title: Text(i == 0 ? SovereignCopy.underZone : 'Zona $i'),
                trailing: Text((totals[i] / 60000).toStringAsFixed(1) + ' min'),
              ),
            const Text(SovereignCopy.zoneGap),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text(SovereignCopy.close))],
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
        title: const Text(SovereignCopy.deleteTitle),
        content: const Text(SovereignCopy.deleteBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(SovereignCopy.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text(SovereignCopy.delete)),
        ],
      ),
    );
    if (ok == true && mounted) await _action(method, {'id': id});
  }

  Future<void> _saveCheckin() async {
    final sleep = double.tryParse(_sleep.text.replaceAll(',', '.'));
    final resting = _resting.text.trim().isEmpty ? null : int.tryParse(_resting.text);
    if (sleep == null || !sleep.isFinite || sleep < 0 || sleep > 24 ||
        (_resting.text.trim().isNotEmpty && (resting == null || resting < 20 || resting > 250))) {
      setState(() => _message = SovereignCopy.invalidCheckin);
      return;
    }
    await _action('checkin', {'sleep': sleep, 'resting': resting, 'energy': _energy});
  }

  String _v(dynamic value) => value is num ? value.toStringAsFixed(0) : (value?.toString() ?? '—');

  @override
  Widget build(BuildContext context) {
    final connected = _status['state'] == 'connected';
    final recording = _status['recording'] == true;
    final devices = (_status['devices'] as List?) ?? [];
    final err = _message ?? _status['error']?.toString();
    final avgSleep = _checkins.isEmpty ? null :
      _checkins.take(7).fold<double>(0, (a, v) => a + (v['sleep'] as num).toDouble()) / _checkins.take(7).length;
    return Scaffold(
      appBar: AppBar(title: const Text(SovereignCopy.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(SovereignCopy.polarName,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
          const Text(SovereignCopy.recordingHelp),
          const SizedBox(height: 12),
          if (_status['supported'] == false)
            const Text(SovereignCopy.requiresAndroid),
          if (_status['permission'] != true)
            FilledButton(onPressed: _busy ? null : () => _action('permission'), child: const Text(SovereignCopy.allowBluetooth)),
          if (_status['permission'] == true && _status['enabled'] != true)
            const Text(SovereignCopy.enableBluetooth),
          if (err != null && err.isNotEmpty)
            Text(err, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(
              onPressed: _busy || recording || _status['enabled'] != true ? null : () => _action('scan'),
              child: const Text(SovereignCopy.scan)),
            OutlinedButton(onPressed: _busy ? null : () => _action('disconnect'), child: const Text(SovereignCopy.disconnect)),
          ]),
          Text(SovereignCopy.state + _v(_status['state'])),
          if (connected) Text(SovereignCopy.battery + (_status['battery'] == null ? SovereignCopy.batteryUnknown : _v(_status['battery']) + '%')),
          if (!connected && !recording)
            for (final d in devices)
              ListTile(leading: const Icon(Icons.bluetooth), title: Text(_v(d['name'])),
                subtitle: Text(_v(d['id'])), onTap: _busy ? null : () => _action('connect', {'id': d['id']})),
          SwitchListTile(
            title: const Text(SovereignCopy.autoRecord),
            subtitle: const Text(SovereignCopy.autoRecordHelp),
            value: _status['autoWorkout'] == true,
            onChanged: _busy ? null : (value) => _action('setAutoWorkout', {'value': value}),
          ),
          TextField(controller: _ceiling, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: SovereignCopy.personalCeiling)),
          TextButton(onPressed: _busy ? null : () {
            final text = _ceiling.text.trim();
            final value = text.isEmpty ? 0 : int.tryParse(text);
            if (value == null || (value != 0 && (value < 80 || value > 250))) {
              setState(() => _message = SovereignCopy.invalidCeiling);
            } else {
              unawaited(_action('setCeiling', {'value': value}));
            }
          }, child: const Text(SovereignCopy.saveCeiling)),
          const Text(SovereignCopy.ceilingHelp),
          TextField(controller: _maxHr, keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: SovereignCopy.hrMaxLabel)),
          TextButton(onPressed: _busy || _hrMax == null ? null : () => _action('setHrMax', {'value': _hrMax}),
              child: const Text(SovereignCopy.saveHrMax)),
          Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
            const Icon(Icons.favorite, color: Colors.red, size: 30),
            Text(_v(_status['bpm']) + ' bpm', style: Theme.of(context).textTheme.displaySmall),
            if (_hrMax != null && _status['bpm'] is int)
              Text(SovereignCopy.zone + HeartZones.zone(_status['bpm'] as int, _hrMax!).toString()),
            Text(SovereignCopy.average + _v(_status['avg']) + SovereignCopy.maximum + _v(_status['max'])),
            Text(_v(_status['count']) + SovereignCopy.samples),
            const SizedBox(height: 10),
            FilledButton(onPressed: _busy || (!connected && !recording) ? null : () => _action(recording ? 'stop' : 'start'),
              child: Text(recording ? SovereignCopy.stopSession : SovereignCopy.startSession)),
          ]))),
          const Text(SovereignCopy.history, style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const Text(SovereignCopy.historyHelp),
          if (_history.isEmpty) const ListTile(title: Text(SovereignCopy.emptyHistory)),
          for (final row in _history)
            ListTile(title: Text(_date(row['started'])),
              subtitle: Text(SovereignCopy.average + _v(row['avg']) + SovereignCopy.maxShort + _v(row['max']) + ' bpm · ' +
                _v(row['count']) + ' mostre' + (row['complete'] == true ? '' : ' · întreruptă')),
              trailing: Wrap(spacing: 0, children: [
                IconButton(tooltip: SovereignCopy.zones, icon: const Icon(Icons.bar_chart), onPressed: () => _zones(row['id'])),
                IconButton(tooltip: SovereignCopy.exportEvents, icon: const Icon(Icons.timeline), onPressed: () => _exportEvents(row['id'])),
                IconButton(tooltip: SovereignCopy.exportCsv, icon: const Icon(Icons.share), onPressed: () => _export(row['id'])),
                IconButton(tooltip: SovereignCopy.delete, icon: const Icon(Icons.delete_outline), onPressed: () => _delete('delete', row['id'])),
              ])),
          const Divider(),
          const Text(SovereignCopy.dailyCheckin, style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const Text(SovereignCopy.checkinHelp),
          TextField(controller: _sleep, keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: SovereignCopy.sleepHours)),
          TextField(controller: _resting, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: SovereignCopy.restingOptional)),
          Text('Energie subiectivă: $_energy / 5'),
          Slider(min: 1, max: 5, divisions: 4, value: _energy.toDouble(),
              label: '$_energy', onChanged: (v) => setState(() => _energy = v.round())),
          FilledButton(onPressed: _busy ? null : _saveCheckin, child: const Text(SovereignCopy.saveCheckin)),
          if (avgSleep != null) Text(SovereignCopy.sleepAverage + avgSleep.toStringAsFixed(1) + ' h'),
          for (final row in _checkins)
            ListTile(title: Text(_date(row['at'])),
              subtitle: Text(SovereignCopy.sleep + _v(row['sleep']) + ' h · Energie ' + _v(row['energy']) +
                SovereignCopy.resting + _v(row['resting']) + ' bpm'),
              trailing: IconButton(tooltip: SovereignCopy.delete, icon: const Icon(Icons.delete_outline),
                onPressed: () => _delete('deleteCheckin', row['id']))),
          const SizedBox(height: 16),
          const Text(SovereignCopy.storageHelp),
        ],
      ),
    );
  }
}
