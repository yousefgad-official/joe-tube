import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/entities/quick_download_result.dart';
import '../providers/download_provider.dart';

/// The download button a result row, a feed row and a library row all carry.
///
/// One tap starts the file at the default quality. While the link is being
/// resolved it spins, while the file downloads it shows the real progress and an
/// X to cancel, so the user never has to leave the list to see what happened.
class QuickDownloadButton extends StatelessWidget {
  const QuickDownloadButton({
    super.key,
    required this.url,
    this.title,
    this.audioOnly = false,
    this.onShowFormats,
  });

  final String url;
  final String? title;
  final bool audioOnly;

  /// When set, the button opens the quality sheet instead of starting a
  /// download at the remembered default. Choosing the quality is the user's
  /// call on a row that offers it.
  final VoidCallback? onShowFormats;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DownloadProvider downloads = context.watch<DownloadProvider>();
    final DownloadTask? task = downloads.taskForUrl(url);

    if (task != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              value: task.progress > 0 ? task.progress : null,
              strokeWidth: 2.4,
            ),
          ),
          IconButton(
            tooltip: l10n.t('common.cancel'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => downloads.cancel(task.id),
          ),
        ],
      );
    }

    if (downloads.isPreparing(url)) {
      return const SizedBox(
        width: 40,
        height: 40,
        child: Padding(
          padding: EdgeInsets.all(10),
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      );
    }

    return SizedBox(
      width: 40,
      height: 40,
      child: IconButton(
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        tooltip: l10n.t(audioOnly ? 'downloads.quickAudio' : 'downloads.quick'),
        icon: Icon(audioOnly ? Icons.headphones_outlined : Icons.download_outlined),
        onPressed: () async {
          final VoidCallback? formats = onShowFormats;
          if (formats != null) {
            formats();
            return;
          }
          final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
          final QuickDownloadResult result = await downloads.quickDownload(
            url: url,
            title: title,
            audioOnly: audioOnly,
          );
          // "Already downloaded" is not a failure, and saying so sent people
          // looking for a problem that was not there.
          switch (result) {
            case QuickDownloadResult.alreadyDownloaded:
              messenger.showSnackBar(
                SnackBar(content: Text(l10n.t('downloads.alreadyHave'))),
              );
            case QuickDownloadResult.failed:
              // The reason, not just the fact: "it failed" with no reason is
              // the silence this app must never answer with.
              final String details = downloads.lastQuickErrorDetails ?? '';
              messenger.showSnackBar(
                SnackBar(
                  content: Text(downloads.lastQuickError ?? l10n.t('downloads.quickFailed')),
                  action: details.isEmpty
                      ? null
                      : SnackBarAction(
                          label: l10n.t('common.details'),
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (BuildContext ctx) => AlertDialog(
                              title: Text(l10n.t('common.details')),
                              content: SingleChildScrollView(child: SelectableText(details)),
                              actions: <Widget>[
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(),
                                  child: Text(l10n.t('common.close')),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              );
            case QuickDownloadResult.started:
            case QuickDownloadResult.busy:
            case QuickDownloadResult.cancelled:
              break;
          }
        },
      ),
    );
  }
}
