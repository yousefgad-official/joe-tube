import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/url_guard.dart';

/// A link reaches yt-dlp as a command line argument. Anything that yt-dlp would
/// read as an option instead of a link is refused here, before any process runs.
void main() {
  test('http and https links are accepted', () {
    expect(UrlGuard.isAllowed('https://www.youtube.com/watch?v=abc'), isTrue);
    expect(UrlGuard.isAllowed('http://example.com/v.mp4'), isTrue);
    expect(UrlGuard.isAllowed('  https://example.com/a  '), isTrue);
  });

  test('option-like strings are refused', () {
    expect(UrlGuard.isAllowed('--exec=calc.exe'), isFalse);
    expect(UrlGuard.isAllowed('-o /tmp/x'), isFalse);
    expect(UrlGuard.isAllowed('--version'), isFalse);
  });

  test('other schemes are refused', () {
    expect(UrlGuard.isAllowed('file:///etc/passwd'), isFalse);
    expect(UrlGuard.isAllowed('ftp://example.com/a.mp4'), isFalse);
    expect(UrlGuard.isAllowed('javascript:alert(1)'), isFalse);
    expect(UrlGuard.isAllowed('smb://host/share'), isFalse);
  });

  test('junk is refused', () {
    expect(UrlGuard.isAllowed(''), isFalse);
    expect(UrlGuard.isAllowed('not a link'), isFalse);
    expect(UrlGuard.isAllowed('https://'), isFalse);
  });

  test('requireAllowed throws instead of returning a bad value', () {
    expect(() => UrlGuard.requireAllowed('--exec=calc.exe'), throwsArgumentError);
    expect(UrlGuard.requireAllowed('https://example.com/a'), 'https://example.com/a');
  });
}
