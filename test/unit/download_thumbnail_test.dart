import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/domain/entities/download_task.dart';

/// A download keeps the poster it came from, so My Files can show it instead of
/// a generic icon. An older row without one still loads.
void main() {
  test('the poster survives a save and a load', () {
    const DownloadTask task = DownloadTask(
      id: 'dl_1',
      url: 'https://example.test/v',
      title: 'clip',
      status: DownloadStatus.completed,
      container: 'mp4',
      thumbnailUrl: 'https://example.test/poster.jpg',
    );

    final DownloadTask back = DownloadTask.fromMap(task.toMap());

    expect(back.thumbnailUrl, 'https://example.test/poster.jpg');
  });

  test('a row written before the poster existed loads with none', () {
    final Map<String, Object?> old = <String, Object?>{
      'id': 'dl_0',
      'url': 'https://example.test/v',
      'title': 'old',
      'status': 'completed',
      'container': 'mp4',
    };

    expect(DownloadTask.fromMap(old).thumbnailUrl, isNull);
  });
}
