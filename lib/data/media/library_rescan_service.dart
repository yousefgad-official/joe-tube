import 'dart:io';

import '../../core/utils/logger.dart';
import 'media_import_service.dart';

/// What one walk of the folders found.
class RescanResult {
  const RescanResult({required this.found, required this.imported});

  /// Files with a supported extension on disk.
  final int found;

  /// Files that were not in the database and are now.
  final int imported;

  bool get added => imported > 0;
}

/// Finds files on the phone that the database does not know about.
///
/// A reinstall - and any install over a build signed with a different key -
/// clears the app's data and leaves the downloaded files where they are. The
/// library then reads zero while a gigabyte of video sits in the folder, which
/// looks like a broken app rather than a lost index. This walks the folders the
/// app itself writes to and imports what is missing. It only ever adds: no file
/// and no row is deleted.
class LibraryRescanService {
  LibraryRescanService({
    required Future<Directory> Function() downloadRoot,
    required MediaImportService importService,
    List<String> extraRoots = const <String>[],
  })  : _downloadRoot = downloadRoot,
        _importService = importService,
        _extraRoots = extraRoots;

  final Future<Directory> Function() _downloadRoot;
  final MediaImportService _importService;
  final List<String> _extraRoots;

  /// The app copies each finished download into a shared folder so other apps
  /// can see it; after a reinstall that copy is the only one left on Android 10
  /// and above. Only the app's own folders are listed - not every video on the
  /// phone.
  static List<String> defaultExtraRoots() => <String>[
        '/storage/emulated/0/Download/JoeTube',
        '/storage/emulated/0/Movies/JoeTube',
      ];

  Future<RescanResult> scan() async {
    final Set<String> files = <String>{};
    for (final String root in await _roots()) {
      try {
        final Directory directory = Directory(root);
        if (!directory.existsSync()) {
          continue;
        }
        await for (final FileSystemEntity entity
            in directory.list(recursive: true, followLinks: false)) {
          if (entity is File && MediaImportService.isSupported(entity.path)) {
            files.add(entity.path);
          }
        }
      } catch (error) {
        // A folder the phone will not let the app read is not a failure of the
        // scan: the other roots still get walked.
        AppLogger.instance.warning('Rescan skipped $root', error);
      }
    }
    final List<String> paths = files.toList(growable: false);
    final int imported = (await _importService.importPaths(paths)).length;
    AppLogger.instance.info('RESCAN found=${paths.length} imported=$imported');
    return RescanResult(found: paths.length, imported: imported);
  }

  Future<List<String>> _roots() async {
    final List<String> roots = <String>[];
    try {
      roots.add((await _downloadRoot()).path);
    } catch (error) {
      AppLogger.instance.warning('Rescan could not resolve the download folder', error);
    }
    roots.addAll(_extraRoots);
    return roots;
  }
}
