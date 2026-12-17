class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    this.description,
    this.isSmart = false,
    this.smartQuery,
    this.createdAt,
    this.updatedAt,
    this.itemCount = 0,
  });

  final String id;
  final String name;
  final String? description;
  final bool isSmart;
  final String? smartQuery;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int itemCount;

  Playlist copyWith({String? name, String? description, bool? isSmart, String? smartQuery, int? itemCount}) {
    return Playlist(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      isSmart: isSmart ?? this.isSmart,
      smartQuery: smartQuery ?? this.smartQuery,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      itemCount: itemCount ?? this.itemCount,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'description': description,
        'isSmart': isSmart ? 1 : 0,
        'smartQuery': smartQuery,
        'createdAt': createdAt?.toIso8601String(),
        'updatedAt': updatedAt?.toIso8601String(),
        'itemCount': itemCount,
      };

  factory Playlist.fromJson(Map<String, Object?> json) => Playlist(
        id: json['id']! as String,
        name: (json['name'] as String?) ?? '',
        description: json['description'] as String?,
        isSmart: (json['isSmart'] as num?) == 1,
        smartQuery: json['smartQuery'] as String?,
        createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
        updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
        itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
      );
}

class PlaylistItem {
  const PlaylistItem({
    required this.id,
    required this.playlistId,
    required this.mediaId,
    required this.position,
    this.addedAt,
  });

  final String id;
  final String playlistId;
  final String mediaId;
  final int position;
  final DateTime? addedAt;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'playlistId': playlistId,
        'mediaId': mediaId,
        'position': position,
        'addedAt': addedAt?.toIso8601String(),
      };
}
