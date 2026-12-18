import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/update/update_service.dart';

/// The desktop update has no APK: it is the setup program the release
/// publishes, and its own sha256 file is what proves it.
void main() {
  Map<String, Object?> release(List<Map<String, Object?>> assets) => <String, Object?>{
        'tag_name': 'v2.9.2',
        'body': 'notes',
        'assets': assets,
      };

  test('a release with only a Windows installer still parses', () {
    final AppRelease? parsed = UpdateService.parseRelease(release(<Map<String, Object?>>[
      <String, Object?>{
        'name': 'JoeTube-2.9.2-windows-setup.exe',
        'browser_download_url': 'https://example.test/setup.exe',
        'size': 42,
      },
      <String, Object?>{
        'name': 'JoeTube-2.9.2-windows-setup.exe.sha256',
        'browser_download_url': 'https://example.test/setup.exe.sha256',
        'size': 64,
      },
    ]));

    expect(parsed, isNotNull);
    expect(parsed!.hasWindowsInstaller, isTrue);
    expect(parsed.windowsSizeBytes, 42);
    expect(parsed.apkUrl, isEmpty);
  });

  test('a Windows installer without its checksum is not installable', () {
    final AppRelease? parsed = UpdateService.parseRelease(release(<Map<String, Object?>>[
      <String, Object?>{
        'name': 'JoeTube-2.9.2-windows-setup.exe',
        'browser_download_url': 'https://example.test/setup.exe',
        'size': 42,
      },
    ]));

    expect(parsed, isNotNull);
    expect(parsed!.hasWindowsInstaller, isFalse);
  });

  test('an APK release is still read the way it was', () {
    final AppRelease? parsed = UpdateService.parseRelease(release(<Map<String, Object?>>[
      <String, Object?>{
        'name': 'JoeTube-2.9.2.apk',
        'browser_download_url': 'https://example.test/app.apk',
        'size': 100,
      },
      <String, Object?>{
        'name': 'JoeTube-2.9.2.apk.sha256',
        'browser_download_url': 'https://example.test/app.apk.sha256',
        'size': 64,
      },
    ]));

    expect(parsed, isNotNull);
    expect(parsed!.apkUrl, 'https://example.test/app.apk');
    expect(parsed.sha256Url, 'https://example.test/app.apk.sha256');
    expect(parsed.hasWindowsInstaller, isFalse);
  });
}
