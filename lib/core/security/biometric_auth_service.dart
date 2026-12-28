import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';

import '../l10n/generated/app_localizations.dart';

/// Localized copy passed to the native biometric / device-credential dialog.
///
/// `local_auth` falls back to English-only defaults when `authMessages` is
/// omitted, so call sites build this object from the active
/// [AppLocalizations] to keep every OS dialog string we control in the in-app
/// language. Truly system-owned UI (e.g. Android's device-credential screen or
/// iOS Face ID chrome) still follows the device language.
class BiometricPromptMessages {
  const BiometricPromptMessages({
    required this.reason,
    required this.signInTitle,
    required this.biometricHint,
    required this.biometricNotRecognized,
    required this.biometricSuccess,
    required this.cancelButton,
    required this.biometricRequiredTitle,
    required this.deviceCredentialsRequiredTitle,
    required this.deviceCredentialsSetupDescription,
    required this.goToSettingsButton,
    required this.goToSettingsDescription,
    required this.lockOut,
    required this.iOSGoToSettingsDescription,
    required this.fallbackTitle,
    required this.okButton,
  });

  /// Builds the full prompt copy from the active app localization.
  factory BiometricPromptMessages.fromL10n(
    AppLocalizations l10n, {
    required String reason,
  }) {
    return BiometricPromptMessages(
      reason: reason,
      signInTitle: l10n.biometricNativeTitle,
      biometricHint: l10n.biometricNativeHint,
      biometricNotRecognized: l10n.biometricNativeNotRecognized,
      biometricSuccess: l10n.biometricNativeSuccess,
      cancelButton: l10n.biometricNativeCancel,
      biometricRequiredTitle: l10n.biometricNativeBiometricRequired,
      deviceCredentialsRequiredTitle:
          l10n.biometricNativeDeviceCredentialsRequired,
      deviceCredentialsSetupDescription:
          l10n.biometricNativeDeviceCredentialsSetupDescription,
      goToSettingsButton: l10n.biometricNativeGoToSettings,
      goToSettingsDescription: l10n.biometricNativeGoToSettingsDescription,
      lockOut: l10n.biometricNativeLockOut,
      iOSGoToSettingsDescription:
          l10n.biometricNativeIosGoToSettingsDescription,
      fallbackTitle: l10n.biometricNativeFallbackTitle,
      okButton: l10n.biometricNativeOkButton,
    );
  }

  /// Primary prompt description (shown as the prompt body / reason).
  final String reason;

  /// Android `BiometricPrompt` title.
  final String signInTitle;

  /// Android `BiometricPrompt` subtitle / hint.
  final String biometricHint;

  /// Android message shown after an unrecognized biometric attempt.
  final String biometricNotRecognized;

  /// Android message shown after a successful biometric attempt.
  final String biometricSuccess;

  /// Cancel button label (Android prompt, iOS fallback alert).
  final String cancelButton;

  /// Android dialog title when biometrics are not enrolled.
  final String biometricRequiredTitle;

  /// Android dialog title when device credentials are not set up.
  final String deviceCredentialsRequiredTitle;

  /// Android description when device credentials are not set up.
  final String deviceCredentialsSetupDescription;

  /// "Go to settings" button label on both platforms.
  final String goToSettingsButton;

  /// Android "go to settings" dialog description.
  final String goToSettingsDescription;

  /// iOS alert shown after biometric lockout.
  final String lockOut;

  /// iOS "go to settings" dialog description.
  final String iOSGoToSettingsDescription;

  /// iOS passcode fallback button title.
  final String fallbackTitle;

  /// iOS fallback alert confirmation button label.
  final String okButton;
}

/// Abstraction over platform biometric / device authentication (`local_auth`)
/// so application lock logic can be cleanly unit-tested without platform channels.
abstract interface class BiometricAuthService {
  /// Returns `true` when the device supports biometric or device-credential auth.
  Future<bool> isSupported();

  /// Prompts the user using Face ID, Touch ID, fingerprint, or device passcode
  /// fallback with the localized copy in [messages].
  Future<bool> authenticate({required BiometricPromptMessages messages});
}

/// Production [BiometricAuthService] backed by `package:local_auth`.
class LocalAuthBiometricService implements BiometricAuthService {
  LocalAuthBiometricService([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isSupported() async {
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported || canCheck;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate({required BiometricPromptMessages messages}) async {
    try {
      return await _auth.authenticate(
        localizedReason: messages.reason,
        options: const AuthenticationOptions(
          // Avoid stickyAuth holding a stale FragmentActivity callback across
          // backgrounding or activity destruction on Android.
          stickyAuth: false,
          biometricOnly: false,
          useErrorDialogs: true,
        ),
        authMessages: [
          AndroidAuthMessages(
            signInTitle: messages.signInTitle,
            biometricHint: messages.biometricHint,
            biometricNotRecognized: messages.biometricNotRecognized,
            biometricSuccess: messages.biometricSuccess,
            cancelButton: messages.cancelButton,
            biometricRequiredTitle: messages.biometricRequiredTitle,
            deviceCredentialsRequiredTitle:
                messages.deviceCredentialsRequiredTitle,
            deviceCredentialsSetupDescription:
                messages.deviceCredentialsSetupDescription,
            goToSettingsButton: messages.goToSettingsButton,
            goToSettingsDescription: messages.goToSettingsDescription,
          ),
          IOSAuthMessages(
            lockOut: messages.lockOut,
            goToSettingsButton: messages.goToSettingsButton,
            goToSettingsDescription: messages.iOSGoToSettingsDescription,
            cancelButton: messages.okButton,
            localizedFallbackTitle: messages.fallbackTitle,
          ),
        ],
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
