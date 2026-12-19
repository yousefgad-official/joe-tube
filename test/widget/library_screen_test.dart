import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/platform/disk_info.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/presentation/providers/library_provider.dart';
import 'package:joetube/presentation/providers/player_provider.dart';
import 'package:joetube/presentation/providers/settings_provider.dart';
import 'package:joetube/presentation/providers/storage_permission_provider.dart';
import 'package:joetube/presentation/providers/vault_provider.dart';
import 'package:joetube/presentation/screens/library/library_screen.dart';
import 'package:joetube/presentation/widgets/empty_state.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The library screen had no test: a row tap, the empty state and the filter
/// were all unverified, and this is where the client's "nothing opens" started.
class _FakeDisk extends DiskInfo {
  @override
  Future<int?> freeBytes(String path) async => 1 << 30;
}

class _SpyPlayer extends PlayerProvider {
  // ignore: use_super_parameters - the superclass names its fields privately.
  _SpyPlayer(AppServices services, LibraryProvider library, SettingsProvider settings, this.sink)
      : super(services, library, settings);

  final List<MediaItem> sink;

  @override
  Future<void> playItem(MediaItem item, {List<MediaItem>? queue, int? index}) async {
    sink.add(item);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory root;
  late AppServices services;
  final List<MediaItem> played = <MediaItem>[];
  int openedPlayer = 0;

  setUp(() async {
    played.clear();
    openedPlayer = 0;
    root = await Directory.systemTemp.createTemp('joetube_library');
    final AppDatabase database =
        AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    services = AppServices(
      database: database,
      paths: AppPaths(downloadRootOverride: root.path, supportRootOverride: root.path),
      diskInfo: _FakeDisk(),
    );
  });

  tearDown(() async {
    await services.database.close();
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  Future<void> pumpLibrary(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final SettingsProvider settings = SettingsProvider(services);
    final LibraryProvider library = LibraryProvider(services);
    // The screen does not load the library itself; the shell does. Load it here
    // with real time so the first frame has rows to draw.
    await tester.runAsync(() async {
      await library.refresh();
    });
    await tester.pumpWidget(MultiProvider(
      providers: <SingleChildWidget>[
        Provider<AppServices>.value(value: services),
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider<LibraryProvider>.value(value: library),
        ChangeNotifierProvider<VaultProvider>(create: (_) => VaultProvider(services)),
        ChangeNotifierProvider<StoragePermissionProvider>(
          create: (_) => StoragePermissionProvider(services.storagePermissionService),
        ),
        ChangeNotifierProvider<PlayerProvider>.value(
          value: _SpyPlayer(services, library, settings, played),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: LibraryScreen(
            onOpenPlayer: () => openedPlayer++,
            onOpenDownloads: () {},
          ),
        ),
      ),
    ));
    // The screen loads the library when it opens; give that real work a moment
    // outside the fake clock, then draw.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
  }

  MediaItem item(String id, String title) => MediaItem(
        id: id,
        title: title,
        kind: MediaKind.video,
        sourceType: MediaSourceType.directUrl,
        sourceId: 'https://example.test/$id.mp4',
      );

  testWidgets('an empty library says so instead of showing nothing',
      (WidgetTester tester) async {
    await pumpLibrary(tester);

    expect(find.byType(EmptyState), findsOneWidget,
        reason: 'an empty screen with no words reads as a broken screen');
  });

  test('a query narrows the list to the rows that match', () async {
    await services.mediaRepository.upsert(item('m1', 'الفاتحة'));
    await services.mediaRepository.upsert(item('m2', 'البقرة'));

    final LibraryProvider library = LibraryProvider(services);
    await library.refresh();
    expect(library.items, hasLength(2));

    await library.search('الفاتحة');
    expect(library.items.map((MediaItem m) => m.id), <String>['m1'],
        reason: 'the search field filters the library, it does not only look busy');

    await library.search('');
    expect(library.items, hasLength(2), reason: 'clearing the query brings the rows back');
  });

  test('deleting an item removes the row and the file it points at', () async {
    final File file = File('${root.path}/clip.mp4')..writeAsBytesSync(<int>[0, 1, 2, 3]);
    await services.mediaRepository.upsert(MediaItem(
      id: 'm3',
      title: 'ملف محلي',
      kind: MediaKind.video,
      sourceType: MediaSourceType.localFile,
      sourceId: file.path,
      localPath: file.path,
    ));

    final LibraryProvider library = LibraryProvider(services);
    await library.refresh();
    final MediaItem stored = library.items.single;

    await library.deleteItem(stored);

    expect(await services.mediaRepository.byId('m3'), isNull);
    expect(file.existsSync(), isFalse, reason: 'the row and the bytes go together');
  });
}
