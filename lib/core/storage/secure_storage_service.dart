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
/// Uses an in-memory write-through cache to avoid repeated Keychain/Keystore
/// platform channel IPC on every API and thumbnail request. Sensitive values
/// are never written to SQLite, SharedPreferences, or logs.
class SecureStorageService {
  SecureStorageService(this._store);

  final SecureKeyValueStore _store;
  final Map<String, String?> _memoryCache = {};

  static String _sessionKey(int serverId) => 'zdir5_session_$serverId';
  static String _csrfKey(int serverId) => 'zdir5_csrf_$serverId';
  static String _apiTokenKey(int serverId) => 'zdir5_api_token_$serverId';

  Future<String?> _readCached(String key) async {
    if (_memoryCache.containsKey(key)) {
      return _memoryCache[key];
    }
    final value = await _store.read(key);
    _memoryCache[key] = value;
    return value;
  }

  Future<void> _writeCached(String key, String value) async {
    await _store.write(key, value);
    _memoryCache[key] = value;
  }

  /// Reads the stored `zdir_session` cookie value for [serverId].
  Future<String?> readSessionCookie(int serverId) =>
      _readCached(_sessionKey(serverId));

  /// Persists the `zdir_session` cookie value for [serverId].
  Future<void> writeSessionCookie(int serverId, String cookieValue) =>
      _writeCached(_sessionKey(serverId), cookieValue);

  /// Reads the cached `X-CSRF-Token` for [serverId].
  Future<String?> readCsrfToken(int serverId) =>
      _readCached(_csrfKey(serverId));

  /// Persists the `X-CSRF-Token` for [serverId].
  Future<void> writeCsrfToken(int serverId, String csrfToken) =>
      _writeCached(_csrfKey(serverId), csrfToken);

  /// Reads the reserved Bearer API token for [serverId] (Phase 2 extension).
  Future<String?> readApiToken(int serverId) =>
      _readCached(_apiTokenKey(serverId));

  /// Persists a Bearer API token for [serverId] (Phase 2 extension).
  Future<void> writeApiToken(int serverId, String token) =>
      _writeCached(_apiTokenKey(serverId), token);

  /// Removes all sensitive credentials belonging to [serverId].
  Future<void> clearServerCredentials(int serverId) async {
    final sessionKey = _sessionKey(serverId);
    final csrfKey = _csrfKey(serverId);
    final apiTokenKey = _apiTokenKey(serverId);
    _memoryCache.remove(sessionKey);
    _memoryCache.remove(csrfKey);
    _memoryCache.remove(apiTokenKey);
    await Future.wait([
      _store.delete(sessionKey),
      _store.delete(csrfKey),
      _store.delete(apiTokenKey),
    ]);
  }
}
