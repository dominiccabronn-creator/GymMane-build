import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../services/motion_catalog.dart';

class SovereignMotion extends StatelessWidget {
  const SovereignMotion({super.key, required this.exerciseId, required this.fallback,
    required this.height, required this.radius, required this.live, this.loops});
  final String exerciseId;
  final Widget fallback;
  final double height, radius;
  final bool live;
  final int? loops;
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, List<MotionClip>>>(
    future: MotionCatalog.load(),
    builder: (context, snapshot) {
      final clips = snapshot.data?[exerciseId];
      if (clips == null || clips.isEmpty) return fallback;
      if (!live) return ClipRRect(borderRadius: BorderRadius.circular(radius),
        child: SizedBox(height: height, child: Image.asset(clips.first.poster,
          fit: BoxFit.contain, errorBuilder: (_, _, _) => fallback)));
      return _MotionTile(key: ValueKey((exerciseId, loops)), clips: clips,
          fallback: fallback, height: height, radius: radius, loops: loops);
    });
}

class _MotionTile extends StatefulWidget {
  const _MotionTile({super.key, required this.clips, required this.fallback,
    required this.height, required this.radius, this.loops});
  final List<MotionClip> clips;
  final Widget fallback;
  final double height, radius;
  final int? loops;
  @override
  State<_MotionTile> createState() => _MotionTileState();
}

class _MotionTileState extends State<_MotionTile> with WidgetsBindingObserver {
  int _angle = 0;
  double _speed = 1;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) setState(() {});
  }
  @override
  Widget build(BuildContext context) => _MotionPlayer(
    key: ValueKey(widget.clips[_angle].video),
    clip: widget.clips[_angle], fallback: widget.fallback,
    height: widget.height, radius: widget.radius, loop: widget.loops == null,
    active: WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed && TickerMode.of(context),
    speed: _speed,
    controls: widget.height >= 200 ? Row(children: [
      PopupMenuButton<double>(
        tooltip: 'Tempo', initialValue: _speed,
        onSelected: (v) => setState(() => _speed = v),
        itemBuilder: (_) => [for (final v in [.25,.5,1.0,1.5])
          PopupMenuItem(value: v, child: Text(v.toString() + '×'))],
        child: Padding(padding: const EdgeInsets.all(12), child: Text(_speed.toString() + '×'))),
      const Spacer(),
      if (widget.clips.length > 1)
        PopupMenuButton<int>(tooltip: 'Unghi', initialValue: _angle,
          onSelected: (v) => setState(() => _angle = v),
          itemBuilder: (_) => [for (var i = 0; i < widget.clips.length; i++)
            PopupMenuItem(value: i, child: Text(widget.clips[i].angle))]),
    ]) : null);
}

class _MotionPlayer extends StatefulWidget {
  const _MotionPlayer({super.key, required this.clip, required this.fallback,
    required this.height, required this.radius, required this.loop, required this.active,
    required this.speed, this.controls});
  final MotionClip clip;
  final Widget fallback;
  final double height, radius, speed;
  final bool loop, active;
  final Widget? controls;
  @override
  State<_MotionPlayer> createState() => _MotionPlayerState();
}

class _MotionPlayerState extends State<_MotionPlayer> {
  late final VideoPlayerController _c;
  bool _ready = false, _failed = false;
  @override
  void initState() {
    super.initState();
    _c = VideoPlayerController.asset(widget.clip.video,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    unawaited(_open());
  }
  Future<void> _open() async {
    try {
      await _c.initialize();
      if (!mounted) return;
      await _c.setVolume(0);
      if (!mounted) return;
      await _c.setLooping(widget.loop);
      if (!mounted) return;
      await _c.setPlaybackSpeed(widget.speed);
      if (!mounted) return;
      if (widget.active) await _c.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }
  Future<void> _sync(bool speedChanged) async {
    try {
      if (!widget.active) await _c.pause();
      if (speedChanged && mounted) await _c.setPlaybackSpeed(widget.speed);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }
  @override
  void didUpdateWidget(covariant _MotionPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ready && (oldWidget.active != widget.active || oldWidget.speed != widget.speed)) {
      unawaited(_sync(oldWidget.speed != widget.speed));
    }
  }
  @override
  void dispose() { unawaited(_c.dispose()); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.fallback;
    return ClipRRect(borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox(height: widget.height, child: ColoredBox(color: Colors.white,
        child: Stack(fit: StackFit.expand, children: [
          if (_ready)
            Center(child: AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)))
          else Image.asset(widget.clip.poster, fit: BoxFit.contain,
            errorBuilder: (_, _, _) => widget.fallback),
          if (_ready && widget.controls != null)
            Positioned(bottom: 0,left: 0,right: 0,child: Material(
              color: Theme.of(context).colorScheme.surface,
              child: Row(children: [
                ValueListenableBuilder<VideoPlayerValue>(valueListenable: _c,
                  builder: (context, value, _) => IconButton(
                    tooltip: value.isPlaying ? 'Pause' : 'Play',
                    onPressed: !widget.active ? null : () async {
                      if (value.isPlaying) { await _c.pause(); }
                      else {
                        if (value.position >= value.duration) await _c.seekTo(Duration.zero);
                        if (mounted && widget.active) await _c.play();
                      }
                    },
                    icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow))),
                Expanded(child: widget.controls!),
              ]))),
        ]))));
  }
}
