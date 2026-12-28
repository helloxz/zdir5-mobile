import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/generated/app_localizations.dart';
import '../../core/security/app_lock_controller.dart';
import '../../core/security/biometric_auth_service.dart';
import '../../core/theme/cloud_air_tokens.dart';
import 'brand_mark.dart';
import 'cloud_air_card.dart';

/// Root lifecycle observer and full-app biometric lock overlay.
///
/// Only renders a lock overlay when [AppLockState.appLocked] is `true`
/// (`BiometricLockMode.appWide`). Does NOT display a background privacy blur.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  bool _autoPromptedForCurrentLock = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = ref.read(appLockControllerProvider.notifier);
    if (state == AppLifecycleState.paused) {
      controller.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      controller.onAppResumed();
      // Force a fresh frame when an Android Activity re-attaches to a
      // surviving cached FlutterEngine so the new surface never stays blank.
      WidgetsBinding.instance.scheduleForcedFrame();
    }
  }

  Future<void> _triggerUnlock() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    await ref.read(appLockControllerProvider.notifier).unlockApp(
          messages: BiometricPromptMessages.fromL10n(
            l10n,
            reason: l10n.biometricPromptApp,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final lockState = ref.watch(appLockControllerProvider);
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    if (!lockState.appLocked) {
      _autoPromptedForCurrentLock = false;
      return widget.child;
    }

    if (!_autoPromptedForCurrentLock && !lockState.authenticating) {
      _autoPromptedForCurrentLock = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _triggerUnlock();
      });
    }

    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: Material(
            color: tokens.canvas,
            child: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: CloudAirCard(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const BrandMark(size: 56),
                          const SizedBox(height: 18),
                          Text(
                            l10n.biometricAppLockedTitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: tokens.ink,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.biometricAppLockedSubtitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: tokens.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 22),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: lockState.authenticating
                                  ? null
                                  : _triggerUnlock,
                              icon: lockState.authenticating
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      LucideIcons.fingerprint,
                                      size: 18,
                                    ),
                              label: Text(l10n.biometricUnlockButton),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
