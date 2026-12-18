import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/domain/entities/vault_file.dart';
import 'package:joetube/presentation/providers/vault_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory root;
  late AppServices services;
  late VaultProvider vault;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('vault_test');
    services = AppServices(
      database: AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath),
      paths: AppPaths(supportRootOverride: root.path),
    );
    vault = VaultProvider(services);
  });

  tearDown(() async {
    await services.database.close();
    root.deleteSync(recursive: true);
  });

  test('locking moves the file into the app sandbox and points the library at it', () async {
    final Directory downloads = Directory(p.join(root.path, 'outside'))..createSync(recursive: true);
    final File file = File(p.join(downloads.path, 'clip.mp4'))..writeAsBytesSync(<int>[1, 2, 3, 4]);
    await services.mediaRepository.upsert(MediaItem(
      id: 'm1',
      title: 'clip',
      kind: MediaKind.video,
      sourceType: MediaSourceType.localFile,
      sourceId: file.path,
      localPath: file.path,
    ));

    final bool locked = await vault.lock(file.path);

    expect(locked, isTrue);
    expect(file.existsSync(), isFalse, reason: 'the file must leave where it was');
    final VaultFile stored = vault.files.single;
    expect(stored.filePath, contains('vault'));
    expect(File(stored.filePath).existsSync(), isTrue);
    expect(stored.originalPath, file.path);
    final MediaItem? item = await services.mediaRepository.byId('m1');
    expect(item!.localPath, stored.filePath, reason: 'playback follows the moved file');
  });

  test('unlocking puts the file back where the user had it', () async {
    final Directory downloads = Directory(p.join(root.path, 'outside'))..createSync(recursive: true);
    final File file = File(p.join(downloads.path, 'song.mp3'))..writeAsBytesSync(<int>[9, 9]);
    await vault.lock(file.path);
    final VaultFile stored = vault.files.single;

    await vault.unlock(stored.id);

    expect(file.existsSync(), isTrue, reason: 'the file is back at its own path');
    expect(File(stored.filePath).existsSync(), isFalse);
    expect(vault.files, isEmpty);
  });
}
