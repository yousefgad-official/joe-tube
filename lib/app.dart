import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'app_services.dart';
import 'core/constants/app_constants.dart';
import 'core/localization/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'presentation/providers/download_provider.dart';
import 'presentation/providers/feed_provider.dart';
import 'presentation/providers/library_provider.dart';
import 'presentation/providers/notification_provider.dart';
import 'presentation/providers/player_provider.dart';
import 'presentation/providers/playlist_provider.dart';
import 'presentation/providers/settings_provider.dart';
import 'presentation/providers/storage_provider.dart';
import 'presentation/shell/app_shell.dart';

class JoeTubeApp extends StatelessWidget {
  const JoeTubeApp({super.key, required this.services, this.feedProvider});

  final AppServices services;

  /// Lets a widget test supply a feed provider that never touches the network,
  /// so booting the app in a test does not spawn yt-dlp.
  final FeedProvider Function()? feedProvider;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: <SingleChildWidget>[
        Provider<AppServices>.value(value: services),
        ChangeNotifierProvider<SettingsProvider>(
          create: (_) => SettingsProvider(services)..load(),
        ),
        ChangeNotifierProvider<LibraryProvider>(create: (_) => LibraryProvider(services)),
        ChangeNotifierProvider<PlaylistProvider>(create: (_) => PlaylistProvider(services)),
        ChangeNotifierProvider<DownloadProvider>(create: (_) => DownloadProvider(services)),
        ChangeNotifierProvider<FeedProvider>(create: (_) => (feedProvider ?? FeedProvider.new)()),
        ChangeNotifierProvider<StorageProvider>(create: (_) => StorageProvider(services)),
        ChangeNotifierProvider<NotificationProvider>(create: (_) => NotificationProvider(services)),
        ChangeNotifierProxyProvider2<SettingsProvider, LibraryProvider, PlayerProvider>(
          create: (BuildContext ctx) => PlayerProvider(
            services,
            ctx.read<LibraryProvider>(),
            ctx.read<SettingsProvider>(),
          ),
          update: (
            BuildContext ctx,
            SettingsProvider settings,
            LibraryProvider library,
            PlayerProvider? previous,
          ) =>
              previous ?? PlayerProvider(services, library, settings),
        ),
      ],
      child: Consumer<SettingsProvider>(
        builder: (BuildContext context, SettingsProvider settings, Widget? child) {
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
