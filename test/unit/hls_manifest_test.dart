import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/media_providers/hls_provider.dart';

void main() {
  group('HlsManifest', () {
    test('reads master playlist variants with resolution and bandwidth', () {
      const String body = '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080,CODECS="avc1.640028,mp4a.40.2"
1080/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=1280x720
720/index.m3u8
''';
      final HlsManifest manifest = HlsManifest.parse(body, baseUri: 'https://cdn.test/master.m3u8');
      expect(manifest.variants.length, 2);
      expect(manifest.variants.first.height, 1080);
      expect(manifest.variants.first.uri, 'https://cdn.test/1080/index.m3u8');
      expect(manifest.variants.last.label, '720p');
      expect(manifest.isMaster, isTrue);
      expect(manifest.isEncrypted, isFalse);
    });

    test('counts media segments', () {
      const String body = '''
#EXTM3U
#EXT-X-TARGETDURATION:6
#EXTINF:6.0,
seg1.ts
#EXTINF:6.0,
seg2.ts
#EXTINF:4.0,
seg3.ts
#EXT-X-ENDLIST
''';
      final HlsManifest manifest = HlsManifest.parse(body);
      expect(manifest.segmentCount, 3);
      expect(manifest.variants, isEmpty);
      expect(manifest.targetDuration, 6);
    });

    test('flags encrypted manifests instead of ignoring the key', () {
      const String body = '''
#EXTM3U
#EXT-X-KEY:METHOD=AES-128,URI="https://cdn.test/key"
#EXTINF:6.0,
seg1.ts
''';
      final HlsManifest manifest = HlsManifest.parse(body);
      expect(manifest.isEncrypted, isTrue);
    });

    test('treats METHOD=NONE as clear', () {
      const String body = '#EXTM3U\n#EXT-X-KEY:METHOD=NONE\n#EXTINF:6.0,\nseg1.ts\n';
      expect(HlsManifest.parse(body).isEncrypted, isFalse);
    });
  });
}
