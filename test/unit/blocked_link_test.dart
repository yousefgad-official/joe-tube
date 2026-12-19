import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/core/filter/content_filter.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/media_providers/media_source_provider.dart';
import 'package:joetube/data/media_providers/source_resolver.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/domain/entities/media_format.dart';
import 'package:joetube/domain/entities/source_analysis.dart';
import 'package:joetube/presentation/providers/download_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A link from a blocked domain must be refused before anything is fetched, and
/// the refusal has to say why instead of failing quietly.
class _CountingResolver extends SourceResolver {
  _CountingResolver() : super(providers: const <MediaSourceProvider>[]);

  int calls = 0;

  @override
  Future<SourceAnalysis> analyze(String url) async {
    calls++;
    return SourceAnalysis(
      url: url,
      providerId: 'test',
      providerName: 'Test',
      isSupported: true,
      isDownloadPermitted: true,
      formats: const <MediaFormat>[],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test('a blocked domain is refused before the resolver is asked', () async {
    final _CountingResolver resolver = _CountingResolver();
    final AppDatabase database = AppDatabase(
      factory: databaseFactoryFfi,
      overridePath: inMemoryDatabasePath,
    );
    addTearDown(database.close);
    final DownloadProvider downloads = DownloadProvider(AppServices(
      database: database,
      paths: AppPaths(downloadRootOverride: '/tmp/joetube_blocked'),
      sourceResolver: resolver,
    ));

    await ContentFilter.instance.load();
    final SourceAnalysis analysis = await downloads.analyze('https://www.pornhub.com/view_video.php?viewkey=1');

    expect(resolver.calls, 0, reason: 'the blocked link must not reach the network');
    expect(analysis.isSupported, isFalse);
    expect(analysis.messageKey, 'msg.blockedContent');
    expect(downloads.analyzeError, isNotNull);
  });

  test('an ordinary link still reaches the resolver', () async {
    final _CountingResolver resolver = _CountingResolver();
    final AppDatabase database = AppDatabase(
      factory: databaseFactoryFfi,
      overridePath: inMemoryDatabasePath,
    );
    addTearDown(database.close);
    final DownloadProvider downloads = DownloadProvider(AppServices(
      database: database,
      paths: AppPaths(downloadRootOverride: '/tmp/joetube_blocked2'),
      sourceResolver: resolver,
    ));

    await ContentFilter.instance.load();
    await downloads.analyze('https://www.youtube.com/watch?v=abc123');

    expect(resolver.calls, 1);
  });
}
