import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:dio/dio.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/core/auth/auth_strategy.dart';
import 'package:zdir5_mobile/core/config/app_constants.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/errors/api_exception.dart';
import 'package:zdir5_mobile/core/l10n/backend_error_mapper.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/security/app_lock_controller.dart';
import 'package:zdir5_mobile/core/security/biometric_auth_service.dart';
import 'package:zdir5_mobile/core/storage/preferences_service.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_theme.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/vault/data/vault_cache_service.dart';
import 'package:zdir5_mobile/features/vault/data/vault_repository.dart';
import 'package:zdir5_mobile/features/vault/presentation/vault_controller.dart';
import 'package:zdir5_mobile/features/vault/presentation/vault_page.dart';
import 'package:zdir5_mobile/features/vault/presentation/vault_preview_pages.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';
import 'package:zdir5_mobile/shared/models/vault_models.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class _NoopVaultCache extends VaultCacheService {
  @override
  Future<void> clearAll() async {}
}

class _FakeBiometricService implements BiometricAuthService {
  _FakeBiometricService({this.supported = true, this.shouldSucceed = true});

  bool supported;
  bool shouldSucceed;
  int authCalls = 0;
  BiometricPromptMessages? lastMessages;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<bool> authenticate({required BiometricPromptMessages messages}) async {
    authCalls++;
    lastMessages = messages;
    return shouldSucceed;
  }
}

final _enL10n = lookupAppLocalizations(const Locale('en'));

BiometricPromptMessages _testMessages(String reason) =>
    BiometricPromptMessages.fromL10n(_enL10n, reason: reason);

class _FixedAuthController extends AuthController {
  _FixedAuthController(this._state);

  final AuthState _state;

  @override
  AuthState build() => _state;
}

class _FakeVaultRepository extends VaultRepository {
  _FakeVaultRepository({
    required super.secureStorage,
    required super.vaultCache,
  }) : super(
          clientFactory: ZdirApiClientFactory(secureStorage),
        );

  final List<String> calls = [];
  VaultStatus status = const VaultStatus(
    initialized: true,
    unlocked: false,
    pro: true,
    readOnly: false,
    idleTimeoutSeconds: 1800,
    remainingSeconds: 0,
  );
  bool rejectNextUnlock = false;
  final List<VaultEntry> entries = [
    VaultEntry(
      name: 'Passport.pdf',
      path: 'Passport.pdf',
      isDir: false,
      size: 204800,
      modifiedAt: DateTime(2026, 12, 27),
      modifiedAtRaw: '2026-12-27T00:00:00Z',
      encrypted: true,
    ),
  ];

  @override
  Future<VaultStatus> getStatus(Server server) async {
    calls.add('status');
    return status;
  }

  @override
  Future<VaultStatus> unlock({
    required Server server,
    required String password,
  }) async {
    calls.add('unlock');
    if (rejectNextUnlock) {
      throw const ApiException(errorKey: 'vault.password_invalid', statusCode: 403);
    }
    status = const VaultStatus(
      initialized: true,
      unlocked: true,
      pro: true,
      readOnly: false,
      idleTimeoutSeconds: 1800,
      remainingSeconds: 1800,
    );
    return status;
  }

  @override
  Future<void> lock(Server server) async {
    calls.add('lock');
    status = const VaultStatus(
      initialized: true,
      unlocked: false,
      pro: true,
      readOnly: false,
      idleTimeoutSeconds: 1800,
      remainingSeconds: 0,
    );
    await clearDecryptedCache();
  }

  @override
  Future<VaultListResult> listEntries({
    required Server server,
    String path = '',
    FileSortField sort = FileSortField.modified,
    SortOrder order = SortOrder.desc,
    int limit = 100,
    String? cursor,
  }) async {
    calls.add('list:$path');
    return VaultListResult(path: path, entries: List.unmodifiable(entries));
  }

  @override
  Future<VaultEntry> createDirectory({
    required Server server,
    required String path,
  }) async {
    calls.add('mkdir:$path');
    final dir = VaultEntry(
      name: path.split('/').last,
      path: path,
      isDir: true,
      size: 0,
      modifiedAt: DateTime(2026, 12, 27),
      modifiedAtRaw: '2026-12-27T00:00:00Z',
      encrypted: true,
    );
    entries.add(dir);
    return dir;
  }

