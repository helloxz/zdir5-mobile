import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/account/data/account_repository.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/downloads/data/offline_downloads_repository.dart';
import '../../features/files/data/files_repository.dart';
import '../../features/files/data/thumbnail_cache_service.dart';
import '../../features/preview/data/audio_player_service.dart';
import '../../features/preview/data/preview_repository.dart';
import '../../features/servers/data/server_repository.dart';
import '../../features/shares/data/shares_repository.dart';
import '../../features/share_inbox/data/share_inbox_service.dart';
import '../../features/system/data/system_status_repository.dart';
import '../../features/transfers/data/transfer_repository.dart';
import '../../features/trash/data/trash_repository.dart';
import '../../features/vault/data/vault_cache_service.dart';
import '../../features/vault/data/vault_repository.dart';
import '../config/app_constants.dart';
import '../database/app_database.dart';
import '../entitlements/entitlements_repository.dart';
import '../network/zdir_api_client.dart';
import '../security/biometric_auth_service.dart';
import '../storage/preferences_service.dart';
import '../storage/secure_storage_service.dart';
import '../telemetry/telemetry_service.dart';
import '../update/app_update_service.dart';

/// Must be overridden at application startup with an initialized [SharedPreferences].
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden in main()');
});

/// Lightweight key-value preference store provider.
final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  return PreferencesService(ref.watch(sharedPreferencesProvider));
});

/// Platform-encrypted credential storage provider.
final secureStorageServiceProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService(PlatformSecureKeyValueStore());
});

/// Anonymous, opt-out daily usage telemetry service.
final telemetryServiceProvider = Provider<TelemetryService>((ref) {
  final service = TelemetryService(ref.watch(preferencesServiceProvider));
  ref.onDispose(service.dispose);
  return service;
});

/// Android-only in-app update discovery service backed by `soft.xiaoz.org`.
final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  final service = AppUpdateService(
    ref.watch(preferencesServiceProvider),
    userAgent: ref.watch(appUserAgentProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Manages and persists the anonymous usage telemetry preference.
class TelemetryEnabledNotifier extends Notifier<bool> {
  @override
  bool build() {
    return ref.watch(preferencesServiceProvider).getTelemetryEnabled();
  }

  /// Persists the opt-in/opt-out choice and checks for a due report when
  /// re-enabled; disabling immediately prevents pending retries.
  Future<void> setEnabled(bool enabled) async {
    await ref.read(preferencesServiceProvider).setTelemetryEnabled(enabled);
    state = enabled;
    if (enabled) {
      unawaited(ref.read(telemetryServiceProvider).checkAndReport());
    }
  }
}

final telemetryEnabledProvider =
    NotifierProvider<TelemetryEnabledNotifier, bool>(
  TelemetryEnabledNotifier.new,
);

/// Local Drift SQLite database provider.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Custom `User-Agent` attached to every Zdir API request.
///
/// Overridden in `main()` with the value resolved from the installed package
/// metadata; unit tests that do not override it receive a stable fallback.
final appUserAgentProvider = Provider<String>((ref) {
  return AppConstants.fallbackUserAgent;
});

/// Factory for creating server-scoped [ZdirApiClient] instances.
final apiClientFactoryProvider = Provider<ZdirApiClientFactory>((ref) {
  final factory = ZdirApiClientFactory(
    ref.watch(secureStorageServiceProvider),
    userAgent: ref.watch(appUserAgentProvider),
  );
  ref.onDispose(factory.close);
  return factory;
});

/// Multi-server profile repository provider.
final serverRepositoryProvider = Provider<ServerRepository>((ref) {
  return ServerRepository(
    database: ref.watch(appDatabaseProvider),
    preferences: ref.watch(preferencesServiceProvider),
    secureStorage: ref.watch(secureStorageServiceProvider),
  );
});

/// Authentication repository provider.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    database: ref.watch(appDatabaseProvider),
    secureStorage: ref.watch(secureStorageServiceProvider),
  );
});

