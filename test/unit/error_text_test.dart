import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/error_text.dart';

/// A person must never be shown a raw exception. These pin the mapping from the
/// failures we actually saw on a phone to a sentence in Arabic.
void main() {
  test('a phone with no IPv6 route maps to a network message', () {
    final String message = ErrorText.friendly(
      'PlatformException(ytdlp_failed, ERROR: query page 2: Unable to download API page: '
      "[Errno 101] Network is unreachable (caused by TransportError(...)))",
    );
    expect(message, contains('الشبكة'));
    expect(message.contains('PlatformException'), isFalse);
    expect(message.contains('Errno'), isFalse);
  });

  test('the YouTube bot check maps to the YouTube message', () {
    expect(
      ErrorText.friendly('ERROR: [youtube] x: Sign in to confirm you are not a bot.'),
      contains('تسجيل دخول'),
    );
  });

  test('a post that needs a login says so instead of showing cookies talk', () {
    final String message = ErrorText.friendly(
      'ERROR: [Instagram] C2s: Instagram sent an empty media response. Check if this post is accessible in your browser without being logged-in. If it is not, then use --cookies-from-browser',
    );
    expect(message, contains('تسجيل دخول'));
    expect(message.contains('cookies'), isFalse);
  });

  test('a site that refuses the request from this network says so', () {
    expect(
      ErrorText.friendly('ERROR: [TikTok] 6718: Unexpected response from webpage request'),
      contains('رفض الطلب'),
    );
  });

  test('a timeout maps to the timeout message', () {
    expect(ErrorText.friendly('TimeoutException after 75 seconds'), contains('وقت'));
  });

  test('anything else still reads as Arabic, never as the raw error', () {
    final String message = ErrorText.friendly(StateError('weird internal thing'));
    expect(message, contains('مشكلة'));
    expect(message.contains('StateError'), isFalse);
  });
}
