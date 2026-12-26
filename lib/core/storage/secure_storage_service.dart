import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction over encrypted key-value storage to allow platform-backed
/// persistence in production and in-memory fakes in unit tests.
abstract interface class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Platform implementation backed by iOS Keychain and Android Keystore.
class PlatformSecureKeyValueStore implements SecureKeyValueStore {
  PlatformSecureKeyValueStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Stores sensitive server-scoped credentials (session cookies, CSRF tokens,
/// and reserved API tokens) strictly isolated by [serverId].
///
/// Sensitive values are never written to SQLite, SharedPreferences, or logs.
class SecureStorageService {
  SecureStorageService(this._store);

  final SecureKeyValueStore _store;

  static String _sessionKey(int serverId) => 'zdir5_session_$serverId';
  static String _csrfKey(int serverId) => 'zdir5_csrf_$serverId';
  static String _apiTokenKey(int serverId) => 'zdir5_api_token_$serverId';

  /// Reads the stored `zdir_session` cookie value for [serverId].
  Future<String?> readSessionCookie(int serverId) =>
      _store.read(_sessionKey(serverId));

  /// Persists the `zdir_session` cookie value for [serverId].
  Future<void> writeSessionCookie(int serverId, String cookieValue) =>
      _store.write(_sessionKey(serverId), cookieValue);

  /// Reads the cached `X-CSRF-Token` for [serverId].
  Future<String?> readCsrfToken(int serverId) =>
      _store.read(_csrfKey(serverId));

  /// Persists the `X-CSRF-Token` for [serverId].
  Future<void> writeCsrfToken(int serverId, String csrfToken) =>
      _store.write(_csrfKey(serverId), csrfToken);

  /// Reads the reserved Bearer API token for [serverId] (Phase 2 extension).
  Future<String?> readApiToken(int serverId) =>
      _store.read(_apiTokenKey(serverId));

  /// Persists a Bearer API token for [serverId] (Phase 2 extension).
  Future<void> writeApiToken(int serverId, String token) =>
      _store.write(_apiTokenKey(serverId), token);

  /// Removes all sensitive credentials belonging to [serverId].
  Future<void> clearServerCredentials(int serverId) async {
    await Future.wait([
      _store.delete(_sessionKey(serverId)),
      _store.delete(_csrfKey(serverId)),
      _store.delete(_apiTokenKey(serverId)),
    ]);
  }
}
