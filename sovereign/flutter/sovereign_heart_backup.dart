import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Device-local native snapshot. Legacy archives omit it and preserve the
/// existing native history. Never interpret a missing channel as an empty DB.
class SovereignHeartBackup {
  static const _channel = MethodChannel('gymmane/sovereign-heart');
  static int _seq = 0;

  static bool get supported => Platform.isAndroid;

  static Future<File> _tempFile(String tag) async {
    final dir = await getTemporaryDirectory();
    final name = 'sovereign-heart-$tag-${DateTime.now().microsecondsSinceEpoch}-${_seq++}.ndjson.gz';
    return File('${dir.path}/$name');
  }

  /// Streaming NDJSON+GZIP v2 export via app-private cache file (avoids MethodChannel IPC limits).
  static Future<Uint8List?> exportBytes() async {
    if (!supported) return null;
    final tmp = await _tempFile('export');
    try {
      await _channel.invokeMethod<void>('backupSnapshotFile', {'path': tmp.path});
      if (!await tmp.exists()) throw StateError('Missing sensor snapshot');
      final bytes = await tmp.readAsBytes();
      if (bytes.isEmpty) throw StateError('Empty sensor snapshot');
      return bytes;
    } finally {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
    }
  }

  /// Streaming NDJSON+GZIP v2 restore/validate via app-private cache file.
  static Future<void> restoreBytes(Uint8List bytes, {required bool validateOnly}) async {
    if (!supported) throw UnsupportedError('Sensor restore requires Android');
    final tmp = await _tempFile(validateOnly ? 'validate' : 'restore');
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      await _channel.invokeMethod<void>(
        validateOnly ? 'validateSnapshotFile' : 'restoreSnapshotFile',
        {'path': tmp.path},
      );
    } finally {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
    }
  }

  /// Legacy v1 JSON export retained for compatibility.
  static Future<String?> export() async {
    if (!supported) return null;
    final text = await _channel.invokeMethod<String>('backupSnapshot');
    if (text == null || text.isEmpty) throw StateError('Missing sensor snapshot');
    return text;
  }

  /// Legacy v1 JSON restore retained for restoring older archives.
  static Future<void> restore(String text, {required bool validateOnly}) async {
    if (!supported) throw UnsupportedError('Sensor restore requires Android');
    await _channel.invokeMethod<void>(
      validateOnly ? 'validateSnapshot' : 'restoreSnapshot',
      {'snapshot': text},
    );
  }
}
