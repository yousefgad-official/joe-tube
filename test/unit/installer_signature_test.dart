import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/platform/app_installer.dart';

/// An APK signed by a different key is not an update of this app. The check
/// lives in the platform, and a platform that cannot answer is a refusal.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('joetube/updater');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('the same certificate is accepted', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => call.method == 'sameSignature' ? true : null);

    expect(await AppInstaller().sameSignature('/tmp/update.apk'), isTrue);
  });

  test('a different certificate is refused', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => false);

    expect(await AppInstaller().sameSignature('/tmp/other.apk'), isFalse);
  });

  test('a platform that cannot answer is a refusal, never a pass', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      throw PlatformException(code: 'boom');
    });

    expect(await AppInstaller().sameSignature('/tmp/update.apk'), isFalse);
  });
}
