import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/domain/entities/playlist.dart';
import 'package:joetube/presentation/providers/playlist_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Playlists had no test at all. A playlist row used to be written with
/// ConflictAlgorithm.replace, which deletes the row and cascades its items:
/// saving the same playlist twice emptied it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory root;
  late AppServices services;
  late PlaylistProvider playlists;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('joetube_playlists');
    final AppDatabase database =
        AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    services = AppServices(
      database: database,
      paths: AppPaths(downloadRootOverride: root.path, supportRootOverride: root.path),
    );
    playlists = PlaylistProvider(services);
    await playlists.refresh();
  });

  tearDown(() async {
    await services.database.close();
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  MediaItem item(String id) => MediaItem(
        id: id,
        title: 'مقطع $id',
        kind: MediaKind.video,
        sourceType: MediaSourceType.directUrl,
        sourceId: 'https://example.test/$id.mp4',
      );

  test('a playlist is created and renamed', () async {
    final String id = await playlists.create('قائمتي');
    await playlists.refresh();

    expect(playlists.playlists.map((Playlist p) => p.name), contains('قائمتي'));

    await playlists.rename(id, 'اسم جديد');
    await playlists.refresh();

    expect(playlists.playlists.map((Playlist p) => p.name), contains('اسم جديد'));
    expect(playlists.playlists.map((Playlist p) => p.name), isNot(contains('قائمتي')));
  });

  test('adding an item keeps it, and removing it takes it out', () async {
    await services.mediaRepository.upsert(item('m1'));
    final String id = await playlists.create('قائمة');

    await playlists.addItem(id, item('m1'));
    expect((await services.playlistRepository.items(id)).map((MediaItem m) => m.id), <String>['m1']);

    await playlists.removeItem(id, 'm1');
    expect(await services.playlistRepository.items(id), isEmpty);
  });

  test('renaming a playlist does not throw its items away', () async {
    await services.mediaRepository.upsert(item('m2'));
    final String id = await playlists.create('قائمة');

    await playlists.addItem(id, item('m2'));
    // The same playlist written again: a replace would have cascaded the items.
    await playlists.rename(id, 'اسم تاني');

    expect((await services.playlistRepository.items(id)).map((MediaItem m) => m.id), <String>['m2'],
        reason: 'saving a playlist must not delete the rows that point at it');
  });

  test('deleting a playlist removes it from the list', () async {
    final String id = await playlists.create('هتتشال');
    await playlists.delete(id);
    await playlists.refresh();

    expect(playlists.playlists.map((Playlist p) => p.id), isNot(contains(id)));
  });
}
