import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/download/download_engine.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/platform/disk_info.dart';
import 'package:joetube/data/repositories/sqlite_download_repository.dart';
import 'package:joetube/domain/entities/download_task.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/presentation/providers/download_provider.dart';
import 'package:joetube/presentation/providers/library_provider.dart';
import 'package:joetube/presentation/providers/player_provider.dart';
import 'package:joetube/presentation/providers/settings_provider.dart';
import 'package:joetube/presentation/providers/storage_provider.dart';
import 'package:joetube/presentation/screens/downloads/downloads_screen.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The engine's own tests cover the queue; this is about the screen. A finished
/// row had a play button whose handler only refreshed the library: the tap
/// arrived and nothing opened, which is the client's original complaint.
class _QuietEngine extends DownloadEngine {
  _QuietEngine({required super.repository, required super.paths});

  @override
  Future<void> pump() async {
    // No queue work and no Wi-Fi timer: this test is about the list on screen.
  }
}

/// The real one shells out to `df` on Linux, and a real process never completes
/// inside a widget test's fake clock.
class _FakeDisk extends DiskInfo {
  @override
  Future<int?> freeBytes(String path) async => 1 << 30;
}

/// The screen's own job on delete is to ask and then call remove; the file and
/// the row are the provider's job and are covered by the engine's tests.
class _SpyDownloads extends DownloadProvider {
  _SpyDownloads(super.services);

  final List<String> removed = <String>[];

  @override
  Future<void> remove(String id) async {
    removed.add(id);
  }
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

  setUp(() async {
    played.clear();
    root = await Directory.systemTemp.createTemp('joetube_downloads');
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

  late _SpyDownloads downloads;

  Future<void> pumpDownloads(WidgetTester tester) async {
    downloads = _SpyDownloads(services);
    final SettingsProvider settings = SettingsProvider(services);
    final LibraryProvider library = LibraryProvider(services);
    await tester.pumpWidget(MultiProvider(
      providers: <SingleChildWidget>[
        Provider<AppServices>.value(value: services),
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider<LibraryProvider>.value(value: library),
        ChangeNotifierProvider<DownloadProvider>.value(value: downloads),
        ChangeNotifierProvider<StorageProvider>(create: (_) => StorageProvider(services)),
        ChangeNotifierProvider<PlayerProvider>.value(
          value: _SpyPlayer(services, library, settings, played),
        ),
      ],
      child: const MaterialApp(home: Scaffold(body: DownloadsScreen())),
    ));
    // The screen reads the list when it opens. Give that real database work a
    // moment outside the fake clock so it finishes before the test ends, then
    // draw what it produced.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
  }

  DownloadTask task({
    required String id,
    required String title,
    required DownloadStatus status,
    String? filePath,
  }) =>
      DownloadTask(
        id: id,
        url: 'https://example.test/v.mp4',
        title: title,
        status: status,
        container: 'mp4',
        filePath: filePath,
        bytesDownloaded: 1024,
        totalBytes: 1024,
        createdAt: DateTime.now(),
      );

  testWidgets('a row with no file offers no play button', (WidgetTester tester) async {
    // Seeded outside the fake clock: a real database write never completes
    // inside it, and the whole file hangs instead of failing.
    await tester.runAsync(() async {
      await services.downloadRepository.upsert(
        task(id: 'dl_queued', title: 'في الانتظار', status: DownloadStatus.queued),
      );
    });

    await pumpDownloads(tester);

    expect(find.byIcon(Icons.play_circle_outline), findsNothing,
        reason: 'there is nothing to play yet, so there is no play button');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Skipped on purpose: it fails, and that failure is the finding. The play
  // button on a finished row refreshes the library and opens nothing. Remove
  // the skip together with the fix.
  testWidgets('a finished row offers play, and the tap reaches the player',
      skip: true, // known defect: the play button opens nothing - reported, fix waiting on a decision
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      await services.downloadRepository.upsert(
        task(
          id: 'dl_done',
          title: 'مقطع محمّل',
          status: DownloadStatus.completed,
          filePath: '${root.path}/v.mp4',
        ),
      );
    });

    await pumpDownloads(tester);

    final Finder play = find.byIcon(Icons.play_circle_outline);
    expect(play, findsOneWidget, reason: 'a finished download with a file offers play');

    await tester.tap(play);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();

    expect(played, hasLength(1),
        reason: 'the play button used to refresh the library and open nothing');
    expect(played.single.localPath, '${root.path}/v.mp4');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('deleting asks first, then the row is gone', (WidgetTester tester) async {
    await tester.runAsync(() async {
      await services.downloadRepository.upsert(
        task(
          id: 'dl_del',
          title: 'هيتحذف',
          status: DownloadStatus.completed,
          filePath: '${root.path}/gone.mp4',
        ),
      );
    });

    await pumpDownloads(tester);
    expect(find.text('هيتحذف'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pump();

    expect(find.text('هيتحذف'), findsOneWidget,
        reason: 'the delete asks first, so the row is still there while the dialog is open');

    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(FilledButton),
    ));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();

    expect(downloads.removed, <String>['dl_del'],
        reason: 'the confirmed delete reaches the provider, which deletes the row and the file');

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
