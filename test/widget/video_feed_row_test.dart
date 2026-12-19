import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';
import 'package:joetube/presentation/widgets/video_feed_row.dart';

/// A device run tapped the middle of a row and the screen never changed: only
/// the 136-pixel thumbnail carried a handler while the row's accessibility node
/// advertised the full width as clickable. The whole row is the target now, and
/// this proves it on the title, where a person actually aims.
void main() {
  const YtdlpVideo video = YtdlpVideo(
    id: 'v0',
    title: 'نتيجة رقم 0',
    uploader: 'رافع',
    durationSeconds: 60,
    thumbnail: '',
    webpageUrl: 'https://www.youtube.com/watch?v=v0',
    streamUrl: '',
    ext: 'mp4',
    filesize: 0,
    ageLimit: 0,
    isLive: false,
    description: '',
  );

  testWidgets('a tap on the title opens the video, not only a tap on the picture',
      (WidgetTester tester) async {
    int opened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: VideoFeedRow(
          video: video,
          onTap: () => opened++,
          showDownloadButton: false,
        ),
      ),
    ));

    await tester.tap(find.text('نتيجة رقم 0'));
    await tester.pump();

    expect(opened, 1, reason: 'the title is inside the row and must open the video');
  });

  testWidgets('a tap on the uploader line opens the video too', (WidgetTester tester) async {
    int opened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: VideoFeedRow(
          video: video,
          onTap: () => opened++,
          showDownloadButton: false,
        ),
      ),
    ));

    await tester.tap(find.text('رافع'));
    await tester.pump();

    expect(opened, 1, reason: 'every part of the row is the target, not just the text block');
  });
}
