#!/usr/bin/env python3
"""Unsigned audit candidate. Apply only after the existing cumulative overlay."""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parent

def edit(path, old, new):
    p = root / path
    text = p.read_text(encoding="utf-8")
    if text.count(old) != 1:
        raise SystemExit(f"Data sovereignty anchor mismatch: {path}: {old[:80]!r}")
    p.write_text(text.replace(old, new, 1), encoding="utf-8")

def copy(path, target):
    dst = root / target
    if dst.exists():
        raise SystemExit(f"Refusing to overwrite {target}")
    shutil.copyfile(source / path, dst)

native = "android/app/src/main/kotlin/com/gymmane/app/"
copy("android/HeartSnapshot.kt", native + "HeartSnapshot.kt")
copy("flutter/sovereign_backup_bounds.dart", "lib/services/sovereign_backup_bounds.dart")
copy("flutter/sovereign_backup_bounds_test.dart", "test/sovereign_backup_bounds_test.dart")
copy("flutter/sovereign_heart_backup.dart", "lib/services/sovereign_heart_backup.dart")

edit(native + "SovereignHeartBridge.kt",
     '                    "history" -> {',
     '''                    "backupSnapshot", "validateSnapshot", "restoreSnapshot" -> {
                        check(recording == null) { "Stop sensor recording before backup or restore" }
                        if (call.method == "backupSnapshot") {
                            runDb(result, "SENSOR_BACKUP", "Sensor snapshot operation failed") {
                                HeartSnapshot.export(db.writableDatabase)
                            }
                        } else {
                            val snapshot = call.argument<String>("snapshot") ?: error("Missing snapshot")
                            val validateOnly = call.method == "validateSnapshot"
                            runDb(result, "SENSOR_BACKUP", "Sensor snapshot operation failed") {
                                HeartSnapshot.restore(db.writableDatabase, snapshot, validateOnly)
                                null
                            }
                        }
                    }
                    "backupSnapshotFile", "validateSnapshotFile", "restoreSnapshotFile" -> {
                        check(recording == null) { "Stop sensor recording before backup or restore" }
                        val path = call.argument<String>("path") ?: error("Missing snapshot path")
                        val file = cacheFile(path)
                        if (call.method == "backupSnapshotFile") {
                            runDb(result, "SENSOR_BACKUP", "Sensor snapshot operation failed") {
                                HeartSnapshot.exportFile(db.writableDatabase, file)
                                null
                            }
                        } else {
                            val validateOnly = call.method == "validateSnapshotFile"
                            runDb(result, "SENSOR_BACKUP", "Sensor snapshot operation failed") {
                                HeartSnapshot.restoreFile(db.writableDatabase, file, validateOnly)
                                null
                            }
                        }
                    }
                    "history" -> {''')

store = "lib/services/local_store.dart"
edit(store, '  SharedPreferences? _prefs;', '''  SharedPreferences? _prefs;
  final persistenceFailure = ValueNotifier<String?>(null);
  bool _corruptState = false;
  bool get isCorrupt => _corruptState;
  Future<void> _writeTail = Future<void>.value();
  String? _pendingText;
  int _writeGeneration = 0;

  static bool validStoredState(String? raw) {
    if (raw == null) return true;
    try {
      return jsonDecode(raw) is Map<String, dynamic>;
    } catch (_) {
      return false;
    }
  }''')
edit(store, '      raw = _prefs?.getString(_key);', '      raw = _pendingText ?? _prefs?.getString(_key);')
edit(store, '    return decodeState(raw);', '''    if (!validStoredState(raw)) {
      _corruptState = true;
      persistenceFailure.value = 'Stored state is invalid; writes blocked to preserve original data.';
    }
    return decodeState(raw);''')
