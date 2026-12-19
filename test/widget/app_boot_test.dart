import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';
import 'package:joetube/presentation/providers/feed_provider.dart';
import 'package:joetube/presentation/providers/download_provider.dart';
import 'package:joetube/presentation/providers/library_provider.dart';
import 'package:joetube/presentation/providers/settings_provider.dart';
import 'package:joetube/presentation/screens/settings/settings_screen.dart';
import 'package:joetube/presentation/screens/vault/vault_screen.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Boots the real application graph (providers, theme, localisation, shell)
/// against an in-memory database: the closest thing to "does the app start"
/// that runs without a device.
/// No network, no yt-dlp process: the home feed returns nothing in tests.
class _OfflineYtdlp extends YtdlpService {
  @override
  Future<List<YtdlpVideo>> search(String query, {int limit = 20}) async => <YtdlpVideo>[];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppServices services;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_boot');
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

  /// Pumps the app and lets real (non-fake) async work - the SQLite calls in
  /// initState - finish before the frame is inspected.
  Future<void> boot(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(JoeTubeApp(services: services, feedProvider: () => FeedProvider(service: _OfflineYtdlp())));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('the app boots, shows the shell and reaches Settings', (WidgetTester tester) async {
    await boot(tester);

    expect(find.byType(NavigationBar), findsOneWidget);

    final SettingsProvider settings = tester.element(find.byType(NavigationBar)).read<SettingsProvider>();
    expect(settings.settings.localeCode, 'ar');
    // Three items: Home, Play, Settings. Home is the search-first surface the
    // app opens on, so it carries a house, not a magnifier under the word
    // "Download".
    expect(find.text('الرئيسية'), findsWidgets);
    expect(find.text('تشغيل'), findsWidgets);
    expect(find.text('الإعدادات'), findsWidgets);

    await tester.tap(find.text('الإعدادات').first);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('المظهر'), findsOneWidget);

    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 200)));
  });

  testWidgets('there is no drawer and no hamburger on a phone layout', (WidgetTester tester) async {
    await boot(tester);

    // The reference app has neither, and the bar is the only navigation.
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byType(Drawer), findsNothing);
    expect(find.byType(NavigationDestination), findsNWidgets(3));

    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 200)));
  });

  testWidgets('every screen that left the bar is reachable from Settings -> Tools',
      (WidgetTester tester) async {
    await boot(tester);
    await tester.tap(find.text('الإعدادات').first);
    await tester.pump(const Duration(milliseconds: 300));

    // The list is long, so it is scrolled the way a person would.
    final Finder list = find.byType(Scrollable).first;
    for (int i = 0; i < 6; i++) {
      await tester.drag(list, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 200));
    }

    for (final String label in <String>[
      'المكتبة',
      'التنزيلات',
      'بحث',
      'ريلز',
      'استكشف',
      'مركز الصوت',
      'قوائم التشغيل',
      'السجل',
      'المفضلة',
      'التخزين',
      'الخزنة',
      'البطارية',
      'المنظف',
    ]) {
      expect(find.text(label), findsWidgets, reason: '$label must be reachable');
    }

    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 200)));
  });

  testWidgets('the vault does not open when the phone lock says no', (WidgetTester tester) async {
    const MethodChannel lock = MethodChannel('joetube/lock');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(lock, (MethodCall call) async {
      // A phone with a lock that the user fails to confirm.
      return call.method == 'available' ? true : false;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(lock, null));

    await boot(tester);
    await tester.tap(find.text('الإعدادات').first);
    await tester.pump(const Duration(milliseconds: 300));

    final Finder list = find.byType(Scrollable).first;
    for (int i = 0; i < 6; i++) {
      await tester.drag(list, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.text('الخزنة').last);
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(VaultScreen), findsNothing);

    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 200)));
  });

  testWidgets('providers are wired to the database and start empty', (WidgetTester tester) async {
    await boot(tester);

    final BuildContext context = tester.element(find.byType(NavigationBar));
    expect(context.read<LibraryProvider>().items, isEmpty);
    expect(context.read<DownloadProvider>().tasks, isEmpty);
    expect(context.read<SettingsProvider>().loaded, isTrue);

    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 200)));
  });
}
