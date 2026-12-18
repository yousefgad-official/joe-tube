import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/presentation/widgets/site_grid.dart';

/// The site grid is how the home page behaves like a browser. A tile that opens
/// the wrong site, or a grid that hides a site the user asked for, is a bug the
/// user sees immediately.
void main() {
  testWidgets('every requested site has a tile, plus the more tile', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SiteGrid(onOpen: (SiteShortcut _) {}))),
    );

    for (final String label in <String>[
      'YouTube',
      'Facebook',
      'Instagram',
      'TikTok',
      'X',
      'Vimeo',
      'Dailymotion',
      'Reddit',
      'Twitch',
      'SoundCloud',
      'WhatsApp',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'missing tile for $label');
    }
    expect(find.text('More'), findsOneWidget);
  });

  testWidgets('a tile opens its own site', (WidgetTester tester) async {
    SiteShortcut? opened;
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SiteGrid(onOpen: (SiteShortcut site) => opened = site))),
    );

    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();

    expect(opened?.id, 'youtube');
    expect(opened?.url, startsWith('https://'));
  });

  testWidgets('the more tile opens a browser page, not a dead end', (WidgetTester tester) async {
    SiteShortcut? opened;
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SiteGrid(onOpen: (SiteShortcut site) => opened = site))),
    );

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();

    expect(opened?.id, 'more');
  });
}