edit(store, '''  Future<void> save(Map<String, dynamic> data, {Map<String, String> raw = const {}}) async {
    try {
      var text = encode(data);
      for (final e in raw.entries) {
        text = text.replaceFirst(jsonEncode(rawMark(e.key)), e.value);
      }
      final link = ServerLink.instance;
      if (link.available) {
        link.push(text);
        return;
      }
      await _prefs?.setString(_key, text);
    } catch (e) {
      debugPrint('Store.save failed: $e');
    }
  }''', '''  Future<void> save(Map<String, dynamic> data, {Map<String, String> raw = const {}}) async {
    await saveChecked(data, raw: raw);
  }

  Future<bool> saveChecked(Map<String, dynamic> data, {Map<String, String> raw = const {}}) =>
      _writeChecked(data, raw: raw, allowCorruptRecovery: false);

  /// Explicit recovery write used only after restoring a verified backup ZIP.
  Future<bool> recoverChecked(Map<String, dynamic> data) =>
      _writeChecked(data, allowCorruptRecovery: true);

  Future<bool> _writeChecked(
    Map<String, dynamic> data, {
    Map<String, String> raw = const {},
    required bool allowCorruptRecovery,
  }) {
    final String text;
    try {
      var encoded = encode(data);
      for (final e in raw.entries) {
        encoded = encoded.replaceFirst(jsonEncode(rawMark(e.key)), e.value);
      }
      if ((raw.isNotEmpty || allowCorruptRecovery) && !validStoredState(encoded)) {
        throw const FormatException('Invalid state');
      }
      text = encoded;
    } catch (_) {
      persistenceFailure.value = 'State encoding failed.';
      return Future.value(false);
    }
    if (_corruptState && !allowCorruptRecovery) return Future.value(false);
    // Preserve synchronous read-your-writes while disk operations serialize.
    final generation = ++_writeGeneration;
    _pendingText = text;
    final operation = _writeTail.then((_) async {
      try {
        if (_corruptState && !allowCorruptRecovery) return false;
        final link = ServerLink.instance;
        if (link.available) {
          link.push(text);
          if (allowCorruptRecovery) _corruptState = false;
          persistenceFailure.value = null;
          return true;
        }
        final prefs = _prefs;
        if (prefs == null || !await prefs.setString(_key, text)) {
          throw StateError('State write failed');
        }
        if (allowCorruptRecovery) _corruptState = false;
        persistenceFailure.value = null;
        return true;
      } catch (_) {
        persistenceFailure.value = 'State write failed; export and verify recovery before closing.';
        return false;
      } finally {
        if (generation == _writeGeneration) _pendingText = null;
      }
    });
    _writeTail = operation.then<void>((_) {});
    return operation;
  }''')

core = "lib/state/fit_core.dart"
edit(core, '  Map<String, String>? _storing;', '''  Future<bool> persistChecked() {
    _dataRev++;
    _saveDebounce?.cancel();
    _saveDebounce = null;
    if (_loading) return Future.value(false);
    return Store.instance.saveChecked(toJson());
  }

  Future<bool> persistRecoveredChecked() {
    _dataRev++;
    _saveDebounce?.cancel();
    _saveDebounce = null;
    if (_loading) return Future.value(false);
    return Store.instance.recoverChecked(toJson());
  }

  Map<String, String>? _storing;''')

alarm = "lib/services/alarm_store.dart"
edit(alarm, '  static Future<void> clear() => _clear();', '''  static int _restoreSequence = 0;

  // Stage a replacement without clearing the previous alarm file.
  static Future<String?> stageBackup(String name, Uint8List bytes) async {
    if (_dir == null || !audioExtensions.contains(_ext(name))) return null;
    try {
      final base = 'alarm-restore-\u0024{DateTime.now().microsecondsSinceEpoch}-\u0024{_restoreSequence++}.\u0024{_ext(name)}';
      await File('\u0024_dir/\u0024base').writeAsBytes(bytes, flush: true);
      return base;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() => _clear();'''.replace(r"\u0024", "$"))

backup = "lib/services/backup_zip.dart"
edit(backup, "import 'media_store.dart';", """import 'media_store.dart';
import 'rest_alarm.dart';
import 'sovereign_backup_bounds.dart';
import 'sovereign_heart_backup.dart';""")
edit(backup, 'Future<Uint8List> buildBackupZip() async {', '''Future<Uint8List> buildBackupZip() async => (await buildBackupZipWithFingerprint()).zip;

Future<({Uint8List zip, int fingerprint})> buildBackupZipWithFingerprint() async {''')
edit(backup, '  return ZipEncoder().encodeBytes(archive);', '''  final sensorBytes = await SovereignHeartBackup.exportBytes();
  if (sensorBytes != null) {
    archive.addFile(ArchiveFile.noCompress(heartSnapshotV2Entry, sensorBytes.length, sensorBytes));
  }
  final zip = ZipEncoder().encodeBytes(archive);
  final verified = decodeBoundedBackup(zip);
  _validatedState(verified);
  return (zip: zip, fingerprint: backupContentFingerprint(verified));''')
