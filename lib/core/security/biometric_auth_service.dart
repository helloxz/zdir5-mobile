import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Abstraction over platform biometric / device authentication (`local_auth`)
/// so application lock logic can be cleanly unit-tested without platform channels.
abstract interface class BiometricAuthService {
  /// Returns `true` when the device supports biometric or device-credential auth.
  Future<bool> isSupported();

  /// Prompts the user with [localizedReason] using Face ID, Touch ID,
  /// fingerprint, or device passcode fallback.
  Future<bool> authenticate({required String localizedReason});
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
  Future<bool> authenticate({required String localizedReason}) async {
    try {
      return await _auth.authenticate(
        localizedReason: localizedReason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
          useErrorDialogs: true,
        ),
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
