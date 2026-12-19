import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/database/app_database.dart';

void main() {
  test('a locked open is retried and then succeeds', () async {
    int calls = 0;
    final String value = await DatabaseOpenRetry.run<String>(
      () async {
        calls++;
        if (calls <= 2) {
          throw Exception('database is locked (code 5 SQLITE_BUSY)');
        }
        return 'open';
      },
      backoff: (_) => Duration.zero,
    );

    expect(value, 'open');
    expect(calls, 3);
  });

  test('a database that stays locked gives up after the retry budget', () async {
    int calls = 0;
    await expectLater(
      DatabaseOpenRetry.run<String>(
        () async {
          calls++;
          throw Exception('database is locked (code 5 SQLITE_BUSY)');
        },
        attempts: 4,
        backoff: (_) => Duration.zero,
      ),
      throwsA(isA<Exception>()),
    );
    expect(calls, 4);
  });

  test('an unrelated failure is not retried', () async {
    int calls = 0;
    await expectLater(
      DatabaseOpenRetry.run<String>(
        () async {
          calls++;
          throw Exception('no such table: media_items');
        },
        backoff: (_) => Duration.zero,
      ),
      throwsA(isA<Exception>()),
    );
    expect(calls, 1);
  });

  test('a cold start that holds the lock past six attempts still opens', () async {
    // Measured on a phone: the first frame asked for the database while the
    // schema work still held the lock, and six attempts were not enough. The
    // app then ran with no database at all.
    int calls = 0;
    final String value = await DatabaseOpenRetry.run<String>(
      () async {
        calls++;
        if (calls <= 10) {
          throw Exception('database is locked (code 5 SQLITE_BUSY)');
        }
        return 'open';
      },
      attempts: DatabaseOpenRetry.defaultAttempts,
      backoff: (_) => Duration.zero,
    );

    expect(value, 'open');
    expect(calls, 11);
    expect(DatabaseOpenRetry.defaultAttempts, greaterThanOrEqualTo(20));
  });
}
