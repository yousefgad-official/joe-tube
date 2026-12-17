/// One place that answers "is this text Arabic?", so the same rule is not
/// re-written with a slightly different range on each screen.
class TextScript {
  const TextScript._();

  static final RegExp _arabic = RegExp(r'[\u0600-\u06FF]');

  static bool hasArabic(String value) => _arabic.hasMatch(value);
}
