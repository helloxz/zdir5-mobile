import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/config/app_user_agent.dart';
import 'core/database/app_database.dart';
import 'core/providers/app_providers.dart';
import 'core/storage/preferences_service.dart';
import 'core/storage/secure_storage_service.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/servers/data/server_repository.dart';
import 'features/vault/data/vault_cache_service.dart';

/// Application entry point initializing platform bindings, native media_kit
/// libraries, synchronous [SharedPreferences], the versioned `User-Agent`, and
/// the purely local initial [AuthState] before mounting [ProviderScope].
///
/// Resolving local session state before `runApp` allows returning users to land
/// directly on `/files` on the very first Flutter frame while session validity
/// is verified silently in the background.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  final database = AppDatabase();
  final secureStorage = SecureStorageService(PlatformSecureKeyValueStore());

  // Run independent local startup tasks concurrently while the native launch
  // screen is visible to minimize cold-start time.
  final results = await Future.wait<Object?>([
    VaultCacheService().clearAll().catchError((_) {}),
    SharedPreferences.getInstance(),
    resolveAppUserAgent(),
  ]);
  final sharedPreferences = results[1]! as SharedPreferences;
  final userAgent = results[2]! as String;

  final serverRepository = ServerRepository(
    database: database,
    preferences: PreferencesService(sharedPreferences),
    secureStorage: secureStorage,
  );
  final initialAuthState = await resolveInitialAuthState(
    serverRepository: serverRepository,
    secureStorage: secureStorage,
  ).timeout(
    const Duration(seconds: 2),
    onTimeout: () => const AuthState.checking(),
  );

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPreferences),
        appUserAgentProvider.overrideWithValue(userAgent),
        appDatabaseProvider.overrideWith((ref) {
          ref.onDispose(database.close);
          return database;
        }),
        secureStorageServiceProvider.overrideWithValue(secureStorage),
        initialAuthStateProvider.overrideWithValue(initialAuthState),
      ],
      child: const Zdir5App(),
    ),
  );
}
