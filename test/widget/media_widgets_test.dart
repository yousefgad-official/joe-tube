import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/presentation/widgets/empty_state.dart';
import 'package:joetube/presentation/widgets/media_thumbnail.dart';
import 'package:joetube/presentation/widgets/media_tile.dart';

MediaItem sample({String? thumbnail}) => MediaItem(
      id: 'm1',
      title: 'Sample video',
      kind: MediaKind.video,
      sourceType: MediaSourceType.directUrl,
      sourceId: 'https://cdn.test/v.mp4',
      author: 'Channel',
      durationMs: 125000,
      thumbnailUrl: thumbnail,
    );

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('MediaTile shows title, author and duration', (WidgetTester tester) async {
    await tester.pumpWidget(wrap(MediaTile(item: sample(), onTap: () {})));
    expect(find.text('Sample video'), findsOneWidget);
    expect(find.textContaining('Channel'), findsOneWidget);
    expect(find.textContaining('2:05'), findsOneWidget);
  });

  testWidgets('MediaTile calls onTap', (WidgetTester tester) async {
    bool tapped = false;
    await tester.pumpWidget(wrap(MediaTile(item: sample(), onTap: () => tapped = true)));
    await tester.tap(find.text('Sample video'));
    expect(tapped, isTrue);
  });

  testWidgets('thumbnail mode off never builds an Image', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(MediaThumbnail(item: sample(thumbnail: 'https://cdn.test/t.jpg'), allowNetwork: false)),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('a thumbnail never loads when no settings scope allows it', (WidgetTester tester) async {
    // The setting is read inside the widget, so a screen that forgets to pass
    // anything still cannot fetch: this is the home-feed bug from the phone.
    await tester.pumpWidget(
      wrap(MediaThumbnail(item: sample(thumbnail: 'https://cdn.test/t.jpg'))),
    );
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a list tile with a thumbnail fetches nothing without the setting', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(MediaTile(item: sample(thumbnail: 'https://cdn.test/t.jpg'), onTap: () {})),
    );
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('EmptyState renders title, body and action', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(EmptyState(
        icon: Icons.inbox,
        title: 'Nothing here',
        body: 'Add something',
        action: FilledButton(onPressed: () {}, child: const Text('Add')),
      )),
    );
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Add something'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
  });
}
