import 'dart:convert';
import 'dart:io';

/// Fetches the words of a song so the audio player can show them, the way the
/// reference app's music screen does.
///
/// lrclib.net is a free, key-less lyrics database. It answers with plain or
/// time-stamped lyrics; both are reduced to plain lines here, and a miss is
/// reported as "no lyrics" instead of an error, because a song without words is
/// normal and must not look broken.
class LyricsService {
  LyricsService({HttpClient Function()? clientFactory, this.endpoint = 'https://lrclib.net/api/get'})
      : _clientFactory = clientFactory ?? HttpClient.new;

  final HttpClient Function() _clientFactory;
  final String endpoint;

  Future<List<String>?> fetch({required String title, String? artist}) async {
    final String query = cleanTitle(title);
    if (query.isEmpty) {
      return null;
    }
    final HttpClient client = _clientFactory();
    // A lyrics lookup that hangs must not keep the player waiting.
    client.connectionTimeout = const Duration(seconds: 8);
    try {
      final Uri uri = Uri.parse(endpoint).replace(queryParameters: <String, String>{
        'track_name': query,
        if (artist != null && artist.trim().isNotEmpty) 'artist_name': artist.trim(),
      });
      final HttpClientRequest request = await client.getUrl(uri);
      request.headers.set('User-Agent', 'JoeTube');
      final HttpClientResponse response =
          await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        return null;
      }
      final String body =
          await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 10));
      return parseLyrics(jsonDecode(body));
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Pulls the lines out of the API's answer. Time stamps are dropped: this
  /// player shows the words, it does not karaoke them.
  static List<String>? parseLyrics(Object? json) {
    if (json is! Map<String, Object?>) {
      return null;
    }
    final Object? plain = json['plainLyrics'];
    if (plain is String && plain.trim().isNotEmpty) {
      return _lines(plain);
    }
    final Object? synced = json['syncedLyrics'];
    if (synced is String && synced.trim().isNotEmpty) {
      final List<String> lines = <String>[];
      for (final String raw in synced.split('\n')) {
        final String withoutStamp = raw.replaceFirst(RegExp(r'^\[[^\]]*\]\s*'), '').trim();
        if (withoutStamp.isNotEmpty) {
          lines.add(withoutStamp);
        }
      }
      return lines.isEmpty ? null : lines;
    }
    return null;
  }

  static List<String> _lines(String text) => text
      .split('\n')
      .map((String line) => line.trimRight())
      .where((String line) => line.trim().isNotEmpty)
      .toList(growable: false);

  /// Download titles carry the quality and the site noise: "(P3_160K)", "[Official Video]".
  static String cleanTitle(String title) {
    String out = title;
    out = out.replaceAll(RegExp(r'\(P3_[^)]*\)', caseSensitive: false), ' ');
    out = out.replaceAll(RegExp(r'\.(mp3|m4a|mp4|webm)\b', caseSensitive: false), ' ');
    out = out.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
    out = out.replaceAll(RegExp(r'\([^)]*(official|video|audio|lyrics|hd|4k)[^)]*\)', caseSensitive: false), ' ');
    out = out.replaceAll(RegExp(r'\s+'), ' ');
    return out.trim();
  }
}
