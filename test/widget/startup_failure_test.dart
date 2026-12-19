import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/presentation/screens/startup/startup_failure_screen.dart';

/// A database that will not open used to boot the normal app: every screen came
/// up empty and the client read that as "all my data is gone". The first frame
/// in that state has to say what happened and offer the same open again.
void main() {
  Future<void> pumpInArabic(WidgetTester tester, Widget screen) async {
    tester.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await tester.pumpWidget(screen);
    await tester.pumpAndSettle();
  }

  testWidgets('a failed open says so, says nothing was lost, and offers a retry',
      (WidgetTester tester) async {
    int retries = 0;
    await pumpInArabic(
      tester,
      StartupFailureScreen(
        error: 'database is locked',
        onRetry: () async {
          retries++;
        },
      ),
    );

    expect(find.byIcon(Icons.storage_outlined), findsOneWidget);
    expect(find.textContaining('مش قادر يفتح قاعدة بياناته'), findsOneWidget);
    expect(find.textContaining('مفيش حاجة اتمسحت'), findsOneWidget,
        reason: 'an empty app reads as lost data, so the screen has to deny it');

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(retries, 1, reason: 'the retry button runs the same startup again');
  });

  testWidgets('a retry that fails again says so instead of looking ignored',
      (WidgetTester tester) async {
    await pumpInArabic(
      tester,
      StartupFailureScreen(
        error: 'database is locked',
        onRetry: () async => throw StateError('still locked'),
      ),
    );

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(find.textContaining('لسه مش بيفتح'), findsOneWidget);
  });
}
