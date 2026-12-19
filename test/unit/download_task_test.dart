import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/domain/entities/download_task.dart';

DownloadTask task({int bytes = 0, int? total, double speed = 0, DownloadStatus status = DownloadStatus.running}) =>
    DownloadTask(
      id: 'dl_1',
      url: 'https://cdn.test/v.mp4',
      title: 'v',
      status: status,
      container: 'mp4',
      bytesDownloaded: bytes,
      totalBytes: total,
      speedBps: speed,
    );

void main() {
  group('DownloadTask', () {
    test('progress is clamped between 0 and 1', () {
      expect(task(bytes: 0, total: 100).progress, 0);
      expect(task(bytes: 50, total: 100).progress, 0.5);
      expect(task(bytes: 120, total: 100).progress, 1);
    });

    test('unknown total is indeterminate', () {
      expect(task(bytes: 10).isIndeterminate, isTrue);
      expect(task(bytes: 10, total: 0).isIndeterminate, isTrue);
      expect(task(bytes: 10, total: 100).isIndeterminate, isFalse);
    });

    test('remaining time needs a speed and a total', () {
      expect(task(bytes: 0, total: 100).remainingTime, isNull);
      expect(task(bytes: 0, total: 100, speed: 10).remainingTime, const Duration(seconds: 10));
    });

    test('round trips through the database map', () {
      final DownloadTask original = task(bytes: 25, total: 100, status: DownloadStatus.paused);
      final DownloadTask restored = DownloadTask.fromMap(original.toMap());
      expect(restored.id, original.id);
      expect(restored.status, DownloadStatus.paused);
      expect(restored.bytesDownloaded, 25);
      expect(restored.totalBytes, 100);
    });

    test('the published location survives the database map', () {
      // Without this the file manager path was lost on every restart and the
      // row could only offer the app's own private folder.
      final DownloadTask original = task(bytes: 25, total: 100, status: DownloadStatus.completed)
          .copyWith(publicPath: 'content://media/external/downloads/42');
      final DownloadTask restored = DownloadTask.fromMap(original.toMap());
      expect(restored.publicPath, 'content://media/external/downloads/42');
    });

    test('status helpers', () {
      expect(DownloadStatus.running.isActive, isTrue);
      expect(DownloadStatus.completed.isFinished, isTrue);
      expect(DownloadStatus.paused.canResume, isTrue);
      expect(DownloadStatus.canceled.canResume, isFalse);
    });
  });
}
