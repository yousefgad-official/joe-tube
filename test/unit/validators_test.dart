import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/validators.dart';

void main() {
  group('Validators', () {
    test('accepts http and https only', () {
      expect(Validators.isHttpUrl('https://example.com/a.mp4'), isTrue);
      expect(Validators.isHttpUrl('http://example.com/a.mp4'), isTrue);
      expect(Validators.isHttpUrl('ftp://example.com/a.mp4'), isFalse);
      expect(Validators.isHttpUrl('javascript:alert(1)'), isFalse);
      expect(Validators.isHttpUrl('not a url'), isFalse);
    });

    test('rejects loopback hosts', () {
      expect(Validators.isSafeRemoteUrl('http://127.0.0.1/a.mp4'), isFalse);
      expect(Validators.isSafeRemoteUrl('http://localhost/a.mp4'), isFalse);
      expect(Validators.isSafeRemoteUrl('https://cdn.example.com/a.mp4'), isTrue);
    });

    test('reads youtube ids from every common shape', () {
      expect(Validators.youtubeVideoId('https://www.youtube.com/watch?v=dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(Validators.youtubeVideoId('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(Validators.youtubeVideoId('https://www.youtube.com/shorts/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(Validators.youtubeVideoId('https://www.youtube.com/embed/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(Validators.youtubeVideoId('dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(Validators.youtubeVideoId('https://example.com/watch?v=dQw4w9WgXcQ'), isNull);
      expect(Validators.youtubeVideoId('https://www.youtube.com/watch?v=short'), isNull);
    });

    test('reads playlist ids', () {
      expect(Validators.youtubePlaylistId('https://www.youtube.com/playlist?list=PL123'), 'PL123');
      expect(Validators.youtubePlaylistId('https://youtu.be/dQw4w9WgXcQ'), isNull);
    });

    test('extensionOf strips query strings', () {
      expect(Validators.extensionOf('https://x.test/v.MP4?token=1'), 'mp4');
      expect(Validators.extensionOf('https://x.test/file'), '');
    });
  });
}
