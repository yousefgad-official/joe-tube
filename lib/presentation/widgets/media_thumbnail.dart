import 'package:flutter/material.dart';

import '../../domain/entities/media_item.dart';

/// Renders a thumbnail only when thumbnails are allowed. In no-thumbnail or
/// data-saver mode it never builds an Image.network, so no request is made.
class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail({
    super.key,
    required this.item,
    this.width = 112,
    this.height = 64,
    this.allowNetwork = true,
    this.radius = 8,
  });

  final MediaItem item;
  final double width;
  final double height;
  final bool allowNetwork;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Widget placeholder = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        item.kind == MediaKind.audio ? Icons.graphic_eq : Icons.play_arrow_rounded,
        color: scheme.onSurfaceVariant,
      ),
    );
    final String? url = item.thumbnailUrl;
    if (!allowNetwork || url == null || url.isEmpty) {
      return ClipRRect(borderRadius: BorderRadius.circular(radius), child: placeholder);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) => placeholder,
        loadingBuilder: (BuildContext context, Widget child, ImageChunkEvent? progress) =>
            progress == null ? child : placeholder,
      ),
    );
  }
}
