import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/platform/device_lock.dart';

import '../../core/localization/app_localizations.dart';
import '../../data/ytdlp/ytdlp_service.dart';
import '../../data/ytdlp/stream_url_cache.dart';
import '../../domain/entities/media_item.dart';
import '../../core/theme/app_colors.dart';
import '../providers/download_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/player_provider.dart';
import '../providers/settings_provider.dart';
import '../screens/audio/audio_center_screen.dart';
import '../screens/downloads/downloads_screen.dart';
import '../screens/explore/explore_screen.dart';
import '../screens/favorites/favorites_screen.dart';
import '../screens/history/history_screen.dart';
import '../screens/feed/feed_screen.dart';
import '../screens/library/library_screen.dart';
import '../screens/reels/reels_screen.dart';
import '../screens/stream/stream_player_screen.dart';
import '../screens/now_playing/now_playing_screen.dart';
import '../screens/playlists/playlists_screen.dart';
import '../screens/search/search_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/storage/storage_screen.dart';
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

const List<_Destination> _destinations = <_Destination>[
  _Destination(labelKey: 'nav.home', icon: Icons.home_outlined, selectedIcon: Icons.home),
  _Destination(labelKey: 'nav.search', icon: Icons.search_outlined, selectedIcon: Icons.search),
  _Destination(labelKey: 'nav.reels', icon: Icons.slideshow_outlined, selectedIcon: Icons.slideshow),
  _Destination(labelKey: 'nav.explore', icon: Icons.explore_outlined, selectedIcon: Icons.explore),
  _Destination(labelKey: 'nav.audio', icon: Icons.graphic_eq, selectedIcon: Icons.graphic_eq),
  _Destination(labelKey: 'nav.library', icon: Icons.video_library_outlined, selectedIcon: Icons.video_library),
  _Destination(labelKey: 'nav.downloads', icon: Icons.download_outlined, selectedIcon: Icons.download),
  _Destination(labelKey: 'nav.playlists', icon: Icons.queue_music_outlined, selectedIcon: Icons.queue_music),
  _Destination(labelKey: 'nav.history', icon: Icons.history, selectedIcon: Icons.history),
  _Destination(labelKey: 'nav.favorites', icon: Icons.favorite_border, selectedIcon: Icons.favorite),
  _Destination(labelKey: 'nav.storage', icon: Icons.storage_outlined, selectedIcon: Icons.storage),
  _Destination(labelKey: 'nav.settings', icon: Icons.settings_outlined, selectedIcon: Icons.settings),
  _Destination(labelKey: 'nav.vault', icon: Icons.lock_outline, selectedIcon: Icons.lock),
  _Destination(labelKey: 'nav.battery', icon: Icons.battery_charging_full, selectedIcon: Icons.battery_charging_full),
  _Destination(labelKey: 'nav.cleaner', icon: Icons.cleaning_services_outlined, selectedIcon: Icons.cleaning_services),
];

const int _downloadsIndex = 6;
const int _settingsIndex = 11;

/// Shell with a rail on wide windows and a bottom bar plus drawer on phones.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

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

  static const int _vaultIndex = 12;

  bool _askingForLock = false;

  Future<void> _go(int index) async {
    // The vault asks the phone's own lock first: a vault that opens for anyone
    // holding the phone is not a vault. A second tap while the prompt is up is
    // ignored instead of leaving a second answer waiting forever.
    if (index == _vaultIndex && _index != _vaultIndex && !_askingForLock) {
      _askingForLock = true;
      bool allowed = false;
      try {
        allowed = await const DeviceLock()
            .authenticate()
            .timeout(const Duration(seconds: 60), onTimeout: () => false);
      } finally {
        _askingForLock = false;
      }
      if (!allowed) {
        return;
      }
    }
    if (!mounted) {
      return;
    }
    setState(() => _index = index);
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }
  }

  Widget _screen(int index) {
    switch (index) {
      case 1:
        return SearchScreen(onOpenVideo: _openVideo, onOpenSettings: () => _go(_settingsIndex));
      case 2:
        return ReelsScreen(onOpenVideo: _openVideo);
      case 3:
        return ExploreScreen(onOpenDownloads: () => _go(_downloadsIndex), onOpenPlayer: _openNowPlaying);
      case 4:
        return AudioCenterScreen(onOpenPlayer: _openNowPlaying);
      case 5:
        return LibraryScreen(onOpenPlayer: _openNowPlaying, onOpenDownloads: () => _go(_downloadsIndex));
      case 6:
        return const DownloadsScreen();
      case 7:
        return PlaylistsScreen(onOpenPlayer: _openNowPlaying);
      case 8:
        return HistoryScreen(onOpenPlayer: _openNowPlaying);
      case 9:
        return FavoritesScreen(onOpenPlayer: _openNowPlaying);
      case 10:
        return const StorageScreen();
      case 11:
        return const SettingsScreen();
      case 12:
        return const VaultScreen();
      case 13:
        return const BatteryScreen();
      case 14:
        return const CleanerScreen();
      default:
        return FeedScreen(onOpenVideo: _openVideo);
    }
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
      _go(_downloadsIndex);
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
  Future<void> _openVideo(YtdlpVideo video) async {
    // A result that was played a moment ago already has a stream URL.
    final String cached = video.streamUrl.isEmpty
        ? StreamUrlCache.instance.read(video.id.isEmpty ? video.webpageUrl : video.id) ?? ''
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

  String _title(int index, AppLocalizations l10n) => l10n.t(_destinations[index].labelKey);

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
                  title: Text(_title(_index, l10n)),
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
      key: _scaffoldKey,
      appBar: AppBar(
        title: Text(_title(_index, l10n)),
        actions: _actions(context),
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: BrandLogo(height: 26),
              ),
              for (int i = 0; i < _destinations.length; i++)
                ListTile(
                  selected: i == _index,
                  selectedColor: AppColors.orange,
                  leading: Icon(i == _index ? _destinations[i].selectedIcon : _destinations[i].icon),
                  title: Text(l10n.t(_destinations[i].labelKey)),
                  onTap: () => _go(i),
                ),
            ],
          ),
        ),
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _primaryIndex(_index),
        onDestinationSelected: (int value) => _go(_primaryDestinations[value]),
        destinations: <Widget>[
          for (final int index in _primaryDestinations)
            NavigationDestination(
              icon: Icon(_destinations[index].icon),
              selectedIcon: Icon(_destinations[index].selectedIcon),
              label: l10n.t(_destinations[index].labelKey),
            ),
        ],
      ),
    );
  }

  // Bottom bar: home, reels, library, downloads, settings. Everything else
  // lives in the drawer so the five that matter stay one tap away.
  static const List<int> _primaryDestinations = <int>[0, 2, 5, 6, 11];

  int _primaryIndex(int index) {
    final int position = _primaryDestinations.indexOf(index);
    return position < 0 ? 0 : position;
  }

  List<Widget> _actions(BuildContext context) {
    final NotificationProvider notifications = context.watch<NotificationProvider>();
    return <Widget>[
      IconButton(
        tooltip: AppLocalizations.of(context).t('settings.notifications'),
        onPressed: () async {
          final AppLocalizations l10n = AppLocalizations.of(context);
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
          child: const Icon(Icons.notifications_none),
        ),
      ),
    ];
  }
}
