/// Typed application exceptions mapped from API and auth layers.
class AppException implements Exception {
  const AppException({
    required this.message,
    this.code = 'UNKNOWN_ERROR',
    this.statusCode,
  });

  final String message;
  final String code;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401 || code == 'AUTHENTICATION_ERROR';

  @override
  String toString() => message;
}
