import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/media_item.dart';
import '../../providers/player_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/sleep_timer_sheet.dart';
import '../../widgets/speed_sheet.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  bool _fullscreen = false;
  bool _controlsVisible = true;
  final FocusNode _focusNode = FocusNode(debugLabel: 'player');

  @override
  void dispose() {
    _focusNode.dispose();
    if (_fullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  Future<void> _toggleFullscreen() async {
    setState(() => _fullscreen = !_fullscreen);
    if (_fullscreen) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  Future<void> _enterPip() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (!Platform.isAndroid) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('player.pipUnsupported'))));
      return;
    }
    try {
      await const MethodChannel('joetube/pip').invokeMethod<void>('enter');
    } on PlatformException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('player.pipUnsupported'))));
    } on MissingPluginException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('player.pipUnsupported'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PlayerProvider player = context.watch<PlayerProvider>();
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final MediaItem? item = player.current;

    if (item == null) {
      return EmptyState(
        icon: Icons.play_circle_outline,
        title: l10n.t('player.nothingPlaying'),
        body: l10n.t('player.nothingPlayingBody'),
      );
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.space): player.togglePlay,
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            player.seek(player.position + const Duration(seconds: 10)),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            player.seek(player.position - const Duration(seconds: 10)),
        const SingleActivator(LogicalKeyboardKey.keyF): _toggleFullscreen,
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_fullscreen) {
            _toggleFullscreen();
          } else {
            widget.onBack?.call();
          }
        },
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        child: Container(
          color: AppColors.black,
          child: Column(
            children: <Widget>[
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    _surface(player, item, settings),
                    if (player.brightness < 1)
                      IgnorePointer(
                        child: Container(color: Colors.black.withValues(alpha: 1 - player.brightness)),
                      ),
                    // The official YouTube player brings its own controls; an
                    // overlay here would swallow its taps, so it is skipped for
                    // YouTube and only the transport bar below is used.
                    if (item.sourceType != MediaSourceType.youtube)
                      GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => setState(() => _controlsVisible = !_controlsVisible),
                        onDoubleTap: () => player.seek(player.position + const Duration(seconds: 10)),
                        child: AnimatedOpacity(
                          opacity: _controlsVisible ? 1 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: _controls(context, player, item, l10n, settings),
                        ),
                      ),
                  ],
                ),
              ),
              _transport(player, item, l10n),
            ],
          ),
        ),
      ),
    );
  }

  Widget _surface(PlayerProvider player, MediaItem item, SettingsProvider settings) {
    if (item.sourceType == MediaSourceType.youtube) {
      return YoutubeSurface(videoId: item.sourceId, title: item.title);
    }
    if (player.hasVideoSurface) {
      final VideoPlayerController controller = player.videoController!;
      return Center(
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio == 0 ? 16 / 9 : controller.value.aspectRatio,
          child: VideoPlayer(controller),
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            item.kind == MediaKind.audio ? Icons.graphic_eq : Icons.movie_outlined,
            size: 72,
            color: AppColors.orange,
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              item.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.white),
            ),
          ),
          if (player.error != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(player.error!, style: const TextStyle(color: AppColors.danger)),
          ],
        ],
      ),
    );
  }

  Widget _controls(
    BuildContext context,
    PlayerProvider player,
    MediaItem item,
    AppLocalizations l10n,
    SettingsProvider settings,
  ) {
    if (player.locked) {
      return Align(
        alignment: Alignment.center,
        child: IconButton(
          tooltip: l10n.t('player.unlock'),
          onPressed: player.toggleLock,
          icon: const Icon(Icons.lock_outline, color: AppColors.white, size: 34),
        ),
      );
    }
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Colors.black54, Colors.transparent, Colors.black87],
          stops: <double>[0, 0.45, 1],
        ),
      ),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
            child: Row(
              children: <Widget>[
                if (widget.onBack != null)
                  IconButton(
                    tooltip: l10n.t('common.back'),
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back, color: AppColors.white),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        item.author ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.silver, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.t('player.pip'),
                  onPressed: _enterPip,
                  icon: const Icon(Icons.picture_in_picture_alt_outlined, color: AppColors.white),
                ),
                IconButton(
                  tooltip: l10n.t('player.fullscreen'),
                  onPressed: _toggleFullscreen,
                  icon: Icon(_fullscreen ? Icons.fullscreen_exit : Icons.fullscreen, color: AppColors.white),
                ),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                IconButton(
                  tooltip: l10n.t('common.back'),
                  onPressed: player.previous,
                  icon: const Icon(Icons.skip_previous, color: AppColors.white, size: 30),
                ),
                const SizedBox(width: 18),
                IconButton.filled(
                  tooltip: player.isPlaying ? l10n.t('common.pause') : l10n.t('common.play'),
                  onPressed: player.togglePlay,
                  icon: Icon(player.isPlaying ? Icons.pause : Icons.play_arrow, size: 30),
                ),
                const SizedBox(width: 18),
                IconButton(
                  tooltip: l10n.t('player.upNext'),
                  onPressed: player.next,
                  icon: const Icon(Icons.skip_next, color: AppColors.white, size: 30),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: <Widget>[
                Text(
                  Formatters.duration(player.position),
                  style: const TextStyle(color: AppColors.silver, fontSize: 12),
                ),
                Expanded(
                  child: Slider(
                    value: player.progress.clamp(0, 1),
                    onChanged: (double value) {
                      final int ms = (player.duration.inMilliseconds * value).round();
                      player.seek(Duration(milliseconds: ms));
                    },
                  ),
                ),
                Text(
                  Formatters.duration(player.duration),
                  style: const TextStyle(color: AppColors.silver, fontSize: 12),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 4,
            alignment: WrapAlignment.center,
            children: <Widget>[
              _control(
                icon: Icons.speed,
                label: '${player.speed}x',
                onTap: () => _pickSpeed(context, player, l10n),
              ),
              _control(
                icon: Icons.timer_outlined,
                label: player.sleepRemaining == null
                    ? l10n.t('player.sleepTimer')
                    : Formatters.duration(player.sleepRemaining!),
                onTap: () => _pickSleep(context, player, l10n),
              ),
              _control(
                icon: Icons.queue_music,
                label: l10n.t('player.queue'),
                onTap: () => _showQueue(context, player, l10n),
              ),
              _control(
                icon: Icons.lock_outline,
                label: l10n.t('player.lock'),
                onTap: player.toggleLock,
              ),
              _control(
                icon: Icons.subtitles_outlined,
                label: player.hasCaptions ? (player.captionsLabel ?? l10n.t('player.subtitles')) : l10n.t('player.noSubtitles'),
                onTap: null,
              ),
              _control(
                icon: Icons.volume_up_outlined,
                label: '${(player.volume * 100).round()}%',
                onTap: () => _pickVolume(context, player, l10n),
              ),
              _control(
                icon: Icons.brightness_6_outlined,
                label: '${(player.brightness * 100).round()}%',
                onTap: () => _pickBrightness(context, player, l10n),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _transport(PlayerProvider player, MediaItem item, AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(item.title, style: theme.textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            <String>[
              if (item.author != null) item.author!,
              if (item.durationMs != null) Formatters.durationFromMs(item.durationMs),
              item.sourceType.name,
            ].join(' - '),
            style: theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (item.sourceType == MediaSourceType.youtube) ...<Widget>[
            const SizedBox(height: 6),
            Text(l10n.t('player.downloadUnavailable'), style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  Widget _control({required IconData icon, required String label, VoidCallback? onTap}) {
    return TextButton.icon(
      onPressed: onTap,
      style: TextButton.styleFrom(foregroundColor: AppColors.white),
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 11)),
    );
  }

  Future<void> _pickSpeed(BuildContext context, PlayerProvider player, AppLocalizations l10n) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SpeedSheet(
        current: player.speed,
        onSelected: (double value) {
          player.setSpeed(value);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  Future<void> _pickSleep(BuildContext context, PlayerProvider player, AppLocalizations l10n) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SleepTimerSheet(
        onSelected: (Duration? value) {
          player.startSleepTimer(value);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  Future<void> _showQueue(BuildContext context, PlayerProvider player, AppLocalizations l10n) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(l10n.t('player.queue'), style: Theme.of(ctx).textTheme.titleMedium),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: player.queue.items.length,
                itemBuilder: (BuildContext c, int index) {
                  final MediaItem entry = player.queue.items[index];
                  final bool current = player.current?.id == entry.id;
                  return ListTile(
                    selected: current,
                    leading: Icon(current ? Icons.equalizer : Icons.play_arrow_outlined, size: 18),
                    title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(entry.author ?? ''),
                    onTap: () {
                      player.jumpTo(index);
                      Navigator.of(ctx).pop();
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickVolume(BuildContext context, PlayerProvider player, AppLocalizations l10n) async {
    double value = player.volume;
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext c, StateSetter setState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(l10n.t('player.volume')),
                Slider(
                  value: value,
                  onChanged: (double v) {
                    setState(() => value = v);
                    player.setVolume(v);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickBrightness(BuildContext context, PlayerProvider player, AppLocalizations l10n) async {
    double value = player.brightness;
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext c, StateSetter setState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(l10n.t('player.brightness')),
                Slider(
                  value: value,
                  min: 0.25,
                  onChanged: (double v) {
                    setState(() => value = v);
                    player.setBrightness(v);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// YouTube plays inside the official IFrame player on Android. On desktop the
/// link is handed to the browser, because no embedded official player exists
/// there.
class YoutubeSurface extends StatefulWidget {
  const YoutubeSurface({super.key, required this.videoId, required this.title});

  final String videoId;
  final String title;

  @override
  State<YoutubeSurface> createState() => _YoutubeSurfaceState();
}

class _YoutubeSurfaceState extends State<YoutubeSurface> {
  WebViewController? _controller;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(AppColors.black)
        ..loadRequest(Uri.parse('https://www.youtube.com/embed/${widget.videoId}?playsinline=1'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final WebViewController? controller = _controller;
    if (controller != null) {
      return WebViewWidget(controller: controller);
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Icon(Icons.play_circle_outline, size: 64, color: AppColors.orange),
            const SizedBox(height: 12),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.white),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => launchUrl(
                Uri.parse('https://www.youtube.com/watch?v=${widget.videoId}'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(AppLocalizations.of(context).t('player.openExternal')),
            ),
          ],
        ),
      ),
    );
  }
}
