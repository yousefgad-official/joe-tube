import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/download/download_engine.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/platform/disk_info.dart';
import 'package:joetube/data/repositories/sqlite_download_repository.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/presentation/providers/library_provider.dart';
import 'package:joetube/presentation/providers/player_provider.dart';
import 'package:joetube/presentation/providers/settings_provider.dart';
import 'package:joetube/presentation/screens/now_playing/now_playing_screen.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The player screen on a phone-sized window. A screenshot from a real device
/// showed the speed row (label + five segments in one Row) wider than the
/// screen: the label was clipped to its last letters and the red error text
/// below slid off the right edge with it. This test draws the screen at
/// 360x640 and fails on any layout overflow.
class _QuietEngine extends DownloadEngine {
  _QuietEngine({required super.repository, required super.paths});

  @override
  Future<void> pump() async {}
}

class _FakeDisk extends DiskInfo {
  @override
  Future<int?> freeBytes(String path) async => 1 << 30;
}

class _FakePlayer extends PlayerProvider {
  // ignore: use_super_parameters - the superclass names its fields privately.
  _FakePlayer(AppServices services, LibraryProvider library, SettingsProvider settings)
      : super(services, library, settings);

  static const MediaItem item = MediaItem(
    id: 'm1',
    title: 'القرآن الكريم كاملا بصوت الشيخ مشاري العفاسي | Sheikh Mishary Alafasy - The Holy Quran Full',
    author: 'قناة تجريبية',
    kind: MediaKind.video,
    sourceType: MediaSourceType.directUrl,
    sourceId: 'https://example.test/v.mp4',
    durationMs: 38357000,
  );

  @override
  MediaItem? get current => item;

  @override
  Duration get duration => const Duration(hours: 10, minutes: 39, seconds: 17);

  @override
  Duration get position => Duration.zero;

  @override
  bool get isPlaying => false;

  @override
  String? get error => 'حصلت مشكلة وأنا بجيب النتائج، جرب تاني ولو كررت ابعت التفاصيل';

  @override
  String? get errorDetails => 'ExoPlaybackException: Source error';

  @override
  Future<void> previous() async {}

  @override
  Future<void> next() async {}

  @override
  Future<void> togglePlay() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setSpeed(double speed) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory root;
  late AppServices services;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('joetube_now_playing');
    final AppDatabase database =
        AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    final AppPaths paths = AppPaths(downloadRootOverride: root.path, supportRootOverride: root.path);
    services = AppServices(
      database: database,
      paths: paths,
      downloadEngine: _QuietEngine(repository: SqliteDownloadRepository(database), paths: paths),
      diskInfo: _FakeDisk(),
    );
  });

  tearDown(() async {
    await services.database.close();
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  testWidgets('the player fits a phone width with a long title and an error', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final SettingsProvider settings = SettingsProvider(services);
    final LibraryProvider library = LibraryProvider(services);
    await tester.pumpWidget(MultiProvider(
      providers: <SingleChildWidget>[
        Provider<AppServices>.value(value: services),
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider<LibraryProvider>.value(value: library),
        ChangeNotifierProvider<PlayerProvider>.value(
          value: _FakePlayer(services, library, settings),
        ),
      ],
      child: const MaterialApp(home: NowPlayingScreen()),
    ));
    await tester.pump();

    expect(tester.takeException(), isNull, reason: 'the screen overflowed its width');
    expect(find.text('2x'), findsOneWidget);
    expect(find.text('0.75x'), findsOneWidget);
    expect(find.textContaining('Source error'), findsNothing);
  });
}
