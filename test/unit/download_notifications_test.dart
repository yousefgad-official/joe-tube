import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/platform/download_notifications.dart';
import 'package:joetube/domain/entities/download_task.dart';

/// The download notification is the only progress the user sees when the app is
/// in the background, so what it says has to be true.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('joetube/downloads');
  late List<Map<Object?, Object?>> sent;

  DownloadTask task({
    String id = 'dl_1',
    DownloadStatus status = DownloadStatus.running,
    int done = 512,
    int? total = 1024,
    double speed = 0,
  }) {
    return DownloadTask(
      id: id,
      url: 'https://example.com/a.mp4',
      title: 'a clip',
      status: status,
      container: 'mp4',
      qualityLabel: '720p',
      isAudioOnly: false,
      totalBytes: total,
      bytesDownloaded: done,
      speedBps: speed,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
  }

  setUp(() {
    sent = <Map<Object?, Object?>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        final Map<Object?, Object?> args = call.arguments as Map<Object?, Object?>;
        sent.addAll((args['items']! as List<Object?>).cast<Map<Object?, Object?>>());
        return null;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('a running download reports its real percentage, size and speed', () async {
    final DownloadNotifications notifications = DownloadNotifications();
    await notifications.update(<DownloadTask>[task(done: 256, total: 1024, speed: 2048)], force: true);

    expect(sent, hasLength(1));
    expect(sent.first['percent'], 25);
    expect(sent.first['bytes'], '256 B / 1.0 KB');
    expect(sent.first['speed'], '2.0 KB/s');
    expect(sent.first['merging'], isFalse);
  });

  test('a merging download says so instead of showing a speed', () async {
    final DownloadNotifications notifications = DownloadNotifications();
    await notifications.update(
      <DownloadTask>[task(status: DownloadStatus.merging, done: 1024, total: 1024)],
      force: true,
    );

    expect(sent.first['merging'], isTrue);
    expect(sent.first['speed'], '');
    expect(sent.first['percent'], 100);
  });

  test('an empty queue sends an empty list, which stops the service', () async {
    final DownloadNotifications notifications = DownloadNotifications();
    await notifications.update(const <DownloadTask>[], force: true);
    expect(sent, isEmpty);
  });

  test('a burst of progress is throttled so the notification is not rebuilt every frame', () async {
    final DownloadNotifications notifications = DownloadNotifications();
    await notifications.update(<DownloadTask>[task(done: 10)], force: true);
    await notifications.update(<DownloadTask>[task(done: 20)]);
    await notifications.update(<DownloadTask>[task(done: 30)]);
    expect(sent, hasLength(1));
  });

  test('the pause all action reaches the engine', () async {
    final DownloadNotifications notifications = DownloadNotifications();
    int paused = 0;
    notifications.onPauseAll = () async => paused++;
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      'joetube/downloads',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('pauseAll')),
      (ByteData? _) {},
    );
    expect(paused, 1);
  });
}
