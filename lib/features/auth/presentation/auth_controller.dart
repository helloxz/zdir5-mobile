import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/app_providers.dart';
import '../../../shared/models/auth_models.dart';
import '../../transfers/presentation/transfer_queue_controller.dart';

/// High-level authentication lifecycle status for the active server.
enum AuthStatus {
  checking,
  unauthenticated,
  twoFactorRequired,
  authenticated,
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

/// Coordinates startup session restoration, server switching, password/captcha
/// sign-in, administrator 2FA verification, and sign-out.
class AuthController extends Notifier<AuthState> {
  bool _bootstrapped = false;

  @override
  AuthState build() {
    if (!_bootstrapped) {
      _bootstrapped = true;
      Future.microtask(bootstrap);
    }
    return const AuthState.checking();
  }

  /// Restores the active server and validates any persisted `zdir_session` cookie.
  Future<void> bootstrap() async {
    state = const AuthState.checking();
    final serverRepo = ref.read(serverRepositoryProvider);
    final activeServer = await serverRepo.getActiveServer();
    if (activeServer == null) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }

    await _restoreSessionForServer(activeServer);
  }

  /// Switches the active server profile and attempts to resume its saved session.
  Future<void> selectServer(Server server) async {
    await ref.read(serverRepositoryProvider).setActiveServerId(server.id);
    await _restoreSessionForServer(server);
  }

  /// Refreshes active server metadata after editing or deleting servers.
  Future<void> syncAfterServerMutation({Server? preferredServer}) async {
    final serverRepo = ref.read(serverRepositoryProvider);
    if (preferredServer != null) {
      await serverRepo.setActiveServerId(preferredServer.id);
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
    if (nextActive == null) {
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
    final secureStorage = ref.read(secureStorageServiceProvider);
    final savedCookie = await secureStorage.readSessionCookie(server.id);
    if (savedCookie == null || savedCookie.isEmpty) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        server: server,
      );
      return;
    }

    state = AuthState(status: AuthStatus.checking, server: server);
    try {
      final session = await ref.read(authRepositoryProvider).fetchSession(server);
      final updatedServer =
          await ref.read(appDatabaseProvider).getServerById(server.id) ?? server;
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
      }
    } catch (_) {
      // Network unreachable or server temporarily down during bootstrap:
      // land on login with the selected server pre-populated so the user can retry.
      state = AuthState(
        status: AuthStatus.unauthenticated,
        server: server,
      );
    }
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
    state = AuthState(
      status: AuthStatus.unauthenticated,
      server: state.server,
    );
  }

  /// Signs out of the active server and clears its persisted credentials.
  Future<void> signOut() async {
    ref.read(transferQueueControllerProvider.notifier).cancelAllActive();
    await ref.read(vaultCacheServiceProvider).clearAll();
    final server = state.server;
    if (server != null) {
      await ref.read(authRepositoryProvider).logout(server);
    }
    state = AuthState(
      status: AuthStatus.unauthenticated,
      server: server,
    );
  }

  /// Handles an unexpected `401` by purging credentials and prompting re-login.
  Future<void> handleSessionExpired() async {
    await ref.read(vaultCacheServiceProvider).clearAll();
    final server = state.server;
    if (server != null) {
      await ref.read(secureStorageServiceProvider).clearServerCredentials(server.id);
    }
    state = AuthState(
      status: AuthStatus.unauthenticated,
      server: server,
      sessionExpiredNotice: true,
    );
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
