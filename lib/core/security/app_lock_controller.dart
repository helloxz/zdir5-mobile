import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../storage/preferences_service.dart';
import 'biometric_auth_service.dart';

/// Immutable state for the local biometric / device credential lock.
class AppLockState {
  const AppLockState({
    required this.mode,
    required this.appLocked,
    required this.vaultGatePassed,
    this.authenticating = false,
  });

  /// Configured protection scope (`off`, `vaultOnly`, or `appWide`).
  final BiometricLockMode mode;

  /// Whether the full-app lock overlay is currently blocking the UI.
  final bool appLocked;

  /// Whether the user has passed the biometric check for viewing unlocked
  /// Vault content in the current active session (relevant when [mode] is
  /// [BiometricLockMode.vaultOnly]).
  final bool vaultGatePassed;

  /// Whether a native biometric authentication dialog is currently in flight.
  final bool authenticating;

  /// Whether viewing unlocked Vault content currently requires a biometric
  /// check first. The locked Vault auth screen is never gated by this check.
  bool get requiresVaultBiometricGate =>
      mode == BiometricLockMode.vaultOnly && !vaultGatePassed;

  AppLockState copyWith({
    BiometricLockMode? mode,
    bool? appLocked,
    bool? vaultGatePassed,
    bool? authenticating,
  }) {
    return AppLockState(
      mode: mode ?? this.mode,
      appLocked: appLocked ?? this.appLocked,
      vaultGatePassed: vaultGatePassed ?? this.vaultGatePassed,
      authenticating: authenticating ?? this.authenticating,
    );
  }
}

/// Manages local biometric app lock and Vault entry gate without background
/// privacy blur overlays.
class AppLockController extends Notifier<AppLockState> {
  /// Background grace window before re-locking to avoid annoying prompts when
  /// briefly switching apps (e.g. picking photos or copying a link).
  static const Duration backgroundGracePeriod = Duration(seconds: 15);

  DateTime? _pausedAt;

  @override
  AppLockState build() {
    final mode = ref.watch(preferencesServiceProvider).getBiometricLockMode();
    return AppLockState(
      mode: mode,
      appLocked: mode == BiometricLockMode.appWide,
      vaultGatePassed: mode != BiometricLockMode.vaultOnly,
    );
  }

  /// Checks whether the current device supports biometric or passcode auth.
  Future<bool> isDeviceSupported() {
    return ref.read(biometricAuthServiceProvider).isSupported();
  }

  /// Updates the biometric lock [mode].
  ///
  /// Turning protection on or changing between protected modes verifies the
  /// user's biometric/device credential first to prevent self-lockout.
  Future<bool> setMode(
    BiometricLockMode mode, {
    required BiometricPromptMessages messages,
  }) async {
    if (mode == state.mode) return true;
    final auth = ref.read(biometricAuthServiceProvider);

    if (mode != BiometricLockMode.off || state.mode != BiometricLockMode.off) {
      final supported = await auth.isSupported();
      if (mode != BiometricLockMode.off && !supported) {
        return false;
      }
      if (supported) {
        state = state.copyWith(authenticating: true);
        final bool ok;
        try {
          ok = await auth.authenticate(messages: messages);
        } finally {
          state = state.copyWith(authenticating: false);
        }
        if (!ok) return false;
      }
    }

    await ref.read(preferencesServiceProvider).setBiometricLockMode(mode);
    state = AppLockState(
      mode: mode,
      appLocked: false,
      vaultGatePassed: true,
    );
    return true;
  }

  /// Prompts biometric auth to unlock the full-app lock screen.
  Future<bool> unlockApp({required BiometricPromptMessages messages}) async {
    if (!state.appLocked || state.authenticating) return !state.appLocked;
    state = state.copyWith(authenticating: true);
    var ok = false;
    try {
      ok = await ref
          .read(biometricAuthServiceProvider)
          .authenticate(messages: messages);
    } finally {
      state = state.copyWith(
        authenticating: false,
        appLocked: !ok,
        vaultGatePassed: ok ? true : state.vaultGatePassed,
      );
    }
    return ok;
  }

  /// Prompts biometric auth before revealing unlocked Vault content when
  /// [BiometricLockMode.vaultOnly] is enabled.
  Future<bool> passVaultGate({required BiometricPromptMessages messages}) async {
    if (!state.requiresVaultBiometricGate || state.authenticating) {
      return !state.requiresVaultBiometricGate;
    }
    state = state.copyWith(authenticating: true);
    var ok = false;
    try {
      ok = await ref
          .read(biometricAuthServiceProvider)
          .authenticate(messages: messages);
    } finally {
      state = state.copyWith(
        authenticating: false,
        vaultGatePassed: ok,
      );
    }
    return ok;
  }

  /// Runs a guarded one-shot biometric prompt (e.g. Vault quick-unlock) while
  /// preventing concurrent prompts and background grace timers from interfering
  /// during the native OS dialog.
  Future<bool> authenticateWithGuard({
    required BiometricPromptMessages messages,
  }) async {
    if (state.authenticating) return false;
    state = state.copyWith(authenticating: true);
    try {
      return await ref
          .read(biometricAuthServiceProvider)
          .authenticate(messages: messages);
    } finally {
      state = state.copyWith(authenticating: false);
    }
  }

  /// Marks the Vault biometric gate as passed after a successful explicit
  /// Vault unlock (master password or biometric quick unlock).
  void markVaultGatePassed() {
    if (state.mode == BiometricLockMode.vaultOnly && !state.vaultGatePassed) {
      state = state.copyWith(vaultGatePassed: true);
    }
  }

  /// Re-arms the Vault biometric gate so the next view of unlocked Vault
  /// content requires biometric verification again. Never triggers a prompt on
  /// its own and never gates the locked Vault screen or the lock action.
  void resetVaultGate() {
    if (state.mode == BiometricLockMode.vaultOnly && state.vaultGatePassed) {
      state = state.copyWith(vaultGatePassed: false);
    }
  }

  /// Records the timestamp when the app transitions to background.
  void onAppPaused({DateTime? now}) {
    if (state.authenticating) return;
    _pausedAt ??= now ?? DateTime.now();
  }

  /// Re-engages app lock or Vault gate if the app stayed in background past
  /// [backgroundGracePeriod].
  void onAppResumed({DateTime? now}) {
    final pausedAt = _pausedAt;
    _pausedAt = null;
    if (pausedAt == null || state.authenticating) return;

    final elapsed = (now ?? DateTime.now()).difference(pausedAt);
    if (elapsed < backgroundGracePeriod) return;

    if (state.mode == BiometricLockMode.appWide) {
      state = state.copyWith(appLocked: true);
    } else if (state.mode == BiometricLockMode.vaultOnly) {
      state = state.copyWith(vaultGatePassed: false);
    }
  }
}

/// Global Riverpod provider for local biometric lock state.
final appLockControllerProvider =
    NotifierProvider<AppLockController, AppLockState>(
  AppLockController.new,
);
