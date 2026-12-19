/// Which sentence an empty list deserves.
///
/// "Nothing here yet" is a lie when the list is empty because the content
/// filter dropped everything: the search worked, the results were refused.
String emptyFeedMessageKey({required bool filteredOut, required bool searching}) {
  if (filteredOut) {
    return searching ? 'search.filteredEmpty' : 'home.filteredEmpty';
  }
  return 'common.empty';
}
