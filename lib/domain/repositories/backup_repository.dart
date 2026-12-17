class BackupResult {
  const BackupResult({required this.path, required this.bytes, required this.items, required this.playlists});

  final String path;
  final int bytes;
  final int items;
  final int playlists;
}

class RestoreResult {
  const RestoreResult({required this.items, required this.playlists, required this.settings});

  final int items;
  final int playlists;
  final int settings;
}

abstract class BackupRepository {
  Future<BackupResult> export();
  Future<RestoreResult> restore(String path);
}
