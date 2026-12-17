import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../../core/utils/validators.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/source_analysis.dart';
import 'media_source_provider.dart';

/// A file that already sits on the device. Nothing to download; the app reads
/// it, checks the extension and imports it into the library.
class LocalFileProvider implements MediaSourceProvider {
  const LocalFileProvider();

  @override
  String get id => 'local_file';

  @override
  String get name => 'Local file';

  @override
  int get priority => 0;

  @override
  bool get supportsDownload => false;

  @override
  bool canHandle(Uri uri) => uri.scheme == 'file' || (!uri.hasScheme && File(uri.toString()).existsSync());

  @override
  Future<SourceAnalysis> analyze(String url) async {
    final String path = url.startsWith('file://') ? Uri.parse(url).toFilePath() : url;
    final File file = File(path);
    if (!file.existsSync()) {
      return SourceAnalysis(
        url: url,
        providerId: id,
        providerName: name,
        isSupported: false,
        isDownloadPermitted: false,
        messageKey: 'msg.importFailed',
      );
    }
    final String extension = Validators.extensionOf(path);
    final bool audio = AppConstants.supportedAudioContainers.contains(extension);
    final int length = file.lengthSync();
    return SourceAnalysis(
      url: url,
      providerId: id,
      providerName: name,
      isSupported: true,
      isDownloadPermitted: false,
      title: p.basenameWithoutExtension(path),
      author: p.dirname(path),
      formats: <MediaFormat>[
        MediaFormat(
          id: 'local',
          label: 'Local file',
          container: extension,
          sizeBytes: length,
          isAudioOnly: audio,
        ),
      ],
      kind: audio ? MediaKind.audio : MediaKind.video,
      detail: 'Already on this device.',
    );
  }
}
