import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../stream/stream_player_screen.dart';

import '../../../core/filter/content_filter.dart';
import '../../../core/localization/app_locale.dart';
import '../../../core/utils/hosts.dart';
import '../../../core/utils/logger.dart';
import '../../../data/ytdlp/ytdlp_service.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../domain/entities/download_task.dart';
import '../../../domain/entities/media_format.dart';
import '../../../domain/entities/source_analysis.dart';
import '../../providers/download_provider.dart';
import '../../widgets/quality_picker_sheet.dart';

/// The in-app browser the home page's site tiles open.
///
/// It is a browser first, like the app it takes its layout from: an address bar,
/// back and forward, reload, and one round download button over the page that
/// fetches whatever link is on screen.
class InAppBrowserScreen extends StatefulWidget {
  const InAppBrowserScreen({super.key, required this.initialUrl, this.title});

  final String initialUrl;
  final String? title;

  @override
  State<InAppBrowserScreen> createState() => _InAppBrowserScreenState();
}

class _InAppBrowserScreenState extends State<InAppBrowserScreen> {
  WebViewController? _controller;
  String _url = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _url = widget.initialUrl;
    if (Platform.isAndroid || Platform.isIOS) {
      final WebViewController controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            // A page can finish loading after the screen is gone: rebuilding
            // then throws, so every callback checks it is still mounted.
            onPageStarted: (String url) {
              if (mounted) {
                setState(() => _url = url);
              }
            },
            onPageFinished: (String url) {
              if (mounted) {
                setState(() => _url = url);
              }
            },
            // A watch page inside a WebView is the YouTube player, which means
            // ads before and during the video. A YouTube link goes to the app's
            // own player instead, which reads the direct stream.
            onNavigationRequest: (NavigationRequest request) {
              if (ContentFilter.instance.isBlockedUrl(request.url)) {
                AppLogger.instance.info('FILTER blocked navigation host=${Uri.tryParse(request.url)?.host ?? ''}');
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppLocale.t('msg.blockedContent'))),
                  );
                }
                return NavigationDecision.prevent;
              }
              if (isYoutubeWatchPage(request.url)) {
                _openInPlayer(request.url);
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
          ),
        )
        ..loadRequest(Uri.parse(widget.initialUrl));
      _controller = controller;
    }
  }


  /// Hands the link to the app's own player, which resolves the direct stream
  /// with yt-dlp: no YouTube player, no ads.
  void _openInPlayer(String url) {
    final YtdlpVideo video = YtdlpVideo(
      id: '',
      title: '',
      uploader: '',
      durationSeconds: 0,
      thumbnail: '',
      webpageUrl: url,
      streamUrl: '',
      ext: 'mp4',
      filesize: 0,
      ageLimit: 0,
      isLive: false,
      description: '',
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => StreamPlayerScreen(video: video)),
    );
  }

  Future<void> _download(BuildContext context) async {
    if (_busy) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DownloadProvider downloads = context.read<DownloadProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final SourceAnalysis analysis = await downloads.analyze(_url);
      if (!context.mounted) {
        return;
      }
      if (!analysis.hasDownloadableFormats) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.t('downloads.unsupportedSource'))));
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        builder: (BuildContext ctx) => QualityPickerSheet(
          analysis: analysis,
          onSelected: (MediaFormat format) async {
            Navigator.of(ctx).pop();
            final DownloadTask? task = await downloads.enqueue(analysis: analysis, format: format);
            messenger.showSnackBar(
              SnackBar(content: Text(task == null ? l10n.t('downloads.quickFailed') : l10n.t('downloads.queue'))),
            );
          },
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final WebViewController? controller = _controller;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          controller == null ? (widget.title ?? _url) : _url,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('browser.back'),
            onPressed: () async {
              if (controller == null) {
                return;
              }
              if (await controller.canGoBack()) {
                await controller.goBack();
              }
            },
            icon: const Icon(Icons.arrow_back),
          ),
          IconButton(
            tooltip: l10n.t('common.refresh'),
            onPressed: () => controller?.reload(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: controller == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(l10n.t('browser.desktopOnly'), textAlign: TextAlign.center),
              ),
            )
          : Stack(
              children: <Widget>[
                WebViewWidget(controller: controller),
                Positioned(
                  right: 16,
                  bottom: 24,
                  child: FloatingActionButton(
                    tooltip: l10n.t('downloads.quick'),
                    backgroundColor: theme.colorScheme.primary,
                    onPressed: _busy ? null : () => _download(context),
                    child: _busy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          )
                        : const Icon(Icons.download),
                  ),
                ),
              ],
            ),
    );
  }
}
