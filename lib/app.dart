import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config/app_constants.dart';
import 'core/l10n/generated/app_localizations.dart';
import 'core/providers/app_providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/cloud_air_theme.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/auth/presentation/auth_feedback_host.dart';
import 'features/share_inbox/presentation/share_inbox_host.dart';
import 'features/update/presentation/app_update_host.dart';
import 'features/vault/presentation/vault_controller.dart';
import 'shared/widgets/app_lock_gate.dart';

/// Root Flutter widget configuring Cloud Air themes, bilingual localization,
/// and the role-guarded [GoRouter].
///
/// Also triggers the daily anonymous telemetry check after the first frame and
/// whenever the app returns to the foreground; no background scheduler is used.
class Zdir5App extends ConsumerStatefulWidget {
  const Zdir5App({super.key});

  @override
  ConsumerState<Zdir5App> createState() => _Zdir5AppState();
}

class _Zdir5AppState extends ConsumerState<Zdir5App>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(telemetryServiceProvider).checkAndReport());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(telemetryServiceProvider).checkAndReport());
      unawaited(
        ref.read(authControllerProvider.notifier).retryPendingVerification(),
      );
      if (ref.exists(vaultControllerProvider)) {
        ref.read(vaultControllerProvider.notifier).syncIdleTimeout();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final localePref = ref.watch(localePreferenceProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: CloudAirTheme.light(),
      darkTheme: CloudAirTheme.dark(),
      themeMode: themeMode,
      locale: localePref.toLocale(),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      builder: (context, child) {
        // Keep status bar icon brightness aligned with the active theme so
        // pages without an AppBar (e.g. the feature shell) never inherit the
        // light-icon overlay style left behind by the black video player.
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: AppLockGate(
            child: AuthFeedbackHost(
              child: ShareInboxHost(
                child: AppUpdateHost(
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );
      },
      routerConfig: router,
    );
  }
}
