import 'package:flutter/material.dart';

import '../../core/localization/app_locale.dart';
import '../../core/localization/app_localizations.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/source_analysis.dart';
import '../../data/ytdlp/ytdlp_service.dart';
import 'quality_picker_sheet.dart';

/// What a tap on a video result opens.
///
/// It is a sheet, not a jump into the player: the sheet is on screen the moment
/// the finger lifts, so a tap always answers. It then reads the real qualities
/// the source reports and lets the pick be a download. A failure keeps its raw
/// text and a retry in the same place instead of disappearing in a snackbar.
class VideoActionSheet extends StatefulWidget {
  const VideoActionSheet({
    super.key,
    required this.video,
    required this.analyze,
    required this.onDownload,
    required this.onPlay,
  });

  final YtdlpVideo video;
  final Future<SourceAnalysis> Function(String url) analyze;
  final Future<void> Function(SourceAnalysis analysis, MediaFormat format) onDownload;
  final VoidCallback onPlay;

  @override
  State<VideoActionSheet> createState() => _VideoActionSheetState();

  static Future<void> show(
    BuildContext context, {
    required YtdlpVideo video,
    required Future<SourceAnalysis> Function(String url) analyze,
    required Future<void> Function(SourceAnalysis analysis, MediaFormat format) onDownload,
    required VoidCallback onPlay,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext ctx) => VideoActionSheet(
        video: video,
        analyze: analyze,
        onDownload: onDownload,
        onPlay: onPlay,
      ),
    );
  }
}

class _VideoActionSheetState extends State<VideoActionSheet> {
  bool _reading = true;
  SourceAnalysis? _analysis;
  String? _error;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    setState(() {
      _reading = true;
      _error = null;
    });
    try {
      final SourceAnalysis result = await widget.analyze(widget.video.webpageUrl);
      if (!mounted) {
        return;
      }
      setState(() {
        _analysis = result;
        _reading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = '$error';
        _reading = false;
      });
    }
  }

  Widget _playButton(AppLocalizations l10n, ThemeData theme) {
    return TextButton.icon(
      onPressed: () {
        Navigator.of(context).pop();
        widget.onPlay();
      },
      icon: const Icon(Icons.play_arrow),
      label: Text(l10n.t('common.play')),
      style: TextButton.styleFrom(foregroundColor: theme.colorScheme.primary),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final String title = widget.video.title.trim().isEmpty
        ? widget.video.webpageUrl
        : widget.video.title.trim();

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 8, 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  _playButton(l10n, theme),
                ],
              ),
            ),
            Flexible(child: _body(l10n, theme)),
          ],
        ),
      ),
    );
  }

  Widget _body(AppLocalizations l10n, ThemeData theme) {
    if (_reading) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
            const SizedBox(width: 14),
            Flexible(child: Text(l10n.t('video.reading'))),
          ],
        ),
      );
    }

    final SourceAnalysis? analysis = _analysis;
    final bool failed = _error != null;
    final bool noFormats = analysis == null || !analysis.hasDownloadableFormats;
    if (failed || noFormats) {
      final String message = failed
          ? l10n.t('video.readFailed')
          : (analysis != null && analysis.messageKey != null
              ? l10n.t(analysis.messageKey!)
              : l10n.t('video.noFormats'));
      final String details = failed ? (_error ?? '') : (analysis?.detail ?? '');
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.error_outline, color: theme.colorScheme.error),
                  const SizedBox(width: 10),
                  Expanded(child: Text(message, style: theme.textTheme.bodyLarge)),
                ],
              ),
              if (details.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SelectableText(
                    details,
                    maxLines: 6,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.tonalIcon(
                  onPressed: _read,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.t('common.retry')),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      child: QualityPickerSheet(
        analysis: analysis,
        onSelected: (MediaFormat format) {
          Navigator.of(context).pop();
          widget.onDownload(analysis, format);
        },
      ),
    );
  }
}
