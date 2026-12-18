import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/platform/share_service.dart';

/// Sharing is a nicety: when the platform cannot do it the download screen says
/// so, and nothing throws.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('joetube/share');
  final List<MethodCall> calls = <MethodCall>[];

  setUp(() => calls.clear());
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('the file path reaches the platform channel', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return true;
    });

    final bool shared =
        await ShareService(android: true).shareFile('/x/clip.mp4');

    expect(shared, isTrue);
    expect(calls.single.method, 'shareFile');
    expect((calls.single.arguments as Map<dynamic, dynamic>)['path'], '/x/clip.mp4');
  });

  test('a platform that refuses the file is reported, not thrown', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => false);

    expect(await ShareService(android: true).shareFile('/x/clip.mp4'), isFalse);
  });

  test('a desktop does not pretend it shared anything', () async {
    expect(await ShareService(android: false).shareFile('/x/clip.mp4'), isFalse);
  });
}
