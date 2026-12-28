/// Application-wide constants, layout breakpoints, and protocol defaults.
abstract final class AppConstants {
  /// Display name of the application.
  static const String appName = 'Zdir5';

  /// Responsive width threshold separating phone layout from tablet portrait.
  static const double phoneMaxWidth = 600.0;

  /// Responsive width threshold separating tablet portrait from landscape dual-pane.
  static const double tabletPortraitMaxWidth = 900.0;

  /// Zdir5 REST API v1 prefix.
  static const String apiV1Prefix = '/api/v1';

  /// Cookie name used by Zdir5 for authenticated admin/user sessions.
  static const String sessionCookieName = 'zdir_session';

  /// HttpOnly cookie name used by Zdir5 for the 30-minute unlocked Vault session.
  static const String vaultCookieName = 'zdir_vault_session';

  /// Header required on every state-changing request for cookie sessions.
  static const String csrfHeaderName = 'X-CSRF-Token';

  /// Stable product token prefix for the app's custom `User-Agent` header.
  ///
  /// The Zdir5 backend matches this prefix (case-insensitive) to identify the
  /// official mobile client and grant longer-lived sessions. Keep it in sync
  /// with the server contract before changing it.
  static const String userAgentPrefix = 'ZdirMobile/';

  /// Fallback `User-Agent` used before startup resolution or in unit tests.
  static const String fallbackUserAgent = '${userAgentPrefix}0 (unknown)';

  /// Maximum single-request multipart upload size (5 MiB). Larger files use chunked uploads.
  static const int singleUploadLimitBytes = 5 * 1024 * 1024;

  /// Default network connect timeout for JSON API requests.
  static const Duration connectTimeout = Duration(seconds: 10);

  /// Default network send timeout for JSON API request bodies.
  static const Duration sendTimeout = Duration(seconds: 30);

  /// Default network receive timeout for JSON API requests.
  static const Duration receiveTimeout = Duration(seconds: 30);

  /// Connect timeout for the lightweight server probe (`/auth/session`).
  static const Duration probeConnectTimeout = Duration(seconds: 5);

  /// Receive timeout for the lightweight server probe (`/auth/session`).
  static const Duration probeReceiveTimeout = Duration(seconds: 10);

  /// Receive timeout for recursive storage search, which may scan large trees.
  static const Duration searchReceiveTimeout = Duration(seconds: 60);

  /// Connect timeout for thumbnail requests.
  static const Duration thumbnailConnectTimeout = Duration(seconds: 10);

  /// Receive timeout for thumbnail requests; failures fall back to file badges.
  static const Duration thumbnailReceiveTimeout = Duration(seconds: 15);
}
