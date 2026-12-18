import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('joetube/ytdlp');
  final List<MethodCall> calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      if (call.method == 'syncCookies') {
        return 'wrote 12';
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('the cookie sync reaches the native side and reports what it wrote', () async {
    final YtdlpService service = YtdlpService(channel: channel, native: true);

    final String result = await service.syncCookies();

    expect(result, 'wrote 12');
    expect(calls.single.method, 'syncCookies');
  });

  test('signing out of YouTube clears the stored cookies', () async {
    final YtdlpService service = YtdlpService(channel: channel, native: true);

    final String result = await service.clearCookies();

    expect(result, 'none');
    expect(calls.map((MethodCall c) => c.method), contains('clearCookies'));
  });

  test('a failing cookie sync is reported, never thrown at the caller', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      throw PlatformException(code: 'boom');
    });
    final YtdlpService service = YtdlpService(channel: channel, native: true);

    expect(await service.syncCookies(), 'failed');
  });

  test('the download concurrency is sent to the native pool', () async {
    final YtdlpService service = YtdlpService(channel: channel, native: true);

    await service.setConcurrency(6);

    final MethodCall call = calls.firstWhere((MethodCall c) => c.method == 'setConcurrency');
    expect((call.arguments as Map<dynamic, dynamic>)['value'], 6);
  });
}
