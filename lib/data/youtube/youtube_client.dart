import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/media_item.dart';

/// YouTube search through the official Data API v3.
///
/// The key belongs to the user and is kept in the platform secure store. There
/// is no fallback scraping: without a key the app says so and searches only the
/// local library.
class YoutubeClient {
  YoutubeClient({FlutterSecureStorage? storage, HttpClient Function()? clientFactory})
      : _storage = storage ?? const FlutterSecureStorage(),
        _clientFactory = clientFactory ??
            (() => HttpClient()..connectionTimeout = const Duration(seconds: 15));

  static const String _keyName = 'youtube_api_key';

  final FlutterSecureStorage _storage;
  final HttpClient Function() _clientFactory;

  Future<String?> readApiKey() async {
    try {
      return await _storage.read(key: _keyName);
    } catch (error) {
      AppLogger.instance.warning('Secure storage unavailable', error);
      return null;
    }
  }

  Future<bool> saveApiKey(String key) async {
    final String trimmed = key.trim();
    if (trimmed.isEmpty) {
      try {
        await _storage.delete(key: _keyName);
        return true;
      } catch (error) {
        AppLogger.instance.warning('Could not clear the API key', error);
        return false;
      }
    }
    try {
      await _storage.write(key: _keyName, value: trimmed);
      return true;
    } catch (error) {
      AppLogger.instance.warning('Could not save the API key', error);
      return false;
    }
  }

  Future<bool> hasApiKey() async {
    final String? key = await readApiKey();
    return key != null && key.isNotEmpty;
  }

  Future<List<MediaItem>> search(String query, {int limit = 25}) async {
    final String? key = await readApiKey();
    if (key == null || key.isEmpty) {
      throw const YoutubeKeyMissingException();
    }
    final Uri uri = Uri.parse('${AppConstants.youtubeApiBase}/search').replace(queryParameters: <String, String>{
      'part': 'snippet',
      'type': 'video',
      'maxResults': '$limit',
      'q': query,
      'key': key,
    });
    final HttpClient client = _clientFactory();
    try {
      final HttpClientResponse response = await (await client.getUrl(uri)).close();
      final String body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw YoutubeApiException('HTTP ${response.statusCode}');
      }
      final Map<String, Object?> decoded = jsonDecode(body) as Map<String, Object?>;
      final List<Object?> items = (decoded['items'] as List<Object?>?) ?? <Object?>[];
      return items.whereType<Map<String, Object?>>().map(_toMediaItem).toList(growable: false);
    } finally {
      client.close(force: true);
    }
  }

  MediaItem _toMediaItem(Map<String, Object?> json) {
    final Map<String, Object?> id = (json['id'] as Map<String, Object?>?) ?? <String, Object?>{};
    final Map<String, Object?> snippet = (json['snippet'] as Map<String, Object?>?) ?? <String, Object?>{};
    final Map<String, Object?> thumbs =
        (snippet['thumbnails'] as Map<String, Object?>?) ?? <String, Object?>{};
    final Map<String, Object?> medium = (thumbs['medium'] as Map<String, Object?>?) ?? <String, Object?>{};
    final String videoId = (id['videoId'] as String?) ?? '';
    return MediaItem(
      id: 'yt_$videoId',
      title: (snippet['title'] as String?) ?? 'YouTube video',
      kind: MediaKind.video,
      sourceType: MediaSourceType.youtube,
      sourceId: videoId,
      author: (snippet['channelTitle'] as String?),
      description: (snippet['description'] as String?),
      thumbnailUrl: medium['url'] as String?,
      publishedAt: DateTime.tryParse((snippet['publishedAt'] as String?) ?? ''),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isDownloadable: false,
    );
  }
}

class YoutubeKeyMissingException implements Exception {
  const YoutubeKeyMissingException();

  String get message => 'A YouTube Data API key is required for YouTube search.';
}

class YoutubeApiException implements Exception {
  const YoutubeApiException(this.message);

  final String message;
}
