import '../../domain/entities/source_analysis.dart';

/// A source Joe Tube can inspect and, when the source allows it, download.
///
/// A provider reports only formats it can actually see in the response; it
/// never invents qualities and never bypasses protection.
abstract class MediaSourceProvider {
  String get id;

  String get name;

  /// Lower runs first. Used to resolve overlapping matchers.
  int get priority;

  bool canHandle(Uri uri);

  /// Inspects the link and returns what is really available.
  Future<SourceAnalysis> analyze(String url);

  bool get supportsDownload;
}
