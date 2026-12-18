import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/platform/notification_service.dart';
import 'package:joetube/presentation/providers/notification_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The bell used to stay lit for ever, because "unread" only meant "the list is
/// not empty". Now opening it clears the dot, and a new download lights it again.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppServices services;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_unread');
    final AppDatabase database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    services = AppServices(
      database: database,
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      notificationService: NotificationService(android: false),
    );
  });

  tearDown(() async {
    await services.database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('a new notification is unread until the bell is opened', () async {
    final NotificationProvider provider = NotificationProvider(services);
    expect(provider.hasUnread, isFalse);

    await services.notificationService.downloadFinished('one.mp4', path: '/x/one.mp4', taskId: 'dl_1');
    provider.refresh();
    expect(provider.hasUnread, isTrue);
    expect(provider.unreadCount, 1);

    provider.markAllRead();
    expect(provider.hasUnread, isFalse);
    expect(provider.unreadCount, 0);

    await services.notificationService.downloadFinished('two.mp4', path: '/x/two.mp4', taskId: 'dl_2');
    provider.refresh();
    expect(provider.unreadCount, 1, reason: 'only the new one is unread');
  });

  test('every notification gets its own id', () async {
    final NotificationService service = services.notificationService;
    await service.downloadFinished('a.mp4', taskId: 'dl_a');
    await service.downloadFinished('b.mp4', taskId: 'dl_b');

    final List<int> ids = service.notifications.map((AppNotification n) => n.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids.first, greaterThan(ids.last), reason: 'newest first, with a higher id');
  });
}
