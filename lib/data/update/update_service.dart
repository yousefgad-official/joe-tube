import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/constants/app_constants.dart';

/// One published release of the app.
class AppRelease {
  const AppRelease({
    required this.tag,
    required this.version,
    required this.apkUrl,
    required this.apkName,
    required this.sizeBytes,
    this.sha256Url,
    this.notes = '',
  });

  final String tag;
  final String version;
  final String apkUrl;
  final String apkName;
  final int sizeBytes;
  final String? sha256Url;
  final String notes;
}

/// What the last check found.
class UpdateCheck {
  const UpdateCheck({this.release, this.error});

  final AppRelease? release;
  final String? error;

  bool get hasError => error != null;

  bool get hasUpdate => release != null;
}

/// Checks GitHub for a newer release, downloads the APK and proves it is the
/// file the release published before offering to install it.
class UpdateService {
  UpdateService({
    this.repository = 'yousefgad-official/joe-tube',
    HttpClient Function()? clientFactory,
  }) : _clientFactory = clientFactory ?? HttpClient.new;

  final String repository;
  final HttpClient Function() _clientFactory;

  static const String _apiBase = 'https://api.github.com/repos';

  /// The newest published release, or an error. Never throws: a failed check is
  /// not allowed to break the screen that asked for it.
  Future<UpdateCheck> check({String? currentVersion}) async {
    final String running = currentVersion ?? AppConstants.version;
    final HttpClient client = _clientFactory();
    try {
      client.connectionTimeout = const Duration(seconds: 10);
      final HttpClientRequest request =
          await client.getUrl(Uri.parse('$_apiBase/$repository/releases/latest'));
      request.headers.set('Accept', 'application/vnd.github+json');
      request.headers.set('User-Agent', 'JoeTube');
      final HttpClientResponse response = await request.close();
      if (response.statusCode != 200) {
        return UpdateCheck(error: 'HTTP ${response.statusCode}');
      }
      final String body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      final AppRelease? release = parseRelease(jsonDecode(body));
      if (release == null) {
        return const UpdateCheck(error: 'no apk in the release');
      }
      if (!isNewer(running, release.version)) {
        return const UpdateCheck();
      }
      return UpdateCheck(release: release);
    } catch (error) {
      return UpdateCheck(error: '$error');
    } finally {
      client.close(force: true);
    }
  }

  /// Reads the release JSON into the fields the installer needs.
  static AppRelease? parseRelease(Object? json) {
    if (json is! Map<String, Object?>) {
      return null;
    }
    final Object? assets = json['assets'];
    if (assets is! List<Object?>) {
      return null;
    }
    Map<String, Object?>? apk;
    Map<String, Object?>? sum;
    for (final Object? entry in assets) {
      if (entry is! Map<String, Object?>) {
        continue;
      }
      final String name = '${entry['name']}';
      if (name.endsWith('.apk')) {
        apk = entry;
      } else if (name.endsWith('.apk.sha256')) {
        sum = entry;
      }
    }
    if (apk == null) {
      return null;
    }
    final String tag = '${json['tag_name'] ?? ''}';
    return AppRelease(
      tag: tag,
      version: normaliseVersion(tag),
      apkUrl: '${apk['browser_download_url']}',
      apkName: '${apk['name']}',
      sizeBytes: apk['size'] is int ? apk['size']! as int : 0,
      sha256Url: sum == null ? null : '${sum['browser_download_url']}',
      notes: '${json['body'] ?? ''}',
    );
  }

  /// A release is installable only when it ships its own checksum file: without
  /// it nothing proves the download is the build that was published.
  static bool isInstallable(AppRelease release) => release.sha256Url != null;

  /// Downloads the APK to the cache and verifies it against the release's own
  /// sha256 file. A mismatch deletes the file instead of installing it.
  Future<File?> download(AppRelease release, {void Function(double progress)? onProgress}) async {
    if (!isInstallable(release)) {
      return null;
    }
    final Directory dir = await getTemporaryDirectory();
    final File target = File(p.join(dir.path, release.apkName));
    final HttpClient client = _clientFactory();
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse(release.apkUrl));
      request.headers.set('User-Agent', 'JoeTube');
      final HttpClientResponse response = await request.close();
      if (response.statusCode != 200) {
        return null;
      }
      final int total = response.contentLength > 0 ? response.contentLength : release.sizeBytes;
      final IOSink sink = target.openWrite();
      int received = 0;
      DateTime lastReport = DateTime.fromMillisecondsSinceEpoch(0);
      await for (final List<int> chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0 && onProgress != null) {
          // One rebuild per chunk made the update screen stutter through a
          // 180 MB file; four reports a second is smooth and still live.
          final DateTime now = DateTime.now();
          if (now.difference(lastReport).inMilliseconds >= 250) {
            lastReport = now;
            onProgress((received / total).clamp(0.0, 1.0));
          }
        }
      }
      if (total > 0 && onProgress != null) {
        onProgress(1);
      }
      await sink.flush();
      await sink.close();

      // No checksum in the release means nothing proves this file is the one
      // that was built: it is never installed, and the screen says so.
      if (release.sha256Url == null) {
        await target.delete();
        return null;
      }
      final String? expected = await _fetchText(client, release.sha256Url!);
      final String actual = await sha256OfFile(target);
      if (expected == null || !expected.trim().toLowerCase().startsWith(actual)) {
        await target.delete();
        return null;
      }
      return target;
    } catch (_) {
      if (await target.exists()) {
        await target.delete();
      }
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> _fetchText(HttpClient client, String url) async {
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse(url));
      request.headers.set('User-Agent', 'JoeTube');
      final HttpClientResponse response = await request.close();
      if (response.statusCode != 200) {
        return null;
      }
      return await response.transform(utf8.decoder).join();
    } catch (_) {
      return null;
    }
  }

  static Future<String> sha256OfFile(File file) async {
    final Digest digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// "v2.8.0" and "2.8.0" are the same version.
  static String normaliseVersion(String tag) => tag.trim().replaceFirst(RegExp('^[vV]'), '');

  /// True when [candidate] is a later version than [current], comparing the
  /// numeric parts so 2.10.0 beats 2.9.0 (a string compare would get that wrong).
  static bool isNewer(String current, String candidate) {
    final List<int> a = _parts(current);
    final List<int> b = _parts(candidate);
    final int length = a.length > b.length ? a.length : b.length;
    for (int i = 0; i < length; i++) {
      final int left = i < a.length ? a[i] : 0;
      final int right = i < b.length ? b[i] : 0;
      if (right != left) {
        return right > left;
      }
    }
    return false;
  }

  static List<int> _parts(String version) {
    final String cleaned = normaliseVersion(version.split('+').first);
    return cleaned
        .split('.')
        .map((String part) => int.tryParse(part.replaceAll(RegExp('[^0-9]'), '')) ?? 0)
        .toList(growable: false);
  }
}
