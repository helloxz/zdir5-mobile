import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/preferences_service.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_theme.dart';
import 'package:zdir5_mobile/core/update/app_update_service.dart';
import 'package:zdir5_mobile/features/update/presentation/app_update_dialog.dart';

class _NoopRemoteClient implements AppUpdateRemoteClient {
  @override
  Future<List<RemotePublicEntry>> listEntries(String remotePath) async =>
      const [];

  @override
  Future<String> fetchReadme(String remotePath) async => '';

  @override
  void close() {}
}

void main() {
  testWidgets('AppUpdateDialog renders notes and triggers browser download',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final prefs = PreferencesService(sp);
    Uri? openedUri;
    final updateService = AppUpdateService(
      prefs,
      client: _NoopRemoteClient(),
      isSupportedPlatform: true,
      openUrl: (uri) async {
        openedUri = uri;
        return true;
      },
    );

    AppUpdateDialogAction? outcome;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          appUpdateServiceProvider.overrideWithValue(updateService),
        ],
        child: MaterialApp(
          theme: CloudAirTheme.light(),
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    outcome = await AppUpdateDialog.show(
                      context: context,
                      result: const AppUpdateCheckResult(
                        currentVersion: '0.0.6',
                        latestVersion: '0.0.7',
                        hasUpdate: true,
                        notes: '## 0.0.7\n* 新增应用内更新检查',
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('发现新版本'), findsOneWidget);
    expect(find.text('v0.0.6 → v0.0.7'), findsOneWidget);
    expect(find.textContaining('新增应用内更新检查'), findsOneWidget);

    await tester.tap(find.text('前往下载'));
    await tester.pumpAndSettle();

    expect(openedUri, Uri.parse(kAppUpdateDownloadUrl));
    expect(outcome, AppUpdateDialogAction.download);
  });

  testWidgets('AppUpdateDialog skip button persists skipped version',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final prefs = PreferencesService(sp);
    final updateService = AppUpdateService(
      prefs,
      client: _NoopRemoteClient(),
      isSupportedPlatform: true,
    );

    AppUpdateDialogAction? outcome;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          appUpdateServiceProvider.overrideWithValue(updateService),
        ],
        child: MaterialApp(
          theme: CloudAirTheme.light(),
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    outcome = await AppUpdateDialog.show(
                      context: context,
                      result: const AppUpdateCheckResult(
                        currentVersion: '0.0.6',
                        latestVersion: '0.0.7',
                        hasUpdate: true,
                        notes: '',
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('新版本已发布，前往浏览器下载最新安装包。'), findsOneWidget);

    await tester.tap(find.text('忽略此版本'));
    await tester.pumpAndSettle();

    expect(outcome, AppUpdateDialogAction.skip);
    expect(prefs.getUpdateSkippedVersion(), '0.0.7');
  });
}
