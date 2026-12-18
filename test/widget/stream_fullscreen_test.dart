import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';
import 'package:joetube/presentation/screens/stream/stream_player_screen.dart';

/// Full screen is a mode, not a decorative icon: the app bar goes away, the
/// exit control appears, and the back gesture leaves the mode before it leaves
/// the screen. These pin the mode switching; the device proof is a screenshot.
class _NoNetworkService extends YtdlpService {
  @override
  Future<YtdlpVideo> extract(String url, {bool audioOnly = false}) async {
    throw StateError('offline in tests');
  }
}

YtdlpVideo sample() => const YtdlpVideo(
      id: 'abc123',
      title: 'Sample',
      uploader: 'Channel',
      durationSeconds: 60,
      thumbnail: '',
      webpageUrl: 'https://www.youtube.com/watch?v=abc123',
      streamUrl: '',
      ext: 'mp4',
      filesize: 0,
      ageLimit: 0,
      isLive: false,
      description: '',
    );

void main() {
  testWidgets('the full screen button enters a full screen layout and the exit button leaves it',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: StreamPlayerScreen(video: sample(), service: _NoNetworkService()),
    ));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);

    await tester.tap(find.byIcon(Icons.fullscreen));
    // The mode switches in the same frame as the tap; the platform call follows.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(AppBar), findsNothing);
    // If the controls auto-hid, one tap brings them back.
    if (find.byIcon(Icons.fullscreen_exit).evaluate().isEmpty) {
      await tester.tapAt(const Offset(400, 300));
      await tester.pump();
    }
    expect(find.byIcon(Icons.fullscreen_exit), findsWidgets);

    await tester.tap(find.byIcon(Icons.fullscreen_exit).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(AppBar), findsOneWidget);

    // The screen probes the network while it fails, and that probe has a
    // timeout timer; let it run out so the test ends with nothing pending.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
