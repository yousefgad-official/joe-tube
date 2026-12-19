import 'package:flutter/material.dart';

import '../../data/ytdlp/ytdlp_service.dart';
import 'media_thumbnail.dart';
import 'quick_download_button.dart';

/// One feed row: 16:9 thumbnail, two-line title, uploader, and the download
/// arrow the reference puts on every row.
///
/// The whole row is the tap target. Only the 136-pixel thumbnail used to carry
/// a handler while the row's accessibility node advertised the full width as
/// clickable, so a tap on the title - where a person aims - landed on nothing
/// and the screen never changed.
class VideoFeedRow extends StatelessWidget {
  const VideoFeedRow({
    super.key,
    required this.video,
    required this.onTap,
    this.allowThumbnails = true,
    this.audio = false,
    this.showDownloadButton = true,
  });

  final YtdlpVideo video;
  final VoidCallback? onTap;
  final bool allowThumbnails;
  final bool audio;

  /// The download arrow needs the download provider; a caller without one (a
  /// screen that only lists results) leaves it out instead of crashing.
  final bool showDownloadButton;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: NetworkThumbnail(
                url: allowThumbnails ? video.thumbnail : '',
                width: 136,
                height: 76,
                placeholder: const ColoredBox(color: Color(0xFF1A1A1A)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    video.uploader,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (showDownloadButton)
              QuickDownloadButton(url: video.webpageUrl, title: video.title, audioOnly: audio),
          ],
        ),
      ),
    );
  }
}
