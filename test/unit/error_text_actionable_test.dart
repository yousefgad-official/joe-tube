import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/error_text.dart';

/// Every failure message has to name the next step, not only the problem.
void main() {
  test('the bot check names what the user can actually do, with no account', () {
    final String message =
        ErrorText.friendly('ERROR: [youtube] x: Sign in to confirm you are not a bot.');

    // There is no session in this app, so the message may not send anyone to a
    // sign-in door that does not exist.
    expect(message, contains('مالوش حساب'));
    expect(message, contains('شبكة'));
    expect(message, isNot(contains('جلسة يوتيوب')));
    expect(message, isNot(contains('PlatformException')));
  });

  test('a network failure mentions the Wi-Fi-only setting', () {
    final String message = ErrorText.friendly('SocketException: network is unreachable');

    expect(message, contains('واي فاي'));
    expect(message, contains('جرّب تاني'));
  });

  test('a removed video says the link may be wrong', () {
    expect(ErrorText.friendly('ERROR: no such file'), contains('الرابط'));
  });

  test('an unknown failure still reads as Arabic, never as the raw error', () {
    final String message = ErrorText.friendly('PlatformException(weird_failure)');

    expect(message, isNot(contains('PlatformException')));
    // Short enough to read at a glance: the reason goes on the line below it,
    // and the retry is the button under both.
    expect(message, contains('السبب تحت'));
    expect(message.length, lessThan(40));
  });
}
