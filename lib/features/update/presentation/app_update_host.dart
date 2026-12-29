import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../auth/presentation/auth_controller.dart';
import 'app_update_dialog.dart';

/// Root listener host that runs at most one silent Android update check per
/// session (throttled to 24 hours across sessions) once the user is
/// authenticated and past any biometric lock screen.
class AppUpdateHost extends ConsumerStatefulWidget {
  const AppUpdateHost({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  ConsumerState<AppUpdateHost> createState() => _AppUpdateHostState();
}

class _AppUpdateHostState extends ConsumerState<AppUpdateHost> {
  bool _scheduled = false;
  bool _presenting = false;

  void _maybeTriggerSilentCheck() {
    if (_scheduled || _presenting || !mounted) return;

    final service = ref.read(appUpdateServiceProvider);
    if (!service.isSupportedPlatform) return;

    final appLock = ref.read(appLockControllerProvider);
    if (appLock.appLocked) return;

    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return;

    final verificationStatus = ref.read(sessionVerificationStatusProvider);
    if (verificationStatus != SessionVerificationStatus.verified) return;

    _scheduled = true;
    unawaited(_runSilentCheck());
  }

  Future<void> _runSilentCheck() async {
    final service = ref.read(appUpdateServiceProvider);
    final result = await service.checkSilentlyIfDue();
    if (!mounted || result == null || !result.hasUpdate) return;

    // Abort presentation if the user logged out or the biometric lock engaged
    // while the network request was in flight.
    if (ref.read(appLockControllerProvider).appLocked) return;
    if (!ref.read(authControllerProvider).isAuthenticated) return;

    final navContext =
        ref.read(appRouterProvider).routerDelegate.navigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;

    _presenting = true;
    try {
      await AppUpdateDialog.show(
        context: navContext,
        result: result,
        allowSkip: true,
      );
    } finally {
      _presenting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(authControllerProvider.select((s) => s.status));
    ref.watch(sessionVerificationStatusProvider);
    ref.watch(appLockControllerProvider.select((s) => s.appLocked));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeTriggerSilentCheck();
    });

    return widget.child;
  }
}
