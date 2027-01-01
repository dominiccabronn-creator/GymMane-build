import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'vo2_coach.dart';

enum GpsState { searching, weak, ready, lost, permission, disabled, unavailable }

class _Point {
  const _Point(this.lat, this.lon, this.time, this.accuracy);
  final double lat, lon, accuracy;
  final int time;

  double distanceTo(_Point other) {
    const rad = math.pi / 180;
    final x = math.sin((other.lat - lat) * rad / 2);
    final y = math.sin((other.lon - lon) * rad / 2);
    final a = x * x + math.cos(lat * rad) * math.cos(other.lat * rad) * y * y;
    return 12742000 * math.asin(math.sqrt(a.clamp(0, 1)));
  }
}

/// One foreground subscription per Coach screen. Only the aggregate is saved.
/// The two points below are discarded on signal loss or leaving the foreground.
class OutdoorGps extends ChangeNotifier {
  static const channel = MethodChannel('gymmane/coach-gps');
  static const _expiryMs = 5000;
  static const _maxAccuracy = 15;

  Sport? _sport;
  bool _active = false, _watching = false;
  int _generation = 0;
  Timer? _expiry;
  _Point? _last, _anchor;
  int _latestMs = -1;
  double _meters = 0;
  int? accuracy, satellites;
  bool partial = false;
  GpsState state = GpsState.searching;

  bool get enabled => _sport != null;
  bool get ready => state == GpsState.ready && _watching;
  bool get canStart => !enabled || ready;
  int get meters => _meters.round();

  void enable(Sport sport) {
    if (!sport.outdoor) return;
    stop();
    _sport = sport;
    watch();
  }

  void watch() {
    if (!enabled) return;
    _watching = true;
    _generation++;
    _breakSegment(GpsState.searching);
    channel.setMethodCallHandler((call) async {
      if (_watching && call.method == 'update' && call.arguments is Map) {
        update(call.arguments as Map);
      }
    });
    unawaited(_call('watch'));
    notifyListeners();
  }

  Future<void> _call(String method) async {
    final token = _generation;
    try {
      await channel.invokeMethod<void>(method);
    } on PlatformException {
      _failed(token);
    } on MissingPluginException {
      _failed(token);
    }
  }

  void _failed(int token) {
    if (_watching && token == _generation) {
      _breakSegment(GpsState.unavailable);
      notifyListeners();
    }
  }

  void requestPermission() => unawaited(_call('permission'));
  void settings() => unawaited(_call('settings'));

  void startSegment() {
    // The first point *after* Start or Resume is the new distance origin.
    _active = ready;
    _anchor = null;
  }

  void pause() {
    _active = false;
    _anchor = null;
  }

  void suspend() {
    if (!_watching) return;
    pause();
    _generation++;
    _watching = false;
    channel.setMethodCallHandler(null);
    unawaited(_call('stop'));
    _breakSegment(GpsState.searching);
  }

  void stop() {
    suspend();
    _sport = null;
    _meters = 0;
    _latestMs = -1;
    partial = false;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  void _breakSegment(GpsState next) {
    if (_active) partial = true;
    _expiry?.cancel();
    _last = _anchor = null;
    accuracy = satellites = null;
    state = next;
  }

  void _expire() {
    _breakSegment(GpsState.lost);
    notifyListeners();
  }

  @visibleForTesting
  void update(Map<dynamic, dynamic> data) {
    if (!_watching) return;
    if (data['state'] != 'fix') {
      _breakSegment(switch (data['state']) {
        'permission' => GpsState.permission,
        'disabled' => GpsState.disabled,
        'searching' => GpsState.searching,
        _ => GpsState.unavailable,
      });
      notifyListeners();
      return;
    }
    final t = data['time'], age = data['age'];
    final lat = data['latitude'], lon = data['longitude'], error = data['accuracy'];
    if (t is! int || t <= _latestMs || age is! int || age < 0 || age >= _expiryMs) return;
    _latestMs = t;
    if (lat is! num || !lat.isFinite || lat.abs() > 90 ||
        lon is! num || !lon.isFinite || lon.abs() > 180 ||
        error is! num || !error.isFinite || error <= 0 || error > _maxAccuracy) {
      _breakSegment(GpsState.weak);
      notifyListeners();
      return;
    }
    final point = _Point(lat.toDouble(), lon.toDouble(), t, error.toDouble());
    final prior = _last;
    if (prior != null) {
      final dt = t - prior.time;
      if (dt >= _expiryMs) {
        _breakSegment(GpsState.lost);
      } else {
        final maxSpeed = _sport == Sport.run ? 13 : 35;
        if (prior.distanceTo(point) > maxSpeed * dt / 1000 + 2) {
          _expire();
          return;
        }
      }
    }
    _expiry?.cancel();
    _expiry = Timer(Duration(milliseconds: _expiryMs - age), _expire);
    accuracy = error.ceil();
    final count = data['satellites'];
    satellites = count is int && count > 0 ? count : null;
    state = _last == null ? GpsState.searching : GpsState.ready;
    _last = point;

    if (_active) {
      final from = _anchor;
      final speed = data['speed'];
      if (from == null || (speed is num && speed < 0.5)) {
        _anchor = point;
      } else {
        // Accumulate small steps from the same origin until outside the noise floor.
        final distance = from.distanceTo(point);
        final floor = math.max(2.0, math.max(from.accuracy, point.accuracy) * 0.6);
        if (distance >= floor) {
          _meters += distance;
          _anchor = point;
        }
      }
    }
    notifyListeners();
  }
}
