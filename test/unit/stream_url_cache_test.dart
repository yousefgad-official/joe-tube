import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/ytdlp/stream_url_cache.dart';

void main() {
  test('a resolved stream is reused inside its hour', () {
    final StreamUrlCache cache = StreamUrlCache();
    cache.write('abc', 'https://cdn.example/v.mp4');

    expect(cache.read('abc'), 'https://cdn.example/v.mp4');
  });

  test('a stream older than the hour is asked for again', () {
    final StreamUrlCache cache = StreamUrlCache(ttl: Duration.zero);
    cache.write('abc', 'https://cdn.example/v.mp4');

    expect(cache.read('abc'), isNull, reason: 'an expired URL must not be reused');
  });

  test('the headers the stream was negotiated with are kept with it', () {
    final StreamUrlCache cache = StreamUrlCache();
    cache.write('abc', 'https://cdn.example/v.mp4',
        headers: <String, String>{'User-Agent': 'JoeTube', 'Referer': 'https://youtube.com/'});

    expect(cache.headersFor('abc'), <String, String>{
      'User-Agent': 'JoeTube',
      'Referer': 'https://youtube.com/',
    });
  });

  test('an expired stream has no headers left either', () {
    final StreamUrlCache cache = StreamUrlCache(ttl: Duration.zero);
    cache.write('abc', 'https://cdn.example/v.mp4', headers: <String, String>{'User-Agent': 'JoeTube'});

    expect(cache.headersFor('abc'), isEmpty);
  });

  test('an empty id or URL is never cached', () {
    final StreamUrlCache cache = StreamUrlCache();
    cache.write('', 'https://cdn.example/v.mp4');
    cache.write('abc', '');

    expect(cache.read(''), isNull);
    expect(cache.read('abc'), isNull);
  });
}