  @override
  Future<void> deleteEntry({
    required Server server,
    required String path,
    bool recursive = false,
  }) async {
    calls.add('delete:$path');
    entries.removeWhere((e) => e.path == path);
  }
}

Server _adminServer() => Server(
      id: 7,
      name: 'NAS',
      baseUrl: 'https://nas.example.com',
      username: 'admin',
      createdAt: DateTime(2026, 12, 27),
    );

void main() {
  group('Vault cookie isolation & VaultCacheService', () {
    test('SessionCookieAuthStrategy attaches zdir_vault_session only to /vault*',
        () async {
      final rawStore = _InMemorySecureStore();
      final secure = SecureStorageService(rawStore);
      await secure.writeSessionCookie(7, 'adm_sess');
      await secure.writeVaultCookie(7, 'vlt_tok');

      final strategy = SessionCookieAuthStrategy(
        serverId: 7,
        secureStorage: secure,
      );

      final normalReq = RequestOptions(path: '/storages/1/entries', method: 'GET');
      await strategy.applyAuth(normalReq);
      expect(
        normalReq.headers[HttpHeaders.cookieHeader],
        '${AppConstants.sessionCookieName}=adm_sess',
      );

      final vaultReq = RequestOptions(path: '/vault/entries', method: 'GET');
      await strategy.applyAuth(vaultReq);
      expect(
        vaultReq.headers[HttpHeaders.cookieHeader],
        '${AppConstants.sessionCookieName}=adm_sess; ${AppConstants.vaultCookieName}=vlt_tok',
      );

      // Server clears vault cookie on lock/expiry -> local vault cookie wiped.
      await strategy.handleResponse(
        Response(
          requestOptions: vaultReq,
          headers: Headers.fromMap({
            HttpHeaders.setCookieHeader: [
              '${AppConstants.vaultCookieName}=; Path=/; Max-Age=-1; HttpOnly',
            ],
          }),
        ),
      );
      expect(await secure.readVaultCookie(7), isNull);
      expect(await secure.readSessionCookie(7), 'adm_sess');
    });

    test('VaultCacheService isolates decrypted files and wipes cleanly',
        () async {
      final sandbox = await Directory.systemTemp.createTemp('zdir5_vault_test_');
      addTearDown(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
      });

      final cache = VaultCacheService(tempDirProvider: () async => sandbox);
      final file = await cache.allocateTempFile(
        serverId: 7,
        vaultPath: 'docs/secret.pdf',
        fileName: 'secret.pdf',
      );
      await file.writeAsString('decrypted-secret-bytes');
      expect(await file.exists(), isTrue);
      expect(await cache.calculateBytes(), greaterThan(0));

      await cache.clearAll();
      expect(await file.exists(), isFalse);
      expect(await cache.calculateBytes(), 0);
    });
  });

  group('AppLockController biometric lock behavior', () {
    test('builds native biometric prompt copy from the active app locale', () {
      final zh = lookupAppLocalizations(const Locale('zh'));
      final messages = BiometricPromptMessages.fromL10n(
        zh,
        reason: zh.biometricPromptApp,
      );

      expect(messages.reason, '验证身份以解锁 Zdir5');
      expect(messages.signInTitle, '身份验证');
      expect(messages.biometricHint, '验证身份');
      expect(messages.cancelButton, '取消');
      expect(messages.fallbackTitle, '使用设备密码');
      expect(messages.lockOut, contains('生物识别已停用'));
      expect(messages.goToSettingsButton, '前往设置');
    });

    test('enables appWide mode after biometric verify and re-locks past grace',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final bio = _FakeBiometricService(supported: true, shouldSucceed: true);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          biometricAuthServiceProvider.overrideWithValue(bio),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(appLockControllerProvider.notifier);
      expect(container.read(appLockControllerProvider).mode, BiometricLockMode.off);
      expect(container.read(appLockControllerProvider).appLocked, isFalse);

      final ok = await ctrl.setMode(
        BiometricLockMode.appWide,
        messages: _testMessages('Enable lock'),
      );
      expect(ok, isTrue);
      expect(bio.authCalls, 1);
      expect(
        container.read(appLockControllerProvider).mode,
        BiometricLockMode.appWide,
      );

      // Brief background (< 15s) does NOT re-lock.
      final t0 = DateTime(2026, 12, 27, 10, 0, 0);
      ctrl.onAppPaused(now: t0);
      ctrl.onAppResumed(now: t0.add(const Duration(seconds: 5)));
      expect(container.read(appLockControllerProvider).appLocked, isFalse);

      // Longer background (>= 15s) re-engages full-app lock.
      ctrl.onAppPaused(now: t0);
      ctrl.onAppResumed(now: t0.add(const Duration(seconds: 20)));
      expect(container.read(appLockControllerProvider).appLocked, isTrue);

      final unlocked = await ctrl.unlockApp(
        messages: _testMessages('Unlock'),
      );
      expect(unlocked, isTrue);
      expect(container.read(appLockControllerProvider).appLocked, isFalse);
    });

    test('vaultOnly gate passes after unlock and re-arms on background timeout',
        () async {
      SharedPreferences.setMockInitialValues({
        'pref_biometric_lock_mode': 'vaultOnly',
      });
      final prefs = await SharedPreferences.getInstance();
      final bio = _FakeBiometricService(supported: true, shouldSucceed: true);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          biometricAuthServiceProvider.overrideWithValue(bio),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(appLockControllerProvider.notifier);
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isTrue,
      );
      await ctrl.passVaultGate(messages: _testMessages('Open Vault'));
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isFalse,
      );

      // Long background re-arms the gate; short background does not.
      final t0 = DateTime(2026, 12, 27, 10, 0, 0);
      ctrl.onAppPaused(now: t0);
      ctrl.onAppResumed(now: t0.add(const Duration(seconds: 5)));
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isFalse,
      );
      ctrl.onAppPaused(now: t0);
      ctrl.onAppResumed(now: t0.add(const Duration(seconds: 20)));
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isTrue,
      );

      // Explicit unlock success clears the gate without another prompt.
      ctrl.markVaultGatePassed();
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isFalse,
      );

      // Explicit reset only re-arms when currently passed.
      ctrl.resetVaultGate();
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isTrue,
      );
      ctrl.resetVaultGate();
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isTrue,
      );
    });
  });

  group('VaultController lifecycle & security boundaries', () {
    test('admin unlocks, browses, creates folder, locks and wipes decrypted cache',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final sandbox = await Directory.systemTemp.createTemp('zdir5_vctrl_');
      addTearDown(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
      });

      final secure = SecureStorageService(_InMemorySecureStore());
      final cache = VaultCacheService(tempDirProvider: () async => sandbox);
      final repo = _FakeVaultRepository(secureStorage: secure, vaultCache: cache);
      final bio = _FakeBiometricService(supported: true, shouldSucceed: true);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureStorageServiceProvider.overrideWithValue(secure),
          vaultCacheServiceProvider.overrideWithValue(cache),
          vaultRepositoryProvider.overrideWithValue(repo),
          biometricAuthServiceProvider.overrideWithValue(bio),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: _adminServer(),
                user: const AuthUser(username: 'admin', role: UserRole.admin),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(vaultControllerProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(vaultControllerProvider).isUnlocked, isFalse);

      final ctrl = container.read(vaultControllerProvider.notifier);
      await ctrl.unlock(password: 'my-secret-pass', saveForBiometric: true);
      expect(container.read(vaultControllerProvider).isUnlocked, isTrue);
      expect(container.read(vaultControllerProvider).entries.length, 1);
      expect(await secure.readVaultPassword(7), 'my-secret-pass');

      // Write a decrypted cache file and verify lock wipes it immediately.
      final temp = await cache.allocateTempFile(
        serverId: 7,
        vaultPath: 'Passport.pdf',
        fileName: 'Passport.pdf',
      );
      await temp.writeAsString('secret');
      expect(await temp.exists(), isTrue);

      await ctrl.createFolder('PrivateDocs');
      expect(container.read(vaultControllerProvider).entries.length, 2);

      await ctrl.lock();
      expect(container.read(vaultControllerProvider).isUnlocked, isFalse);
      expect(container.read(vaultControllerProvider).entries, isEmpty);
      expect(await temp.exists(), isFalse);

      // Re-unlock via biometrics using stored master password.
      final bioOk = await ctrl.unlockWithBiometrics(
        messages: _testMessages('Vault'),
      );
      expect(bioOk, isTrue);
      expect(container.read(vaultControllerProvider).isUnlocked, isTrue);

      // If remote password changed, stale biometric password is cleared.
      await ctrl.lock();
      repo.rejectNextUnlock = true;
      await expectLater(
        ctrl.unlockWithBiometrics(messages: _testMessages('Vault')),
        throwsA(isA<ApiException>()),
      );
      expect(await secure.readVaultPassword(7), isNull);
    });

    test('vaultOnly manual lock never re-triggers the biometric gate', () async {
      SharedPreferences.setMockInitialValues({
        'pref_biometric_lock_mode': 'vaultOnly',
      });
      final prefs = await SharedPreferences.getInstance();
      final sandbox = await Directory.systemTemp.createTemp('zdir5_vgate_');
      addTearDown(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
      });

      final secure = SecureStorageService(_InMemorySecureStore());
      final cache = VaultCacheService(tempDirProvider: () async => sandbox);
      final repo = _FakeVaultRepository(secureStorage: secure, vaultCache: cache);
      final bio = _FakeBiometricService(supported: true, shouldSucceed: true);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureStorageServiceProvider.overrideWithValue(secure),
          vaultCacheServiceProvider.overrideWithValue(cache),
          vaultRepositoryProvider.overrideWithValue(repo),
          biometricAuthServiceProvider.overrideWithValue(bio),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: _adminServer(),
                user: const AuthUser(username: 'admin', role: UserRole.admin),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(vaultControllerProvider);
      await Future<void>.delayed(Duration.zero);
      final appLock = container.read(appLockControllerProvider.notifier);
      final vault = container.read(vaultControllerProvider.notifier);
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isTrue,
      );

      // Master-password unlock marks the gate passed without biometrics.
      await vault.unlock(password: 'my-secret-pass', saveForBiometric: true);
      expect(container.read(vaultControllerProvider).isUnlocked, isTrue);
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isFalse,
      );
      expect(bio.authCalls, 0);

      // Manual lock must not re-arm a biometric prompt.
      await vault.lock();
      expect(container.read(vaultControllerProvider).isUnlocked, isFalse);
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isFalse,
      );
      expect(bio.authCalls, 0);

      // Background timeout re-arms the gate; biometric quick unlock then asks
      // for biometrics only once with no follow-up gate prompt.
      final t0 = DateTime(2026, 12, 27, 10, 0, 0);
      appLock.onAppPaused(now: t0);
      appLock.onAppResumed(now: t0.add(const Duration(seconds: 20)));
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isTrue,
      );
      final bioOk = await vault.unlockWithBiometrics(
        messages: _testMessages('Vault'),
      );
      expect(bioOk, isTrue);
      expect(bio.authCalls, 1);
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isFalse,
      );

      await vault.lock();
      expect(bio.authCalls, 1);
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isFalse,
      );
    });

    test('regular user never calls Vault endpoints', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final secure = SecureStorageService(_InMemorySecureStore());
      final cache = VaultCacheService();
      final repo = _FakeVaultRepository(secureStorage: secure, vaultCache: cache);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureStorageServiceProvider.overrideWithValue(secure),
          vaultCacheServiceProvider.overrideWithValue(cache),
          vaultRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: _adminServer(),
                user: const AuthUser(
                  username: 'alice',
                  role: UserRole.user,
                  storageId: 1,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(vaultControllerProvider);
      await Future<void>.delayed(Duration.zero);
      expect(repo.calls, isEmpty);
    });

    test('BackendErrorMapper translates vault errors including rate limit', () {
      const zh = Locale('zh');
      const en = Locale('en');

      expect(
        VaultRepository.wireSortField(FileSortField.modified),
        'modified_at',
      );
      expect(VaultRepository.wireSortField(FileSortField.name), 'name');
      expect(VaultRepository.wireSortField(FileSortField.size), 'size');

      expect(
        BackendErrorMapper.translate('vault.password_invalid', zh),
        contains('密码不正确'),
      );
      expect(
        BackendErrorMapper.translate(
          'vault.rate_limited',
          en,
          retryAfterSeconds: 120,
        ),
        contains('2 minutes'),
      );
    });

    test('VaultPreviewLauncher.resolveImageGallery filters sibling images', () {
      VaultEntry makeEntry(
        String name, {
        bool isDir = false,
        int size = 1024,
        bool corrupted = false,
      }) =>
          VaultEntry(
            name: name,
            path: name,
            isDir: isDir,
            size: size,
            modifiedAt: DateTime.utc(2026, 12, 27),
            modifiedAtRaw: '2026-12-27T00:00:00Z',
            encrypted: !isDir,
            corrupted: corrupted,
          );

      final folder = makeEntry('photos', isDir: true, size: 0);
      final img1 = makeEntry('a.webp');
      final doc = makeEntry('note.md', size: 256);
      final corruptedImg = makeEntry('broken.jpg', corrupted: true);
      final img2 = makeEntry('b.png', size: 2048);

      final resolved = VaultPreviewLauncher.resolveImageGallery(
        target: img2,
        siblings: [folder, img1, doc, corruptedImg, img2],
      );
      expect(resolved.images.map((e) => e.path).toList(), ['a.webp', 'b.png']);
      expect(resolved.initialIndex, 1);

      final fallback = VaultPreviewLauncher.resolveImageGallery(
        target: img1,
        siblings: [folder, doc],
      );
      expect(fallback.images.map((e) => e.path).toList(), ['a.webp']);
      expect(fallback.initialIndex, 0);
    });
  });

  group('VaultPage biometric gate UX', () {
    testWidgets('vaultOnly locks directly without re-prompting biometrics', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'pref_biometric_lock_mode': 'vaultOnly',
      });
      final prefs = await SharedPreferences.getInstance();
      final secure = SecureStorageService(_InMemorySecureStore());
      final cache = _NoopVaultCache();
      final repo = _FakeVaultRepository(secureStorage: secure, vaultCache: cache);
      final bio = _FakeBiometricService(supported: true, shouldSucceed: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureStorageServiceProvider.overrideWithValue(secure),
            vaultCacheServiceProvider.overrideWithValue(cache),
            vaultRepositoryProvider.overrideWithValue(repo),
            biometricAuthServiceProvider.overrideWithValue(bio),
            authControllerProvider.overrideWith(
              () => _FixedAuthController(
                AuthState(
                  status: AuthStatus.authenticated,
                  server: _adminServer(),
                  user: const AuthUser(
                    username: 'admin',
                    role: UserRole.admin,
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: CloudAirTheme.light(),
            locale: const Locale('en'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: VaultPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Locked Vault renders directly with no biometric gate prompt.
      expect(find.text(_enL10n.vaultLockedTitle), findsOneWidget);
      expect(find.text(_enL10n.vaultBiometricGateTitle), findsNothing);
      expect(bio.authCalls, 0);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(VaultPage)),
        listen: false,
      );

      await container
          .read(vaultControllerProvider.notifier)
          .unlock(password: 'my-secret-pass');
      await tester.pump();
      expect(find.text('Passport.pdf'), findsOneWidget);
      expect(bio.authCalls, 0);

      await tester.tap(find.byTooltip(_enL10n.vaultLockNowAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(_enL10n.vaultLockedTitle), findsOneWidget);
      expect(find.text(_enL10n.vaultBiometricGateTitle), findsNothing);
      expect(
        container.read(appLockControllerProvider).requiresVaultBiometricGate,
        isFalse,
      );
      expect(bio.authCalls, 0);

      // Background timeout while unlocked still gates content; when the
      // biometric prompt is cancelled, the gate card offers a lock fallback.
      await container
          .read(vaultControllerProvider.notifier)
          .unlock(password: 'my-secret-pass');
      await tester.pump();
      bio.shouldSucceed = false;
      final appLock = container.read(appLockControllerProvider.notifier);
      final t0 = DateTime(2026, 12, 27, 10, 0, 0);
      appLock.onAppPaused(now: t0);
      appLock.onAppResumed(now: t0.add(const Duration(seconds: 20)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(_enL10n.vaultBiometricGateTitle), findsOneWidget);
      expect(bio.authCalls, 1);

      await tester.tap(find.text(_enL10n.vaultLockNowAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(_enL10n.vaultLockedTitle), findsOneWidget);
      expect(container.read(vaultControllerProvider).isUnlocked, isFalse);

      // Let the lock success SnackBar expire before the test ends.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}
