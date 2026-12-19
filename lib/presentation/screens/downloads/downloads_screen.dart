import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/utils/error_text.dart';
import '../../../core/utils/file_location.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../app_services.dart';
import '../../../data/audio/audio_extractor.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/download_task.dart';
import '../../../domain/entities/media_format.dart';
import '../../../domain/entities/source_analysis.dart';
import '../../../domain/entities/media_item.dart';
import '../../providers/download_provider.dart';
import '../../providers/player_provider.dart';
import '../now_playing/now_playing_screen.dart';
import '../../providers/library_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/storage_provider.dart';
import '../../widgets/download_task_row.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/quality_picker_sheet.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> with SingleTickerProviderStateMixin {
  final TextEditingController _linkController = TextEditingController();
  late final TabController _tabController = TabController(length: 3, vsync: this);

  /// A notification tap names one task; the list scrolls to it and marks it.
  final GlobalKey _focusKey = GlobalKey();
  String? _revealedFor;

  /// The status filter the old tab bar carried; the tabs are now the file kinds,
  /// so the states live in one chip row instead of five tabs.
  DownloadStatus? _statusFilter;

  List<DownloadTask> _byStatus(List<DownloadTask> tasks) => _statusFilter == null
      ? tasks
      : tasks.where((DownloadTask task) => task.status == _statusFilter).toList(growable: false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DownloadProvider>().load();
      // The storage strip is only a number until the storage provider has read
      // the disk, so read it when the screen opens.
      context.read<StorageProvider>().refresh();
    });
  }

  @override
  void dispose() {
    _linkController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _analyze() async {
    final DownloadProvider downloads = context.read<DownloadProvider>();
    final String link = _linkController.text.trim();
    if (link.isEmpty) {
      return;
    }
    await downloads.analyze(link);
  }

  Future<void> _paste() async {
    final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) {
      _linkController.text = data!.text!.trim();
      await _analyze();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DownloadProvider downloads = context.watch<DownloadProvider>();
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final ThemeData theme = Theme.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool wide = MediaQuery.sizeOf(context).width >= 900;

    // The header scrolls, the tabs and the list keep the rest of the screen:
    // a fixed-height list pushed the tabs off a 640dp phone entirely.
    return Column(
      children: <Widget>[
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _linkController,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _analyze(),
                  decoration: InputDecoration(
                    hintText: l10n.t('downloads.pasteHint'),
                    prefixIcon: const Icon(Icons.link),
                    suffixIcon: IconButton(
                      tooltip: l10n.t('common.paste'),
                      onPressed: _paste,
                      icon: const Icon(Icons.content_paste),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: downloads.analyzing ? null : _analyze,
                icon: downloads.analyzing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search, size: 18),
                label: Text(l10n.t('downloads.analyze')),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(l10n.t('downloads.noTasksBody'), style: theme.textTheme.bodySmall),
        ),
        if (downloads.analysis != null) _analysisCard(context, downloads, l10n, theme),
        _dashboard(downloads, settings, l10n, theme),
        // The storage strip the reference app keeps just above the nav: what is
        // left on the phone, and one tap to free the temporary files.
        Consumer<StorageProvider>(
          builder: (BuildContext context, StorageProvider storage, Widget? _) {
            final int free = storage.report?.freeBytes ?? 0;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.sd_storage_outlined, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.n('downloads.storageLeft', <String, Object>{
                        'size': free > 0 ? Formatters.bytes(free) : '--',
                      }),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      final int freed;
                      try {
                        freed = await storage.cleanTemporary();
                      } catch (error) {
                        messenger.showSnackBar(
                          SnackBar(content: Text(ErrorText.friendly(error))),
                        );
                        return;
                      }
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(l10n.n('storage.cleanupDone', <String, Object>{
                            'size': Formatters.bytes(freed),
                          })),
                        ),
                      );
                    },
                    child: Text(l10n.t('storage.cleanup')),
                  ),
                ],
              ),
            );
          },
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: <Widget>[
              for (final MapEntry<String, DownloadStatus?> entry in <String, DownloadStatus?>{
                'common.all': null,
                'downloads.active': DownloadStatus.running,
                'downloads.completed': DownloadStatus.completed,
                'downloads.failed': DownloadStatus.failed,
                'downloads.paused': DownloadStatus.paused,
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    label: Text(l10n.t(entry.key)),
                    selected: _statusFilter == entry.value,
                    onSelected: (_) => setState(() => _statusFilter = entry.value),
                  ),
                ),
            ],
          ),
        ),
              ],
            ),
          ),
        ),
        // My Files, the way the reference app splits it: everything that was
        // downloaded, then the music, then the video.
        // The reference library: three plain labels, the active one bold with a
        // short accent underline, no counters.
        AnimatedBuilder(
          animation: _tabController,
          builder: (BuildContext context, Widget? _) => Row(
            children: <Widget>[
              for (int i = 0; i < 3; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => _tabController.animateTo(i),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            <String>[
                              l10n.t('downloads.tabDownload'),
                              l10n.t('downloads.music'),
                              l10n.t('downloads.videos'),
                            ][i],
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 14,
                              fontWeight: _tabController.index == i
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _tabController.index == i
                                  ? theme.colorScheme.onSurface
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            height: 3,
                            width: _tabController.index == i ? 18 : 0,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: <Widget>[
              _taskList(context, downloads, _byStatus(downloads.tasks), l10n, wide),
              _taskList(
                context,
                downloads,
                _byStatus(downloads.tasks.where((DownloadTask t) => t.isAudioOnly).toList(growable: false)),
                l10n,
                wide,
              ),
              _taskList(
                context,
                downloads,
                _byStatus(downloads.tasks.where((DownloadTask t) => !t.isAudioOnly).toList(growable: false)),
                l10n,
                wide,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _analysisCard(BuildContext context, DownloadProvider downloads, AppLocalizations l10n, ThemeData theme) {
    final SourceAnalysis analysis = downloads.analysis!;
    final bool permitted = analysis.hasDownloadableFormats;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  permitted ? Icons.check_circle_outline : Icons.info_outline,
                  color: permitted ? AppColors.success : AppColors.warning,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    analysis.title ?? analysis.url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(analysis.providerName, style: theme.textTheme.bodySmall),
              ],
            ),
            if (analysis.author != null) ...<Widget>[
              const SizedBox(height: 2),
              Text(analysis.author!, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 6),
            if (!analysis.isSupported)
              Text(
                l10n.t(analysis.messageKey ?? 'downloads.unsupportedSource'),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
              )
            else if (!analysis.isDownloadPermitted)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.t(analysis.messageKey ?? 'downloads.notPermitted'),
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    analysis.detail ?? l10n.t('player.downloadUnavailableBody'),
                    style: theme.textTheme.bodySmall,
                  ),
                  if (analysis.youtubeId != null) ...<Widget>[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.read<AppServices>().youtubePlayback
                          .openExternally(analysis.youtubeId!),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: Text(l10n.t('player.openExternal')),
                    ),
                  ],
                ],
              )
            else ...<Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  if (analysis.videoFormats.isNotEmpty)
                    FilledButton.icon(
                      onPressed: () => _pickFormat(context, downloads, analysis, l10n, audioOnly: false),
                      icon: const Icon(Icons.movie_outlined, size: 18),
                      label: Text(l10n.t('downloads.video')),
                    ),
                  if (analysis.audioFormats.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => _pickFormat(context, downloads, analysis, l10n, audioOnly: true),
                      icon: const Icon(Icons.audiotrack, size: 18),
                      label: Text(l10n.t('downloads.audioOnly')),
                    ),
                  if (analysis.videoFormats.isEmpty && analysis.formats.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => _pickFormat(context, downloads, analysis, l10n, audioOnly: false),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: Text(l10n.t('downloads.start')),
                    ),
                ],
              ),
              // The honest line: YouTube is not off limits, but a few videos
              // are, and the reason will come from yt-dlp when it happens.
              if ((analysis.providerId == 'youtube' || analysis.providerId == 'ytdlp') &&
                  analysis.messageKey != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  l10n.t(analysis.messageKey!),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _dashboard(
    DownloadProvider downloads,
    SettingsProvider settings,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // A queue that could not be read must say so: three zeros and "no
          // downloads" over a database error reads as "your files are gone".
          if ((downloads.loadError ?? '').isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.error_outline, size: 18, color: theme.colorScheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      downloads.loadError!,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onErrorContainer),
                    ),
                  ),
                  TextButton(
                    onPressed: downloads.load,
                    child: Text(l10n.t('common.retry')),
                  ),
                ],
              ),
            ),
          Text(l10n.t('downloads.dashboard'), style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              _stat(theme, l10n.t('downloads.active'), '${downloads.active.length}'),
              _stat(theme, l10n.t('downloads.completed'), '${downloads.completed.length}'),
              _stat(theme, l10n.t('downloads.failed'), '${downloads.failed.length}'),
              _stat(theme, l10n.t('downloads.totalSize'), Formatters.bytes(downloads.totalBytes)),
              _stat(theme, l10n.t('common.speed'), Formatters.speed(downloads.currentSpeed)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${l10n.t('downloads.concurrent')}: ${settings.settings.concurrentDownloads}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              IconButton(
                tooltip: l10n.t('a11y.fewer'),
                onPressed: settings.settings.concurrentDownloads <= 1
                    ? null
                    : () => settings.setConcurrentDownloads(settings.settings.concurrentDownloads - 1),
                icon: const Icon(Icons.remove_circle_outline, size: 18),
              ),
              IconButton(
                tooltip: l10n.t('a11y.more'),
                onPressed: settings.settings.concurrentDownloads >= 8
                    ? null
                    : () => settings.setConcurrentDownloads(settings.settings.concurrentDownloads + 1),
                icon: const Icon(Icons.add_circle_outline, size: 18),
              ),
              const SizedBox(width: 8),
              Text(
                '${l10n.t('downloads.speedLimit')}: '
                '${settings.settings.speedLimitKbps == 0 ? l10n.t('common.off') : '${settings.settings.speedLimitKbps} kbps'}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: downloads.clearCompleted,
              icon: const Icon(Icons.cleaning_services_outlined, size: 16),
              label: Text(l10n.t('downloads.clearCompleted')),
            ),
          ),
        ],
      ),
    );
  }

  /// Plays a finished download from the file on disk.
  ///
  /// The button used to refresh the library and open nothing at all: the row
  /// offered play, the tap arrived, and no player ever appeared.
  Future<void> _playDownload(BuildContext context, DownloadTask task) async {
    final String? path = task.filePath;
    if (path == null || path.isEmpty) {
      return;
    }
    final PlayerProvider player = context.read<PlayerProvider>();
    final NavigatorState navigator = Navigator.of(context);
    await player.playItem(MediaItem(
      id: task.mediaId ?? task.id,
      title: task.title,
      kind: task.isAudioOnly ? MediaKind.audio : MediaKind.video,
      sourceType: MediaSourceType.localFile,
      sourceId: path,
      localPath: path,
      thumbnailUrl: task.thumbnailUrl,
    ));
    if (!mounted) {
      return;
    }
    await navigator.push(
      MaterialPageRoute<void>(builder: (_) => const NowPlayingScreen()),
    );
  }

  Widget _stat(ThemeData theme, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(value, style: theme.textTheme.titleSmall),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _taskList(
    BuildContext context,
    DownloadProvider downloads,
    List<DownloadTask> tasks,
    AppLocalizations l10n,
    bool wide,
  ) {
    if (tasks.isEmpty) {
      return EmptyState(
        icon: Icons.download_outlined,
        title: l10n.t('downloads.noTasks'),
        body: l10n.t('downloads.noTasksBody'),
      );
    }
    return ListView.separated(
      itemCount: tasks.length,
      separatorBuilder: (BuildContext context, int index) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final DownloadTask task = tasks[index];
        final bool focused = downloads.focusTaskId == task.id;
        if (focused && _revealedFor != task.id) {
          _revealedFor = task.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final BuildContext? rowContext = _focusKey.currentContext;
            if (rowContext != null) {
              Scrollable.ensureVisible(
                rowContext,
                duration: const Duration(milliseconds: 300),
                alignment: 0.2,
              );
            }
          });
        }
        final Widget row = DownloadTaskRow(
          task: task,
          wide: wide,
          onPause: () => downloads.pause(task.id),
          onResume: () => downloads.resume(task.id),
          onCancel: () => downloads.cancel(task.id),
          onRetry: () => downloads.retry(task.id),
          onRemove: () async {
            // The button deletes the file, so it asks first and says so: it
            // used to read "remove from list" and take the file with it.
            final bool confirmed = await showDialog<bool>(
                  context: context,
                  builder: (BuildContext ctx) => AlertDialog(
                    title: Text(l10n.t('downloads.remove')),
                    content: Text(l10n.t('downloads.deleteConfirm')),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: Text(l10n.t('common.cancel')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: Text(l10n.t('common.delete')),
                      ),
                    ],
                  ),
                ) ??
                false;
            if (!confirmed) {
              return;
            }
            await downloads.remove(task.id);
          },
          onOpen: task.filePath == null ? null : () => _playDownload(context, task),
          onShowLocation: task.filePath == null
              ? null
              : () => showDialog<void>(
                    context: context,
                    builder: (BuildContext ctx) => AlertDialog(
                      title: Text(l10n.t('downloads.fileLocation')),
                      // Shown as the file system reports it, with the doubled
                      // separators collapsed: "//files" is not a path anyone
                      // can retype into a file manager.
                      content: _LocationBody(
                        publicPath: task.publicPath,
                        localPath: task.filePath,
                      ),
                      actions: <Widget>[
                        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.t('common.close'))),
                      ],
                    ),
                  ),
          onConvertToAudio: task.filePath == null || task.isAudioOnly
              ? null
              : () => _convertToAudio(context, task),
          onShare: task.filePath == null
              ? null
              : () async {
                  final ScaffoldMessengerState messenger =
                      ScaffoldMessenger.of(context);
                  final bool shared = await context
                      .read<AppServices>()
                      .share
                      .shareFile(task.filePath!);
                  if (!shared) {
                    messenger.showSnackBar(
                      SnackBar(content: Text(l10n.t('downloads.shareFailed'))),
                    );
                  }
                },
          onRedownload: () async {
            final SourceAnalysis again = await downloads.analyze(task.url);
            if (!context.mounted) {
              return;
            }
            await _pickFormat(context, downloads, again, l10n, audioOnly: task.isAudioOnly);
          },
        );
        if (!focused) {
          return row;
        }
        return ColoredBox(
          key: _focusKey,
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
          child: row,
        );
      },
    );
  }

  /// Pulls the sound out of a finished download and files it in the library.
  Future<void> _convertToAudio(BuildContext context, DownloadTask task) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final AppServices services = context.read<AppServices>();
    final LibraryProvider library = context.read<LibraryProvider>();
    final ExtractionCapability capability = await services.audioExtractor.capability();
    if (!capability.available) {
      messenger.showSnackBar(
        SnackBar(content: Text(capability.note ?? l10n.t('common.error'))),
      );
      return;
    }
    final AudioTargetFormat format = capability.formats.contains(AudioTargetFormat.mp3)
        ? AudioTargetFormat.mp3
        : AudioTargetFormat.m4a;
    try {
      final Directory output = await services.paths.downloadRoot();
      final File converted = await services.audioExtractor.extract(
        source: File(task.filePath!),
        format: format,
        outputDirectory: output,
      );
      await library.importFiles(<String>[converted.path]);
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('msg.converted'))));
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('${l10n.t('msg.failed')}: $error')),
      );
    }
  }

  Future<void> _pickFormat(
    BuildContext context,
    DownloadProvider downloads,
    SourceAnalysis analysis,
    AppLocalizations l10n, {
    required bool audioOnly,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final SettingsProvider settings = context.read<SettingsProvider>();
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => QualityPickerSheet(
        analysis: analysis,
        audioOnly: audioOnly,
        onSaveDefault: (MediaFormat format) =>
            settings.setDefaultVideoQuality(DownloadProvider.qualityKeyFor(format)),
        onSelected: (MediaFormat format) async {
          Navigator.of(ctx).pop();
          // Choosing a quality is an explicit "download it": an existing file
          // of the same link must not silently cancel the request.
          final DownloadTask? task =
              await downloads.enqueue(analysis: analysis, format: format, force: true);
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                task == null ? l10n.t('downloads.quickFailed') : l10n.t('downloads.queue'),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The two lines of the "where is the file" dialog, plus the note that says the
/// file is inside the app when no public copy exists.
class _LocationBody extends StatelessWidget {
  const _LocationBody({required this.publicPath, required this.localPath});

  final String? publicPath;
  final String? localPath;

  @override
  Widget build(BuildContext context) {
    final ({String primary, String? secondary, String? noteKey}) lines =
        FileLocation.describe(
      publicPath: publicPath,
      localPath: localPath,
      android: Platform.isAndroid,
    );
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SelectableText(lines.primary),
        if (lines.secondary != null) ...<Widget>[
          const SizedBox(height: 10),
          SelectableText(
            lines.secondary!,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
        if (lines.noteKey != null) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            l10n.t(lines.noteKey!),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}
