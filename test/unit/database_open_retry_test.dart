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
}
