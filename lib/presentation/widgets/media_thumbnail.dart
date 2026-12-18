import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/entities/media_item.dart';
import '../providers/settings_provider.dart';

/// The one place that decides whether a thumbnail may be fetched from the
/// network.
///
/// The setting is read here rather than passed in, so no screen can forget it:
/// with «إخفاء كل الصور المصغرة» or data saver on, this builds a placeholder and
/// never constructs an Image, which means no request leaves the app.
class NetworkThumbnail extends StatelessWidget {
  const NetworkThumbnail({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.radius,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final double? radius;

  /// False when the setting says no, and false when there is no settings scope
  /// at all (a preview or a test): the safe direction is not to fetch.
  static bool allowed(BuildContext context) {
    try {
      return Provider.of<SettingsProvider>(context, listen: true).settings.thumbnailsAllowed;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Widget fallback = placeholder ??
        SizedBox(
          width: width ?? 96,
          height: height ?? 54,
          child: ColoredBox(
            color: scheme.surfaceContainerHighest,
            child: Icon(Icons.play_arrow_rounded, color: scheme.onSurfaceVariant),
          ),
        );
    if (url.isEmpty || !allowed(context)) {
      return _maybeClip(fallback);
    }
    return _maybeClip(
      Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) => fallback,
        loadingBuilder: (BuildContext context, Widget child, ImageChunkEvent? progress) =>
            progress == null ? child : fallback,
      ),
    );
  }

  Widget _maybeClip(Widget child) => radius == null
      ? child
      : ClipRRect(borderRadius: BorderRadius.circular(radius!), child: child);
}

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

  /// An extra restriction from the caller. It can only turn thumbnails off;
  /// the stored setting always has the final say.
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
    if (!allowNetwork) {
      return ClipRRect(borderRadius: BorderRadius.circular(radius), child: placeholder);
    }
    return NetworkThumbnail(
      url: item.thumbnailUrl ?? '',
      width: width,
      height: height,
      radius: radius,
      placeholder: placeholder,
    );
  }
}
