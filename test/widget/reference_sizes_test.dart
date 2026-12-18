import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/presentation/providers/download_provider.dart';
import 'package:joetube/presentation/widgets/media_grid_card.dart';
import 'package:joetube/presentation/widgets/media_tile.dart';
import 'package:joetube/presentation/widgets/quick_download_button.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The measurements the reference sheet fixes, taken from the built widgets:
/// a row thumbnail 136x76 with a 4dp corner, a library card with a 12dp corner,
/// and one 40x40 download slot in every state so a row never jumps.
MediaItem sample() => const MediaItem(
      id: 'm1',
      title: 'Sample video',
      kind: MediaKind.video,
      sourceType: MediaSourceType.directUrl,
      sourceId: 'https://cdn.test/v.mp4',
      author: 'Channel',
      durationMs: 125000,
    );

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppServices services;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_sizes');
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

  testWidgets('a media row thumbnail is 136x76 with a 4dp corner', (WidgetTester tester) async {
    await tester.pumpWidget(wrap(MediaTile(item: sample(), onTap: () {})));

    final Finder thumbClip =
        find.descendant(of: find.byType(MediaTile), matching: find.byType(ClipRRect)).first;
    final Size thumb = tester.getSize(thumbClip);
    expect(thumb.width, 136);
    expect(thumb.height, 76);

    final ClipRRect clip = tester.widget<ClipRRect>(thumbClip);
    expect(clip.borderRadius, BorderRadius.circular(4));
  });

  testWidgets('a media row keeps the 16dp page margin', (WidgetTester tester) async {
    await tester.pumpWidget(wrap(MediaTile(item: sample(), onTap: () {})));
    final Padding padding = tester.widget<Padding>(
      find.descendant(of: find.byType(MediaTile), matching: find.byType(Padding)).first,
    );
    expect(padding.padding, const EdgeInsets.symmetric(horizontal: 16, vertical: 12));
  });

  testWidgets('a library grid card has a 12dp corner on its picture', (WidgetTester tester) async {
    await tester.pumpWidget(wrap(MediaGridCard(item: sample(), onTap: () {})));
    final Finder cardClip =
        find.descendant(of: find.byType(MediaGridCard), matching: find.byType(ClipRRect)).first;
    final ClipRRect clip = tester.widget<ClipRRect>(cardClip);
    expect(clip.borderRadius, BorderRadius.circular(12));
  });

  testWidgets('the download button is one 40x40 slot while it prepares', (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<DownloadProvider>(
        create: (_) => DownloadProvider(services),
        child: wrap(const QuickDownloadButton(url: 'https://cdn.test/v.mp4')),
      ),
    );

    final Finder slot =
        find.descendant(of: find.byType(QuickDownloadButton), matching: find.byType(SizedBox)).first;
    expect(tester.getSize(slot), const Size(40, 40));
    final Finder button =
        find.descendant(of: find.byType(QuickDownloadButton), matching: find.byType(IconButton));
    expect(button, findsOneWidget);
    expect(tester.getSize(button), const Size(40, 40));
  });
}
