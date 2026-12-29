import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_destinations.dart';
import '../../../core/router/app_router.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../files/presentation/files_controller.dart';
import 'auth_controller.dart';

/// Root listener host that presents non-blocking error prompts emitted by
/// silent background session verification and unexpected session expiration.
///
/// Coordinates with [AppLockGate] so prompts are held until any active
/// biometric lock screen is unlocked, and suppresses duplicate network
/// SnackBars when [FilesPage] is already showing its full-page error state.
class AuthFeedbackHost extends ConsumerStatefulWidget {
  const AuthFeedbackHost({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  ConsumerState<AuthFeedbackHost> createState() => _AuthFeedbackHostState();
}

class _AuthFeedbackHostState extends ConsumerState<AuthFeedbackHost> {
  int? _presentingEventId;
  Listenable? _routerListenable;

  @override
  void initState() {
    super.initState();
    final delegate = ref.read(appRouterProvider).routerDelegate;
    _routerListenable = delegate;
    delegate.addListener(_onRouteChanged);
  }

  @override
  void dispose() {
    _routerListenable?.removeListener(_onRouteChanged);
    super.dispose();
  }

  void _onRouteChanged() {
    if (!mounted) return;
    if (ref.read(authFeedbackProvider) != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybePresent();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  void _maybePresent() {
    if (!mounted) return;
    final event = ref.read(authFeedbackProvider);
    if (event == null || _presentingEventId == event.id) return;

    // Wait until full-app biometric lock is dismissed so the SnackBar is not
    // lost behind the lock overlay.
    if (ref.read(appLockControllerProvider).appLocked) return;

    final router = ref.read(appRouterProvider);
    final navContext = router.routerDelegate.navigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;

    if (event.kind == AuthFeedbackKind.verificationNetworkError) {
      if (!ref.read(authControllerProvider).isAuthenticated) {
        ref.read(authFeedbackProvider.notifier).consume(event.id);
        return;
      }

      final location =
          router.routerDelegate.currentConfiguration.uri.path;
      if (location == AppDestination.files.routePath) {
        final filesState = ref.read(filesControllerProvider);
        // Wait for the initial FilesPage load to finish so we do not flash a
        // redundant SnackBar right before CloudAirErrorState appears.
        if (filesState.loadingStorages ||
            (filesState.loadingEntries && filesState.entries.isEmpty)) {
          return;
        }
        if (filesState.errorKey != null && filesState.entries.isEmpty) {
          ref.read(authFeedbackProvider.notifier).consume(event.id);
          return;
        }
      }
    }

    _presentingEventId = event.id;
    _presentEvent(event);
  }

  void _presentEvent(AuthFeedbackEvent event) {
    try {
      final current = ref.read(authFeedbackProvider);
      if (current?.id != event.id) return;
      if (ref.read(appLockControllerProvider).appLocked) return;

      final navContext = ref
          .read(appRouterProvider)
          .routerDelegate
          .navigatorKey
          .currentContext;
      if (navContext == null || !navContext.mounted) return;

      final messenger = ScaffoldMessenger.maybeOf(navContext);
      if (messenger == null) return;

      final l10n = AppLocalizations.of(navContext);
      final locale = Localizations.localeOf(navContext);

      ref.read(authFeedbackProvider.notifier).consume(event.id);
      messenger.clearSnackBars();

      switch (event.kind) {
        case AuthFeedbackKind.sessionExpired:
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.sessionExpiredBanner)),
          );
        case AuthFeedbackKind.verificationNetworkError:
          final message = BackendErrorMapper.translate(
            event.errorKey ?? 'ui.errors.network',
            locale,
          );
          messenger.showSnackBar(
            SnackBar(
              content: Text(message),
              action: SnackBarAction(
                label: l10n.retryAction,
                onPressed: () {
                  unawaited(
                    ref
                        .read(authControllerProvider.notifier)
                        .retryPendingVerification(emitNetworkFeedback: true),
                  );
                },
              ),
            ),
          );
      }
    } finally {
      if (_presentingEventId == event.id) {
        _presentingEventId = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingEvent = ref.watch(authFeedbackProvider);
    ref.watch(appLockControllerProvider.select((s) => s.appLocked));

    // Only observe FilesController settling when a network-error prompt is
    // pending so normal cold starts incur zero extra rebuilds.
    if (pendingEvent?.kind == AuthFeedbackKind.verificationNetworkError) {
      ref.watch(
        filesControllerProvider.select(
          (s) => (
            s.loadingStorages,
            s.loadingEntries,
            s.entries.isEmpty,
            s.errorKey,
          ),
        ),
      );
    }

    if (pendingEvent != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybePresent();
      });
    }

    return widget.child;
  }
}
