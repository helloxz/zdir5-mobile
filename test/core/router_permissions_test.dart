import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/router/app_destinations.dart';
import 'package:zdir5_mobile/core/router/app_router.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';

class _MutableAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUser(username: 'admin', role: UserRole.admin),
      );

  void emit(AuthState next) => state = next;
}

void main() {
  group('Role-based navigation & route guards', () {
    test('admin sees 5 compact Phase 2 destinations while user sees only 3', () {
      expect(
        AppDestination.forRole(UserRole.admin),
        [
          AppDestination.files,
          AppDestination.transfers,
          AppDestination.vault,
          AppDestination.manage,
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

    test('tablet landscape groups expose direct admin destinations only to admin',
        () {
      expect(
        AppDestination.tabletPrimaryForRole(UserRole.admin),
        [
          AppDestination.files,
          AppDestination.transfers,
          AppDestination.offlineDownloads,
          AppDestination.vault,
        ],
      );
      expect(
        AppDestination.tabletManageForRole(UserRole.admin),
        [
          AppDestination.shares,
          AppDestination.trash,
          AppDestination.systemStatus,
        ],
      );
      expect(
        AppDestination.tabletPrimaryForRole(UserRole.user),
        [AppDestination.files, AppDestination.transfers],
      );
      expect(AppDestination.tabletManageForRole(UserRole.user), isEmpty);
    });

    test('compactHighlight maps child routes to their parent compact tab', () {
      expect(AppDestination.shares.compactHighlight, AppDestination.manage);
      expect(AppDestination.trash.compactHighlight, AppDestination.manage);
      expect(
        AppDestination.systemStatus.compactHighlight,
        AppDestination.manage,
      );
      expect(
        AppDestination.offlineDownloads.compactHighlight,
        AppDestination.transfers,
      );
      expect(AppDestination.vault.compactHighlight, AppDestination.vault);
    });

    test('redirects regular user away from all admin-only routes', () {
      const userAuth = AuthState(
        status: AuthStatus.authenticated,
        user: AuthUser(username: 'alice', role: UserRole.user, storageId: 1),
      );

      for (final path in const [
        '/downloads',
        '/vault',
        '/manage',
        '/shares',
        '/trash',
        '/system-status',
      ]) {
        expect(
          resolveAuthRedirect(authState: userAuth, location: path),
          '/files',
          reason: 'Regular users must be blocked from $path',
        );
      }

      expect(
        resolveAuthRedirect(authState: userAuth, location: '/files'),
        isNull,
      );
      expect(
        resolveAuthRedirect(authState: userAuth, location: '/transfers'),
        isNull,
      );
      expect(
        resolveAuthRedirect(authState: userAuth, location: '/settings'),
        isNull,
      );
    });

    test('allows admin to visit all Phase 2 admin routes', () {
      const adminAuth = AuthState(
        status: AuthStatus.authenticated,
        user: AuthUser(username: 'admin', role: UserRole.admin),
      );

      for (final path in const [
        '/downloads',
        '/vault',
        '/manage',
        '/shares',
        '/trash',
        '/system-status',
      ]) {
        expect(
          resolveAuthRedirect(authState: adminAuth, location: path),
          isNull,
          reason: 'Admins must be permitted to visit $path',
        );
      }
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

    test('resolveInitialLocation lands directly on target route without /splash',
        () {
      expect(
        resolveInitialLocation(const AuthState.checking()),
        '/splash',
      );
      expect(
        resolveInitialLocation(
          const AuthState(status: AuthStatus.unauthenticated),
        ),
        '/login',
      );
      expect(
        resolveInitialLocation(
          const AuthState(
            status: AuthStatus.twoFactorRequired,
            challengeToken: 'chg',
          ),
        ),
        '/login/2fa',
      );
      expect(
        resolveInitialLocation(
          const AuthState(
            status: AuthStatus.authenticated,
            user: AuthUser(username: 'admin', role: UserRole.admin),
          ),
        ),
        '/files',
      );
    });

    test('appRouterProvider keeps a single GoRouter instance across auth updates',
        () {
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_MutableAuthController.new),
        ],
      );
      addTearDown(container.dispose);

      final routerBefore = container.read(appRouterProvider);
      (container.read(authControllerProvider.notifier)
              as _MutableAuthController)
          .emit(const AuthState(status: AuthStatus.unauthenticated));
      final routerAfter = container.read(appRouterProvider);

      expect(identical(routerBefore, routerAfter), isTrue);
    });
  });
}
