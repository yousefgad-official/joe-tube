import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/platform/notification_service.dart';

/// The result notification has to say which download it belongs to, or tapping
/// it opens the app with no idea what finished.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('joetube/notifications');
  final List<MethodCall> calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      if (call.method == 'state') {
        return 'granted';
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('a finished download posts its title, path and task id', () async {
    final NotificationService service = NotificationService(android: true);

    await service.downloadFinished('clip.mp4', path: '/x/clip.mp4', taskId: 'dl_1');

    final MethodCall show = calls.firstWhere((MethodCall c) => c.method == 'show');
    final Map<dynamic, dynamic> args = show.arguments as Map<dynamic, dynamic>;
    expect(args['title'], 'clip.mp4');
    expect(args['body'], '/x/clip.mp4');
    expect(args['taskId'], 'dl_1');
  });

  test('a failed download posts the reason and the task id', () async {
    final NotificationService service = NotificationService(android: true);

    await service.downloadFailed('clip.mp4', 'الشبكة مش متاحة دلوقتي.', taskId: 'dl_2');

    final MethodCall show = calls.firstWhere((MethodCall c) => c.method == 'show');
    final Map<dynamic, dynamic> args = show.arguments as Map<dynamic, dynamic>;
    expect(args['body'], contains('الشبكة'));
    expect(args['taskId'], 'dl_2');
  });
}
