import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_router.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../../shared/models/share_inbox_models.dart';
import '../../auth/presentation/auth_controller.dart';
import 'share_inbox_controller.dart';
import 'share_inbox_sheet.dart';

/// Root listener host that presents [ShareToZdirSheet] whenever an incoming OS
/// share batch arrives and the app is unlocked and ready.
///
/// If the user is unauthenticated, displays a sign-in hint and immediately
/// wipes the staged files so zero orphaned copies remain on disk.
class ShareInboxHost extends ConsumerStatefulWidget {
  const ShareInboxHost({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  ConsumerState<ShareInboxHost> createState() => _ShareInboxHostState();
}

class _ShareInboxHostState extends ConsumerState<ShareInboxHost> {
  bool _presenting = false;

  void _maybePresent() {
    if (_presenting || !mounted) return;

    final inbox = ref.read(shareInboxControllerProvider);
    final batch = inbox.activeBatch;
    if (batch == null) return;

    final appLock = ref.read(appLockControllerProvider);
    if (appLock.appLocked) return;

    final auth = ref.read(authControllerProvider);
    if (auth.status == AuthStatus.checking) return;

    final navContext =
        ref.read(appRouterProvider).routerDelegate.navigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;

    _presenting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_runPresentation(batch));
    });
  }

  Future<void> _runPresentation(SharedIncomingBatch batch) async {
    try {
      final navContext = ref
          .read(appRouterProvider)
          .routerDelegate
          .navigatorKey
          .currentContext;
      if (navContext == null || !navContext.mounted) return;

      final auth = ref.read(authControllerProvider);
      if (!auth.isAuthenticated) {
        final l10n = AppLocalizations.of(navContext);
        ScaffoldMessenger.maybeOf(navContext)?.showSnackBar(
          SnackBar(content: Text(l10n.shareInboxSignInRequired)),
        );
        await ref
            .read(shareInboxControllerProvider.notifier)
            .dismissActiveBatch(deleteStagedFiles: true);
        return;
      }

      final outcome = await ShareToZdirSheet.show(
        context: navContext,
        batch: batch,
      );

      await ref.read(shareInboxControllerProvider.notifier).dismissActiveBatch(
            deleteStagedFiles: outcome != ShareSheetOutcome.enqueuedToStorage,
          );
    } finally {
      _presenting = false;
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybePresent();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the inbox controller active from app startup so cold-start intents
    // are fetched immediately and hot-resume intents are streamed live.
    ref.watch(shareInboxControllerProvider);
    ref.watch(authControllerProvider.select((s) => s.status));
    ref.watch(appLockControllerProvider.select((s) => s.appLocked));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybePresent();
    });

    return widget.child;
  }
}
