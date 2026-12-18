import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/update/update_service.dart';

/// The update check decides whether the user is offered a new build, and the
/// download is only installed when its sha256 matches the release's own file.
void main() {
  group('version comparison', () {
    test('a tag with a v is the same version', () {
      expect(UpdateService.normaliseVersion('v2.8.0'), '2.8.0');
      expect(UpdateService.normaliseVersion('2.8.0'), '2.8.0');
    });

    test('a later release is newer', () {
      expect(UpdateService.isNewer('2.8.0', '2.9.0'), isTrue);
      expect(UpdateService.isNewer('2.8.0', '2.8.1'), isTrue);
      expect(UpdateService.isNewer('2.9.0', '2.10.0'), isTrue);
    });

    test('the same or an older release is not offered', () {
      expect(UpdateService.isNewer('2.8.0', '2.8.0'), isFalse);
      expect(UpdateService.isNewer('2.8.0', '2.7.9'), isFalse);
    });

    test('a build number suffix is ignored', () {
      expect(UpdateService.isNewer('2.8.0+280', '2.8.0'), isFalse);
      expect(UpdateService.isNewer('2.8.0+280', '2.8.1'), isTrue);
    });
  });

  group('release parsing', () {
    test('the apk and its sha256 are picked out of the assets', () {
      final AppRelease? release = UpdateService.parseRelease(<String, Object?>{
        'tag_name': 'v2.9.0',
        'body': 'notes',
        'assets': <Object?>[
          <String, Object?>{
            'name': 'JoeTube-2.9.0-signed.apk',
            'size': 123,
            'browser_download_url': 'https://example.com/a.apk',
          },
          <String, Object?>{
            'name': 'JoeTube-2.9.0-signed.apk.sha256',
            'size': 91,
            'browser_download_url': 'https://example.com/a.apk.sha256',
          },
        ],
      });
      expect(release?.version, '2.9.0');
      expect(release?.apkUrl, 'https://example.com/a.apk');
      expect(release?.sha256Url, 'https://example.com/a.apk.sha256');
      expect(release?.sizeBytes, 123);
    });

    test('a release with no apk is not an update', () {
      final AppRelease? release = UpdateService.parseRelease(<String, Object?>{
        'tag_name': 'v2.9.0',
        'assets': <Object?>[
          <String, Object?>{'name': 'notes.txt', 'browser_download_url': 'https://example.com/n.txt'},
        ],
      });
      expect(release, isNull);
    });

    test('junk from the network does not crash the check', () {
      expect(UpdateService.parseRelease(null), isNull);
      expect(UpdateService.parseRelease('nope'), isNull);
      expect(UpdateService.parseRelease(<String, Object?>{'tag_name': 'v1'}), isNull);
    });
  });

  group('install needs a checksum', () {
    test('a release without a sha256 file is not installable', () {
      final AppRelease? release = UpdateService.parseRelease(<String, Object?>{
        'tag_name': 'v2.9.1',
        'assets': <Object?>[
          <String, Object?>{
            'name': 'JoeTube-2.9.1-signed.apk',
            'browser_download_url': 'https://example.com/a.apk',
            'size': 1,
          },
        ],
      });
      expect(release, isNotNull);
      expect(release!.sha256Url, isNull);
      expect(UpdateService.isInstallable(release), isFalse);
    });
  });
}
