import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/media_item.dart';

/// A single library row. In minimal mode it is text only and never touches the
/// network for artwork.
class MediaTile extends StatelessWidget {
  const MediaTile({
    super.key,
    required this.item,
    required this.onTap,
    this.onFavorite,
    this.isFavorite = false,
    this.showThumbnail = true,
    this.compact = false,
    this.trailing,
    this.subtitle,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onFavorite;
  final bool isFavorite;
  final bool showThumbnail;
  final bool compact;
  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 6 : 10),
        child: Row(
          children: <Widget>[
            if (showThumbnail && !compact) ...<Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 92,
                  height: 54,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: item.thumbnailUrl != null
                      ? Image.network(
                          item.thumbnailUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (BuildContext c, Object e, StackTrace? s) =>
                              Icon(Icons.play_arrow_rounded, color: theme.colorScheme.onSurfaceVariant),
                        )
                      : Icon(
                          item.kind == MediaKind.audio ? Icons.graphic_eq : Icons.play_arrow_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                ),
              ),
              const SizedBox(width: 12),
            ] else ...<Widget>[
              Icon(
                item.kind == MediaKind.audio ? Icons.graphic_eq : Icons.play_arrow_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
            ],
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
                  const SizedBox(height: 2),
                  Text(
                    subtitle ??
                        <String>[
                          if (item.author != null && item.author!.isNotEmpty) item.author!,
                          if (item.durationMs != null) Formatters.durationFromMs(item.durationMs),
                          item.sourceType.name,
                        ].join(' - '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (onFavorite != null)
              IconButton(
                tooltip: l10n.t('nav.favorites'),
                onPressed: onFavorite,
                icon: Icon(
                  isFavorite ? Icons.favorite : Icons.favorite_border,
                  size: 20,
                  color: isFavorite ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}
