import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/two_factor_page.dart';
import '../../features/downloads/presentation/offline_downloads_controller.dart';
import '../../features/downloads/presentation/offline_downloads_page.dart';
import '../../features/files/presentation/files_page.dart';
import '../../features/manage/presentation/manage_hub_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/shares/presentation/shares_page.dart';
import '../../features/system/presentation/system_status_page.dart';
import '../../features/transfers/presentation/transfer_queue_controller.dart';
import '../../features/transfers/presentation/transfers_page.dart';
import '../../features/trash/presentation/trash_page.dart';
import '../../features/vault/presentation/vault_controller.dart';
import '../../features/vault/presentation/vault_page.dart';
import '../../shared/models/auth_models.dart';
import '../../shared/widgets/adaptive_shell.dart';
import '../../shared/widgets/brand_mark.dart';
import '../l10n/generated/app_localizations.dart';
import '../theme/cloud_air_tokens.dart';
import 'app_destinations.dart';

/// Bridges Riverpod [AuthState] transitions to [GoRouter.refreshListenable].
class _AuthRouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

/// Evaluates declarative route redirection based on authentication status and
/// role-based permission boundaries.
///
/// Exposed as a pure helper so router guard rules can be unit-tested directly.
String? resolveAuthRedirect({
  required AuthState authState,
  required String location,
}) {
  final isSplash = location == '/splash';
  final isLogin = location == '/login';
  final isTwoFactor = location == '/login/2fa';

  switch (authState.status) {
    case AuthStatus.checking:
      return isSplash ? null : '/splash';
    case AuthStatus.unauthenticated:
      return isLogin ? null : '/login';
    case AuthStatus.twoFactorRequired:
      return isTwoFactor ? null : '/login/2fa';
    case AuthStatus.authenticated:
      if (isSplash || isLogin || isTwoFactor || location == '/') {
        return AppDestination.files.routePath;
      }
      // Strictly block regular users from administrator-only routes.
      final dest = AppDestination.fromPath(location);
      if (dest.requiresAdmin && !authState.isAdmin) {
        return AppDestination.files.routePath;
      }
      return null;
  }
}

/// Resolves the initial [GoRouter] location from the startup [AuthState] so
/// preloaded sessions render `/files` or `/login` directly on frame 1 without
/// flashing `/splash`.
String resolveInitialLocation(AuthState authState) {
  return switch (authState.status) {
    AuthStatus.authenticated => AppDestination.files.routePath,
    AuthStatus.unauthenticated => '/login',
    AuthStatus.twoFactorRequired => '/login/2fa',
    AuthStatus.checking => '/splash',
  };
}

/// Application [GoRouter] provider with authentication and role guards.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _AuthRouterRefreshNotifier();
  ref.listen<AuthState>(
    authControllerProvider,
    (_, _) => refreshNotifier.refresh(),
  );
  ref.onDispose(refreshNotifier.dispose);

  final initialAuth = ref.read(authControllerProvider);

  return GoRouter(
    initialLocation: resolveInitialLocation(initialAuth),
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      return resolveAuthRedirect(
        authState: authState,
        location: state.matchedLocation,
      );
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const _SplashCheckingPage(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginPage(),
      ),
      GoRoute(
        path: '/login/2fa',
        builder: (_, _) => const TwoFactorPage(),
      ),
      ShellRoute(
        builder: (context, state, child) {
          return _RouterShellHost(
            location: state.matchedLocation,
            child: child,
          );
        },
        routes: [
          GoRoute(
            path: AppDestination.files.routePath,
            pageBuilder: (_, _) => const NoTransitionPage(
              child: FilesPage(),
            ),
          ),
          GoRoute(
            path: AppDestination.transfers.routePath,
            pageBuilder: (_, _) => const NoTransitionPage(
              child: TransfersPage(),
            ),
          ),
          GoRoute(
            path: AppDestination.offlineDownloads.routePath,
            pageBuilder: (_, _) => const NoTransitionPage(
              child: OfflineDownloadsPage(),
            ),
          ),
          GoRoute(
            path: AppDestination.vault.routePath,
            pageBuilder: (_, _) => const NoTransitionPage(
              child: VaultPage(),
            ),
          ),
          GoRoute(
            path: AppDestination.manage.routePath,
            pageBuilder: (_, _) => const NoTransitionPage(
              child: ManageHubPage(),
            ),
          ),
          GoRoute(
            path: AppDestination.shares.routePath,
            pageBuilder: (_, _) => const NoTransitionPage(
              child: SharesPage(),
            ),
          ),
          GoRoute(
            path: AppDestination.trash.routePath,
            pageBuilder: (_, _) => const NoTransitionPage(
              child: TrashPage(),
            ),
          ),
          GoRoute(
            path: AppDestination.systemStatus.routePath,
            pageBuilder: (_, _) => const NoTransitionPage(
              child: SystemStatusPage(),
            ),
          ),
          GoRoute(
            path: AppDestination.settings.routePath,
            pageBuilder: (_, _) => const NoTransitionPage(
              child: SettingsPage(),
            ),
          ),
        ],
      ),
    ],
  );
});

class _RouterShellHost extends ConsumerWidget {
  const _RouterShellHost({
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final transferBadgeCount = ref.watch(
      transferQueueControllerProvider.select((s) => s.activeCount),
    );
    final offlineBadgeCount = authState.isAdmin
        ? ref.watch(
            offlineDownloadsControllerProvider.select((s) => s.activeCount),
          )
        : 0;
    final vaultUnlocked = authState.isAdmin
        ? ref.watch(vaultControllerProvider.select((s) => s.isUnlocked))
        : false;
    final role = authState.user?.role ?? UserRole.user;
    final currentDest = AppDestination.fromPath(location);

    return AdaptiveShell(
      currentDestination: currentDest,
      role: role,
      username: authState.user?.username ?? '',
      serverName: authState.server?.name ?? '',
      transferBadgeCount: transferBadgeCount,
      offlineBadgeCount: offlineBadgeCount,
      vaultUnlocked: vaultUnlocked,
      onSelectDestination: (dest) {
        if (dest.routePath != location) {
          context.go(dest.routePath);
        }
      },
      child: child,
    );
  }
}

class _SplashCheckingPage extends StatelessWidget {
  const _SplashCheckingPage();

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 56),
            const SizedBox(height: 18),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: tokens.brand,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.sessionRestoring,
              style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
