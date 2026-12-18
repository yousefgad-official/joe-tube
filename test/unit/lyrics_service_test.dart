import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/lyrics/lyrics_service.dart';

/// The audio player shows lyrics when it can find them, and says so plainly when
/// it cannot. A wrong parse puts nonsense under a song, so the shapes the API
/// really returns are pinned here.
void main() {
  test('plain lyrics come back line by line', () {
    final List<String>? lines = LyricsService.parseLyrics(<String, Object?>{
      'plainLyrics': 'first line\n\nsecond line\n',
    });
    expect(lines, <String>['first line', 'second line']);
  });

  test('time stamps are dropped from synced lyrics', () {
    final List<String>? lines = LyricsService.parseLyrics(<String, Object?>{
      'syncedLyrics': '[00:12.30] first\n[00:15.00] second\n',
    });
    expect(lines, <String>['first', 'second']);
  });

  test('plain wins over synced when both are there', () {
    final List<String>? lines = LyricsService.parseLyrics(<String, Object?>{
      'plainLyrics': 'plain',
      'syncedLyrics': '[00:01.00] synced',
    });
    expect(lines, <String>['plain']);
  });

  test('an instrumental answer is not an error', () {
    expect(LyricsService.parseLyrics(<String, Object?>{'instrumental': true}), isNull);
    expect(LyricsService.parseLyrics(<String, Object?>{'plainLyrics': '   '}), isNull);
    expect(LyricsService.parseLyrics('nope'), isNull);
  });

  test('a downloaded file name is cleaned into a searchable title', () {
    expect(LyricsService.cleanTitle('Rahma Mohsen - Malosh (Tani _ Official ...720P_HD)'), isNotEmpty);
    expect(LyricsService.cleanTitle('عمرو دياب - تملي معاك (P3_160K)'), 'عمرو دياب - تملي معاك');
    expect(LyricsService.cleanTitle('Song [Official Video].mp3'), 'Song');
  });
}
