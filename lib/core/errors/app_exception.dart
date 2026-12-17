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
  const DatabaseException(String message, {super.details}) : super('database', message);
}

class NetworkException extends AppException {
  const NetworkException(String message, {super.details}) : super('network', message);
}

class SourceNotSupportedException extends AppException {
  const SourceNotSupportedException(String message, {super.details}) : super('source_not_supported', message);
}

class DownloadNotPermittedException extends AppException {
  const DownloadNotPermittedException(String message, {super.details}) : super('download_not_permitted', message);
}

class StorageFullException extends AppException {
  const StorageFullException(String message, {super.details}) : super('storage_full', message);
}

class MediaValidationException extends AppException {
  const MediaValidationException(String message, {super.details}) : super('media_invalid', message);
}

class PermissionDeniedException extends AppException {
  const PermissionDeniedException(String message, {super.details}) : super('permission_denied', message);
}
