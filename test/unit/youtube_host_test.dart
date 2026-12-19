import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/hosts.dart';

/// A domain that merely ends with a name is not that name.
void main() {
  test('youtube and its subdomains are YouTube', () {
    expect(isYoutubeHost('youtube.com'), isTrue);
    expect(isYoutubeHost('m.youtube.com'), isTrue);
    expect(isYoutubeHost('WWW.YouTube.com'), isTrue);
    expect(isYoutubeHost('youtu.be'), isTrue);
    expect(isYoutubeHost('youtube-nocookie.com'), isTrue);
  });

  test('a lookalike domain is not', () {
    expect(isYoutubeHost('evilyoutube.com'), isFalse);
    expect(isYoutubeHost('notyoutube.com'), isFalse);
    expect(isYoutubeHost('youtube.com.evil.test'), isFalse);
    expect(isYoutubeHost('youtubee.com'), isFalse);
  });

  test('a link that would play in YouTube\'s own player is recognised', () {
    // Those pages carry the site's player, and its ads. They belong in the
    // app's own player, on the direct stream.
    expect(isYoutubeWatchPage('https://www.youtube.com/watch?v=abc123'), isTrue);
    expect(isYoutubeWatchPage('https://m.youtube.com/watch?v=abc123&si=x'), isTrue);
    expect(isYoutubeWatchPage('https://youtu.be/abc123'), isTrue);
    expect(isYoutubeWatchPage('https://www.youtube.com/shorts/abc123'), isTrue);
    expect(isYoutubeWatchPage('https://www.youtube.com/embed/abc123'), isTrue);
    expect(isYoutubeWatchPage('https://www.youtube.com/live/abc123'), isTrue);
  });

  test('a plain site page is not a watch page', () {
    expect(isYoutubeWatchPage('https://www.youtube.com/'), isFalse);
    expect(isYoutubeWatchPage('https://www.youtube.com/@someone'), isFalse);
    expect(isYoutubeWatchPage('https://example.com/watch?v=1'), isFalse);
    expect(isYoutubeWatchPage('https://evilyoutube.com/watch?v=1'), isFalse);
  });
}
