import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/media_providers/media_source_provider.dart';
import 'package:joetube/data/media_providers/source_resolver.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/domain/entities/media_format.dart';
import 'package:joetube/domain/entities/quick_download_result.dart';
import 'package:joetube/domain/entities/source_analysis.dart';
import 'package:joetube/presentation/providers/download_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The one-tap button used to answer a failure with a bare "it failed". The
/// reason is what lets a person act, so it has to survive out of the provider.
class _FailingResolver extends SourceResolver {
  _FailingResolver() : super(providers: const <MediaSourceProvider>[]);

  @override
  Future<SourceAnalysis> analyze(String url) async {
    throw Exception('ERROR: [youtube] abc123: Video unavailable');
  }
}

class _EmptyResolver extends SourceResolver {
  _EmptyResolver() : super(providers: const <MediaSourceProvider>[]);

  @override
  Future<SourceAnalysis> analyze(String url) async => SourceAnalysis(
        url: url,
        providerId: 'youtube',
        providerName: 'YouTube',
        isSupported: true,
        isDownloadPermitted: true,
        detail: 'no formats were reported',
        formats: const <MediaFormat>[],
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppDatabase database;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_reason');
    database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
  });

  tearDown(() async {
    await database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  DownloadProvider provider(SourceResolver resolver) => DownloadProvider(AppServices(
        database: database,
        paths: AppPaths(downloadRootOverride: tempRoot.path),
        sourceResolver: resolver,
      ));

  test('a refused link keeps the reason for the button to show', () async {
    final DownloadProvider downloads = provider(_FailingResolver());

    final QuickDownloadResult result =
        await downloads.quickDownload(url: 'https://www.youtube.com/watch?v=abc123', title: 'clip');

    expect(result, QuickDownloadResult.failed);
    expect(downloads.lastQuickError, isNotNull);
    expect(downloads.lastQuickError!.trim(), isNotEmpty);
    expect(downloads.lastQuickErrorDetails, contains('Video unavailable'));
  });

  test('a source with no formats says why instead of failing silently', () async {
    final DownloadProvider downloads = provider(_EmptyResolver());

    final QuickDownloadResult result =
        await downloads.quickDownload(url: 'https://www.youtube.com/watch?v=abc123', title: 'clip');

    expect(result, QuickDownloadResult.failed);
    expect(downloads.lastQuickError, isNotNull);
    expect(downloads.lastQuickError!.trim(), isNotEmpty);
    expect(downloads.lastQuickErrorDetails, contains('no formats were reported'));
  });
}
