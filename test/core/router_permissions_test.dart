import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/router/app_destinations.dart';
import 'package:zdir5_mobile/core/router/app_router.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';

void main() {
  group('Role-based navigation & route guards', () {
    test('admin sees all 5 Phase 1 destinations while user sees only 3', () {
      expect(
        AppDestination.forRole(UserRole.admin),
        [
          AppDestination.files,
          AppDestination.transfers,
          AppDestination.shares,
          AppDestination.trash,
          AppDestination.settings,
        ],
      );
      expect(
        AppDestination.forRole(UserRole.user),
        [
          AppDestination.files,
          AppDestination.transfers,
          AppDestination.settings,
        ],
      );
    });

    test('redirects regular user away from admin-only routes', () {
      const userAuth = AuthState(
        status: AuthStatus.authenticated,
        user: AuthUser(username: 'alice', role: UserRole.user, storageId: 1),
      );

      expect(
        resolveAuthRedirect(authState: userAuth, location: '/shares'),
        '/files',
      );
      expect(
        resolveAuthRedirect(authState: userAuth, location: '/trash'),
        '/files',
      );
      expect(
        resolveAuthRedirect(authState: userAuth, location: '/settings'),
        isNull,
      );
    });

    test('allows admin to visit shares and trash routes', () {
      const adminAuth = AuthState(
        status: AuthStatus.authenticated,
        user: AuthUser(username: 'admin', role: UserRole.admin),
      );

      expect(
        resolveAuthRedirect(authState: adminAuth, location: '/shares'),
        isNull,
      );
      expect(
        resolveAuthRedirect(authState: adminAuth, location: '/trash'),
        isNull,
      );
    });

    test('enforces login and 2FA transitions', () {
      const unauth = AuthState(status: AuthStatus.unauthenticated);
      expect(
        resolveAuthRedirect(authState: unauth, location: '/files'),
        '/login',
      );

      const twoFa = AuthState(
        status: AuthStatus.twoFactorRequired,
        challengeToken: 'chg_123',
      );
      expect(
        resolveAuthRedirect(authState: twoFa, location: '/login'),
        '/login/2fa',
      );
    });
  });
}
