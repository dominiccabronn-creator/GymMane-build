import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'local_store.dart';
import 'sovereign_heart_backup.dart';

/// Durable write-ahead journal for cross-store backup restores
/// (Flutter SharedPreferences + Android Polar SQLite).
///
/// Protocol:
/// 1. `prepare()` writes pending sensor snapshot + `phase: prepared` atomically.
/// 2. After Flutter state persists, `markStateCommitted()` updates `phase: state_committed`.
/// 3. After native Polar SQLite commits, `clear()` removes the journal.
/// 4. On next boot, `replayIfPending()` rolls forward any interrupted `state_committed`
///    restore or cleans up an uncommitted `prepared` journal.
class SovereignRestoreJournal {
  static const _dirName = 'sovereign_restore_journal';
  static const _metaFile = 'journal.json';
  static const _v2File = 'pending_sensor.ndjson.gz';
  static const _v1File = 'pending_sensor.json';

  static Future<Directory?> _resolveDir(Directory? rootOverride) async {
    try {
      final base = rootOverride ?? await getApplicationSupportDirectory();
      return Directory('${base.path}/$_dirName');
    } catch (_) {
      return null;
    }
  }

  static Future<void> _atomicWriteString(File target, String content) async {
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(content, flush: true);
    if (await target.exists()) await target.delete();
    await tmp.rename(target.path);
  }

  static Future<void> _atomicWriteBytes(File target, Uint8List bytes) async {
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (await target.exists()) await target.delete();
    await tmp.rename(target.path);
  }

  static Future<bool> prepare({
    Uint8List? sensorV2,
    String? sensorV1,
    Directory? rootOverride,
  }) async {
    if (sensorV2 == null && sensorV1 == null) return true;
    final dir = await _resolveDir(rootOverride);
    if (dir == null) return false;
    try {
      await dir.create(recursive: true);
      final String kind;
      if (sensorV2 != null) {
        kind = 'v2';
        await _atomicWriteBytes(File('${dir.path}/$_v2File'), sensorV2);
      } else {
        kind = 'v1';
        await _atomicWriteString(File('${dir.path}/$_v1File'), sensorV1!);
      }
      await _atomicWriteString(
        File('${dir.path}/$_metaFile'),
        jsonEncode({
          'version': 1,
          'phase': 'prepared',
          'sensorKind': kind,
          'ts': DateTime.now().millisecondsSinceEpoch,
        }),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> markStateCommitted({Directory? rootOverride}) async {
    final dir = await _resolveDir(rootOverride);
    if (dir == null) return false;
    final meta = File('${dir.path}/$_metaFile');
    if (!await meta.exists()) return true;
    try {
      final decoded = jsonDecode(await meta.readAsString());
      if (decoded is! Map<String, dynamic>) return false;
      decoded['phase'] = 'state_committed';
      decoded['committedAt'] = DateTime.now().millisecondsSinceEpoch;
      await _atomicWriteString(meta, jsonEncode(decoded));
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> clear({Directory? rootOverride}) async {
    final dir = await _resolveDir(rootOverride);
    if (dir == null) return;
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// Replays an interrupted cross-store restore on startup.
  /// Returns `true` if a pending sensor restore was replayed and cleared.
  static Future<bool> replayIfPending({
    Directory? rootOverride,
    Future<void> Function(Uint8List bytes)? applyV2,
    Future<void> Function(String text)? applyV1,
  }) async {
    final dir = await _resolveDir(rootOverride);
    if (dir == null || !await dir.exists()) return false;
    final meta = File('${dir.path}/$_metaFile');
    if (!await meta.exists()) {
      await clear(rootOverride: rootOverride);
      return false;
    }
    try {
      final decoded = jsonDecode(await meta.readAsString());
      if (decoded is! Map<String, dynamic>) {
        await clear(rootOverride: rootOverride);
        return false;
      }
      final phase = decoded['phase'];
      final kind = decoded['sensorKind'];
      if (phase != 'state_committed') {
        // Crash occurred before SharedPreferences committed; safe to discard.
        await clear(rootOverride: rootOverride);
        return false;
      }
      if (kind == 'v2') {
        final f = File('${dir.path}/$_v2File');
        if (!await f.exists()) throw StateError('Missing pending v2 snapshot');
        final bytes = await f.readAsBytes();
        if (applyV2 != null) {
          await applyV2(bytes);
        } else if (SovereignHeartBackup.supported) {
          await SovereignHeartBackup.restoreBytes(bytes, validateOnly: false);
        }
      } else if (kind == 'v1') {
        final f = File('${dir.path}/$_v1File');
        if (!await f.exists()) throw StateError('Missing pending v1 snapshot');
        final text = await f.readAsString();
        if (applyV1 != null) {
          await applyV1(text);
        } else if (SovereignHeartBackup.supported) {
          await SovereignHeartBackup.restore(text, validateOnly: false);
        }
      }
      await clear(rootOverride: rootOverride);
      return true;
    } catch (_) {
      Store.instance.persistenceFailure.value =
          'Interrupted backup restore pending; verify or re-import backup.';
      return false;
    }
  }

  /// Removes stale temporary backup/snapshot files left behind after crashes.
  static Future<int> sweepStaleTempFiles({
    Directory? tempDirOverride,
    Duration maxAge = const Duration(minutes: 10),
    DateTime? now,
  }) async {
    var removed = 0;
    try {
      final dir = tempDirOverride ?? await getTemporaryDirectory();
      if (!await dir.exists()) return 0;
      final cutoff = (now ?? DateTime.now()).subtract(maxAge);
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isEmpty ? '' : entity.uri.pathSegments.last;
        final stalePrefix = name.startsWith('sovereign-heart-') || name.startsWith('pull-');
        if (!stalePrefix) continue;
        try {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete();
            removed++;
          }
        } catch (_) {}
      }
    } catch (_) {}
    return removed;
  }
}
