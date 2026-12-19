import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/error_text.dart';
import 'package:joetube/presentation/providers/player_provider.dart';

/// A player call that never answers left the screen grey at 0:00 with nothing
/// said. Every call that opens a file now has a ceiling, and the ceiling says
/// what happened.
void main() {
  test('a player call that never answers stops at the ceiling', () async {
    await expectLater(
      PlayerProvider.bounded<int>(Completer<int>().future, const Duration(milliseconds: 30)),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('a player call that answers is passed straight through', () async {
    final int value = await PlayerProvider.bounded<int>(
      Future<int>.value(7),
      const Duration(seconds: 5),
    );
    expect(value, 7);
  });

  test('the timeout reaches the screen as a sentence, not an exception', () {
    final String text = ErrorText.friendly(
      TimeoutException('the player did not answer in 30s'),
    );
    expect(text, isNot(contains('TimeoutException')));
    expect(text, isNot(contains('30s')));
    expect(text.trim(), isNotEmpty);
  });
}
