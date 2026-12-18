import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import '../../domain/entities/media_item.dart';
import 'media_thumbnail.dart';

class MediaGridCard extends StatelessWidget {
  const MediaGridCard({
    super.key,
    required this.item,
    required this.onTap,
    this.showThumbnail = true,
    this.width = 180,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final bool showThumbnail;
  final double width;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: MediaThumbnail(item: item, width: width, height: width * 0.56, allowNetwork: showThumbnail),
            ),
            const SizedBox(height: 8),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              <String>[
                if (item.author != null) item.author!,
                if (item.durationMs != null) Formatters.durationFromMs(item.durationMs),
              ].join(' - '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
