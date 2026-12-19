import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/core/localization/app_localizations.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';
import 'package:joetube/presentation/providers/download_provider.dart';
import 'package:joetube/presentation/providers/feed_provider.dart';
import 'package:joetube/presentation/providers/library_provider.dart';
import 'package:joetube/presentation/providers/settings_provider.dart';
import 'package:joetube/presentation/screens/home/home_screen.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Two rows, instantly: these defects are about what the screen does with the
/// results it already has, not about how long yt-dlp takes.
class _TwoRows extends YtdlpService {
  @override
  Future<List<YtdlpVideo>> search(String query, {int limit = 20}) async {
    return <YtdlpVideo>[
      for (int i = 0; i < 2 && i < limit; i++)
        YtdlpVideo(
          id: 'v$i',
          title: 'نتيجة رقم $i',
          uploader: 'رافع',
          durationSeconds: 60,
          thumbnail: '',
          webpageUrl: 'https://www.youtube.com/watch?v=v$i',
          streamUrl: '',
          ext: 'mp4',
          filesize: 0,
          ageLimit: 0,
          isLive: false,
          description: '',
        ),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppServices services;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_home_row');
    final AppDatabase database =
        AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    services = AppServices(database: database, paths: AppPaths(downloadRootOverride: tempRoot.path));
  });

  tearDown(() async {
    await services.database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  Future<void> pumpHome(WidgetTester tester, List<YtdlpVideo> opened) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(MultiProvider(
        providers: <SingleChildWidget>[
          Provider<AppServices>.value(value: services),
          ChangeNotifierProvider<SettingsProvider>(create: (_) => SettingsProvider(services)..load()),
          ChangeNotifierProvider<LibraryProvider>(create: (_) => LibraryProvider(services)),
          ChangeNotifierProvider<DownloadProvider>(create: (_) => DownloadProvider(services)),
          ChangeNotifierProvider<FeedProvider>(create: (_) => FeedProvider(service: _TwoRows())),
        ],
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<Object>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: HomeScreen(
              onOpenDownloads: () {},
              onOpenLibrary: () {},
              onOpenPlayer: () {},
              onOpenVideo: opened.add,
            ),
          ),
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('a search typed on home is drawn, and tapping its row opens the video',
      (WidgetTester tester) async {
    final List<YtdlpVideo> opened = <YtdlpVideo>[];
    await pumpHome(tester, opened);

    await tester.enterText(find.byType(TextField).first, 'تلاوة');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('نتيجة رقم 0'), findsOneWidget,
        reason: 'the search field must fill the list the screen draws');

    await tester.tap(find.text('نتيجة رقم 0'));
    await tester.pump();

    expect(opened, hasLength(1),
        reason: 'the whole row is the tap target, not only the 136-pixel thumbnail');

    // Let the tree go before tearDown closes the database: the download provider
    // keeps a background query running, and it throws after the test otherwise.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  });
}
