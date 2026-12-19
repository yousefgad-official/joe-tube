import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/domain/entities/download_task.dart';
import 'package:joetube/domain/repositories/download_repository.dart';
import 'package:joetube/presentation/providers/download_provider.dart';

/// An empty queue and a queue that could not be read look identical on screen,
/// and the dashboard said "0 / 0 / 0, no downloads" for both. That read as "your
/// files are gone" when the truth was a database that did not open.
class _BrokenRepository implements DownloadRepository {
  @override
  Future<List<DownloadTask>> all() async => throw StateError('database is closed');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a queue that could not be read says why instead of looking empty', () async {
    final DownloadProvider provider = DownloadProvider(
      AppServices(
        downloadRepository: _BrokenRepository(),
        paths: AppPaths(downloadRootOverride: '/tmp/joetube_load_error'),
      ),
    );

    await provider.load();

    expect(provider.tasks, isEmpty);
    expect(provider.loadError, isNotNull);
    expect(provider.loadError!.trim(), isNotEmpty);
    expect(provider.loadErrorDetails, contains('database is closed'));
  });
}
