import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';
import 'package:joetube/presentation/providers/feed_provider.dart';
import 'package:joetube/presentation/widgets/failure_state.dart';

/// Reels used to show "no reels right now" when the network failed, which reads
/// as an empty feed instead of a problem. It now carries its own error, and the
/// screen offers a retry with the raw text behind «تفاصيل».
class _BrokenYtdlp extends YtdlpService {
  _BrokenYtdlp({required this.failing});

  bool failing;

  @override
  Future<List<YtdlpVideo>> search(String query, {int limit = 20}) async {
    if (failing) {
      throw Exception('youtube.com unreachable');
    }
    return const <YtdlpVideo>[
      YtdlpVideo(
        id: 'v1',
        title: 'تلاوة قصيرة',
        webpageUrl: 'https://www.youtube.com/shorts/v1',
        streamUrl: '',
        durationSeconds: 30,
        thumbnail: '',
        uploader: 'channel',
        description: '',
        ext: 'mp4',
        filesize: 0,
        ageLimit: 0,
        isLive: false,
      ),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a failed reels load is an error, not an empty feed', () async {
    final FeedProvider feed = FeedProvider(service: _BrokenYtdlp(failing: true));

    await feed.loadReels();

    expect(feed.reels, isEmpty);
    expect(feed.reelsError, isNotNull);
    expect(feed.reelsErrorDetail, contains('youtube.com unreachable'));
  });

  test('a successful retry clears the error', () async {
    final _BrokenYtdlp service = _BrokenYtdlp(failing: true);
    final FeedProvider feed = FeedProvider(service: service);

    await feed.loadReels();
    expect(feed.reelsError, isNotNull);

    service.failing = false;
    await feed.loadReels(force: true);

    expect(feed.reelsError, isNull);
    expect(feed.reelsErrorDetail, isNull);
    expect(feed.reels, hasLength(1));
  });

  testWidgets('the failure screen takes its words from the localisation, not from the widget',
      (WidgetTester tester) async {
    bool retried = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FailureState(
          message: 'SocketException: unreachable',
          details: 'SocketException: unreachable (detail)',
          onRetry: () => retried = true,
        ),
      ),
    ));

    // English is the fallback here, which is the point: the widget carries no
    // Arabic of its own, so the labels come out of the shared table.
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);

    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    expect(find.text('SocketException: unreachable (detail)'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);
  });
}
