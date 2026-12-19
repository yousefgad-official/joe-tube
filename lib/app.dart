import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'app_services.dart';
import 'core/constants/app_constants.dart';
import 'core/localization/app_locale.dart';
import 'core/localization/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'data/ytdlp/ytdlp_service.dart';
import 'presentation/providers/download_provider.dart';
import 'presentation/providers/feed_provider.dart';
import 'presentation/providers/library_provider.dart';
import 'presentation/providers/notification_provider.dart';
import 'presentation/providers/player_provider.dart';
import 'presentation/providers/playlist_provider.dart';
import 'presentation/providers/settings_provider.dart';
import 'presentation/providers/storage_permission_provider.dart';
import 'presentation/providers/storage_provider.dart';
import 'presentation/providers/update_provider.dart';
import 'presentation/providers/vault_provider.dart';
import 'presentation/shell/app_shell.dart';

class JoeTubeApp extends StatefulWidget {
  const JoeTubeApp({super.key, required this.services, this.feedProvider});

  final AppServices services;

  /// Lets a widget test supply a feed provider that never touches the network,
  /// so booting the app in a test does not spawn yt-dlp.
  final FeedProvider Function()? feedProvider;

  @override
  State<JoeTubeApp> createState() => _JoeTubeAppState();
}

class _JoeTubeAppState extends State<JoeTubeApp> {
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    // Closing the window stops yt-dlp too; otherwise the download keeps running
    // with nothing on screen to stop it.
    onExitRequested: () async {
      DesktopYtdlp.instance.killRunning();
      return AppExitResponse.exit;
    },
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: <SingleChildWidget>[
        Provider<AppServices>.value(value: widget.services),
        ChangeNotifierProvider<SettingsProvider>(
          create: (_) => SettingsProvider(widget.services)..load(),
        ),
        ChangeNotifierProvider<LibraryProvider>(create: (_) => LibraryProvider(widget.services)),
        ChangeNotifierProvider<PlaylistProvider>(create: (_) => PlaylistProvider(widget.services)),
        ChangeNotifierProvider<DownloadProvider>(create: (_) => DownloadProvider(widget.services)),
        ChangeNotifierProvider<FeedProvider>(create: (_) => (widget.feedProvider ?? FeedProvider.new)()),
        ChangeNotifierProvider<StorageProvider>(create: (_) => StorageProvider(widget.services)),
        ChangeNotifierProvider<StoragePermissionProvider>(
          create: (_) => StoragePermissionProvider(widget.services.storagePermissionService)..refresh(),
        ),
        ChangeNotifierProvider<NotificationProvider>(create: (_) => NotificationProvider(widget.services)),
        ChangeNotifierProvider<UpdateProvider>(
          // The client asked for an app that updates itself, so the check is
          // on by default: one request a day, and the setting turns it off.
          create: (BuildContext ctx) {
            final UpdateProvider updates = UpdateProvider(widget.services);
            // Turned on, it looks at most once every 24 hours, as the setting
            // promises. Off, the app never asks the network about a new build.
            // A debug build never asks: a test binding has no network and no
            // open database, and a check there leaves a timer running.
            if (!kDebugMode && ctx.read<SettingsProvider>().settings.autoUpdateCheck) {
              updates.checkIfDue();
            }
            return updates;
          },
        ),
        ChangeNotifierProvider<VaultProvider>(create: (_) => VaultProvider(widget.services)..load()),
        ChangeNotifierProxyProvider2<SettingsProvider, LibraryProvider, PlayerProvider>(
          create: (BuildContext ctx) => PlayerProvider(
            widget.services,
            ctx.read<LibraryProvider>(),
            ctx.read<SettingsProvider>(),
          ),
          update: (
            BuildContext ctx,
            SettingsProvider settings,
            LibraryProvider library,
            PlayerProvider? previous,
          ) =>
              previous ?? PlayerProvider(widget.services, library, settings),
        ),
      ],
      child: Consumer<SettingsProvider>(
        builder: (BuildContext context, SettingsProvider settings, Widget? child) {
          // Anything without a BuildContext reads the same language the screens
          // are drawn in.
          AppLocale.code = settings.settings.localeCode;
          return MaterialApp(
            title: AppConstants.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: settings.themeMode,
            locale: settings.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const <LocalizationsDelegate<Object>>[
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            // One text scale for the whole app: every screen follows the
            // user's choice without each one having to know about it.
            builder: (BuildContext context, Widget? appChild) {
              final MediaQueryData media = MediaQuery.of(context);
              // The in-app slider multiplies the system font size instead of
              // replacing it: someone who already runs their phone large keeps
              // that, and the slider takes them further.
              final double systemFactor = media.textScaler.scale(100) / 100;
              final double combined = (systemFactor * settings.textScale).clamp(0.8, 2.0);
              return MediaQuery(
                data: media.copyWith(
                  textScaler: TextScaler.linear(combined),
                ),
                child: appChild ?? const SizedBox.shrink(),
              );
            },
            home: child,
          );
        },
        child: const AppShell(),
      ),
    );
  }
}
