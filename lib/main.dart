import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/config/app_user_agent.dart';
import 'core/providers/app_providers.dart';
import 'features/vault/data/vault_cache_service.dart';

/// Application entry point initializing platform bindings, native media_kit
/// libraries, synchronous [SharedPreferences], and the versioned `User-Agent`
/// before mounting [ProviderScope].
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // Purge any orphaned decrypted Vault temp files left behind by a prior crash.
  await VaultCacheService().clearAll();
  final sharedPreferences = await SharedPreferences.getInstance();
  final userAgent = await resolveAppUserAgent();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPreferences),
        appUserAgentProvider.overrideWithValue(userAgent),
      ],
      child: const Zdir5App(),
    ),
  );
}
