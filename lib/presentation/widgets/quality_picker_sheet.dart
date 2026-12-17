import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/source_analysis.dart';

/// Shows only the formats the source really reported. Nothing is invented here.
class QualityPickerSheet extends StatelessWidget {
  const QualityPickerSheet({
    super.key,
    required this.analysis,
    required this.onSelected,
    this.audioOnly = false,
  });

  final SourceAnalysis analysis;
  final ValueChanged<MediaFormat> onSelected;
  final bool audioOnly;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<MediaFormat> formats = audioOnly ? analysis.audioFormats : analysis.videoFormats;
    final List<MediaFormat> shown = formats.isEmpty && !audioOnly ? analysis.formats : formats;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(l10n.t('downloads.selectQuality'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              analysis.title ?? analysis.url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(l10n.t('downloads.unsupportedSource'), style: theme.textTheme.bodyMedium),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: shown.length,
                  separatorBuilder: (BuildContext context, int index) => const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final MediaFormat format = shown[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(format.isAudioOnly ? format.label : format.resolutionLabel),
                      subtitle: Text(
                        <String>[
                          format.container.toUpperCase(),
                          if (format.fps != null) '${format.fps}fps',
                          if (format.bitrateKbps != null) '${format.bitrateKbps} kbps',
                          if (format.sizeBytes != null) Formatters.bytes(format.sizeBytes),
                          if (format.videoCodec != null) format.videoCodec!,
                          if (format.audioCodec != null) format.audioCodec!,
                        ].join(' - '),
                        maxLines: 2,
                      ),
                      trailing: const Icon(Icons.download_outlined, size: 20),
                      onTap: () => onSelected(format),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
