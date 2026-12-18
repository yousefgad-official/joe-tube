/// Turns a raw tool failure into a short sentence a person can act on.
///
/// The technical text is never thrown away: it goes to the details view, so the
/// screen says "the network is unreachable" instead of printing a stack trace.
class ErrorText {
  const ErrorText._();

  /// A short Arabic message for a yt-dlp or network failure.
  static String friendly(Object error) {
    final String raw = error.toString().toLowerCase();
    if (raw.contains('network is unreachable') || raw.contains('errno 101')) {
      return 'الشبكة مش متاحة دلوقتي. اتأكد من الاتصال وجرّب تاني.';
    }
    if (raw.contains('sign in to confirm') || raw.contains('bot')) {
      return 'يوتيوب رافض يشغّل الفيديو من الشبكة دي. تقدر تفتحه في يوتيوب.';
    }
    if (raw.contains('timed out') || raw.contains('timeout')) {
      return 'العملية خدت وقت طويل فوقفناها. جرّب تاني.';
    }
    if (raw.contains('unable to download') || raw.contains('http error 5')) {
      return 'السيرفر مش بيرد دلوقتي. جرّب تاني بعد شوية.';
    }
    if (raw.contains('no such file') || raw.contains('not found')) {
      return 'مش لاقي حاجة على الرابط ده.';
    }
    return 'حصلت مشكلة وأنا بجيب النتايج. جرّب تاني، ولو كررت ابعت التفاصيل.';
  }
}
