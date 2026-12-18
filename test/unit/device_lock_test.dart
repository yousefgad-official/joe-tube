import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/platform/device_lock.dart';

/// The vault opens only when the phone says yes. A broken check is a no.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('joetube/lock');

  void mock(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, handler);
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('a phone with no lock opens the vault without a prompt', () async {
    mock((MethodCall call) async => call.method == 'available' ? false : null);

    expect(await const DeviceLock(android: true).authenticate(), isTrue);
  });

  test('a failed check does not open the vault', () async {
    mock((MethodCall call) async {
      if (call.method == 'available') {
        return true;
      }
      throw PlatformException(code: 'boom');
    });

    expect(await const DeviceLock(android: true).authenticate(), isFalse);
  });

  test('an unanswered check does not open the vault', () async {
    mock((MethodCall call) async => call.method == 'available' ? true : null);

    expect(await const DeviceLock(android: true).authenticate(), isFalse);
  });

  test('a confirmed user opens the vault', () async {
    mock((MethodCall call) async => true);

    expect(await const DeviceLock(android: true).authenticate(), isTrue);
  });
}
