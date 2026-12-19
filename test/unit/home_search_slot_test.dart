import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';
import 'package:joetube/presentation/providers/feed_provider.dart';

/// Two rows, instantly. The defect is about where the results are stored, not
/// about how long the extractor takes to produce them.
class _TwoRows extends YtdlpService {
  @override
  Future<List<YtdlpVideo>> search(String query, {int limit = 20}) async {
    return <YtdlpVideo>[
      for (int i = 0; i < 2 && i < limit; i++)
        YtdlpVideo(
          id: 'v$i',
          title: 'نتيجة رقم $i',
          uploader: 'رافع',
          durationSeconds: 60,
          thumbnail: '',
          webpageUrl: 'https://www.youtube.com/watch?v=v$i',
          streamUrl: '',
          ext: 'mp4',
          filesize: 0,
          ageLimit: 0,
          isLive: false,
          description: '',
        ),
    ];
  }
}

/// The search field on Home draws [FeedProvider.searchItems]. A search that
/// wrote its rows anywhere else left the field's own list empty, so a query
/// that found results still said "nothing found".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the home search field fills the list the screen draws', () async {
    final FeedProvider feed = FeedProvider(service: _TwoRows());

    await feed.search('تلاوة');

    expect(feed.searchItems.length, 2,
        reason: 'the search surface draws searchItems, so that is where the rows must land');
    expect(feed.items, isEmpty,
        reason: 'a search must not replace the home shelf behind it');
  });
}
