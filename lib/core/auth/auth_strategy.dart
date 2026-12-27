import 'dart:io';

import 'package:dio/dio.dart';

import '../config/app_constants.dart';
import '../storage/secure_storage_service.dart';

/// Strategy abstraction for attaching authentication credentials to Zdir5 API
/// requests and capturing refreshed session state from responses.
///
/// Phase 1 uses [SessionCookieAuthStrategy]. [BearerTokenAuthStrategy] is
/// reserved so Phase 2 can enable API token sign-in without rewriting API clients.
abstract interface class AuthStrategy {
  /// Attaches authentication headers or cookies to an outgoing [options].
  Future<void> applyAuth(RequestOptions options);

  /// Inspects incoming [response] headers (e.g. `Set-Cookie`) to keep stored
  /// session credentials synchronized.
  Future<void> handleResponse(Response<dynamic> response);

  /// Updates the cached CSRF token if this strategy relies on CSRF protection.
  Future<void> updateCsrfToken(String? csrfToken);

  /// Clears all locally persisted credentials managed by this strategy.
  Future<void> clear();
}

/// Unauthenticated strategy used for pre-login server probing.
class NoOpAuthStrategy implements AuthStrategy {
  const NoOpAuthStrategy();

  @override
  Future<void> applyAuth(RequestOptions options) async {}

  @override
  Future<void> handleResponse(Response<dynamic> response) async {}

  @override
  Future<void> updateCsrfToken(String? csrfToken) async {}

  @override
  Future<void> clear() async {}
}

/// Cookie-based authentication strategy implementing Zdir5's `zdir_session`
/// HttpOnly cookie + `X-CSRF-Token` protocol.
///
/// Credentials are stored strictly in encrypted platform storage via
/// [SecureStorageService], isolated per [serverId].
class SessionCookieAuthStrategy implements AuthStrategy {
  SessionCookieAuthStrategy({
    required this.serverId,
    required this._secureStorage,
  });

  final int serverId;
  final SecureStorageService _secureStorage;

  String? _cachedCookie;
  String? _cachedCsrf;
  bool _loaded = false;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _cachedCookie = await _secureStorage.readSessionCookie(serverId);
    _cachedCsrf = await _secureStorage.readCsrfToken(serverId);
    _loaded = true;
  }

  static bool _isStateChangingMethod(String method) {
    final upper = method.toUpperCase();
    return upper != 'GET' && upper != 'HEAD' && upper != 'OPTIONS';
  }

  @override
  Future<void> applyAuth(RequestOptions options) async {
    await _ensureLoaded();
    final cookies = <String>[];
    if (_cachedCookie != null && _cachedCookie!.isNotEmpty) {
      cookies.add('${AppConstants.sessionCookieName}=$_cachedCookie');
    }
    // Only attach the independent vault session cookie to `/vault*` requests.
    if (options.path.startsWith('/vault')) {
      final vaultCookie = await _secureStorage.readVaultCookie(serverId);
      if (vaultCookie != null && vaultCookie.isNotEmpty) {
        cookies.add('${AppConstants.vaultCookieName}=$vaultCookie');
      }
    }
    if (cookies.isNotEmpty) {
      options.headers[HttpHeaders.cookieHeader] = cookies.join('; ');
    }
    if (_isStateChangingMethod(options.method) &&
        _cachedCsrf != null &&
        _cachedCsrf!.isNotEmpty) {
      options.headers[AppConstants.csrfHeaderName] = _cachedCsrf;
    }
  }

  @override
  Future<void> handleResponse(Response<dynamic> response) async {
    final setCookies = response.headers[HttpHeaders.setCookieHeader];
    if (setCookies == null || setCookies.isEmpty) return;

    for (final rawHeader in setCookies) {
      try {
        final cookie = Cookie.fromSetCookieValue(rawHeader);
        final isCleared = cookie.value.isEmpty ||
            (cookie.maxAge != null && cookie.maxAge! <= 0);

        if (cookie.name == AppConstants.sessionCookieName) {
          if (isCleared) {
            _cachedCookie = null;
            _cachedCsrf = null;
            _loaded = true;
            await _secureStorage.clearServerCredentials(serverId);
          } else {
            _cachedCookie = cookie.value;
            _loaded = true;
            await _secureStorage.writeSessionCookie(serverId, cookie.value);
          }
        } else if (cookie.name == AppConstants.vaultCookieName) {
          if (isCleared) {
            await _secureStorage.clearVaultCookie(serverId);
          } else {
            await _secureStorage.writeVaultCookie(serverId, cookie.value);
          }
        }
      } catch (_) {
        // Ignore malformed Set-Cookie headers safely.
      }
    }
  }

  @override
  Future<void> updateCsrfToken(String? csrfToken) async {
    if (csrfToken == null || csrfToken.isEmpty) return;
    _cachedCsrf = csrfToken;
    _loaded = true;
    await _secureStorage.writeCsrfToken(serverId, csrfToken);
  }

  @override
  Future<void> clear() async {
    _cachedCookie = null;
    _cachedCsrf = null;
    _loaded = true;
    await _secureStorage.clearServerCredentials(serverId);
  }
}

/// Reserved Phase 2 authentication strategy for Bearer API tokens.
///
/// Mirrors Zdir5's `requireAPIAuth` contract: sends `Authorization: Bearer`
/// without cookies or CSRF headers.
class BearerTokenAuthStrategy implements AuthStrategy {
  BearerTokenAuthStrategy({
    required this.serverId,
    required this._secureStorage,
  });

  final int serverId;
  final SecureStorageService _secureStorage;

  String? _cachedToken;
  bool _loaded = false;

  @override
  Future<void> applyAuth(RequestOptions options) async {
    if (!_loaded) {
      _cachedToken = await _secureStorage.readApiToken(serverId);
      _loaded = true;
    }
    if (_cachedToken != null && _cachedToken!.isNotEmpty) {
      options.headers[HttpHeaders.authorizationHeader] =
          'Bearer $_cachedToken';
    }
  }

  @override
  Future<void> handleResponse(Response<dynamic> response) async {}

  @override
  Future<void> updateCsrfToken(String? csrfToken) async {}

  @override
  Future<void> clear() async {
    _cachedToken = null;
    _loaded = true;
    await _secureStorage.clearServerCredentials(serverId);
  }
}
