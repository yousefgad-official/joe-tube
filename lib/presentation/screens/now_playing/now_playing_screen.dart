import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../domain/entities/media_item.dart';
import '../../providers/player_provider.dart';
import '../../widgets/lyrics_card.dart';
import '../../../core/utils/formatters.dart';

/// The one player surface for anything started from the library, search, the
/// downloads list or a playlist. It renders whatever [PlayerProvider] is
/// playing: the video surface when there is one, the cover when there is not.
/// No WebView, no embedded site player.
class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({super.key});

  static const MethodChannel _pipChannel = MethodChannel('joetube/pip');

  Future<void> _enterPip() async {
    try {
      await _pipChannel.invokeMethod<bool>('enter');
    } catch (_) {
      // PiP is unavailable on this device or OS version.
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PlayerProvider player = context.watch<PlayerProvider>();
    final MediaItem? item = player.current;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('player.nowPlaying')),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('player.pip'),
            icon: const Icon(Icons.picture_in_picture_alt),
            onPressed: _enterPip,
          ),
        ],
      ),
      body: SafeArea(
        child: item == null
            ? _Empty(l10n: l10n)
            : LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final bool wide = constraints.maxWidth >= 720;
                  final Widget surface = _Surface(player: player, item: item);
                  final Widget controls = _Controls(player: player, item: item, l10n: l10n);
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(flex: 3, child: Padding(padding: const EdgeInsets.all(16), child: surface)),
                        Expanded(
                          flex: 2,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                controls,
                                if (item.kind == MediaKind.audio)
                                  LyricsCard(title: item.title, artist: item.author),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        surface,
                        const SizedBox(height: 12),
                        controls,
                        if (item.kind == MediaKind.audio) LyricsCard(title: item.title, artist: item.author),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.music_off_outlined, size: 48),
            const SizedBox(height: 12),
            Text(l10n.t('player.nothingPlaying'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(l10n.t('player.nothingPlayingBody'), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _Surface extends StatelessWidget {
  const _Surface({required this.player, required this.item});

  final PlayerProvider player;
  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? video = player.videoController;
    final bool ready = video != null && video.value.isInitialized;
    if (ready) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: AspectRatio(
          aspectRatio: video.value.aspectRatio == 0 ? 16 / 9 : video.value.aspectRatio,
          child: VideoPlayer(video),
        ),
      );
    }
    final ThemeData theme = Theme.of(context);
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Icon(
            item.kind == MediaKind.audio ? Icons.graphic_eq : Icons.movie_outlined,
            size: 56,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.player, required this.item, required this.l10n});

  final PlayerProvider player;
  final MediaItem item;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final double max = player.duration.inMilliseconds.toDouble();
    final double safeMax = max <= 0 ? 1.0 : max;
    final double value = player.position.inMilliseconds.toDouble().clamp(0.0, safeMax).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(item.title, style: Theme.of(context).textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
        if ((item.author ?? '').isNotEmpty)
          Text(item.author!, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 8),
        Slider(
          value: value,
          max: safeMax,
          onChanged: max <= 0 ? null : (double next) => player.seek(Duration(milliseconds: next.round())),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(Formatters.duration(player.position)),
            Text(Formatters.duration(player.duration)),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            IconButton(
              tooltip: l10n.t('player.previous'),
              iconSize: 32,
              icon: const Icon(Icons.skip_previous),
              onPressed: player.previous,
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 64,
              height: 64,
              child: FilledButton(
                onPressed: player.togglePlay,
                style: FilledButton.styleFrom(padding: EdgeInsets.zero, shape: const CircleBorder()),
                child: Icon(player.isPlaying ? Icons.pause : Icons.play_arrow, size: 32),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: l10n.t('player.next'),
              iconSize: 32,
              icon: const Icon(Icons.skip_next),
              onPressed: player.next,
            ),
          ],
        ),
        const SizedBox(height: 8),
        // The label used to sit beside the segments in one Row. Five segments
        // plus the label are wider than a phone: the row overflowed, the label
        // was clipped to its last letters, and everything below it (the error
        // text) slid off the right edge with it.
        Text(l10n.t('player.speed')),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<double>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(EdgeInsets.symmetric(horizontal: 6)),
            ),
            segments: const <ButtonSegment<double>>[
              ButtonSegment<double>(value: 0.75, label: Text('0.75x')),
              ButtonSegment<double>(value: 1, label: Text('1x')),
              ButtonSegment<double>(value: 1.25, label: Text('1.25x')),
              ButtonSegment<double>(value: 1.5, label: Text('1.5x')),
              ButtonSegment<double>(value: 2, label: Text('2x')),
            ],
            selected: <double>{_nearest(player.speed)},
            onSelectionChanged: (Set<double> next) => player.setSpeed(next.first),
          ),
        ),
        if (player.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  player.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                // The raw text stays reachable: it is the only thing that
                // tells a missing file apart from a codec this phone cannot
                // decode, and support needs it verbatim.
                if ((player.errorDetails ?? '').isNotEmpty)
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (BuildContext ctx) => AlertDialog(
                        title: Text(AppLocalizations.of(context).t('common.details')),
                        content: SingleChildScrollView(child: SelectableText(player.errorDetails!)),
                        actions: <Widget>[
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: Text(AppLocalizations.of(context).t('common.close')),
                          ),
                        ],
                      ),
                    ),
                    child: Text(AppLocalizations.of(context).t('common.details')),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static double _nearest(double speed) {
    const List<double> options = <double>[0.75, 1, 1.25, 1.5, 2];
    double best = options.first;
    for (final double option in options) {
      if ((option - speed).abs() < (best - speed).abs()) {
        best = option;
      }
    }
    return best;
  }
}
