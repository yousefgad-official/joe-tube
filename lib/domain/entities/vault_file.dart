import 'package:path/path.dart' as p;

/// One file the user locked in the vault.
class VaultFile {
  const VaultFile({
    required this.id,
    required this.title,
    required this.filePath,
    required this.isAudio,
    required this.sizeBytes,
    required this.addedAt,
    this.originalPath,
  });

  final String id;
  final String title;
  final String filePath;
  final bool isAudio;
  final int sizeBytes;
  final DateTime addedAt;

  /// Where the file lived before it was moved into the vault.
  final String? originalPath;

  String get extension => p.extension(filePath).replaceFirst('.', '').toLowerCase();

  bool get isImage => const <String>['jpg', 'jpeg', 'png', 'webp', 'gif'].contains(extension);

  Map<String, Object?> toRow() => <String, Object?>{
        'id': id,
        'title': title,
        'file_path': filePath,
        'is_audio': isAudio ? 1 : 0,
        'size_bytes': sizeBytes,
        'added_at': addedAt.toIso8601String(),
        'original_path': originalPath,
      };

  static VaultFile fromRow(Map<String, Object?> row) => VaultFile(
        id: '${row['id']}',
        title: '${row['title']}',
        filePath: '${row['file_path']}',
        isAudio: (row['is_audio'] as int? ?? 0) == 1,
        sizeBytes: row['size_bytes'] as int? ?? 0,
        addedAt: DateTime.tryParse('${row['added_at']}') ?? DateTime.now(),
        originalPath: row['original_path'] as String?,
      );
}
