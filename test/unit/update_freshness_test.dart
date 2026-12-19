import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/update/update_service.dart';

/// A release published minutes ago has been tried by nobody. The automatic
/// check leaves it alone for a day, because a build that breaks the app cannot
/// be pulled back once every phone has installed it.
void main() {
  Map<String, Object?> release({String publishedAt = '', List<String> blocked = const <String>[]}) {
    return <String, Object?>{
      'tag_name': 'v2.9.5',
      'body': 'notes',
      'published_at': publishedAt,
      'blocked_versions': blocked,
      'assets': <Object?>[
        <String, Object?>{
          'name': 'JoeTube-2.9.5.apk',
          'size': 100,
          'browser_download_url': 'https://example.test/JoeTube-2.9.5.apk',
        },
        <String, Object?>{
          'name': 'JoeTube-2.9.5.apk.sha256',
          'browser_download_url': 'https://example.test/JoeTube-2.9.5.apk.sha256',
        },
      ],
    };
  }

  test('a release from an hour ago is too fresh for the automatic check', () {
    final AppRelease fresh = UpdateService.parseRelease(
      release(publishedAt: DateTime.now().subtract(const Duration(hours: 1)).toIso8601String()),
    )!;
    expect(fresh.isTooFresh, isTrue);
  });

  test('a release from two days ago is offered normally', () {
    final AppRelease old = UpdateService.parseRelease(
      release(publishedAt: DateTime.now().subtract(const Duration(days: 2)).toIso8601String()),
    )!;
    expect(old.isTooFresh, isFalse);
  });

  test('a release with no date is not held back', () {
    final AppRelease none = UpdateService.parseRelease(release())!;
    expect(none.isTooFresh, isFalse);
  });

  test('a version named in the blocklist is refused', () {
    final AppRelease blocked = UpdateService.parseRelease(release(blocked: <String>['2.9.5']))!;
    expect(blocked.isBlocked, isTrue);
    final AppRelease fine = UpdateService.parseRelease(release(blocked: <String>['2.9.4']))!;
    expect(fine.isBlocked, isFalse);
  });
}
