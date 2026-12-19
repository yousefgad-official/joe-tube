import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';
import 'package:joetube/domain/entities/media_format.dart';
import 'package:joetube/domain/entities/source_analysis.dart';
import 'package:joetube/presentation/widgets/video_action_sheet.dart';

/// The user's report was "I tap a result and nothing happens, no quality picker".
/// A tap must always put something on the screen at once, and a failure must
/// stay visible with its reason instead of vanishing.
void main() {
  const YtdlpVideo video = YtdlpVideo(
    id: 'abc123',
    title: 'A test clip',
    uploader: 'someone',
    durationSeconds: 61,
    thumbnail: '',
    webpageUrl: 'https://www.youtube.com/watch?v=abc123',
    streamUrl: '',
    ext: 'mp4',
    filesize: 0,
    ageLimit: 0,
    isLive: false,
    description: '',
  );

  SourceAnalysis analysisWithFormats() => const SourceAnalysis(
        url: 'https://www.youtube.com/watch?v=abc123',
        providerId: 'youtube',
        providerName: 'YouTube',
        isSupported: true,
        isDownloadPermitted: true,
        title: 'A test clip',
        formats: <MediaFormat>[
          MediaFormat(id: '137', label: '1080p', container: 'mp4', height: 1080),
          MediaFormat(id: '140', label: 'Audio 128k', container: 'm4a', isAudioOnly: true),
        ],
      );

  Future<void> open(WidgetTester tester, Future<SourceAnalysis> Function(String) analyze,
      {ValueChanged<MediaFormat>? picked, VoidCallback? played}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext ctx) => TextButton(
            onPressed: () => VideoActionSheet.show(
              ctx,
              video: video,
              analyze: analyze,
              onDownload: (SourceAnalysis a, MediaFormat f) async => picked?.call(f),
              onPlay: () => played?.call(),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('the sheet answers the tap before the source has answered', (WidgetTester tester) async {
    final Completer<SourceAnalysis> pending = Completer<SourceAnalysis>();
    await open(tester, (String _) => pending.future);

    expect(find.text('Reading the available qualities…'), findsOneWidget);
    expect(find.text('A test clip'), findsOneWidget);

    pending.complete(analysisWithFormats());
    await tester.pumpAndSettle();
    expect(find.text('Reading the available qualities…'), findsNothing);
  });

  testWidgets('the qualities the source reported are the ones offered', (WidgetTester tester) async {
    MediaFormat? picked;
    await open(tester, (String _) async => analysisWithFormats(), picked: (MediaFormat f) => picked = f);

    await tester.pumpAndSettle();
    expect(find.textContaining('1080'), findsWidgets);
    expect(find.textContaining('Audio'), findsWidgets);

    await tester.tap(find.textContaining('1080').first);
    await tester.pumpAndSettle();
    expect(picked, isNotNull);
  });

  testWidgets('a failure stays on screen with its reason and a retry', (WidgetTester tester) async {
    int calls = 0;
    await open(tester, (String _) async {
      calls++;
      throw StateError('ERROR: [youtube] abc123: Video unavailable');
    });

    await tester.pumpAndSettle();
    expect(find.text('Could not read this video.'), findsOneWidget);
    expect(find.textContaining('Video unavailable'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('a source that reports no formats says so instead of showing an empty sheet',
      (WidgetTester tester) async {
    await open(tester, (String _) async => SourceAnalysis.unsupported('https://x/y', 'msg.invalidUrl'));

    await tester.pumpAndSettle();
    expect(find.text('Could not read this video.'), findsNothing);
    expect(find.textContaining('not a valid http(s) address'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('play is still one tap away from the sheet', (WidgetTester tester) async {
    bool played = false;
    await open(tester, (String _) async => analysisWithFormats(), played: () => played = true);

    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(played, isTrue);
  });
}
