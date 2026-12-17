import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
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
  static const MethodChannel _pipChannel = MethodChannel('joetube/pip');

  VideoPlayerController? _controller;
  String _status = 'Resolving stream…';
  String? _error;
  String _errorDetails = '';
  bool _audioMissing = false;
  bool _audioOnly = false;
  StreamSubscription<YtdlpProgress>? _progressSub;
  double _downloadPercent = -1;
  String? _downloadedPath;

  bool get _downloading => _downloadPercent >= 0;

  Future<void> _download() async {
    if (_downloading) {
      return;
    }
    setState(() {
      _downloadPercent = 0;
      _downloadedPath = null;
    });
    final Directory base = await getApplicationDocumentsDirectory();
    final Directory target = Directory('${base.path}/JoeTube');
    await target.create(recursive: true);
    _progressSub = _service.progress.listen((YtdlpProgress progress) {
      if (!mounted) {
        return;
      }
      setState(() => _downloadPercent = progress.percent);
    });
    try {
      final YtdlpDownloadResult result = await _service.download(
        widget.video.webpageUrl,
        target.path,
        audioOnly: _audioOnly,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _downloadPercent = -1;
        _downloadedPath = result.succeeded
            ? (result.publicPath.isNotEmpty ? 'Downloads/JoeTube/${result.path.split('/').last}' : result.path)
            : null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.succeeded
              ? 'Saved: ${result.path}'
              : 'Download failed: ${result.error.isEmpty ? result.output : result.error}'),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _downloadPercent = -1);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download failed: $error')));
    } finally {
      await _progressSub?.cancel();
      _progressSub = null;
    }
  }

  Future<void> _enterPip() async {
    try {
      await _pipChannel.invokeMethod<bool>('enter');
    } catch (_) {
      // PiP is unavailable on this device or OS version.
    }
  }

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    setState(() {
      _status = 'Resolving stream…';
      _error = null;
      _errorDetails = '';
    });
    try {
      await ContentFilter.instance.load();
      if (ContentFilter.instance.blocksContent(
        webpageUrl: widget.video.webpageUrl,
        title: widget.video.title,
        uploader: widget.video.uploader,
        description: widget.video.description,
        ageLimit: widget.video.ageLimit,
      )) {
        setState(() => _error = 'This video is blocked by the content filter.');
        return;
      }
      final YtdlpVideo resolved =
          await _service.extract(widget.video.webpageUrl, audioOnly: _audioOnly);
      if (resolved.streamUrl.isEmpty) {
        setState(() {
          _error = 'yt-dlp did not return a playable stream.';
          _errorDetails = 'yt-dlp returned no stream URL for ${widget.video.webpageUrl}';
        });
        return;
      }
      if (resolved.audioUrl.isNotEmpty) {
        // Video-only stream: play it, but say so instead of pretending it has sound.
        _audioMissing = true;
      }
      // The bundled video_player has no Windows/Linux/macOS implementation, so
      // on desktop the resolved stream is handed to the system player.
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        final bool opened =
            await launchUrl(Uri.parse(resolved.streamUrl), mode: LaunchMode.externalApplication);
        if (!mounted) {
          return;
        }
        setState(() {
          _status = resolved.title.isEmpty ? widget.video.title : resolved.title;
          _error = opened ? null : 'The system player did not accept the stream.';
          _errorDetails = opened ? '' : 'launchUrl returned false for ${resolved.streamUrl}';
        });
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
      setState(() {
        _error = 'Could not resolve this link.';
        _errorDetails = error.toString();
      });
    }
  }

  Future<void> _diagnose() async {
    setState(() {
      _status = 'Running diagnostics, this takes a minute…';
      _errorDetails = '';
    });
    String report;
    try {
      report = await _service.probe(widget.video.webpageUrl);
    } catch (error) {
      report = 'diagnostics failed: $error';
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _status = widget.video.title;
      _errorDetails = report;
    });
    await _showReport('yt-dlp diagnostics', report);
  }

  /// Build details stay out of the visible dialog but stay in the copied text,
  /// so a paste still names the exact yt-dlp build being debugged.
  static String _visibleReport(String body) {
    return body
        .split('\n')
        .where((String line) =>
            !line.startsWith('yt-dlp ') &&
            !line.startsWith('version=') &&
            !line.startsWith('update=') &&
            !line.startsWith('js='))
        .join('\n')
        .trim();
  }

  Future<void> _showReport(String title, String body) {
    final String visible = _visibleReport(body);
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: SelectableText(
            visible.isEmpty ? body : visible,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: body));
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Copied. Paste it anywhere to send it.')),
              );
            },
            child: const Text('Copy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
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
    _progressSub?.cancel();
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
            tooltip: 'Download',
            icon: _downloading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(value: _downloadPercent / 100, strokeWidth: 2),
                  )
                : const Icon(Icons.download),
            onPressed: _download,
          ),
          IconButton(
            tooltip: 'Floating window',
            icon: const Icon(Icons.picture_in_picture_alt),
            onPressed: _enterPip,
          ),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      if (_errorDetails.isNotEmpty)
                        OutlinedButton(
                          onPressed: () => _showReport('yt-dlp details', _errorDetails),
                          child: const Text('Show details'),
                        ),
                      OutlinedButton(
                        onPressed: _diagnose,
                        child: const Text('Run diagnostics'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (_audioMissing)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'This stream is video only, so there is no sound. Download it to get the full file.',
                style: Theme.of(context).textTheme.bodySmall,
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
                  if (_downloadedPath != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('Saved: $_downloadedPath', style: Theme.of(context).textTheme.bodySmall),
                    ),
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
