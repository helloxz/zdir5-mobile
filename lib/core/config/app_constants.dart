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

  /// Maximum single-request multipart upload size (5 MiB). Larger files use chunked uploads.
  static const int singleUploadLimitBytes = 5 * 1024 * 1024;

  /// Default network connect timeout.
  static const Duration connectTimeout = Duration(seconds: 15);

  /// Default network receive timeout.
  static const Duration receiveTimeout = Duration(seconds: 30);
}
