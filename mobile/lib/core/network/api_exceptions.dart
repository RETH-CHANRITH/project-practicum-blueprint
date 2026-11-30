/// Typed network and API exceptions for JobMatch mobile client.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final dynamic details;

  ApiException(this.message, {this.statusCode, this.details});

  @override
  String toString() => 'ApiException: $message (Status: $statusCode)';
}

/// Thrown when connection fails, times out, or host is unreachable.
class NetworkException extends ApiException {
  NetworkException(super.message, {super.details})
      : super(statusCode: null);
}

/// Thrown on 401 Unauthorized responses.
class UnauthorizedException extends ApiException {
  UnauthorizedException({String message = 'Session expired. Please log in again.'})
      : super(message, statusCode: 401);
}

/// Thrown on 403 Forbidden responses.
class ForbiddenException extends ApiException {
  ForbiddenException({String message = 'Access denied.'})
      : super(message, statusCode: 403);
}

/// Thrown on 404 Not Found responses.
class NotFoundException extends ApiException {
  NotFoundException({String message = 'The requested resource was not found.'})
      : super(message, statusCode: 404);
}

/// Thrown on 422 Unprocessable Entity or validation errors.
class ValidationException extends ApiException {
  ValidationException(super.message, {super.details})
      : super(statusCode: 422);
}

/// Thrown on 5xx Server errors.
class ServerException extends ApiException {
  ServerException({String message = 'Server error. Please try again later.'})
      : super(message, statusCode: 500);
}
