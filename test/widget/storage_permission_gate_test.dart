import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/localization/app_localizations.dart';
import 'package:joetube/data/platform/storage_permission_service.dart';
import 'package:joetube/presentation/providers/storage_permission_provider.dart';
import 'package:joetube/presentation/widgets/storage_permission_gate.dart';
import 'package:provider/provider.dart';

class _FakeStoragePermission extends StoragePermissionService {
  _FakeStoragePermission(this.current);

  StoragePermissionState current;
  int requests = 0;
  int settingsOpened = 0;

  @override
  Future<StoragePermissionState> state() async => current;

  @override
  Future<StoragePermissionState> request() async {
    requests++;
    current = StoragePermissionState.granted;
    return current;
  }

  @override
  Future<void> openSettings() async {
    settingsOpened++;
  }
}

void main() {
  late _FakeStoragePermission service;
  bool? result;

  Widget host() {
    return ChangeNotifierProvider<StoragePermissionProvider>(
      create: (_) => StoragePermissionProvider(service, observeLifecycle: false),
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () async {
                result = await ensureStoragePermission(context);
              },
              child: const Text('import'),
            ),
          ),
        ),
      ),
    );
  }

  setUp(() {
    result = null;
  });

  testWidgets('a granted permission goes straight through, with no dialog', (WidgetTester tester) async {
    service = _FakeStoragePermission(StoragePermissionState.granted);
    await tester.pumpWidget(host());
    // The Arabic locale data loads asynchronously, so the first frame is empty.
    await tester.pumpAndSettle();
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(result, isTrue);
    expect(service.requests, 0);
  });

  testWidgets('a refusal explains itself in Arabic and asks once', (WidgetTester tester) async {
    service = _FakeStoragePermission(StoragePermissionState.denied);
    await tester.pumpWidget(host());
    // The Arabic locale data loads asynchronously, so the first frame is empty.
    await tester.pumpAndSettle();
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    expect(find.text('الوصول للملفات'), findsOneWidget);

    await tester.tap(find.text('اسمح بالوصول'));
    await tester.pumpAndSettle();

    expect(service.requests, 1);
    expect(result, isTrue);
  });

  testWidgets('cancelling leaves the import alone', (WidgetTester tester) async {
    service = _FakeStoragePermission(StoragePermissionState.denied);
    await tester.pumpWidget(host());
    // The Arabic locale data loads asynchronously, so the first frame is empty.
    await tester.pumpAndSettle();
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(service.requests, 0);
    expect(result, isFalse);
  });

  testWidgets('a permanent refusal sends the user to the settings page', (WidgetTester tester) async {
    service = _FakeStoragePermission(StoragePermissionState.permanentlyDenied);
    await tester.pumpWidget(host());
    // The Arabic locale data loads asynchronously, so the first frame is empty.
    await tester.pumpAndSettle();
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('افتح الإعدادات'));
    await tester.pumpAndSettle();

    expect(service.settingsOpened, 1);
    expect(service.requests, 0);
    expect(result, isFalse);
  });

  testWidgets('an unknown answer does not block the import', (WidgetTester tester) async {
    service = _FakeStoragePermission(StoragePermissionState.unknown);
    await tester.pumpWidget(host());
    // The Arabic locale data loads asynchronously, so the first frame is empty.
    await tester.pumpAndSettle();
    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(result, isTrue);
  });
}
