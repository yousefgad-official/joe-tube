import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/error_text.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';

/// A device run showed `PlatformException(VideoError, ... ExoPlaybackException:
/// Source error, null, null)` on a video whose metadata arrived fine. The
/// extractor now probes the media URL and marks a refusal, and this is the
/// sentence the user gets instead of the raw exception.
void main() {
  test('a refused media URL says YouTube refused it, not a generic failure', () {
    const String raw = 'PlatformException(ytdlp_failed, REFUSED: YouTube refused the media URL (HTTP 403), null)';
    final String text = ErrorText.friendly(raw);
    expect(text, contains('403'));
    expect(text, isNot(contains('PlatformException')));
  });

  test('the codec yt-dlp picked survives the bridge', () {
    final YtdlpVideo video = YtdlpVideo.fromMap(<String, dynamic>{
      'id': 'x',
      'title': 't',
      'uploader': 'u',
      'durationSeconds': 1,
      'thumbnail': '',
      'webpageUrl': 'https://www.youtube.com/watch?v=x',
      'url': 'https://rr1---sn-x.googlevideo.com/videoplayback?x=1',
      'ext': 'mp4',
      'filesize': 0,
      'ageLimit': 0,
      'isLive': false,
      'description': '',
      'vcodec': 'avc1.42001E/mp4a.40.2',
    });
    expect(video.vcodec, 'avc1.42001E/mp4a.40.2');
  });

  test('each failure names its own reason', () {
    expect(ErrorText.friendly('PlatformException(VideoError, ExoPlaybackException: Source error)'),
        isNot(contains('403')));
    expect(ErrorText.friendly('MediaCodecVideoRenderer error: decoder init failed'),
        contains('codec'));
    expect(ErrorText.friendly('FileSystemException: Cannot open file, path = /a/b.mp4 (OS Error: No such file or directory)'),
        contains('الملف'));
    expect(ErrorText.friendly('REFUSED: YouTube refused the media URL (HTTP 403)'),
        contains('403'));
  });

  test('a plain player error keeps the generic sentence', () {
    const String raw = 'PlatformException(VideoError, Video player had error '
        'androidx.media3.exoplayer.ExoPlaybackException: Source error, null, null)';
    expect(ErrorText.friendly(raw), isNot(contains('403')));
  });
}
