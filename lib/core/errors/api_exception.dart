/// Structured error thrown by the Zdir5 API client.
///
/// Carries the backend i18n message key ([errorKey]) so UI layers can render
/// accurate localized feedback without coupling to hardcoded server strings.
class ApiException implements Exception {
  const ApiException({
    required this.errorKey,
    this.statusCode,
    this.retryAfterSeconds,
  });

  /// Backend `msg` i18n key (e.g. `auth.invalid_credentials`) or client key
  /// (e.g. `ui.errors.network`).
  final String errorKey;

  /// HTTP status code if a server response was received.
  final int? statusCode;

  /// Optional wait time parsed from the `Retry-After` response header on 429s.
  final int? retryAfterSeconds;

  bool get isUnauthorized =>
      statusCode == 401 || errorKey == 'auth.unauthenticated';

  bool get isCaptchaInvalid => errorKey == 'auth.captcha_invalid';

  bool get isNotInitialized =>
      statusCode == 428 || errorKey == 'system.not_initialized';

  bool get isRateLimited =>
      statusCode == 429 || errorKey == 'auth.rate_limited';

  @override
  String toString() =>
      'ApiException(errorKey: $errorKey, statusCode: $statusCode, retryAfter: $retryAfterSeconds)';
}
