import 'dart:math';

/// Small unique id helper. Ids are time ordered so they sort sensibly.
class IdGenerator {
  const IdGenerator._();

  static final Random _random = Random.secure();

  static String next([String prefix = 'id']) {
    final int stamp = DateTime.now().microsecondsSinceEpoch;
    final String suffix = List<String>.generate(
      4,
      (_) => _random.nextInt(36).toRadixString(36),
    ).join();
    return '${prefix}_${stamp}_$suffix';
  }

  static String slug(String input) {
    final String cleaned = input
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) {
      return 'item';
    }
    return cleaned.length <= 80 ? cleaned : cleaned.substring(0, 80);
  }
}
