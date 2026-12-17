import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/entities/media_item.dart';
import '../providers/player_provider.dart';
import 'media_thumbnail.dart';

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({super.key, required this.onOpen, this.allowThumbnails = true});

  final VoidCallback onOpen;
  final bool allowThumbnails;

  @override
  Widget build(BuildContext context) {
    final PlayerProvider player = context.watch<PlayerProvider>();
    final MediaItem? item = player.current;
    if (item == null) {
      return const SizedBox.shrink();
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            LinearProgressIndicator(
              value: player.progress,
              minHeight: 2,
              backgroundColor: theme.colorScheme.outline,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.orange),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: <Widget>[
                  MediaThumbnail(item: item, width: 42, height: 32, allowNetwork: allowThumbnails),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          item.author ?? l10n.t('player.nowPlaying'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: player.isPlaying ? l10n.t('common.pause') : l10n.t('common.play'),
                    onPressed: player.togglePlay,
                    icon: Icon(player.isPlaying ? Icons.pause : Icons.play_arrow),
                  ),
                  IconButton(
                    tooltip: l10n.t('player.upNext'),
                    onPressed: player.next,
                    icon: const Icon(Icons.skip_next),
                  ),
                  IconButton(
                    tooltip: l10n.t('common.close'),
                    onPressed: player.stop,
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
