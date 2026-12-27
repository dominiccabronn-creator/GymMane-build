import 'dart:async';

import 'package:flutter/services.dart';

/// One native subscription shared by all visible Polar views. Polls still
/// supply settings, recorder state and a fallback if notifications stop.
class PolarPulse {
  PolarPulse(this._onChange, {this.isCoaching});

  static final _events = const EventChannel(
    'gymmane/sovereign-pulse',
  ).receiveBroadcastStream();

  final void Function() _onChange;
  final bool Function()? isCoaching;
  StreamSubscription<dynamic>? _subscription;
  Timer? _expiry;
  int _seq = -1;
  int? _expiryLimit;
  int? _bpm;
  int? get bpm => _bpm;
  int? _intervalMs;
  int? get intervalMs => _bpm == null ? null : _intervalMs;

  /// Called before the view refreshes. Older bridges only support polling.
  void updateStatus(Map<dynamic, dynamic>? status) {
    if (status?['pulseSeq'] is int) {
      _subscription ??= _events.listen(
        (event) {
          if (event is! Map || event['pulseSeq'] is! int) return;
          final previous = _bpm;
          final previousInterval = intervalMs;
          _apply(event);
          if (previous != _bpm || previousInterval != intervalMs) _onChange();
        },
        onError: (Object _) {
          // The last reading still expires even if the status call stalls.
        },
      );
    }
    _apply(status, connected: status?['state'] == 'connected');
  }

  void _apply(Map<dynamic, dynamic>? data, {bool connected = true}) {
    final seq = data?['pulseSeq'];
    // A status response can be in flight when a newer BLE packet arrives.
    if (seq is int && seq < _seq) return;
    final duplicate = seq == _seq;
    if (seq is int) _seq = seq;
    final value = data?['bpm'];
    final age = data?['sampleAgeMs'] ?? 0;
    final limit = isCoaching?.call() == true ? 2500 : 5000;
    if (!connected ||
        value is! int ||
        value < 20 ||
        value > 250 ||
        age is! int ||
        age < 0 ||
        age > limit) {
      _expiry?.cancel();
      _bpm = null;
      return;
    }
    // Polling an unchanged sample must never extend its lifetime. A change
    // from setup to coaching still applies the tighter freshness limit.
    if (duplicate && _expiryLimit == limit) return;
    _expiry?.cancel();
    _expiryLimit = limit;
    _bpm = value;
    final interval = data?['pulseIntervalMs'];
    _intervalMs = interval is int && interval > 0 ? interval : null;
    if (seq is int) {
      _expiry = Timer(Duration(milliseconds: limit - age + 1), () {
        _bpm = null;
        _onChange();
      });
    }
  }

  void stop() {
    _expiry?.cancel();
    _expiryLimit = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _bpm = null;
  }
}
