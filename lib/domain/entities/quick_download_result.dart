/// What one tap on a row's download button did.
enum QuickDownloadResult {
  /// The file is queued.
  started,

  /// The same link is already downloaded, so nothing was queued.
  alreadyDownloaded,

  /// The link could not be read, or the queue refused it.
  failed,

  /// The button was already working on this link.
  busy,
}
