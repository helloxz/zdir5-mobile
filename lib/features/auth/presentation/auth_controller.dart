import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../shared/models/auth_models.dart';
import '../../servers/data/server_repository.dart';
import '../../transfers/presentation/transfer_queue_controller.dart';

/// High-level authentication lifecycle status for the active server.
enum AuthStatus {
  checking,
  unauthenticated,
  twoFactorRequired,
  authenticated,
}

/// Background session verification phase tracked independently from [AuthState]
/// so silent startup/switch revalidation never forces auth-watching feature
/// controllers to rebuild when the cached session is confirmed valid.
enum SessionVerificationStatus {
  /// Session has been confirmed by the server, or no silent check is pending.
  verified,

  /// An optimistic local session is active while `GET /auth/session` runs
  /// silently in the background without blocking the UI.
  verifying,

  /// Silent verification failed due to a transient network/server error; the
  /// cached session remains active and will re-verify on retry or app resume.
  networkError,
}

/// Category of one-shot user-facing notification emitted by [AuthController].
enum AuthFeedbackKind {
  /// Session was confirmed expired/revoked and the user was returned to login.
  sessionExpired,

  /// Silent background verification failed due to a transient network/server
  /// error while keeping the cached session active.
  verificationNetworkError,
}

/// One-shot authentication feedback payload consumed by [AuthFeedbackHost].
@immutable
class AuthFeedbackEvent {
  const AuthFeedbackEvent({
    required this.id,
    required this.kind,
    this.errorKey,
  });

  final int id;
  final AuthFeedbackKind kind;
  final String? errorKey;
}

/// Immutable state representing the currently selected server and session.
@immutable
class AuthState {
  const AuthState({
    required this.status,
    this.server,
    this.user,
    this.challengeToken,
    this.sessionExpiredNotice = false,
  });

  const AuthState.checking() : this(status: AuthStatus.checking);

  final AuthStatus status;
  final Server? server;
  final AuthUser? user;
  final String? challengeToken;
  final bool sessionExpiredNotice;

  bool get isAuthenticated => status == AuthStatus.authenticated && user != null;
  bool get isAdmin => user?.role.isAdmin ?? false;
  bool get isRegularUser => user?.role.isRegularUser ?? false;

  AuthState copyWith({
    AuthStatus? status,
    Server? server,
    bool clearServer = false,
    AuthUser? user,
    bool clearUser = false,
    String? challengeToken,
    bool clearChallenge = false,
    bool? sessionExpiredNotice,
  }) {
    return AuthState(
      status: status ?? this.status,
      server: clearServer ? null : (server ?? this.server),
      user: clearUser ? null : (user ?? this.user),
      challengeToken:
          clearChallenge ? null : (challengeToken ?? this.challengeToken),
      sessionExpiredNotice: sessionExpiredNotice ?? this.sessionExpiredNotice,
    );
  }
}

/// Extracts a cached [AuthUser] from non-sensitive [Server] metadata only when
/// both `username` and an explicit `role` (`'admin'` or `'user'`) are present.
///
/// Strictly refuses to default a missing/unknown role to administrator so
/// optimistic startup never violates regular-user permission boundaries.
AuthUser? cachedAuthUserFromServer(Server server) {
  final username = server.username?.trim();
  final rawRole = server.role?.trim();
  if (username == null || username.isEmpty) return null;
  if (rawRole != UserRole.admin.wireValue &&
      rawRole != UserRole.user.wireValue) {
    return null;
  }
  final role = UserRole.fromRaw(rawRole);
  return AuthUser(
    username: username,
    role: role,
    storageId: role.isRegularUser ? server.boundStorageId : null,
  );
}

