import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/localization/app_localizations.dart';
import 'package:joetube/presentation/screens/startup/startup_failure_screen.dart';

/// A database that will not open used to boot the normal app: every screen came
/// up empty and the client read that as "all my data is gone". The first frame
/// in that state has to say what happened and offer the same open again.
void main() {
  /// The screen follows the platform language, so the test looks for the copy
  /// in either language instead of assuming one.
  Finder copyFor(String key) {
    final String en = const AppLocalizations(Locale('en')).t(key);
    final String ar = const AppLocalizations(Locale('ar')).t(key);
    return find.byWidgetPredicate((Widget widget) =>
        widget is Text && (widget.data == en || widget.data == ar));
  }

  testWidgets('a failed open says so, says nothing was lost, and offers a retry',
      (WidgetTester tester) async {
    int retries = 0;
    await tester.pumpWidget(
      StartupFailureScreen(
        error: 'database is locked',
        onRetry: () async {
          retries++;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.storage_outlined), findsOneWidget);
    expect(copyFor('startup.failedTitle'), findsOneWidget);
    expect(copyFor('startup.failedBody'), findsOneWidget,
        reason: 'an empty app reads as lost data, so the screen has to deny it');

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(retries, 1, reason: 'the retry button runs the same startup again');
  });

  testWidgets('a retry that fails again says so instead of looking ignored',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      StartupFailureScreen(
        error: 'database is locked',
        onRetry: () async => throw StateError('still locked'),
      ),
    );
    await tester.pumpAndSettle();

    expect(copyFor('startup.retryFailed'), findsNothing);

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(copyFor('startup.retryFailed'), findsOneWidget);
  });
}