/// Storage, directory listing, search, and thumbnail repository provider.
final filesRepositoryProvider = Provider<FilesRepository>((ref) {
  return FilesRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Two-tier memory and local disk thumbnail cache service provider.
final thumbnailCacheServiceProvider = Provider<ThumbnailCacheService>((ref) {
  return ThumbnailCacheService(
    filesRepository: ref.watch(filesRepositoryProvider),
  );
});

/// Native preview, text editing, and temporary media download repository provider.
final previewRepositoryProvider = Provider<PreviewRepository>((ref) {
  return PreviewRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    secureStorage: ref.watch(secureStorageServiceProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Background-capable audio player service provider.
final audioPlayerServiceProvider = Provider<AudioPlayerService>((ref) {
  return AudioPlayerService();
});

/// Streaming upload (single/chunked/S3 direct) and resumable download repository.
final transferRepositoryProvider = Provider<TransferRepository>((ref) {
  return TransferRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Administrator share link management repository (`/api/v1/shares`).
final sharesRepositoryProvider = Provider<SharesRepository>((ref) {
  return SharesRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Administrator trash recovery and purge repository (`/api/v1/trash`).
final trashRepositoryProvider = Provider<TrashRepository>((ref) {
  return TrashRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Regular user self-service account & WebDAV repository (`/api/v1/account/*`).
final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return AccountRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Administrator Pro entitlement status repository (`/api/v1/entitlements`).
final entitlementsRepositoryProvider = Provider<EntitlementsRepository>((ref) {
  return EntitlementsRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Administrator offline downloads (`aria2-next`) repository (`/api/v1/downloads/*`).
final offlineDownloadsRepositoryProvider =
    Provider<OfflineDownloadsRepository>((ref) {
  return OfflineDownloadsRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Platform biometric / device-credential authentication service (`local_auth`).
final biometricAuthServiceProvider = Provider<BiometricAuthService>((ref) {
  return LocalAuthBiometricService();
});

/// Isolated temporary cache directory for decrypted Vault preview files.
final vaultCacheServiceProvider = Provider<VaultCacheService>((ref) {
  return VaultCacheService();
});

/// Administrator Encrypted Vault repository (`/api/v1/vault/*`).
final vaultRepositoryProvider = Provider<VaultRepository>((ref) {
  return VaultRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    secureStorage: ref.watch(secureStorageServiceProvider),
    vaultCache: ref.watch(vaultCacheServiceProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Administrator live server status repository (`GET /api/v1/system/status`).
final systemStatusRepositoryProvider = Provider<SystemStatusRepository>((ref) {
  return SystemStatusRepository(
    clientFactory: ref.watch(apiClientFactoryProvider),
    onUnauthorized: (serverId) {
      ref
          .read(authControllerProvider.notifier)
          .handleSessionExpired(serverId: serverId);
    },
  );
});

/// Platform bridge and staging manager for OS Share-To-Zdir5 batches.
final shareInboxServiceProvider = Provider<ShareInboxService>((ref) {
  final service = ShareInboxService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

/// Manages and persists the active [ThemeMode].
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    return ref.watch(preferencesServiceProvider).getThemeMode();
  }

  /// Updates the active theme mode and persists it to preferences.
  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    await ref.read(preferencesServiceProvider).setThemeMode(mode);
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

/// Manages and persists the active [AppLocalePreference].
class LocalePreferenceNotifier extends Notifier<AppLocalePreference> {
  @override
  AppLocalePreference build() {
    return ref.watch(preferencesServiceProvider).getLocalePreference();
  }

  /// Updates the selected display language and persists it to preferences.
  Future<void> setLocalePreference(AppLocalePreference preference) async {
    state = preference;
    await ref.read(preferencesServiceProvider).setLocalePreference(preference);
  }
}

final localePreferenceProvider =
    NotifierProvider<LocalePreferenceNotifier, AppLocalePreference>(
  LocalePreferenceNotifier.new,
);

/// Reads the installed application version string (e.g. `0.0.1` or `0.1.0-beta`)
/// from platform package metadata populated by `pubspec.yaml` or CI `--build-name`.
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return info.version;
});
