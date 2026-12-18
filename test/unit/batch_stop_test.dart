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

/// The batch queue runs one link at a time on purpose (five extracts at once is
/// how a source decides you are a bot). What it needs is a stop that stops: a
/// link still being read must not be queued after the user says stop.
class _SlowResolver extends SourceResolver {
  _SlowResolver() : super(providers: const <MediaSourceProvider>[]);

  @override
  Future<SourceAnalysis> analyze(String url) async {
    await Future<void>.delayed(const Duration(milliseconds: 60));
    return SourceAnalysis(
      url: url,
      providerId: 'test',
      providerName: 'Test',
      isSupported: true,
      isDownloadPermitted: true,
      title: 'clip',
      formats: const <MediaFormat>[
        MediaFormat(id: 'v720', label: '720p', container: 'mp4', height: 720, sizeBytes: 41000000),
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppServices services;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_batch');
    final AppDatabase database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    services = AppServices(
      database: database,
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      sourceResolver: _SlowResolver(),
    );
  });

  tearDown(() async {
    await services.database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('stopping while a link is being read queues nothing for it', () async {
    final DownloadProvider downloads = DownloadProvider(services);
    const String url = 'https://example.com/watch?v=stop';

    final Future<QuickDownloadResult> pending = downloads.quickDownload(url: url, title: 'clip');
    expect(downloads.isPreparing(url), isTrue);

    downloads.cancelPreparing(url);

    expect(await pending, QuickDownloadResult.cancelled);
    expect(downloads.isPreparing(url), isFalse);
  });

  test('a link that was never stopped still starts', () async {
    final DownloadProvider downloads = DownloadProvider(services);
    final QuickDownloadResult result =
        await downloads.quickDownload(url: 'https://example.com/watch?v=go', title: 'clip');

    expect(result, isNot(QuickDownloadResult.cancelled));
  });
}
