import '../../../core/database/app_database.dart';
import '../../../core/network/zdir_api_client.dart';

/// Regular user's personal WebDAV configuration returned by `/account/webdav`.
class AccountWebDavInfo {
  const AccountWebDavInfo({
    required this.username,
    required this.webdavEnabled,
    required this.webdavPassword,
  });

  final String username;
  final bool webdavEnabled;
  final String webdavPassword;

  /// Resolves the WebDAV endpoint URL (`<baseUrl>/dav`) for [serverBaseUrl].
  static String endpointUrl(String serverBaseUrl) {
    var base = serverBaseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    return '$base/dav';
  }

  factory AccountWebDavInfo.fromJson(Map<String, dynamic> json) {
    return AccountWebDavInfo(
      username: json['username'] as String? ?? '',
      webdavEnabled: json['webdav_enabled'] == true,
      webdavPassword: json['webdav_password'] as String? ?? '',
    );
  }
}

/// Repository for regular user self-service account endpoints (`/api/v1/account/*`).
///
/// Must only be invoked for regular user sessions (`role == 'user'`).
class AccountRepository {
  AccountRepository({
    required this._clientFactory,
    this._onUnauthorized,
  });

  final ZdirApiClientFactory _clientFactory;
  final void Function(int serverId)? _onUnauthorized;

  ZdirApiClient _clientFor(Server server) {
    return _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
      onUnauthorized: _onUnauthorized == null
          ? null
          : () => _onUnauthorized(server.id),
    );
  }

  /// Fetches the authenticated regular user's personal WebDAV configuration.
  Future<AccountWebDavInfo> fetchWebDav(Server server) async {
    final client = _clientFor(server);
    return client.getJson(
      '/account/webdav',
      parseData: (raw) =>
          AccountWebDavInfo.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Updates the regular user's WebDAV enable state or dedicated password.
  ///
  /// When [generate] is `true`, enables WebDAV and asks the server to generate
  /// a fresh cryptographically random password.
  Future<AccountWebDavInfo> updateWebDav({
    required Server server,
    required bool webdavEnabled,
    String? webdavPassword,
    bool generate = false,
  }) async {
    final client = _clientFor(server);
    final body = generate
        ? const <String, dynamic>{
            'webdav_enabled': true,
            'generate': true,
          }
        : <String, dynamic>{
            'webdav_enabled': webdavEnabled,
            if (webdavPassword != null && webdavPassword.isNotEmpty)
              'webdav_password': webdavPassword,
          };
    return client.patchJson(
      '/account/webdav',
      body: body,
      parseData: (raw) =>
          AccountWebDavInfo.fromJson(raw as Map<String, dynamic>),
    );
  }
}
