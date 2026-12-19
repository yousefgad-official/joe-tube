import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/error_text.dart';
import '../../domain/entities/download_task.dart';
import 'status_chip.dart';

/// Download manager row: file name, size, status, speed, added date and the
/// actions that apply to the current state.
class DownloadTaskRow extends StatelessWidget {
  const DownloadTaskRow({
    super.key,
    required this.task,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
    required this.onRetry,
    required this.onRemove,
    this.onOpen,
    this.onShowLocation,
    this.onRedownload,
    this.onConvertToAudio,
    this.onShare,
    this.wide = false,
  });

  final DownloadTask task;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback onRemove;
  final VoidCallback? onOpen;

  /// Where the file sits on the phone.
  final VoidCallback? onShowLocation;

  /// Fetch the same link again at another quality.
  final VoidCallback? onRedownload;

  /// Pull the sound out of a downloaded video.
  final VoidCallback? onConvertToAudio;

  /// Hand the finished file to another app.
  final VoidCallback? onShare;
  final bool wide;

  String _statusLabel(AppLocalizations l10n) => switch (task.status) {
        DownloadStatus.completed => l10n.t('downloads.completed'),
        DownloadStatus.failed => l10n.t('downloads.failed'),
        DownloadStatus.paused => l10n.t('downloads.paused'),
        DownloadStatus.canceled => l10n.t('downloads.canceledLabel'),
        DownloadStatus.queued => l10n.t('downloads.queue'),
        DownloadStatus.merging => l10n.t('downloads.merging'),
        DownloadStatus.running => l10n.t('downloads.active'),
      };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool finished = task.status.isFinished;

    final Widget? poster = task.thumbnailUrl == null || task.thumbnailUrl!.isEmpty
        ? null
        : ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              width: 136,
              height: 76,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Image.network(
                    task.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (BuildContext c, Object e, StackTrace? s) =>
                        ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
                  ),
                  if (task.isAudioOnly)
                    const PositionedDirectional(
                      start: 4,
                      bottom: 4,
                      child: Icon(Icons.music_note, size: 14, color: Colors.white),
                    ),
                ],
              ),
            ),
          );

    final Widget details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(
              task.isAudioOnly ? Icons.audiotrack : Icons.movie_outlined,
              size: 16,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          <String>[
            if (task.qualityLabel != null) task.qualityLabel!,
            task.container.toUpperCase(),
            if (task.totalBytes != null) Formatters.bytes(task.totalBytes),
            if (task.createdAt != null) Formatters.date(task.createdAt!, Localizations.localeOf(context).toString()),
          ].join(' - '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        if (task.status == DownloadStatus.running) ...<Widget>[
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: task.isIndeterminate ? null : task.progress,
            minHeight: 3,
          ),
          const SizedBox(height: 4),
          Text(
            <String>[
              if (!task.isIndeterminate)
                '${Formatters.bytes(task.bytesDownloaded)} / ${Formatters.bytes(task.totalBytes)}',
              Formatters.speed(task.speedBps),
              if (task.remainingTime != null)
                '${l10n.t('downloads.remaining')}: ${Formatters.remaining(task.remainingTime!)}',
            ].join(' - '),
            style: theme.textTheme.bodySmall,
          ),
        ],
        // A paused task has a reason too ("waiting for Wi-Fi"), and hiding it
        // made the row look stuck for no reason.
        if (task.errorMessage != null && task.errorMessage!.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            ErrorText.friendly(task.errorMessage!),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: task.status == DownloadStatus.failed
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    final Widget actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (task.status == DownloadStatus.running || task.status == DownloadStatus.queued)
          IconButton(
            tooltip: l10n.t('common.pause'),
            onPressed: onPause,
            icon: const Icon(Icons.pause, size: 20),
          ),
        if (task.status == DownloadStatus.paused || task.status == DownloadStatus.failed)
          IconButton(
            tooltip: task.status == DownloadStatus.failed ? l10n.t('common.retry') : l10n.t('common.resume'),
            onPressed: task.status == DownloadStatus.failed ? onRetry : onResume,
            icon: Icon(task.status == DownloadStatus.failed ? Icons.refresh : Icons.play_arrow, size: 20),
          ),
        if (!finished)
          IconButton(
            tooltip: l10n.t('downloads.cancel'),
            onPressed: onCancel,
            icon: const Icon(Icons.stop_circle_outlined, size: 20),
          ),
        if (finished && onOpen != null)
          IconButton(
            tooltip: l10n.t('common.open'),
            onPressed: onOpen,
            icon: const Icon(Icons.play_circle_outline, size: 20),
          ),
        IconButton(
          tooltip: l10n.t('downloads.remove'),
          onPressed: onRemove,
          icon: const Icon(Icons.delete_outline, size: 20),
        ),
        if (onShowLocation != null || onRedownload != null || onConvertToAudio != null || onShare != null)
          PopupMenuButton<String>(
            tooltip: l10n.t('common.more'),
            onSelected: (String value) {
              if (value == 'location') {
                onShowLocation?.call();
              } else if (value == 'again') {
                onRedownload?.call();
              } else if (value == 'audio') {
                onConvertToAudio?.call();
              } else if (value == 'share') {
                onShare?.call();
              }
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              if (onShowLocation != null)
                PopupMenuItem<String>(
                  value: 'location',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.folder_outlined, size: 20),
                    title: Text(l10n.t('downloads.fileLocation')),
                  ),
                ),
              if (onConvertToAudio != null)
                PopupMenuItem<String>(
                  value: 'audio',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.music_note_outlined, size: 20),
                    title: Text(l10n.t('downloads.convertToAudio')),
                  ),
                ),
              if (onShare != null)
                PopupMenuItem<String>(
                  value: 'share',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.share_outlined, size: 20),
                    title: Text(l10n.t('downloads.share')),
                  ),
                ),
              if (onRedownload != null)
                PopupMenuItem<String>(
                  value: 'again',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.download_outlined, size: 20),
                    title: Text(l10n.t('downloads.otherQuality')),
                  ),
                ),
            ],
          ),
      ],
    );

    if (wide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (poster != null) ...<Widget>[poster, const SizedBox(width: 12)],
            Expanded(flex: 5, child: details),
            const SizedBox(width: 12),
            SizedBox(width: 130, child: StatusChip(status: task.status, label: _statusLabel(l10n))),
            SizedBox(
              width: 90,
              child: Text(
                task.status == DownloadStatus.running ? Formatters.speed(task.speedBps) : '--',
                style: theme.textTheme.bodySmall,
              ),
            ),
            actions,
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Row(
        children: <Widget>[
          if (poster != null) ...<Widget>[poster, const SizedBox(width: 12)],
          Expanded(child: details),
          StatusChip(status: task.status, label: _statusLabel(l10n)),
          actions,
        ],
      ),
    );
  }
}
