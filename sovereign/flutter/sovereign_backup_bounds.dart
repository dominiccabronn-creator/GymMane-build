import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Parse the limited ZIP subset produced by GymMane. Bound inflation before
/// handing decoded data to the existing restore code; reject ZIP64 and encryption.
const backupByteLimit = 128 * 1024 * 1024;
const backupEntryLimit = 4096;
const heartSnapshotEntry = 'sovereign-heart-v1.json';
const heartSnapshotV2Entry = 'sovereign-heart-v2.ndjson.gz';

class _BoundedSink implements Sink<List<int>> {
  _BoundedSink(this.limit);
  final int limit;
  final BytesBuilder bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> data) {
    if (data.length > limit - bytes.length) {
      throw const FormatException('ZIP expansion limit');
    }
    bytes.add(data);
  }

  @override
  void close() {}
}

Archive decodeBoundedBackup(Uint8List bytes) {
  if (bytes.length < 22 || bytes.length > backupByteLimit) {
    throw const FormatException('ZIP size limit');
  }
  final view = ByteData.sublistView(bytes);
  int u16(int at) => view.getUint16(at, Endian.little);
  int u32(int at) => view.getUint32(at, Endian.little);
  Never bad() => throw const FormatException('Invalid backup ZIP');
  var end = bytes.length - 22;
  final minimum = (end - 65535).clamp(0, end).toInt();
  while (end >= minimum &&
      (u32(end) != 0x06054b50 || end + 22 + u16(end + 20) != bytes.length)) {
    end--;
  }
  if (end < minimum || u16(end + 4) != 0 || u16(end + 6) != 0) bad();
  final count = u16(end + 10);
  if (count != u16(end + 8) || count == 0 || count > backupEntryLimit) bad();
  final centralStart = u32(end + 16);
  if (centralStart + u32(end + 12) != end) bad();
  var central = centralStart;
  var expanded = 0;
  final seen = <String>{};
  final archive = Archive();
  final spans = <(int, int)>[];
  for (var i = 0; i < count; i++) {
    if (central + 46 > end || u32(central) != 0x02014b50) bad();
    final flags = u16(central + 8);
    final method = u16(central + 10);
    final crc = u32(central + 16);
    final compressed = u32(central + 20);
    final size = u32(central + 24);
    final nameLen = u16(central + 28);
    final extra = u16(central + 30);
    final comment = u16(central + 32);
    final local = u32(central + 42);
    final next = central + 46 + nameLen + extra + comment;
    if (next > end || nameLen == 0 || nameLen > 512 ||
        u16(central + 34) != 0 || (flags & ~0x080e) != 0 ||
        (method != 0 && method != 8) || size > backupByteLimit - expanded) {
      bad();
    }
    final name = utf8.decode(bytes.sublist(central + 46, central + 46 + nameLen));
    final directory = name.endsWith('/');
    final parts = (directory ? name.substring(0, name.length - 1) : name).split('/');
    if (name.contains('\\') || name.contains(':') ||
        name.runes.any((r) => r < 32 || r == 127) ||
        parts.any((p) => p.isEmpty || p == '.' || p == '..') ||
        !seen.add(name)) {
      bad();
    }
    if (local + 30 > centralStart || u32(local) != 0x04034b50 ||
        u16(local + 6) != flags || u16(local + 8) != method ||
        u16(local + 26) != nameLen) bad();
    final dataStart = local + 30 + nameLen + u16(local + 28);
    final dataEnd = dataStart + compressed;
    if (dataEnd > centralStart || dataStart > centralStart) bad();
    for (var j = 0; j < nameLen; j++) {
      if (bytes[local + 30 + j] != bytes[central + 46 + j]) bad();
    }
    if ((flags & 8) == 0 &&
        (u32(local + 14) != crc || u32(local + 18) != compressed ||
         u32(local + 22) != size)) bad();
    if (spans.any((s) => local < s.$2 && s.$1 < dataEnd)) bad();
    spans.add((local, dataEnd));
    final Uint8List payload;
    if (method == 0) {
      if (compressed != size) bad();
      payload = Uint8List.sublistView(bytes, dataStart, dataEnd);
    } else {
      final sink = _BoundedSink(size);
      final decoder = io.ZLibDecoder(raw: true).startChunkedConversion(sink);
      for (var offset = dataStart; offset < dataEnd;) {
        final stop = (offset + 16384).clamp(offset, dataEnd).toInt();
        decoder.addSlice(bytes, offset, stop, false);
        offset = stop;
      }
      decoder.close();
      payload = sink.bytes.takeBytes();
    }
    if (payload.length != size || getCrc32(payload) != crc) bad();
    expanded += size;
    if (directory) {
      if (size != 0) bad();
    } else {
      archive.addFile(ArchiveFile.noCompress(name, size, payload));
    }
    central = next;
  }
  if (central != end) bad();
  return archive;
}

const backupMediaGroups = [
  'media', 'noteMedia', 'shotMedia', 'momentMedia', 'foodMedia', 'passMedia',
];

void validateBackupReferences(Archive archive, Map<String, dynamic> state) {
  // Do not mistake a sensor-only JSON file or an empty map for a state backup.
  if (!state.containsKey('profile') && !state.containsKey('sessions') &&
      !state.containsKey('routines')) {
    throw const FormatException('Missing GymMane state');
  }
  for (final group in backupMediaGroups) {
    final map = state[group];
    if (map == null) continue;
    if (map is! Map) throw const FormatException('Invalid media map');
    for (final entry in map.entries) {
      final path = entry.value;
      if (entry.key is! String || path is! String || path.isEmpty ||
          !RegExp(r'\.[a-zA-Z0-9]{1,10}$').hasMatch(path) ||
          archive.findFile(path)?.isFile != true ||
          archive.findFile(path)!.size == 0) {
        throw const FormatException('Missing or invalid referenced media');
      }
    }
  }
  final alarm = state['alarmSound'];
  if (alarm != null && (alarm is! String || alarm.contains('/') ||
      alarm.contains('\\') || alarm.contains(':') ||
      archive.findFile('alarm/$alarm')?.isFile != true)) {
    throw const FormatException('Missing alarm media');
  }
}


/// Content CRCs (not cryptographic authentication) for auto-backup deduplication.
/// Sorting prevents entry ordering and ZIP timestamps from masking changes.
int backupContentFingerprint(Archive archive) {
  final entries = archive.files.where((f) => f.isFile).toList()
    ..sort((a, b) => a.name.compareTo(b.name));
  final manifest = [
    for (final entry in entries)
      [entry.name, entry.size, getCrc32(entry.readBytes()!)],
  ];
  return getCrc32(utf8.encode(jsonEncode(manifest)));
}
