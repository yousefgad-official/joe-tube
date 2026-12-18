/// Turns a raw tool failure into a short sentence a person can act on.
///
/// The technical text is never thrown away: it goes to the details view, so the
/// screen says "the network is unreachable" instead of printing a stack trace.
class ErrorText {
  const ErrorText._();

  /// Maps a code the data layer stores into a sentence, and leaves anything
  /// that is already a sentence alone.
  static String code(String raw) {
    switch (raw) {
      case 'wifi_waiting':
        return 'مستني شبكة واي فاي';
      case 'wifi_unknown':
        return 'مش قادر أتأكد من نوع الشبكة، هستنى واي فاي';
      default:
        return raw;
    }
  }

  /// A short Arabic message for a yt-dlp or network failure.
  static String friendly(Object error) {
    final String raw = error.toString().toLowerCase();
    if (raw == 'wifi_waiting') {
      return 'مستني شبكة واي فاي';
    }
    if (raw == 'wifi_unknown') {
      return 'مش قادر أتأكد من نوع الشبكة، هستنى واي فاي';
    }
    if (raw.contains('network is unreachable') || raw.contains('errno 101')) {
      return 'الشبكة مش متاحة دلوقتي. اتأكد من الاتصال وجرّب تاني.';
    }
    // Only the real phrase: "bot" alone also matches words like "both" and
    // "robot", which would tell people to sign in for no reason.
    if (raw.contains('sign in to confirm') || raw.contains('not a bot')) {
      return 'يوتيوب طلب تسجيل دخول قبل التنزيل. افتح يوتيوب من المتصفح اللي جوّه التطبيق وسجّل دخول مرة واحدة، وبعدها التنزيل هيشتغل عادي.';
    }
    if (raw.contains('empty media response') ||
        raw.contains('cookies') ||
        raw.contains('login required') ||
        raw.contains('log in') ||
        raw.contains('private')) {
      return 'الموقع ده محتاج تسجيل دخول عشان ينزّل المنشور، وجو تيوب مش بيستخدم حسابك. المنشورات العامة بس اللي بتنزل.';
    }
    if (raw.contains('unexpected response from webpage') ||
        raw.contains('unable to extract webpage') ||
        raw.contains('http error 403')) {
      return 'الموقع رفض الطلب من الشبكة دي. جرّب تاني بعد شوية، أو على شبكة تانية.';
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
