import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/filter/content_filter.dart';
import '../../../data/ytdlp/ytdlp_service.dart';

/// Resolves a video through yt-dlp and plays the direct stream with ExoPlayer
/// (video_player). No WebView, no embedded site player, no ads.
class StreamPlayerScreen extends StatefulWidget {
  const StreamPlayerScreen({super.key, required this.video, this.service});

  final YtdlpVideo video;
  final YtdlpService? service;

  @override
  State<StreamPlayerScreen> createState() => _StreamPlayerScreenState();
}

class _StreamPlayerScreenState extends State<StreamPlayerScreen> {
  late final YtdlpService _service = widget.service ?? YtdlpService();
  VideoPlayerController? _controller;
  String _status = 'Resolving stream…';
  String? _error;
  bool _audioOnly = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    setState(() {
      _status = 'Resolving stream…';
      _error = null;
    });
    try {
      await ContentFilter.instance.load();
      if (!ContentFilter.instance
          .allowsVideo(webpageUrl: widget.video.webpageUrl, ageLimit: widget.video.ageLimit)) {
        setState(() => _error = 'This video is blocked by the content filter.');
        return;
      }
      final YtdlpVideo resolved =
          await _service.extract(widget.video.webpageUrl, audioOnly: _audioOnly);
      if (resolved.streamUrl.isEmpty) {
        setState(() => _error = 'yt-dlp did not return a playable stream.');
        return;
      }
      await _controller?.dispose();
      final VideoPlayerController controller =
          VideoPlayerController.networkUrl(Uri.parse(resolved.streamUrl));
      await controller.initialize();
      controller.addListener(_onTick);
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _status = resolved.title.isEmpty ? widget.video.title : resolved.title;
      });
    } catch (error) {
      setState(() => _error = error.toString());
    }
  }

  void _onTick() {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !mounted) {
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? controller = _controller;
    return Scaffold(
      appBar: AppBar(
        title: Text(_status, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          IconButton(
            tooltip: _audioOnly ? 'Video' : 'Audio only',
            icon: Icon(_audioOnly ? Icons.videocam : Icons.headphones),
            onPressed: () {
              setState(() => _audioOnly = !_audioOnly);
              _resolve();
            },
          ),
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(Icons.refresh),
            onPressed: _resolve,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (controller != null && controller.value.isInitialized)
            AspectRatio(
              aspectRatio: controller.value.aspectRatio == 0 ? 16 / 9 : controller.value.aspectRatio,
              child: VideoPlayer(controller),
            )
          else if (_error == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          if (controller != null && controller.value.isInitialized)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  VideoProgressIndicator(controller, allowScrubbing: true, padding: const EdgeInsets.symmetric(vertical: 8)),
                  Row(
                    children: <Widget>[
                      IconButton(
                        icon: Icon(controller.value.isPlaying ? Icons.pause : Icons.play_arrow),
                        onPressed: () {
                          controller.value.isPlaying ? controller.pause() : controller.play();
                        },
                      ),
                      Text(
                        '${_clock(controller.value.position)} / ${_clock(controller.value.duration)}',
                      ),
                    ],
                  ),
                  Text(widget.video.title, style: Theme.of(context).textTheme.titleMedium),
                  if (widget.video.uploader.isNotEmpty)
                    Text(widget.video.uploader, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _clock(Duration d) {
    final int minutes = d.inMinutes.remainder(60);
    final int seconds = d.inSeconds.remainder(60).abs();
    final String tail = seconds.toString().padLeft(2, '0');
    if (d.inHours > 0) {
      return '${d.inHours}:${minutes.toString().padLeft(2, '0')}:$tail';
    }
    return '$minutes:$tail';
  }
}