p = root / backup
s = p.read_text(encoding="utf-8")
start = s.index("bool isValidBackupZip(")
end = s.index("Future<bool?> mergeBackupZip(", start)
s = s[:start] + '''Map<String, dynamic> _validatedState(Archive archive) {
  final jsonFile = _findJson(archive);
  if (jsonFile == null || jsonFile.name == heartSnapshotEntry) {
    throw const FormatException('Missing state');
  }
  final decoded = jsonDecode(utf8.decode(jsonFile.readBytes() ?? const []));
  if (decoded is! Map<String, dynamic>) throw const FormatException('Invalid state');
  validateBackupReferences(archive, decoded);
  return decoded;
}

bool isValidBackupZip(Uint8List zipBytes) {
  try {
    _validatedState(decodeBoundedBackup(zipBytes));
    return true;
  } catch (_) {
    return false;
  }
}

bool _restoring = false;

Future<bool> restoreBackupZip(Uint8List zipBytes) async {
  if (_restoring || (fit.session != null && !fit.session!.complete)) return false;
  _restoring = true;
  final added = <String>[];
  Map<String, dynamic>? before;
  var stateTouched = false;
  var rollbackOk = true;
  var committed = false;
  final recoveringCorrupt = Store.instance.isCorrupt;
  final oldAlarm = fit.alarmSound;
  final oldAlarmName = fit.alarmSoundName;
  try {
    final archive = decodeBoundedBackup(zipBytes);
    final data = _validatedState(archive);
    final snapshotV2 = archive.findFile(heartSnapshotV2Entry);
    final Uint8List? sensorV2 = snapshotV2?.readBytes();
    final snapshotV1 = sensorV2 == null ? archive.findFile(heartSnapshotEntry) : null;
    final String? sensorV1 = snapshotV1 == null ? null :
        utf8.decode(snapshotV1.readBytes() ?? const []);
    if (sensorV2 != null) {
      await SovereignHeartBackup.restoreBytes(sensorV2, validateOnly: true);
    } else if (sensorV1 != null) {
      await SovereignHeartBackup.restore(sensorV1, validateOnly: true);
    }
    if (!recoveringCorrupt) {
      if (!await fit.persistChecked()) return false;
      before = jsonDecode(jsonEncode(Store.finite(fit.toJson()))) as Map<String, dynamic>;
    }
    Future<Map<String, String>> stage(String group) async {
      final result = <String, String>{};
      final map = (data[group] as Map?) ?? const {};
      for (final entry in map.entries) {
        final path = entry.value as String;
        final bytes = archive.findFile(path)!.readBytes()!;
        // Use a trusted generated basename, never an imported exercise ID.
        final name = await MediaStore.saveBytes('restore', MediaStore.extOf(path), bytes);
        if (name == null) throw StateError('Media staging failed');
        added.add(name);
        result[entry.key as String] = name;
      }
      return result;
    }

    final media = await stage('media');
    final notes = await stage('noteMedia');
    final shots = await stage('shotMedia');
    final moments = await stage('momentMedia');
    final foods = await stage('foodMedia');
    final passes = await stage('passMedia');
    final alarmName = data['alarmSound'] as String?;
    final String? alarmBase;
    if (alarmName != null) {
      alarmBase = await AlarmStore.stageBackup(alarmName,
          archive.findFile('alarm/$alarmName')!.readBytes()!);
      if (alarmBase == null) throw StateError('Alarm staging failed');
    } else {
      alarmBase = null;
    }

    stateTouched = true;
    if (!fit.tryApplyBackup(data, restoredMedia: media, restoredNoteMedia: notes,
        restoredShots: shots, restoredMoments: moments, restoredFoods: foods,
        restoredPasses: passes)) throw StateError('State restore failed');
    if (alarmBase != null) {
      fit.setAlarmSound(alarmBase, (data['alarmSoundName'] as String?) ?? alarmBase);
    } else {
      fit.alarmSound = null;
      fit.alarmSoundName = null;
      RestAlarm.instance.customSoundPath = null;
    }
    final persisted = recoveringCorrupt
        ? await fit.persistRecoveredChecked()
        : await fit.persistChecked();
    if (!persisted) throw StateError('Restore persistence failed');
    if (sensorV2 != null) {
      await SovereignHeartBackup.restoreBytes(sensorV2, validateOnly: false);
    } else if (sensorV1 != null) {
      await SovereignHeartBackup.restore(sensorV1, validateOnly: false);
    }
    committed = true;
    // Keep old media and alarms until crash-safe cross-store recovery exists.
    return true;
  } catch (_) {
    if (stateTouched && before != null) {
      try {
        rollbackOk = fit.tryApplyBackup(before);
        fit.alarmSound = oldAlarm;
        fit.alarmSoundName = oldAlarmName;
        RestAlarm.instance.customSoundPath = fit.alarmSoundPath;
        rollbackOk = await fit.persistChecked() && rollbackOk;
      } catch (_) {
        rollbackOk = false;
      }
    }
    return false;
  } finally {
    if (!committed && rollbackOk) {
      for (final name in added) {
        await MediaStore.delete(name);
      }
    }
    _restoring = false;
  }
}

''' + s[end:]
# Existing automatic merge retains local Polar data; don't silently replace it.
s = s.replace("archive = ZipDecoder().decodeBytes(zipBytes);", "archive = decodeBoundedBackup(zipBytes);")
s = s.replace("    if (jsonFile == null) return null;", "    if (jsonFile == null || jsonFile.name == heartSnapshotEntry) return null;")
s = s.replace("    incoming = decoded;", "    validateBackupReferences(archive, decoded);\n    incoming = decoded;")
s = s.replace("  fit.persistNow();", "  if (!await fit.persistChecked()) return null;")
s = s.replace("  if (fit.tryApplyBackup(out)) return true;", "  if (fit.tryApplyBackup(out) && await fit.persistChecked()) return true;")
p.write_text(s, encoding="utf-8")
# The old test explicitly accepted destructive partial restore. Replace its
# expectation with the safer contract rather than deleting the test.
test = "test/backup_zip_test.dart"
edit(test, "a day whose photos are missing from the zip is dropped, not left broken",
     "a ZIP with missing referenced photos is rejected without replacing current state")
