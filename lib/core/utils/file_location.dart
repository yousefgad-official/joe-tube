import 'package:path/path.dart' as p;

/// What the "where is the file" dialog shows.
///
/// The published copy leads, because a path inside the app's own folder is
/// invisible to the phone's file manager: leading with it sent people looking
/// in a place they cannot open. When there is no published copy - an Android
/// older than 10, or a copy that failed - the dialog says so, instead of
/// leaving the user hunting for a file the file manager will never show.
class FileLocation {
  const FileLocation._();

  static ({String primary, String? secondary, String? noteKey}) describe({
    required String? publicPath,
    required String? localPath,
    required bool android,
  }) {
    final String local = localPath == null ? '' : p.normalize(localPath);
    final String published = (publicPath ?? '').trim();
    if (published.isNotEmpty) {
      return (
        primary: published,
        secondary: local.isEmpty ? null : local,
        noteKey: null,
      );
    }
    return (
      primary: local,
      secondary: null,
      noteKey: android ? 'downloads.privateFolderNote' : null,
    );
  }
}
