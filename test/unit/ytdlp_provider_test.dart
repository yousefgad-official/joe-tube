import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/media_providers/ytdlp_provider.dart';
import 'package:joetube/domain/entities/source_analysis.dart';

/// The sites the user named must reach yt-dlp instead of being refused as
/// "direct links" that are really HTML pages.
void main() {
  const YtdlpProvider provider = YtdlpProvider();

  test('each named platform is handled and downloadable', () async {
    const Map<String, String> links = <String, String>{
      'https://www.instagram.com/reel/Cabc123/': 'Instagram',
      'https://www.tiktok.com/@someone/video/7300000000000000000': 'TikTok',
      'https://www.facebook.com/watch/?v=1234567890': 'Facebook',
      'https://fb.watch/abcdEFG/': 'Facebook',
    };
    for (final MapEntry<String, String> entry in links.entries) {
      final SourceAnalysis analysis = await provider.analyze(entry.key);
      expect(analysis.isSupported, isTrue, reason: entry.key);
      expect(analysis.isDownloadPermitted, isTrue, reason: entry.key);
      expect(analysis.hasDownloadableFormats, isTrue, reason: entry.key);
      expect(analysis.providerName, entry.value, reason: entry.key);
      expect(analysis.providerId, 'ytdlp');
    }
  });

  test('a plain direct media link is not claimed by this provider', () {
    expect(provider.canHandle(Uri.parse('https://cdn.test/video.mp4')), isFalse);
    expect(provider.canHandle(Uri.parse('https://www.youtube.com/watch?v=abc')), isFalse);
  });
}
