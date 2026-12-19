import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/error_text.dart';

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

  test('a plain player error keeps the generic sentence', () {
    const String raw = 'PlatformException(VideoError, Video player had error '
        'androidx.media3.exoplayer.ExoPlaybackException: Source error, null, null)';
    expect(ErrorText.friendly(raw), isNot(contains('403')));
  });
}
