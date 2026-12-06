import 'dart:io';

import 'package:flutter/services.dart';

/// Device-local native snapshot. Legacy archives omit it and preserve the
/// existing native history. Never interpret a missing channel as an empty DB.
class SovereignHeartBackup {
  static const _channel = MethodChannel('gymmane/sovereign-heart');

  static bool get supported => Platform.isAndroid;

  static Future<String?> export() async {
    if (!supported) return null;
    final text = await _channel.invokeMethod<String>('backupSnapshot');
    if (text == null || text.isEmpty) throw StateError('Missing sensor snapshot');
    return text;
  }

  static Future<void> restore(String text, {required bool validateOnly}) async {
    if (!supported) throw UnsupportedError('Sensor restore requires Android');
    await _channel.invokeMethod<void>(
      validateOnly ? 'validateSnapshot' : 'restoreSnapshot', {'snapshot': text});
  }
}