/// Resolves the purely local initial [AuthState] before the first Flutter frame
/// is rendered so returning users enter `/files` instantaneously without waiting
/// on a network round-trip or flashing `/splash`.
///
/// Never throws: any local SQLite or platform keystore error falls back safely
/// to [AuthStatus.unauthenticated] while preserving the active server if read.
Future<AuthState> resolveInitialAuthState({
  required ServerRepository serverRepository,
  required SecureStorageService secureStorage,
}) async {
  Server? activeServer;
  try {
    activeServer = await serverRepository.getActiveServer();
  } catch (_) {
    return const AuthState(status: AuthStatus.unauthenticated);
  }
  if (activeServer == null) {
    return const AuthState(status: AuthStatus.unauthenticated);
  }

  String? savedCookie;
  try {
    savedCookie = await secureStorage.readSessionCookie(activeServer.id);
    if (savedCookie != null && savedCookie.isNotEmpty) {
      // Pre-warm the CSRF cache in memory so immediate write actions work
      // without waiting for background session verification.
      await secureStorage.readCsrfToken(activeServer.id);
    }
  } catch (_) {
    return AuthState(
      status: AuthStatus.unauthenticated,
      server: activeServer,
    );
  }

  if (savedCookie == null || savedCookie.isEmpty) {
    return AuthState(
      status: AuthStatus.unauthenticated,
      server: activeServer,
    );
  }

  final cachedUser = cachedAuthUserFromServer(activeServer);
  if (cachedUser != null) {
    return AuthState(
      status: AuthStatus.authenticated,
      server: activeServer,
      user: cachedUser,
    );
  }

  // Rare legacy case: cookie exists without persisted role/username metadata.
  // Fall back to blocking verification on /splash to preserve role isolation.
  return AuthState(
    status: AuthStatus.checking,
    server: activeServer,
  );
}

/// Optional pre-resolved local [AuthState] computed in `main()` before `runApp`
/// so cold starts land directly on `/files` or `/login` on frame 1.
///
/// When `null` (such as in widget tests that mount [Zdir5App] directly),
/// [AuthController] executes [AuthController.bootstrap] asynchronously.
final initialAuthStateProvider = Provider<AuthState?>((ref) => null);

/// Tracks background session verification progress independently of [AuthState].
class SessionVerificationNotifier extends Notifier<SessionVerificationStatus> {
  @override
  SessionVerificationStatus build() {
    final initialAuth = ref.watch(initialAuthStateProvider);
    if (initialAuth != null && initialAuth.isAuthenticated) {
      return SessionVerificationStatus.verifying;
    }
    return SessionVerificationStatus.verified;
  }

  /// Updates the current silent verification phase.
  void setStatus(SessionVerificationStatus next) {
    if (state == next) return;
    state = next;
  }
}

final sessionVerificationStatusProvider =
    NotifierProvider<SessionVerificationNotifier, SessionVerificationStatus>(
  SessionVerificationNotifier.new,
);

/// Holds the latest unconsumed one-shot [AuthFeedbackEvent] for [AuthFeedbackHost].
class AuthFeedbackNotifier extends Notifier<AuthFeedbackEvent?> {
  int _serial = 0;

  @override
  AuthFeedbackEvent? build() => null;

  /// Emits a new one-shot authentication feedback event.
  void publish({required AuthFeedbackKind kind, String? errorKey}) {
    state = AuthFeedbackEvent(
      id: ++_serial,
      kind: kind,
      errorKey: errorKey,
    );
  }

  /// Marks [eventId] as consumed so it is never presented twice.
  void consume(int eventId) {
    if (state?.id == eventId) {
      state = null;
    }
  }

  /// Clears any pending feedback event (e.g. after a fresh sign-in or sign-out).
  void clear() {
    if (state != null) {
      state = null;
    }
  }
}

final authFeedbackProvider =
    NotifierProvider<AuthFeedbackNotifier, AuthFeedbackEvent?>(
  AuthFeedbackNotifier.new,
);

/// Coordinates optimistic local session startup, silent background verification,
/// server switching, password/captcha sign-in, administrator 2FA verification,
/// idempotent session expiration handling, and sign-out.
class AuthController extends Notifier<AuthState> {
  bool _bootstrapped = false;
  bool _disposed = false;
  int _sessionGeneration = 0;
  CancelToken? _verifyCancelToken;

