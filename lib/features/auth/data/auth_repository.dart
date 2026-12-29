import 'package:dio/dio.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../shared/models/auth_models.dart';

/// Repository coordinating Zdir5 authentication APIs, credential persistence,
/// and non-sensitive server session metadata updates.
class AuthRepository {
  AuthRepository({
    required this._clientFactory,
    required this._database,
    required this._secureStorage,
  });

  final ZdirApiClientFactory _clientFactory;
  final AppDatabase _database;
  final SecureStorageService _secureStorage;

  /// Probes whether [baseUrl] is a reachable Zdir5 instance and whether initial
  /// setup has been completed.
  ///
  /// Uses shorter connect/receive timeouts than regular API calls so the
  /// interactive "test connection" action fails fast on unreachable servers.
  Future<SessionPayload> probeServer(String baseUrl) async {
    final client = _clientFactory.createProbeClient(baseUrl);
    return client.getJson(
      '/auth/session',
      options: Options(
        connectTimeout: AppConstants.probeConnectTimeout,
        receiveTimeout: AppConstants.probeReceiveTimeout,
      ),
      parseData: (raw) => SessionPayload.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Refreshes the persisted cookie session for [server] and syncs CSRF + user metadata.
  Future<SessionPayload> fetchSession(
    Server server, {
    CancelToken? cancelToken,
  }) async {
    final client = _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
    );
    final payload = await client.getJson(
      '/auth/session',
      cancelToken: cancelToken,
      parseData: (raw) => SessionPayload.fromJson(raw as Map<String, dynamic>),
    );

    if (payload.authenticated && payload.user != null) {
      await client.authStrategy.updateCsrfToken(payload.csrfToken);
      await _database.updateServerSessionMetadata(
        id: server.id,
        username: payload.user!.username,
        role: payload.user!.role.wireValue,
        boundStorageId: payload.user!.storageId,
      );
    } else if (cancelToken?.isCancelled != true) {
      await _secureStorage.clearServerCredentials(server.id);
    }

    return payload;
  }

  /// Requests a one-time graphical captcha challenge for [server].
  Future<CaptchaChallenge> fetchCaptcha(Server server) async {
    final client = _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
    );
    return client.getJson(
      '/auth/captcha',
      parseData: (raw) =>
          CaptchaChallenge.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Signs into [server] using username, password, and graphical captcha.
  ///
  /// Returns a [SessionPayload] that is either authenticated immediately or
  /// flags `requires2FA == true` with a `challengeToken` for step 2.
  Future<SessionPayload> login({
    required Server server,
    required String username,
    required String password,
    required String captchaId,
    required String captchaCode,
  }) async {
    final client = _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
    );
    final payload = await client.postJson(
      '/auth/login',
      body: {
        'username': username.trim(),
        'password': password,
        'captcha_id': captchaId,
        'captcha_code': captchaCode.trim(),
      },
      parseData: (raw) => SessionPayload.fromJson(raw as Map<String, dynamic>),
    );

    if (payload.authenticated && payload.user != null) {
      await client.authStrategy.updateCsrfToken(payload.csrfToken);
      await _database.updateServerSessionMetadata(
        id: server.id,
        username: payload.user!.username,
        role: payload.user!.role.wireValue,
        boundStorageId: payload.user!.storageId,
      );
    }

    return payload;
  }

  /// Completes two-factor authentication for an administrator account.
  Future<SessionPayload> verifyTwoFactor({
    required Server server,
    required String challengeToken,
    required String code,
  }) async {
    final client = _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
    );
    final payload = await client.postJson(
      '/auth/login/2fa',
      body: {
        'challenge_token': challengeToken,
        'code': code.trim(),
      },
      parseData: (raw) => SessionPayload.fromJson(raw as Map<String, dynamic>),
    );

    if (payload.authenticated && payload.user != null) {
      await client.authStrategy.updateCsrfToken(payload.csrfToken);
      await _database.updateServerSessionMetadata(
        id: server.id,
        username: payload.user!.username,
        role: payload.user!.role.wireValue,
        boundStorageId: payload.user!.storageId,
      );
    }

    return payload;
  }

  /// Changes the authenticated account's login password (`POST /auth/password`).
  ///
  /// The current session stays active while other sessions for the same account
  /// are revoked by the backend.
  Future<void> changePassword({
    required Server server,
    required String currentPassword,
    required String newPassword,
  }) async {
    final client = _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
    );
    await client.postJson<void>(
      '/auth/password',
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
      },
      parseData: (_) {},
    );
  }

  /// Signs out of [server] and always purges local encrypted session credentials.
  Future<void> logout(Server server) async {
    final client = _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
    );
    try {
      await client.postJson<void>(
        '/auth/logout',
        parseData: (_) {},
      );
    } catch (_) {
      // Even if remote logout fails (e.g. already expired or offline), local
      // credentials must be cleared cleanly.
    } finally {
      await client.authStrategy.clear();
    }
  }
}
