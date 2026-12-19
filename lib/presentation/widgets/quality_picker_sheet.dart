import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/source_analysis.dart';
import 'media_thumbnail.dart';

/// Shows only the formats the source really reported. Nothing is invented here.
///
/// Audio and video are two labelled groups with the expected size on every card,
/// and the pick can be remembered as the default, so the next one-tap download
/// starts at the quality the user actually wants.
class QualityPickerSheet extends StatefulWidget {
  const QualityPickerSheet({
    super.key,
    required this.analysis,
    required this.onSelected,
    this.audioOnly = false,
    this.onSaveDefault,
  });

  final SourceAnalysis analysis;
  final ValueChanged<MediaFormat> onSelected;
  final bool audioOnly;

  /// Called with the picked format when the user ticked "remember this choice".
  final ValueChanged<MediaFormat>? onSaveDefault;

  @override
  State<QualityPickerSheet> createState() => _QualityPickerSheetState();
}

class _QualityPickerSheetState extends State<QualityPickerSheet> {
  bool _remember = false;

  void _pick(MediaFormat format) {
    if (_remember) {
      widget.onSaveDefault?.call(format);
    }
    widget.onSelected(format);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<MediaFormat> audio = widget.analysis.audioFormats;
    final List<MediaFormat> video = widget.analysis.videoFormats;
    final List<MediaFormat> everything = widget.analysis.formats;
    final bool empty = everything.isEmpty;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // The reference sheet leads with what is being downloaded: the
            // thumbnail, then the title, then the heading and the network.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (widget.analysis.thumbnailUrl != null &&
                    widget.analysis.thumbnailUrl!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: NetworkThumbnail(
                      url: widget.analysis.thumbnailUrl!,
                      width: 96,
                      height: 54,
                      radius: 5,
                      placeholder: const SizedBox(width: 96, height: 54),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        widget.analysis.title ?? widget.analysis.url,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.t('downloads.selectQuality'),
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      // The network is a fact about the download, not a heading
                      // for the list: it sits under the title, not beside it.
                      Text(
                        l10n.t('downloads.network'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (empty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(l10n.t('downloads.unsupportedSource'), style: theme.textTheme.bodyMedium),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    if (audio.isNotEmpty)
                      _group(
                        context: context,
                        title: l10n.t('downloads.audioOnly'),
                        icon: Icons.music_note,
                        formats: audio,
                      ),
                    if (video.isNotEmpty)
                      _group(
                        context: context,
                        title: l10n.t('downloads.video'),
                        icon: Icons.videocam_outlined,
                        formats: video,
                      ),
                    if (audio.isEmpty && video.isEmpty)
                      _group(
                        context: context,
                        title: l10n.t('downloads.available'),
                        icon: Icons.download_outlined,
                        formats: everything,
                      ),
                    if (widget.onSaveDefault != null)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _remember,
                        onChanged: (bool value) => setState(() => _remember = value),
                        title: Text(l10n.t('downloads.rememberChoice')),
                        subtitle: Text(l10n.t('downloads.rememberChoiceBody')),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _group({
    required BuildContext context,
    required String title,
    required IconData icon,
    required List<MediaFormat> formats,
  }) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Text(title, style: theme.textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: 8),
          // One format per row, full width. A wrapping grid put 1080/720/480 on
          // one line and left 360 alone on the next: the eye cannot compare
          // qualities laid out like that, and the orphan card was the first
          // thing clipped on a short screen.
          for (final MediaFormat format in formats)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _card(context, format),
            ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, MediaFormat format) {
    final ThemeData theme = Theme.of(context);
    final String label = format.isAudioOnly
        ? format.label
        : (format.height != null ? '${format.height}p' : format.label);
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _pick(format),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: <Widget>[
                // The resolution is what the choice is about, so it leads.
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const Spacer(),
                Text(
                  // A source that does not report a size says so instead of
                  // showing a made-up number.
                  format.sizeBytes == null ? '--' : Formatters.bytes(format.sizeBytes),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