edit(test, '''    fit.resetAllData();
    expect(await restoreBackupZip(ZipEncoder().encodeBytes(stripped)), true);
    expect(fit.timeline, isEmpty);''', '''    expect(await restoreBackupZip(ZipEncoder().encodeBytes(stripped)), false);
    expect(fit.timeline, hasLength(1));''')

app = "lib/app/gymmane_app.dart"
edit(app, "import '../state/fit_state.dart';", """import '../state/fit_state.dart';
import '../services/local_store.dart';
import '../widgets/sovereign_persistence_notice.dart';""")
copy("flutter/sovereign_persistence_notice.dart", "lib/widgets/sovereign_persistence_notice.dart")
edit(app, "child: kIsWeb ? _WebFrame(child: child!) : KeyboardGuard(child: _ButtonNavScrim(child: child!)),",
     """child: SovereignPersistenceNotice(
              failure: Store.instance.persistenceFailure,
              child: kIsWeb ? _WebFrame(child: child!) : KeyboardGuard(child: _ButtonNavScrim(child: child!)),
            ),""")

auto = "lib/services/auto_backup.dart"
edit(auto, "import 'package:archive/archive.dart';\n", "")
edit(auto, '''    fit.persistNow();
    final crc = getCrc32(utf8.encode(jsonEncode(Store.finite(fit.toJson()))));
    if (!force && crc == _lastCrc && lastAt != null) {
      lastAt = DateTime.now();
      return true;
    }
    final zip = await buildBackupZip();
    if (!isValidBackupZip(zip)) return false;''', '''    if (!await fit.persistChecked()) return false;
    // Compare verified backup content (including sensor changes) without double-decoding.
    final (:zip, fingerprint: crc) = await buildBackupZipWithFingerprint();
    if (!force && crc == _lastCrc && lastAt != null) {
      lastAt = DateTime.now();
      return true;
    }''')
# Keep the existing automatic merge path but prevent imported exercise IDs
# from becoming filesystem paths. A complete transactional merge is separate.
edit(backup, "await MediaStore.saveBytes(id, MediaStore.extOf(path), bytes)",
     "await MediaStore.saveBytes('restore', MediaStore.extOf(path), bytes)")

copy("flutter/sovereign_persistence_test.dart", "test/sovereign_persistence_test.dart")

print("Data Sovereignty audit candidate applied (unsigned tests only).")
