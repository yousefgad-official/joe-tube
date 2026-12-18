import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/presentation/providers/library_provider.dart';
import 'package:joetube/presentation/providers/player_provider.dart';
import 'package:joetube/presentation/providers/settings_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A history row can outlive its file. On a desktop that used to be handed
/// straight to the system player, which threw a raw English platform exception;
/// now the file is checked first and the answer is one Arabic sentence.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppServices services;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_play');
    final AppDatabase database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    services = AppServices(database: database, paths: AppPaths(downloadRootOverride: tempRoot.path));
  });

  tearDown(() async {
    await services.database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  MediaItem itemWith(String? localPath) => MediaItem(
        id: 'm1',
        title: 'Missing clip',
        kind: MediaKind.video,
        sourceType: MediaSourceType.directUrl,
        sourceId: 'https://cdn.test/gone.mp4',
        localPath: localPath,
      );

  PlayerProvider provider() => PlayerProvider(
        services,
        LibraryProvider(services),
        SettingsProvider(services),
        desktop: true,
      );

  test('a row whose file is gone says so instead of opening nothing', () async {
    final PlayerProvider player = provider();
    await player.playQueue(<MediaItem>[itemWith('${tempRoot.path}/gone.mp4')]);

    expect(player.error, 'الملف مش موجود على الجهاز.');
  });

  test('a row with no local file at all says the same thing', () async {
    final PlayerProvider player = provider();
    await player.playQueue(<MediaItem>[itemWith(null)]);

    expect(player.error, 'الملف مش موجود على الجهاز.');
  });

  test('an existing file is handed to the system player, not reported missing', () async {
    final File file = File('${tempRoot.path}/here.mp4')..writeAsBytesSync(<int>[0, 1, 2, 3]);
    final PlayerProvider player = provider();
    await player.playQueue(<MediaItem>[itemWith(file.path)]);

    // The platform channel is absent in a test, so the open itself cannot
    // succeed; what matters is that it was attempted rather than refused as
    // missing.
    expect(player.error, isNot('الملف مش موجود على الجهاز.'));
    expect(player.error, 'مش قادر أفتح الملف في مشغل الجهاز.');
  });
}
