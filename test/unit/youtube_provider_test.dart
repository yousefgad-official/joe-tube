import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/media_providers/youtube_provider.dart';
import 'package:joetube/domain/entities/source_analysis.dart';

/// A YouTube downloader that refuses YouTube is not the product. These pin the
/// two things that must stay true: a watch link is downloadable, and the only
/// thing that can refuse it is the video itself.
void main() {
  const YoutubeProvider provider = YoutubeProvider();

  test('a watch link is offered for download', () async {
    final SourceAnalysis analysis =
        await provider.analyze('https://www.youtube.com/watch?v=dQw4w9WgXcQ');
    expect(analysis.isSupported, isTrue);
    expect(analysis.isDownloadPermitted, isTrue);
    expect(analysis.hasDownloadableFormats, isTrue);
    expect(analysis.videoFormats, isNotEmpty);
    expect(analysis.audioFormats, isNotEmpty);
    expect(analysis.youtubeId, 'dQw4w9WgXcQ');
  });

  test('a short link and a shorts link are downloadable too', () async {
    for (final String url in <String>[
      'https://youtu.be/dQw4w9WgXcQ',
      'https://www.youtube.com/shorts/dQw4w9WgXcQ',
    ]) {
      final SourceAnalysis analysis = await provider.analyze(url);
      expect(analysis.isDownloadPermitted, isTrue, reason: url);
    }
  });

  test('the notice is an honest line about restricted videos, not a policy refusal', () async {
    final SourceAnalysis analysis =
        await provider.analyze('https://www.youtube.com/watch?v=dQw4w9WgXcQ');
    expect(analysis.messageKey, 'downloads.youtubeNote');
    expect(analysis.requiresExternalPlayer, isFalse);
  });

  test('a playlist link is downloadable as well', () async {
    final SourceAnalysis analysis =
        await provider.analyze('https://www.youtube.com/playlist?list=PL1234567890');
    expect(analysis.isDownloadPermitted, isTrue);
  });
}