  @override
  AuthState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _cancelPendingVerification();
    });

    if (!_bootstrapped) {
      _bootstrapped = true;
      final preloaded = ref.read(initialAuthStateProvider);
      if (preloaded != null) {
        if (preloaded.isAuthenticated && preloaded.server != null) {
          final gen = ++_sessionGeneration;
          final server = preloaded.server!;
          Future.microtask(
            () => _verifySessionSilently(
              server,
              gen,
              emitNetworkFeedback: true,
            ),
          );
        } else if (preloaded.status == AuthStatus.checking) {
          Future.microtask(bootstrap);
        }
        return preloaded;
      }
      Future.microtask(bootstrap);
    }
    return const AuthState.checking();
  }

  void _cancelPendingVerification() {
    final token = _verifyCancelToken;
    _verifyCancelToken = null;
    if (token != null && !token.isCancelled) {
      token.cancel('auth_verification_superseded');
    }
  }

  static bool _sameIdentity(AuthUser? a, AuthUser b) {
    if (a == null) return false;
    return a.username == b.username &&
        a.role == b.role &&
        a.storageId == b.storageId;
  }

  /// Restores the active server from local storage and validates its persisted
  /// `zdir_session` cookie silently in the background whenever cached identity
  /// metadata is available.
  Future<void> bootstrap() async {
    if (_disposed) return;
    _cancelPendingVerification();
    final gen = ++_sessionGeneration;
    state = const AuthState.checking();

    Server? activeServer;
    try {
      activeServer = await ref.read(serverRepositoryProvider).getActiveServer();
    } catch (_) {
      if (_disposed || gen != _sessionGeneration) return;
      _setVerificationStatus(SessionVerificationStatus.verified);
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    if (_disposed || gen != _sessionGeneration) return;

    if (activeServer == null) {
      _setVerificationStatus(SessionVerificationStatus.verified);
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }

    await _restoreSessionForServer(activeServer);
  }

  /// Switches the active server profile and optimistically resumes its saved
  /// session (with silent background verification) when cached metadata exists.
  Future<void> selectServer(Server server) async {
    await ref.read(serverRepositoryProvider).setActiveServerId(server.id);
    if (_disposed) return;
    await _restoreSessionForServer(server);
  }

  /// Refreshes active server metadata after editing or deleting servers.
  Future<void> syncAfterServerMutation({Server? preferredServer}) async {
    final serverRepo = ref.read(serverRepositoryProvider);
    if (preferredServer != null) {
      await serverRepo.setActiveServerId(preferredServer.id);
      if (_disposed) return;
      if (state.isAuthenticated && state.server?.id == preferredServer.id) {
        if (state.server?.baseUrl != preferredServer.baseUrl) {
          await _restoreSessionForServer(preferredServer);
        } else {
          state = state.copyWith(server: preferredServer);
        }
        return;
      }
      await _restoreSessionForServer(preferredServer);
      return;
    }

    final nextActive = await serverRepo.getActiveServer();
    if (_disposed) return;
    if (nextActive == null) {
      _cancelPendingVerification();
      _sessionGeneration++;
      _setVerificationStatus(SessionVerificationStatus.verified);
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    if (state.server?.id != nextActive.id) {
      await _restoreSessionForServer(nextActive);
    } else {
      state = state.copyWith(server: nextActive);
    }
  }

  Future<void> _restoreSessionForServer(Server server) async {
    _cancelPendingVerification();
    final gen = ++_sessionGeneration;
    ref.read(authFeedbackProvider.notifier).clear();

    String? savedCookie;
    try {
      final secureStorage = ref.read(secureStorageServiceProvider);
      savedCookie = await secureStorage.readSessionCookie(server.id);
      if (savedCookie != null && savedCookie.isNotEmpty) {
        await secureStorage.readCsrfToken(server.id);
      }
    } catch (_) {
      if (_disposed || gen != _sessionGeneration) return;
      _setVerificationStatus(SessionVerificationStatus.verified);
      state = AuthState(
        status: AuthStatus.unauthenticated,
        server: server,
      );
      return;
    }
    if (_disposed || gen != _sessionGeneration) return;

    if (savedCookie == null || savedCookie.isEmpty) {
      _setVerificationStatus(SessionVerificationStatus.verified);
      state = AuthState(
        status: AuthStatus.unauthenticated,
        server: server,
      );
      return;
    }

    final cachedUser = cachedAuthUserFromServer(server);
    if (cachedUser != null) {
      // Optimistically enter the app immediately and validate silently in the
      // background without showing a blocking splash spinner.
      _setVerificationStatus(SessionVerificationStatus.verifying);
      state = AuthState(
        status: AuthStatus.authenticated,
        server: server,
        user: cachedUser,
      );
      unawaited(
        _verifySessionSilently(
          server,
          gen,
          emitNetworkFeedback: true,
        ),
      );
      return;
    }

    // Legacy fallback: cookie exists without cached role/username metadata.
    await _verifySessionBlocking(server, gen);
  }

  /// Fallback blocking verification used strictly when a persisted cookie has
  /// no cached `role`/`username` metadata so role boundaries are never guessed.
  Future<void> _verifySessionBlocking(Server server, int gen) async {
    _setVerificationStatus(SessionVerificationStatus.verifying);
    state = AuthState(status: AuthStatus.checking, server: server);
    final cancelToken = CancelToken();
    _verifyCancelToken = cancelToken;

    try {
      final session = await ref
          .read(authRepositoryProvider)
          .fetchSession(server, cancelToken: cancelToken);
      if (_disposed || gen != _sessionGeneration || cancelToken.isCancelled) {
        return;
      }
      final updatedServer =
          await ref.read(appDatabaseProvider).getServerById(server.id) ??
              server;
      if (_disposed || gen != _sessionGeneration) return;

      _setVerificationStatus(SessionVerificationStatus.verified);
      if (session.authenticated && session.user != null) {
        state = AuthState(
          status: AuthStatus.authenticated,
          server: updatedServer,
          user: session.user,
        );
      } else {
        state = AuthState(
          status: AuthStatus.unauthenticated,
          server: updatedServer,
          sessionExpiredNotice: true,
        );
        ref.read(authFeedbackProvider.notifier).publish(
              kind: AuthFeedbackKind.sessionExpired,
            );
      }
    } catch (_) {
      if (_disposed || gen != _sessionGeneration || cancelToken.isCancelled) {
        return;
      }
      _setVerificationStatus(SessionVerificationStatus.verified);
      state = AuthState(
        status: AuthStatus.unauthenticated,
        server: server,
      );
    } finally {
      if (_verifyCancelToken == cancelToken) {
        _verifyCancelToken = null;
      }
    }
  }

  /// Silently validates the active optimistic session via `GET /auth/session`.
  ///
  /// - When valid and identity (`username`, `role`, `storageId`) matches the
  ///   cached snapshot, leaves [AuthState] untouched so feature controllers
  ///   never rebuild, drop caches, or trigger duplicate API requests.
  /// - When valid with changed identity/role, updates [AuthState] so router
  ///   guards and controllers immediately converge to the authoritative role.
  /// - When confirmed unauthenticated (or HTTP 401), expires the session and
  ///   redirects to `/login` with an expiration notice.
  /// - When unreachable due to a transient network/server error, keeps the
  ///   cached session intact and emits optional non-blocking feedback.
  Future<void> _verifySessionSilently(
    Server server,
    int gen, {
    required bool emitNetworkFeedback,
  }) async {
    if (_disposed || gen != _sessionGeneration) return;
    if (!state.isAuthenticated || state.server?.id != server.id) return;

    _cancelPendingVerification();
    final cancelToken = CancelToken();
    _verifyCancelToken = cancelToken;
    _setVerificationStatus(SessionVerificationStatus.verifying);

    try {
      final session = await ref
          .read(authRepositoryProvider)
          .fetchSession(server, cancelToken: cancelToken);
      if (_disposed ||
          gen != _sessionGeneration ||
          cancelToken.isCancelled ||
          !state.isAuthenticated ||
          state.server?.id != server.id) {
        return;
      }

      if (session.authenticated && session.user != null) {
        _setVerificationStatus(SessionVerificationStatus.verified);
        if (!_sameIdentity(state.user, session.user!)) {
          final updatedServer =
              await ref.read(appDatabaseProvider).getServerById(server.id) ??
                  server;
          if (_disposed ||
              gen != _sessionGeneration ||
              !state.isAuthenticated ||
              state.server?.id != server.id) {
            return;
          }
          state = AuthState(
            status: AuthStatus.authenticated,
            server: updatedServer,
            user: session.user,
          );
        }
        return;
      }

      await _expireActiveSession(server: server, expectedGen: gen);
    } on ApiException catch (err) {
      if (_disposed ||
          gen != _sessionGeneration ||
          cancelToken.isCancelled ||
          !state.isAuthenticated ||
          state.server?.id != server.id) {
        return;
      }
      if (err.errorKey == 'ui.errors.aborted') return;
      if (err.statusCode == 401) {
        await _expireActiveSession(server: server, expectedGen: gen);
        return;
      }

      _setVerificationStatus(SessionVerificationStatus.networkError);
      if (emitNetworkFeedback) {
        ref.read(authFeedbackProvider.notifier).publish(
              kind: AuthFeedbackKind.verificationNetworkError,
              errorKey: err.errorKey,
            );
      }
    } catch (_) {
      if (_disposed ||
          gen != _sessionGeneration ||
          cancelToken.isCancelled ||
          !state.isAuthenticated ||
          state.server?.id != server.id) {
        return;
      }
      _setVerificationStatus(SessionVerificationStatus.networkError);
      if (emitNetworkFeedback) {
        ref.read(authFeedbackProvider.notifier).publish(
              kind: AuthFeedbackKind.verificationNetworkError,
              errorKey: 'ui.errors.network',
            );
      }
    } finally {
      if (_verifyCancelToken == cancelToken) {
        _verifyCancelToken = null;
      }
    }
  }

  /// Re-runs silent verification when an earlier background check failed due to
  /// a transient network/server error (called on app resume, manual Retry, or
  /// file list refresh).
  Future<void> retryPendingVerification({
    bool emitNetworkFeedback = false,
  }) async {
    if (_disposed) return;
    final server = state.server;
    if (!state.isAuthenticated || server == null) return;
    final status = ref.read(sessionVerificationStatusProvider);
    if (status != SessionVerificationStatus.networkError) return;

    await _verifySessionSilently(
      server,
      _sessionGeneration,
      emitNetworkFeedback: emitNetworkFeedback,
    );
  }

  void _setVerificationStatus(SessionVerificationStatus next) {
    if (_disposed) return;
    ref.read(sessionVerificationStatusProvider.notifier).setStatus(next);
  }

  /// Performs step 1 sign-in (username + password + captcha) against the active server.
  Future<SessionPayload> signIn({
    required String username,
    required String password,
    required String captchaId,
    required String captchaCode,
  }) async {
    final server = state.server;
    if (server == null) {
      throw StateError('No active server selected');
    }

    final payload = await ref.read(authRepositoryProvider).login(
          server: server,
          username: username,
          password: password,
          captchaId: captchaId,
          captchaCode: captchaCode,
        );

    final updatedServer =
        await ref.read(appDatabaseProvider).getServerById(server.id) ?? server;
    if (_disposed) return payload;

    _cancelPendingVerification();
    _sessionGeneration++;
    ref.read(authFeedbackProvider.notifier).clear();
    _setVerificationStatus(SessionVerificationStatus.verified);

    if (payload.requires2FA &&
        payload.challengeToken != null &&
        payload.challengeToken!.isNotEmpty) {
      state = AuthState(
        status: AuthStatus.twoFactorRequired,
        server: updatedServer,
        challengeToken: payload.challengeToken,
      );
      return payload;
    }

    if (payload.authenticated && payload.user != null) {
      state = AuthState(
        status: AuthStatus.authenticated,
        server: updatedServer,
        user: payload.user,
      );
    }

    return payload;
  }

  /// Performs step 2 administrator 2FA verification using TOTP or recovery code.
  Future<SessionPayload> verifyTwoFactor(String code) async {
    final server = state.server;
    final challenge = state.challengeToken;
    if (server == null || challenge == null || challenge.isEmpty) {
      throw StateError('Missing active 2FA challenge');
    }

    final payload = await ref.read(authRepositoryProvider).verifyTwoFactor(
          server: server,
          challengeToken: challenge,
          code: code,
        );

    final updatedServer =
        await ref.read(appDatabaseProvider).getServerById(server.id) ?? server;
    if (_disposed) return payload;

    _cancelPendingVerification();
    _sessionGeneration++;
    ref.read(authFeedbackProvider.notifier).clear();
    _setVerificationStatus(SessionVerificationStatus.verified);

    if (payload.authenticated && payload.user != null) {
      state = AuthState(
        status: AuthStatus.authenticated,
        server: updatedServer,
        user: payload.user,
      );
    }
    return payload;
  }

  /// Cancels an active 2FA step and returns to the password login screen.
  void cancelTwoFactor() {
    _cancelPendingVerification();
    _sessionGeneration++;
    _setVerificationStatus(SessionVerificationStatus.verified);
    state = AuthState(
      status: AuthStatus.unauthenticated,
      server: state.server,
    );
  }

  /// Signs out of the active server and clears its persisted credentials.
  Future<void> signOut() async {
    _cancelPendingVerification();
    _sessionGeneration++;
    ref.read(authFeedbackProvider.notifier).clear();
    _setVerificationStatus(SessionVerificationStatus.verified);
    if (ref.exists(transferQueueControllerProvider)) {
      ref.read(transferQueueControllerProvider.notifier).cancelAllActive();
    }
    await ref.read(vaultCacheServiceProvider).clearAll();
    final server = state.server;
    if (server != null) {
      await ref.read(authRepositoryProvider).logout(server);
    }
    if (_disposed) return;
    state = AuthState(
      status: AuthStatus.unauthenticated,
      server: server,
    );
  }

  /// Handles an unexpected `401` by purging credentials and prompting re-login.
  ///
  /// Idempotent and server-scoped: ignores stale `401` callbacks from a server
  /// that is no longer active or when expiration has already been processed.
  Future<void> handleSessionExpired({int? serverId}) async {
    if (_disposed) return;
    final server = state.server;
    if (!state.isAuthenticated || server == null) return;
    if (serverId != null && server.id != serverId) return;

    await _expireActiveSession(server: server);
  }

  Future<void> _expireActiveSession({
    required Server server,
    int? expectedGen,
  }) async {
    if (_disposed) return;
    if (expectedGen != null && expectedGen != _sessionGeneration) return;
    if (!state.isAuthenticated || state.server?.id != server.id) return;

    // Transition state synchronously before awaiting disk cleanup so parallel
    // 401 responses or in-flight session checks cannot trigger duplicate
    // redirects or error prompts.
    _cancelPendingVerification();
    _sessionGeneration++;
    if (ref.exists(transferQueueControllerProvider)) {
      ref.read(transferQueueControllerProvider.notifier).cancelAllActive();
    }
    _setVerificationStatus(SessionVerificationStatus.verified);
    state = AuthState(
      status: AuthStatus.unauthenticated,
      server: server,
      sessionExpiredNotice: true,
    );
    ref.read(authFeedbackProvider.notifier).publish(
          kind: AuthFeedbackKind.sessionExpired,
        );

    await Future.wait([
      ref.read(vaultCacheServiceProvider).clearAll(),
      ref.read(secureStorageServiceProvider).clearServerCredentials(server.id),
    ]);
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
