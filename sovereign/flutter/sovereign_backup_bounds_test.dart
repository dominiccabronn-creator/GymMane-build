import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/sovereign_backup_bounds.dart';

Uint8List zip(Map<String, String> files) {
  final archive = Archive();
  for (final e in files.entries) {
    archive.addFile(ArchiveFile.string(e.key, e.value));
  }
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  test('deduplication includes sensor-only changes and ignores entry order', () {
    final a = decodeBoundedBackup(zip({'gymmane.json': '{}', heartSnapshotEntry: 'one'}));
    final b = decodeBoundedBackup(zip({heartSnapshotEntry: 'one', 'gymmane.json': '{}'}));
    final c = decodeBoundedBackup(zip({'gymmane.json': '{}', heartSnapshotEntry: 'two'}));
    expect(backupContentFingerprint(a), backupContentFingerprint(b));
    expect(backupContentFingerprint(a), isNot(backupContentFingerprint(c)));
    final v2a = decodeBoundedBackup(zip({'gymmane.json': '{}', heartSnapshotV2Entry: 'gz-one'}));
    final v2b = decodeBoundedBackup(zip({heartSnapshotV2Entry: 'gz-one', 'gymmane.json': '{}'}));
    final v2c = decodeBoundedBackup(zip({'gymmane.json': '{}', heartSnapshotV2Entry: 'gz-two'}));
    expect(backupContentFingerprint(v2a), backupContentFingerprint(v2b));
    expect(backupContentFingerprint(v2a), isNot(backupContentFingerprint(v2c)));
  });

  test('valid ZIP and media references', () {
    final a = decodeBoundedBackup(zip({'gymmane.json': '{}', 'media/a.png': 'abc'}));
    validateBackupReferences(a, {'profile': {}, 'media': {'a': 'media/a.png'}});
    expect(utf8.decode(a.findFile('media/a.png')!.readBytes()!), 'abc');
  });

  test('missing referenced file or invalid media map rejects', () {
    final a = decodeBoundedBackup(zip({'gymmane.json': '{}'}));
    expect(() => validateBackupReferences(a, {'profile': {}, 'shotMedia': {'a': 'timeline/a.png'}}),
        throwsFormatException);
    expect(() => validateBackupReferences(a, {'profile': {}, 'media': []}), throwsFormatException);
    expect(() => validateBackupReferences(a, {}), throwsFormatException);
  });

  test('traversal, invalid CRC and advertised expansion rejected', () {
    expect(() => decodeBoundedBackup(zip({'../evil.json': '{}'})), throwsFormatException);
    final data = zip({'gymmane.json': 'abc'});
    final view = ByteData.sublistView(data);
    final end = data.length - 22;
    final central = view.getUint32(end + 16, Endian.little);
    view.setUint32(central + 16, 0, Endian.little);
    expect(() => decodeBoundedBackup(data), throwsFormatException);
    final huge = zip({'gymmane.json': '{}'});
    final h = ByteData.sublistView(huge);
    final at = h.getUint32(huge.length - 22 + 16, Endian.little);
    h.setUint32(at + 24, backupByteLimit + 1, Endian.little);
    expect(() => decodeBoundedBackup(huge), throwsFormatException);
  });

  test('truncated archive rejects', () {
    final data = zip({'gymmane.json': '{}'});
    expect(() => decodeBoundedBackup(Uint8List.sublistView(data, 0, data.length - 1)),
        throwsFormatException);
  });
}
