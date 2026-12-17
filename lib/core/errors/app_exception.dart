/// Base class for failures the UI can explain to the user.
class AppException implements Exception {
  const AppException(this.code, this.message, {this.details});

  final String code;
  final String message;
  final String? details;

  @override
  String toString() => 'AppException($code): $message';
}

class DatabaseException extends AppException {
  const DatabaseException(String message, {String? details})
      : super('database', message, details: details);
}

class NetworkException extends AppException {
  const NetworkException(String message, {String? details})
      : super('network', message, details: details);
}

class SourceNotSupportedException extends AppException {
  const SourceNotSupportedException(String message, {String? details})
      : super('source_not_supported', message, details: details);
}

class DownloadNotPermittedException extends AppException {
  const DownloadNotPermittedException(String message, {String? details})
      : super('download_not_permitted', message, details: details);
}

class StorageFullException extends AppException {
  const StorageFullException(String message, {String? details})
      : super('storage_full', message, details: details);
}

class MediaValidationException extends AppException {
  const MediaValidationException(String message, {String? details})
      : super('media_invalid', message, details: details);
}

class PermissionDeniedException extends AppException {
  const PermissionDeniedException(String message, {String? details})
      : super('permission_denied', message, details: details);
}
