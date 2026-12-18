/// Escapes the characters SQLite's LIKE treats as wildcards, so a search for
/// `100%` finds titles containing "100%" instead of everything.
String escapeLike(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll('%', r'\%')
    .replaceAll('_', r'\_');
