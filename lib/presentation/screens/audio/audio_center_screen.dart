import 'dart:io';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:provider/provider.dart';

import '../../../app_services.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/audio/audio_extractor.dart';
import '../../../domain/entities/library_entities.dart';
import '../../../domain/entities/media_item.dart';
import '../../../domain/playback_queue.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/sleep_timer_sheet.dart';

class AudioCenterScreen extends StatefulWidget {
  const AudioCenterScreen({super.key, required this.onOpenPlayer});

  final VoidCallback onOpenPlayer;

  @override
  State<AudioCenterScreen> createState() => _AudioCenterScreenState();
}

class _AudioCenterScreenState extends State<AudioCenterScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<LibraryProvider>().refresh());
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.watch<LibraryProvider>();
    final PlayerProvider player = context.watch<PlayerProvider>();
    final ThemeData theme = Theme.of(context);
    final List<MediaItem> tracks =
        library.items.where((MediaItem i) => i.kind == MediaKind.audio).toList(growable: false);

    return Column(
      children: <Widget>[
        _transport(player, tracks, l10n, theme),
        Expanded(
          child: tracks.isEmpty
              ? EmptyState(
                  icon: Icons.graphic_eq,
                  title: l10n.t('audio.noTracks'),
                  body: l10n.t('audio.noTracksBody'),
                  action: OutlinedButton.icon(
                    onPressed: () => _convertDialog(context, library, l10n),
                    icon: const Icon(Icons.music_note, size: 18),
                    label: Text(l10n.t('audio.convert')),
                  ),
                )
              : ListView.builder(
                  itemCount: tracks.length,
                  itemBuilder: (BuildContext context, int index) {
                    final MediaItem track = tracks[index];
                    final bool playing = player.current?.id == track.id;
                    return ListTile(
                      dense: true,
                      selected: playing,
                      leading: Text(
                        '${index + 1}'.padLeft(2, '0'),
                        style: theme.textTheme.bodySmall,
                      ),
                      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        <String>[
                          track.author ?? l10n.t('common.unknown'),
                          track.sourceType.name,
                        ].join(' - '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(Formatters.durationFromMs(track.durationMs), style: theme.textTheme.bodySmall),
                          IconButton(
                            tooltip: l10n.t('audio.metadata'),
                            onPressed: () => _metadataDialog(context, library, track, l10n),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                          ),
                        ],
                      ),
                      onTap: () async {
                        await player.playItem(track, queue: tracks, index: index);
                        widget.onOpenPlayer();
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _transport(PlayerProvider player, List<MediaItem> tracks, AppLocalizations l10n, ThemeData theme) {
    final MediaItem? item = player.current;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border(bottom: BorderSide(color: theme.colorScheme.outline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item?.title ?? l10n.t('player.nothingPlaying'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      item?.author ?? l10n.t('audio.library'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.t('audio.shuffle'),
                onPressed: tracks.isEmpty ? null : player.toggleShuffle,
                icon: Icon(
                  Icons.shuffle,
                  color: player.queue.shuffle ? AppColors.orange : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              IconButton(
                tooltip: l10n.t('audio.repeat'),
                onPressed: tracks.isEmpty ? null : player.cycleRepeat,
                icon: Icon(
                  player.queue.repeatMode == RepeatMode.one ? Icons.repeat_one : Icons.repeat,
                  color: player.queue.repeatMode == RepeatMode.off
                      ? theme.colorScheme.onSurfaceVariant
                      : AppColors.orange,
                ),
              ),
              IconButton(
                tooltip: l10n.t('audio.equalizer'),
                onPressed: () => _equalizerSheet(context, player, l10n),
                icon: const Icon(Icons.equalizer),
              ),
              IconButton(
                tooltip: l10n.t('audio.sleepTimer'),
                onPressed: () async {
                  await showModalBottomSheet<void>(
                    context: context,
                    builder: (BuildContext ctx) => SleepTimerSheet(
                      onSelected: (Duration? value) {
                        player.startSleepTimer(value);
                        Navigator.of(ctx).pop();
                      },
                    ),
                  );
                },
                icon: const Icon(Icons.timer_outlined),
              ),
              IconButton(
                tooltip: l10n.t('audio.convert'),
                onPressed: () => _convertDialog(context, context.read<LibraryProvider>(), l10n),
                icon: const Icon(Icons.sync_alt),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Text(Formatters.duration(player.position), style: theme.textTheme.bodySmall),
              Expanded(
                child: Slider(
                  value: player.progress.clamp(0, 1),
                  onChanged: (double value) => player.seek(
                    Duration(milliseconds: (player.duration.inMilliseconds * value).round()),
                  ),
                ),
              ),
              Text(Formatters.duration(player.duration), style: theme.textTheme.bodySmall),
              IconButton.filled(
                onPressed: item == null ? null : player.togglePlay,
                icon: Icon(player.isPlaying ? Icons.pause : Icons.play_arrow, size: 20),
              ),
              IconButton(
                tooltip: l10n.t('player.next'),
                onPressed: item == null ? null : player.next,
                icon: const Icon(Icons.skip_next),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _equalizerSheet(BuildContext context, PlayerProvider player, AppLocalizations l10n) async {
    final SettingsProvider settings = context.read<SettingsProvider>();
    List<double> gains = List<double>.from(settings.settings.equalizerBands);
    final bool supported = player.equalizerSupported;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext c, StateSetter setState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(l10n.t('audio.equalizer'), style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  supported
                      ? l10n.t('audio.equalizerBandsHint')
                      : '${l10n.t('common.off')} - ${l10n.t('about.platform')}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                for (int i = 0; i < 5; i++)
                  Row(
                    children: <Widget>[
                      SizedBox(
                        width: 60,
                        child: Text('${[60, 230, 910, 3600, 14000][i]} Hz', style: Theme.of(ctx).textTheme.bodySmall),
                      ),
                      Expanded(
                        child: Slider(
                          value: gains[i],
                          min: -12,
                          max: 12,
                          divisions: 24,
                          onChanged: supported
                              ? (double value) {
                                  setState(() => gains[i] = value);
                                  settings.setEqualizerBands(gains);
                                  player.equalizer?.apply(gains);
                                }
                              : null,
                        ),
                      ),
                      SizedBox(
                        width: 42,
                        child: Text('${gains[i].round()} dB', style: Theme.of(ctx).textTheme.bodySmall),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () {
                        setState(() => gains = <double>[0, 0, 0, 0, 0]);
                        settings.setEqualizerBands(gains);
                        player.equalizer?.apply(gains);
                      },
                      child: Text(l10n.t('common.reset')),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(l10n.t('common.done')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _metadataDialog(
    BuildContext context,
    LibraryProvider library,
    MediaItem item,
    AppLocalizations l10n,
  ) async {
    final AudioMetadata? existing = await library.metadataFor(item.id);
    final TextEditingController title = TextEditingController(text: existing?.title ?? item.title);
    final TextEditingController artist = TextEditingController(text: existing?.artist ?? item.author ?? '');
    final TextEditingController album = TextEditingController(text: existing?.album ?? '');
    if (!context.mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(l10n.t('audio.metadata')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(controller: title, decoration: InputDecoration(labelText: l10n.t('common.title'))),
            const SizedBox(height: 10),
            TextField(controller: artist, decoration: InputDecoration(labelText: l10n.t('common.artist'))),
            const SizedBox(height: 10),
            TextField(controller: album, decoration: InputDecoration(labelText: l10n.t('common.album'))),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.t('common.cancel'))),
          FilledButton(
            onPressed: () async {
              await library.saveMetadata(AudioMetadata(
                mediaId: item.id,
                title: title.text.trim(),
                artist: artist.text.trim(),
                album: album.text.trim(),
                updatedAt: DateTime.now(),
              ));
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
              }
            },
            child: Text(l10n.t('common.save')),
          ),
        ],
      ),
    );
  }

  Future<void> _convertDialog(BuildContext context, LibraryProvider library, AppLocalizations l10n) async {
    final AppServices services = context.read<AppServices>();
    final ExtractionCapability capability = await services.audioExtractor.capability();
    if (!context.mounted) {
      return;
    }
    if (!capability.available) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text(l10n.t('audio.convert')),
          content: Text(capability.note ?? l10n.t('common.error')),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.t('common.close'))),
          ],
        ),
      );
      return;
    }
    final List<MediaItem> videos =
        library.items.where((MediaItem i) => i.kind == MediaKind.video && i.localPath != null).toList(growable: false);
    if (videos.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text(l10n.t('audio.convert')),
          content: Text(l10n.t('audio.noTracksBody')),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.t('common.close'))),
          ],
        ),
      );
      return;
    }
    MediaItem selected = videos.first;
    AudioTargetFormat format = capability.formats.contains(AudioTargetFormat.mp3)
        ? AudioTargetFormat.mp3
        : capability.formats.first;
    int bitrate = 192;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext c, StateSetter setState) => AlertDialog(
          title: Text(l10n.t('audio.convert')),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(l10n.t('common.file'), style: Theme.of(c).textTheme.bodySmall),
                DropdownButton<MediaItem>(
                  isExpanded: true,
                  value: selected,
                  items: videos
                      .map((MediaItem item) => DropdownMenuItem<MediaItem>(
                            value: item,
                            child: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(growable: false),
                  onChanged: (MediaItem? value) {
                    if (value != null) {
                      setState(() => selected = value);
                    }
                  },
                ),
                const SizedBox(height: 10),
                Text(l10n.t('common.format'), style: Theme.of(c).textTheme.bodySmall),
                DropdownButton<AudioTargetFormat>(
                  isExpanded: true,
                  value: format,
                  items: capability.formats
                      .map((AudioTargetFormat f) => DropdownMenuItem<AudioTargetFormat>(
                            value: f,
                            child: Text(f.name.toUpperCase()),
                          ))
                      .toList(growable: false),
                  onChanged: (AudioTargetFormat? value) {
                    if (value != null) {
                      setState(() => format = value);
                    }
                  },
                ),
                if (format.supportsBitrate) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(l10n.t('audio.bitrate'), style: Theme.of(c).textTheme.bodySmall),
                  DropdownButton<int>(
                    isExpanded: true,
                    value: bitrate,
                    items: const <int>[64, 96, 128, 192, 256, 320]
                        .map((int value) => DropdownMenuItem<int>(
                              value: value,
                              child: Text('$value kbps'),
                            ))
                        .toList(growable: false),
                    onChanged: (int? value) {
                      if (value != null) {
                        setState(() => bitrate = value);
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.t('common.cancel'))),
            FilledButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                try {
                  final Directory output = await services.paths.downloadRoot();
                  final File converted = await services.audioExtractor.extract(
                    source: File(selected.localPath!),
                    format: format,
                    outputDirectory: output,
                    bitrateKbps: format.supportsBitrate ? bitrate : null,
                  );
                  await library.importFiles(<String>[converted.path]);
                  messenger.showSnackBar(SnackBar(content: Text(l10n.t('msg.converted'))));
                } catch (error) {
                  messenger.showSnackBar(SnackBar(content: Text('${l10n.t('msg.failed')}: $error')));
                }
              },
              child: Text(l10n.t('audio.convert')),
            ),
          ],
        ),
      ),
    );
  }
}
