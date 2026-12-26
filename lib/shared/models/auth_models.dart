import 'dart:convert';
import 'dart:typed_data';

/// Authenticated account role returned by Zdir5.
enum UserRole {
  admin,
  user;

  /// Parses the backend `role` string (`"admin"` or `"user"`).
  static UserRole fromRaw(String? raw) =>
      raw == 'user' ? UserRole.user : UserRole.admin;

  String get wireValue => name;

  bool get isAdmin => this == UserRole.admin;
  bool get isRegularUser => this == UserRole.user;
}

/// Authenticated user identity returned inside `/api/v1/auth/session` and login responses.
class AuthUser {
  const AuthUser({
    required this.username,
    required this.role,
    this.storageId,
  });

  final String username;
  final UserRole role;

  /// Non-null for regular users bound to a dedicated local storage.
  final int? storageId;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final rawStorageId = json['storage_id'];
    return AuthUser(
      username: (json['username'] as String? ?? '').trim(),
      role: UserRole.fromRaw(json['role'] as String?),
      storageId: rawStorageId is num ? rawStorageId.toInt() : null,
    );
  }
}

/// Payload returned by `/auth/session`, `/auth/login`, and `/auth/login/2fa`.
class SessionPayload {
  const SessionPayload({
    required this.initialized,
    required this.authenticated,
    this.user,
    this.csrfToken,
    this.expiresAt,
    this.requires2FA = false,
    this.challengeToken,
    this.challengeExpiresAt,
  });

  final bool initialized;
  final bool authenticated;
  final AuthUser? user;
  final String? csrfToken;
  final DateTime? expiresAt;
  final bool requires2FA;
  final String? challengeToken;
  final DateTime? challengeExpiresAt;

  factory SessionPayload.fromJson(Map<String, dynamic> json) {
    final userJson = json['user'];
    final expiresRaw = json['expires_at'] as String?;
    final challengeExpiresRaw = json['challenge_expires_at'] as String?;
    return SessionPayload(
      initialized: json['initialized'] == true,
      authenticated: json['authenticated'] == true,
      user: userJson is Map<String, dynamic>
          ? AuthUser.fromJson(userJson)
          : null,
      csrfToken: json['csrf_token'] as String?,
      expiresAt: expiresRaw != null ? DateTime.tryParse(expiresRaw) : null,
      requires2FA: json['requires_2fa'] == true,
      challengeToken: json['challenge_token'] as String?,
      challengeExpiresAt: challengeExpiresRaw != null
          ? DateTime.tryParse(challengeExpiresRaw)
          : null,
    );
  }
}

/// One-time graphical captcha challenge returned by `GET /api/v1/auth/captcha`.
class CaptchaChallenge {
  const CaptchaChallenge({
    required this.id,
    required this.imageDataUri,
  });

  final String id;
  final String imageDataUri;

  factory CaptchaChallenge.fromJson(Map<String, dynamic> json) {
    return CaptchaChallenge(
      id: json['id'] as String? ?? '',
      imageDataUri: json['image'] as String? ?? '',
    );
  }

  /// Decodes the base64 PNG data URI into raw bytes for `Image.memory`.
  Uint8List? decodeImageBytes() {
    if (imageDataUri.isEmpty) return null;
    final commaIdx = imageDataUri.indexOf(',');
    final payload =
        commaIdx >= 0 ? imageDataUri.substring(commaIdx + 1) : imageDataUri;
    try {
      return base64Decode(payload.trim());
    } catch (_) {
      return null;
    }
  }
}
