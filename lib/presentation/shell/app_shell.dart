import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/platform/device_lock.dart';
import 'extra_screen.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/utils/logger.dart';
import '../../data/ytdlp/ytdlp_service.dart';
import '../../data/ytdlp/stream_url_cache.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/source_analysis.dart';
import '../providers/download_provider.dart';
import '../providers/library_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/player_provider.dart';
import '../providers/settings_provider.dart';
import '../screens/audio/audio_center_screen.dart';
import '../screens/downloads/downloads_screen.dart';
import '../screens/explore/explore_screen.dart';
import '../screens/favorites/favorites_screen.dart';
import '../screens/history/history_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/library/library_screen.dart';
import '../screens/reels/reels_screen.dart';
import '../screens/stream/stream_player_screen.dart';
import '../screens/now_playing/now_playing_screen.dart';
import '../screens/playlists/playlists_screen.dart';
import '../screens/search/search_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/storage/storage_screen.dart';
import '../widgets/video_action_sheet.dart';
import '../screens/battery/battery_screen.dart';
import '../screens/cleaner/cleaner_screen.dart';
import '../screens/vault/vault_screen.dart';
import '../widgets/brand_logo.dart';
import '../widgets/mini_player.dart';

class _Destination {
  const _Destination({required this.labelKey, required this.icon, required this.selectedIcon});

  final String labelKey;
  final IconData icon;
  final IconData selectedIcon;
}

/// Three items: Home (the search-first surface the app opens on), Play, then
/// Settings (gear). A magnifier under the word "Download" said two different
/// things at once, and the screen it opened is the home feed, so it is Home.
/// My Files is one tap from the header, and Downloads keeps its own name.
const List<_Destination> _destinations = <_Destination>[
  _Destination(labelKey: 'nav.home', icon: Icons.home_outlined, selectedIcon: Icons.home),
  _Destination(labelKey: 'nav.play', icon: Icons.play_circle_outline, selectedIcon: Icons.play_circle_fill),
  _Destination(labelKey: 'nav.settings', icon: Icons.settings_outlined, selectedIcon: Icons.settings),
];

const int _playIndex = 1;
const int _settingsIndex = 2;

