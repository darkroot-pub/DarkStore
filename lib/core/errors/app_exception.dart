sealed class AppException implements Exception {
  final String message;
  final Object? cause;

  const AppException(this.message, [this.cause]);

  @override
  String toString() => message;
}

class NetworkException extends AppException {
  const NetworkException([String message = 'Network error', Object? cause])
      : super(message, cause);
}

class AuthException extends AppException {
  const AuthException([String message = 'Authentication error', Object? cause])
      : super(message, cause);
}

class DataException extends AppException {
  const DataException([String message = 'Data error', Object? cause])
      : super(message, cause);
}

class DownloadException extends AppException {
  const DownloadException([String message = 'Download failed', Object? cause])
      : super(message, cause);
}

class PermissionException extends AppException {
  const PermissionException(
      [String message = 'Permission denied', Object? cause])
      : super(message, cause);
}
