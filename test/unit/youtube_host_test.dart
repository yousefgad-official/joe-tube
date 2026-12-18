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
}