/// The Play item with nothing playing. It says what to do instead of showing a
/// dead surface, and keeps the tab honest about its state.
class _NothingPlaying extends StatelessWidget {
  const _NothingPlaying();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.play_circle_outline, size: 48, color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(l10n.t('player.nothingPlaying'), style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 8),
            Text(
              l10n.t('player.nothingPlayingBody'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Shell with a rail on wide windows and a three-item bar on phones.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const MethodChannel _linkChannel = MethodChannel('joetube/links');

  @override
  void initState() {
    super.initState();
    // The link that started the app is pulled once the shell exists: the native
    // side holds it until this call, so a slow cold start cannot lose it.
    _linkChannel.invokeMethod<String>('consume').then((String? link) {
      if (link != null && link.isNotEmpty) {
        _handleLink(link);
      }
    }).catchError((Object _) => null);
    _linkChannel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'open' && call.arguments is String) {
        _handleLink(call.arguments as String);
      }
    });
    // Applies the stored playback speed / auto-next preference and reloads
    // history so Continue watching is right on the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<PlayerProvider>().initialize();
      }
    });
  }

  bool _askingForLock = false;

  /// The phone's own lock, asked once, with a deadline. A second tap while the
  /// prompt is up is ignored instead of leaving a second answer waiting.
  Future<bool> _unlockVault() async {
    if (_askingForLock) {
      return false;
    }
    _askingForLock = true;
    try {
      return await const DeviceLock()
          .authenticate()
          .timeout(const Duration(seconds: 60), onTimeout: () => false);
    } finally {
      _askingForLock = false;
    }
  }

  Future<void> _go(int index) async {
    if (!mounted) {
      return;
    }
    setState(() => _index = index);
  }

  Widget _screen(int index) {
    switch (index) {
      case _playIndex:
        // The middle item is the player, not a list: it shows whatever is
        // playing, and says so plainly when nothing is.
        return context.watch<PlayerProvider>().current == null
            ? const _NothingPlaying()
            : const NowPlayingScreen();
      case _settingsIndex:
        return SettingsScreen(onOpenScreen: _pushScreen);
      default:
        // The search-first surface: one search field, the tab strip, the site
        // tiles and the feed, with My Files one tap away.
        return HomeScreen(
          onOpenDownloads: () => unawaited(_pushScreen(ExtraScreen.myFiles)),
          onOpenLibrary: () => unawaited(_pushScreen(ExtraScreen.myFiles)),
          onOpenPlayer: _openNowPlaying,
          onOpenVideo: _openVideo,
          onDownloadVideo: _openVideoQuality,
        );
    }
  }

  /// The screens that used to be bar items. They are reached from Settings, so
  /// nothing the app could do before became unreachable.
  Future<void> _pushScreen(ExtraScreen screen) async {
    // The vault asks the phone's own lock first, whichever door it is opened
    // from: a vault that opens for anyone holding the phone is not a vault.
    if (screen == ExtraScreen.vault && !await _unlockVault()) {
      return;
    }
    if (!mounted) {
      return;
    }
    final Widget page;
    switch (screen) {
      case ExtraScreen.myFiles:
        page = const DownloadsScreen();
      case ExtraScreen.search:
        page = SearchScreen(
          onOpenVideo: _openVideo,
          onDownloadVideo: _openVideoQuality,
          onOpenSettings: () => _go(_settingsIndex),
        );
      case ExtraScreen.reels:
        page = ReelsScreen(onOpenVideo: _openVideo, onDownloadVideo: _openVideoQuality);
      case ExtraScreen.explore:
        page = ExploreScreen(onOpenDownloads: () => _pushScreen(ExtraScreen.myFiles), onOpenPlayer: _openNowPlaying);
      case ExtraScreen.audioCenter:
        page = AudioCenterScreen(onOpenPlayer: _openNowPlaying);
      case ExtraScreen.library:
        page = LibraryScreen(onOpenPlayer: _openNowPlaying, onOpenDownloads: () => _pushScreen(ExtraScreen.myFiles));
      case ExtraScreen.playlists:
        page = PlaylistsScreen(onOpenPlayer: _openNowPlaying);
      case ExtraScreen.history:
        page = HistoryScreen(onOpenPlayer: _openNowPlaying);
      case ExtraScreen.favorites:
        page = FavoritesScreen(onOpenPlayer: _openNowPlaying);
      case ExtraScreen.storage:
        page = const StorageScreen();
      case ExtraScreen.vault:
        page = const VaultScreen();
      case ExtraScreen.battery:
        page = const BatteryScreen();
      case ExtraScreen.cleaner:
        page = const CleanerScreen();
    }
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  /// The now-playing screen replaces the old player tab, which rendered a
  /// WebView. One player surface, and it is the app's own.
  /// A link arrives either as a video or as a route the app asked for itself
  /// (a notification tap asks for the downloads tab).
  void _handleLink(String link) {
    if (!mounted || link.isEmpty) {
      return;
    }
    if (link.startsWith('joetube://settings')) {
      _go(_settingsIndex);
      return;
    }
    if (link.startsWith('joetube://downloads')) {
      final Uri route = Uri.parse(link);
      final String? task = route.queryParameters['task'];
      if (task != null && task.isNotEmpty && mounted) {
        context.read<DownloadProvider>().focusTask(task);
      }
      unawaited(_pushScreen(ExtraScreen.myFiles));
      return;
    }
    _openVideo(
      YtdlpVideo(
        id: '',
        title: link,
        uploader: '',
        durationSeconds: 0,
        thumbnail: '',
        webpageUrl: link,
        streamUrl: '',
        ext: 'mp4',
        filesize: 0,
        ageLimit: 0,
        isLive: false,
        description: '',
      ),
    );
  }

  void _openNowPlaying() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const NowPlayingScreen()),
    );
  }

  /// A link with no resolved stream goes to the stream screen: that screen asks
  /// yt-dlp for the media URL and its headers, which is the only way a watch
  /// page plays. A link that already has a stream, and any local file, plays in
  /// the app's own player so the mini player keeps it.
  /// A tap on a result plays it. The quality sheet belongs to the download
  /// icon on the row, not to the row itself: choosing a quality is a download
  /// decision, and a tap means "show me this".
  Future<void> _openVideo(YtdlpVideo video) => _playVideo(video);

  /// The download icon on a row: the sheet lists the qualities the source
  /// really reported, and picking one queues the file.
  Future<void> _openVideoQuality(YtdlpVideo video) async {
    AppLogger.instance.info('OPEN quality-sheet "${video.title}" id=${video.id}');
    final DownloadProvider downloads = context.read<DownloadProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    await VideoActionSheet.show(
      context,
      video: video,
      analyze: downloads.analyze,
      onDownload: (SourceAnalysis analysis, MediaFormat format) async {
        final DownloadTask? task = await downloads.enqueue(
          analysis: analysis,
          format: format,
          titleOverride: video.title,
          force: true,
        );
        messenger.showSnackBar(SnackBar(
          content: Text(task == null ? l10n.t('downloads.quickFailed') : l10n.t('downloads.queue')),
        ));
      },
      onPlay: () => _playVideo(video),
    );
  }

  Future<void> _playVideo(YtdlpVideo video) async {
    // The tap has to be visible in the log: a row that looks clickable and does
    // nothing is the client's original complaint, and "did the tap arrive" is
    // the first thing to answer.
    AppLogger.instance.info('OPEN video="${video.title}" id=${video.id}');
    // A result that was played a moment ago already has a stream URL.
    final String cacheKey = video.id.isEmpty ? video.webpageUrl : video.id;
    final String cached = video.streamUrl.isEmpty
        ? StreamUrlCache.instance.read(cacheKey) ?? ''
        : video.streamUrl;
    if (cached.isEmpty) {
      // Two players playing at once is never what a tap means.
      await context.read<PlayerProvider>().stop();
      if (!mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => StreamPlayerScreen(video: video)),
      );
      return;
    }
    final PlayerProvider player = context.read<PlayerProvider>();
    final MediaItem item = MediaItem(
      id: video.id.isEmpty ? cached : video.id,
      title: video.title.isEmpty ? cached : video.title,
      kind: MediaKind.video,
      sourceType: MediaSourceType.directUrl,
      sourceId: cached,
      // The cached URL is only half of what yt-dlp gave us. Playing it without
      // the headers it was negotiated with is a tap that opens a player which
      // never starts.
      httpHeaders: StreamUrlCache.instance.headersFor(cacheKey),
      author: video.uploader.isEmpty ? null : video.uploader,
      thumbnailUrl: video.thumbnail.isEmpty ? null : video.thumbnail,
      durationMs: (video.durationSeconds * 1000).round(),
    );
    await player.playItem(item);
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const NowPlayingScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final double width = MediaQuery.sizeOf(context).width;
    final bool wide = width >= 900;
    final bool allowThumbnails = settings.settings.thumbnailsAllowed;

    final Widget body = Column(
      children: <Widget>[
        Expanded(child: _screen(_index)),
        MiniPlayerBar(onOpen: _openNowPlaying, allowThumbnails: allowThumbnails),
      ],
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: <Widget>[
            SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height),
                child: IntrinsicHeight(
                  child: NavigationRail(
                    extended: width >= 1180,
                    selectedIndex: _index,
                    onDestinationSelected: _go,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: width >= 1180 ? const BrandLogo(height: 26) : const BrandSymbol(size: 32),
                    ),
                    labelType: width >= 1180 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                    destinations: <NavigationRailDestination>[
                      for (final _Destination destination in _destinations)
                        NavigationRailDestination(
                          icon: Icon(destination.icon),
                          selectedIcon: Icon(destination.selectedIcon),
                          label: Text(l10n.t(destination.labelKey)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: Scaffold(
                appBar: AppBar(
                  title: const BrandLogo(height: 24),
                  titleSpacing: 16,
                  toolbarHeight: 52,
                  actions: _actions(context),
                ),
                body: body,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        // The bar used to carry the screen's name in words, which the bar below
        // already says. The logo takes that corner, and every action sits in
        // one row instead of the bell alone on the far side.
        title: const BrandLogo(height: 24),
        titleSpacing: 16,
        toolbarHeight: 52,
        actions: _actions(context),
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        // The reference bar is 56dp; Material's default is 80.
        height: 56,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: Colors.transparent,
        selectedIndex: _primaryIndex(_index),
        onDestinationSelected: (int value) => _go(_primaryDestinations[value]),
        destinations: <Widget>[
          for (final int index in _primaryDestinations)
            NavigationDestination(
              // The reference wraps each icon in a 40x32 box so the label sits
              // close to it; without the wrap Material reserves its own pill.
              icon: SizedBox(
                width: 40,
                height: 32,
                child: Icon(_destinations[index].icon, size: 24),
              ),
              selectedIcon: SizedBox(
                width: 40,
                height: 32,
                child: Icon(
                  _destinations[index].selectedIcon,
                  size: 24,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              label: l10n.t(_destinations[index].labelKey),
            ),
        ],
      ),
    );
  }

  // Bottom bar: the search-first download surface, the player and settings.
  // Everything else is one tap inside Settings -> Tools.
  static const List<int> _primaryDestinations = <int>[0, 1, 2];

  int _primaryIndex(int index) {
    final int position = _primaryDestinations.indexOf(index);
    return position < 0 ? 0 : position;
  }

  List<Widget> _actions(BuildContext context) {
    final NotificationProvider notifications = context.watch<NotificationProvider>();
    final AppLocalizations l10n = AppLocalizations.of(context);
    return <Widget>[
      IconButton(
        tooltip: l10n.t('common.refresh'),
        onPressed: () async {
          final LibraryProvider library = context.read<LibraryProvider>();
          await library.refresh();
          await library.refreshHistory();
        },
        icon: const Icon(Icons.refresh),
      ),
      IconButton(
        tooltip: l10n.t('nav.myFiles'),
        onPressed: () => unawaited(_pushScreen(ExtraScreen.myFiles)),
        icon: const Icon(Icons.video_library_outlined),
      ),
      IconButton(
        tooltip: AppLocalizations.of(context).t('settings.notifications'),
        onPressed: () async {
          final AppLocalizations l10n = AppLocalizations.of(context);
          notifications.markAllRead();
          await showDialog<void>(
            context: context,
            builder: (BuildContext ctx) => AlertDialog(
              title: Text(l10n.t('settings.notifications')),
              content: SizedBox(
                width: 420,
                child: notifications.notifications.isEmpty
                    ? Text(l10n.t('common.empty'))
                    : ListView(
                        shrinkWrap: true,
                        children: <Widget>[
                          for (final notification in notifications.notifications)
                            ListTile(
                              dense: true,
                              title: Text(notification.title),
                              subtitle: Text(notification.body ?? ''),
                            ),
                        ],
                      ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () {
                    notifications.clear();
                    Navigator.of(ctx).pop();
                  },
                  child: Text(l10n.t('common.clear')),
                ),
              ],
            ),
          );
        },
        icon: Badge(
          isLabelVisible: notifications.hasUnread,
          label: Text('${notifications.unreadCount}'),
          child: const Icon(Icons.notifications_none),
        ),
      ),
    ];
  }
}
