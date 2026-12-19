import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../data/ytdlp/ytdlp_service.dart';
import '../../providers/feed_provider.dart';
import '../../providers/settings_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../widgets/failure_state.dart';
import '../../widgets/media_thumbnail.dart';

/// Reels: the short vertical videos, one per page, swiped between like a feed.
/// Tapping one opens the same player everything else uses, so there is only one
/// playback path to keep working.
class ReelsScreen extends StatefulWidget {
  const ReelsScreen({super.key, required this.onOpenVideo, this.onDownloadVideo});

  final void Function(YtdlpVideo video) onOpenVideo;

  final void Function(YtdlpVideo video)? onDownloadVideo;

  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  final PageController _controller = PageController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<FeedProvider>().loadReels();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final FeedProvider feed = context.watch<FeedProvider>();
    final ThemeData theme = Theme.of(context);
    // The same thumbnail setting the rest of the app honours.
    final bool allowThumbnails = context.watch<SettingsProvider>().settings.thumbnailsAllowed;

    if (feed.reelsLoading && feed.reels.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (feed.reelsError != null) {
      return FailureState(
        message: feed.reelsError!,
        details: feed.reelsErrorDetail,
        icon: Icons.wifi_off_rounded,
        onRetry: () => context.read<FeedProvider>().loadReels(force: true),
      );
    }
    if (feed.reels.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(AppLocalizations.of(context).t('reels.empty'), style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.read<FeedProvider>().loadReels(force: true),
              child: Text(AppLocalizations.of(context).t('common.retry')),
            ),
          ],
        ),
      );
    }

    return PageView.builder(
      controller: _controller,
      scrollDirection: Axis.vertical,
      itemCount: feed.reels.length,
      itemBuilder: (BuildContext context, int index) {
        final YtdlpVideo video = feed.reels[index];
        return GestureDetector(
          onTap: () => widget.onOpenVideo(video),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              NetworkThumbnail(
                url: allowThumbnails ? video.thumbnail : '',
                placeholder: const ColoredBox(color: Colors.black),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[Colors.transparent, Color(0xCC000000)],
                    stops: <double>[0.55, 1.0],
                  ),
                ),
              ),
              Center(
                child: Semantics(
                  label: AppLocalizations.of(context).t('reels.play'),
                  button: true,
                  child: const Icon(Icons.play_circle_fill, size: 64, color: Colors.white70),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 28,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      video.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      <String>[
                        if (video.uploader.isNotEmpty) video.uploader,
                        if (video.durationSeconds > 0) Formatters.duration(video.duration),
                      ].join(' · '),
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

}
