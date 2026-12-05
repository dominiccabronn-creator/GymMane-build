import 'dart:convert';
import 'package:flutter/services.dart';

class MotionClip {
  const MotionClip(this.angle, this.video, this.poster);
  final String angle, video, poster;
}

/// Bundled, exercise-specific and explicitly reviewed assets only.
class MotionCatalog {
  static Future<Map<String, List<MotionClip>>>? _loading;
  static Future<Map<String, List<MotionClip>>> load() => _loading ??= _read();
  static Future<Map<String, List<MotionClip>>> _read() async {
    try {
      return parse(await rootBundle.loadString('assets/sovereign_motion/index.json'));
    } catch (_) { return const {}; }
  }
  static Map<String, List<MotionClip>> parse(String raw) {
    final Object? doc;
    try { doc = jsonDecode(raw); } catch (_) { return const {}; }
    if (doc is! Map || doc['schema'] != 1 || doc['exercises'] is! Map) return const {};
    final result = <String, List<MotionClip>>{};
    for (final entry in (doc['exercises'] as Map).entries) {
      final id = entry.key, data = entry.value;
      if (id is! String || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id) ||
          data is! Map || data['reviewed'] != true || data['fps'] != 30 || data['clips'] is! List) continue;
      final clips = <MotionClip>[], angles = <String>{};
      for (final item in data['clips'] as List) {
        if (item is! Map) continue;
        final angle = item['angle'], video = item['video'], poster = item['poster'];
        if (angle is! String || !const {'front','side','rear','threeQuarter'}.contains(angle) ||
            video is! String || poster is! String || !_valid(video,'.mp4') ||
            !_valid(poster,'.webp') || !angles.add(angle)) continue;
        clips.add(MotionClip(angle, video, poster));
      }
      if (clips.isNotEmpty) result[id] = List.unmodifiable(clips);
    }
    return Map.unmodifiable(result);
  }
  static bool _valid(String path, String suffix) => path.endsWith(suffix) &&
      RegExp(r'^assets/sovereign_motion/[A-Za-z0-9_-]+\.(?:mp4|webp).hasMatch(path);
}
).hasMatch(path);
}
