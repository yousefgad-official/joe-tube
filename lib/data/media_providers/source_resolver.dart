import '../../core/utils/validators.dart';
import '../../domain/entities/source_analysis.dart';
import 'dash_provider.dart';
import 'direct_http_provider.dart';
import 'hls_provider.dart';
import 'local_file_provider.dart';
import 'media_source_provider.dart';
import 'ytdlp_provider.dart';
import 'youtube_provider.dart';
import '../../core/utils/hosts.dart';

/// Picks the provider for a link and runs it. Providers are ordered by
/// priority, so a YouTube link never falls through to the direct downloader.
class SourceResolver {
  SourceResolver({List<MediaSourceProvider>? providers})
      : _providers = List<MediaSourceProvider>.from(providers ??
            <MediaSourceProvider>[
              const LocalFileProvider(),
              const YoutubeProvider(),
              const YtdlpProvider(),
              const HlsProvider(),
              const DashProvider(),
              const DirectHttpProvider(),
            ])
          ..sort((MediaSourceProvider a, MediaSourceProvider b) => a.priority.compareTo(b.priority));

  final List<MediaSourceProvider> _providers;

  List<MediaSourceProvider> get providers => List<MediaSourceProvider>.unmodifiable(_providers);

  MediaSourceProvider? providerFor(String url) {
    final String trimmed = url.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null) {
      return null;
    }
    // Shared text can carry any scheme; only the ones we can actually open are
    // considered, so smb:// or javascript: never reach a provider.
    final String scheme = uri.scheme.toLowerCase();
    const Set<String> allowed = <String>{'http', 'https', 'file'};
    if (scheme.isNotEmpty && !allowed.contains(scheme)) {
      return null;
    }
    for (final MediaSourceProvider provider in _providers) {
      if (provider.canHandle(uri)) {
        return provider;
      }
    }
    return null;
  }

  Future<SourceAnalysis> analyze(String url) async {
    final String trimmed = url.trim();
    if (trimmed.isEmpty) {
      return SourceAnalysis.unsupported(trimmed, 'msg.required');
    }
    if (!Validators.hasScheme(trimmed) && !trimmed.startsWith('/')) {
      // A bare word is not a link.
      return SourceAnalysis.unsupported(trimmed, 'msg.invalidUrl');
    }
    final MediaSourceProvider? provider = providerFor(trimmed);
    if (provider == null) {
      final bool looksLikeUrl = Validators.hasScheme(trimmed);
      return SourceAnalysis.unsupported(trimmed, looksLikeUrl ? 'downloads.unsupportedSource' : 'msg.invalidUrl');
    }
    return provider.analyze(trimmed);
  }

  /// YouTube links are identified without any network call so the player can
  /// open them directly.
  bool isYoutubeLink(String url) {
    final Uri? uri = Uri.tryParse(url.trim());
    if (uri == null) {
      return false;
    }
    // One definition of "this is YouTube", shared with the provider itself.
    return const YoutubeProvider().canHandle(uri);
  }
}
