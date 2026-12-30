import 'dart:async';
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
import 'package:zdir5_mobile/features/vault/presentation/vault_upload_queue.dart';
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
  Completer<void>? listGate;
  Completer<void>? unlockGate;
  Completer<void>? downloadGate;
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
    final gate = unlockGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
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
    final gate = listGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    return VaultListResult(path: path, entries: List.unmodifiable(entries));
  }

  @override
  Future<String> readTextPreview({
    required Server server,
    required String path,
  }) async {
    calls.add('text:$path');
    return 'TOP_SECRET_VAULT_CONTENT';
  }

  @override
  Future<File> downloadToVaultCache({
    required Server server,
    required VaultEntry entry,
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
    int? maxBytes,
  }) async {
    calls.add('download:${entry.path}');
    final gate = downloadGate;
    if (gate != null && !gate.isCompleted) {
      if (cancelToken != null) {
        await Future.any<void>([
          gate.future,
          cancelToken.whenCancel.then((_) {}),
        ]);
      } else {
        await gate.future;
      }
    }
    if (cancelToken?.isCancelled ?? false) {
      throw const ApiException(errorKey: 'ui.errors.aborted');
    }
    throw const ApiException(errorKey: 'ui.errors.network');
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

  final List<String> uploadCalls = [];
  final Map<String, Completer<void>> uploadGates = {};
  final Map<String, Object> uploadErrors = {};

  @override
  Future<VaultEntry> uploadFile({
    required Server server,
    required String directory,
    required File file,
    required String fileName,
    bool overwrite = false,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    final label =
        '$fileName@$directory${overwrite ? ':overwrite' : ''}';
    uploadCalls.add(label);
    calls.add('upload:$label');
    onProgress?.call(0, 100);
    final gate = uploadGates[fileName];
    if (gate != null) {
      if (cancelToken != null) {
        await Future.any<void>([
          gate.future,
          cancelToken.whenCancel.then((_) {}),
        ]);
      } else {
        await gate.future;
      }
    }
    if (cancelToken?.isCancelled ?? false) {
      throw const ApiException(errorKey: 'ui.errors.network');
    }
    final error = uploadErrors.remove(fileName);
    if (error != null) throw error;
    onProgress?.call(100, 100);
    return VaultEntry(
      name: fileName,
      path: directory.isEmpty ? fileName : '$directory/$fileName',
      isDir: false,
      size: 100,
      modifiedAt: DateTime(2026, 12, 27),
      modifiedAtRaw: '2026-12-27T00:00:00Z',
      encrypted: true,
    );
  }
}

ProviderContainer _vaultContainer({
  required SharedPreferences prefs,
  required SecureStorageService secure,
  required VaultCacheService cache,
  required _FakeVaultRepository repo,
  required _FakeBiometricService bio,
}) {
  return ProviderContainer(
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
}

Future<void> _waitUntil(bool Function() predicate) async {
  for (var i = 0; i < 200; i++) {
    if (predicate()) return;
    await Future<void>.delayed(Duration.zero);
  }
  fail('Condition was not met in time');
}

Future<File> _writeTempFile(Directory dir, String name, int bytes) async {
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(List<int>.filled(bytes, 7));
  return file;
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate,
) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (predicate()) {
      await tester.pump();
      return;
    }
  }
  fail('Widget condition was not met in time');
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

  group('Vault upload queue', () {
    test('runs sequentially, snapshots target directory, refreshes once',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final sandbox = await Directory.systemTemp.createTemp('zdir5_uq_seq_');
      addTearDown(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
      });
      final secure = SecureStorageService(_InMemorySecureStore());
      final cache = VaultCacheService(tempDirProvider: () async => sandbox);
      final repo = _FakeVaultRepository(secureStorage: secure, vaultCache: cache);
      final bio = _FakeBiometricService();
      final container = _vaultContainer(
        prefs: prefs,
        secure: secure,
        cache: cache,
        repo: repo,
        bio: bio,
      );
      addTearDown(container.dispose);

      container.read(vaultControllerProvider);
      await Future<void>.delayed(Duration.zero);
      final vault = container.read(vaultControllerProvider.notifier);
      await vault.unlock(password: 'my-secret-pass');
      await vault.loadDirectory('docs');
      final a = await _writeTempFile(sandbox, 'a.bin', 120);
      final b = await _writeTempFile(sandbox, 'b.bin', 60);
      final c = await _writeTempFile(sandbox, 'c.bin', 30);

      repo.uploadGates['a.bin'] = Completer<void>();
      final listCallsBefore =
          repo.calls.where((call) => call.startsWith('list:')).length;
      await vault.enqueueUploads([
        VaultUploadSource(fileName: 'a.bin', localPath: a.path),
        VaultUploadSource(fileName: 'b.bin', localPath: b.path),
        VaultUploadSource(fileName: 'c.bin', localPath: c.path),
      ]);
      await _waitUntil(() {
        final tasks = container.read(vaultControllerProvider).uploadTasks;
        return tasks.isNotEmpty &&
            tasks.first.status == VaultUploadTaskStatus.uploading;
      });
      var state = container.read(vaultControllerProvider);
      expect(state.uploadTasks[0].status, VaultUploadTaskStatus.uploading);
      expect(state.uploadTasks[1].status, VaultUploadTaskStatus.queued);
      expect(state.uploadTasks[2].status, VaultUploadTaskStatus.queued);
      expect(
        state.uploadTasks.every((task) => task.targetDirectory == 'docs'),
        isTrue,
      );
      expect(repo.uploadCalls, ['a.bin@docs']);

      // Navigation during upload must not redirect queued snapshots.
      await vault.loadDirectory('other');
      repo.uploadGates['a.bin']!.complete();
      await _waitUntil(
        () => container
            .read(vaultControllerProvider)
            .uploadTasks
            .every((task) => task.status == VaultUploadTaskStatus.completed),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        repo.uploadCalls,
        ['a.bin@docs', 'b.bin@docs', 'c.bin@docs'],
      );
      expect(
        repo.calls.where((call) => call.startsWith('list:')).length,
        listCallsBefore + 1,
      );

      // Uploading in the currently viewed directory refreshes it once.
      await vault.loadDirectory('docs');
      final listCallsBeforeBatch =
          repo.calls.where((call) => call.startsWith('list:')).length;
      final d = await _writeTempFile(sandbox, 'd.bin', 10);
      final e = await _writeTempFile(sandbox, 'e.bin', 20);
      await vault.enqueueUploads([
        VaultUploadSource(fileName: 'd.bin', localPath: d.path),
        VaultUploadSource(fileName: 'e.bin', localPath: e.path),
      ]);
      await _waitUntil(() {
        final tasks = container.read(vaultControllerProvider).uploadTasks;
        return tasks.length == 2 &&
            tasks.every((task) => task.status == VaultUploadTaskStatus.completed);
      });
      await _waitUntil(
        () =>
            repo.calls.where((call) => call.startsWith('list:')).length ==
            listCallsBeforeBatch + 1,
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        repo.calls.where((call) => call.startsWith('list:')).length,
        listCallsBeforeBatch + 1,
      );
    });

    test('conflicts resolve inline while other files keep uploading', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final sandbox = await Directory.systemTemp.createTemp('zdir5_uq_conf_');
      addTearDown(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
      });
      final secure = SecureStorageService(_InMemorySecureStore());
      final cache = VaultCacheService(tempDirProvider: () async => sandbox);
      final repo = _FakeVaultRepository(secureStorage: secure, vaultCache: cache);
      final bio = _FakeBiometricService();
      final container = _vaultContainer(
        prefs: prefs,
        secure: secure,
        cache: cache,
        repo: repo,
        bio: bio,
      );
      addTearDown(container.dispose);

      container.read(vaultControllerProvider);
      await Future<void>.delayed(Duration.zero);
      final vault = container.read(vaultControllerProvider.notifier);
      await vault.unlock(password: 'my-secret-pass');

      final conflict = await _writeTempFile(sandbox, 'conflict.bin', 40);
      final next = await _writeTempFile(sandbox, 'next.bin', 20);
      repo.uploadErrors['conflict.bin'] = const ApiException(
        errorKey: 'files.already_exists',
        statusCode: 409,
      );
      await vault.enqueueUploads([
        VaultUploadSource(
          fileName: 'conflict.bin',
          localPath: conflict.path,
        ),
        VaultUploadSource(fileName: 'next.bin', localPath: next.path),
      ]);
      await _waitUntil(() {
        final tasks = container.read(vaultControllerProvider).uploadTasks;
        return tasks.length == 2 &&
            tasks[0].status == VaultUploadTaskStatus.conflict &&
            tasks[1].status == VaultUploadTaskStatus.completed;
      });
      expect(repo.uploadCalls, ['conflict.bin@', 'next.bin@']);

      final conflictTask =
          container.read(vaultControllerProvider).uploadTasks[0];
      vault.resolveUploadConflict(conflictTask.id, overwrite: true);
      await _waitUntil(
        () => container
            .read(vaultControllerProvider)
            .uploadTasks
            .firstWhere((task) => task.id == conflictTask.id)
            .status == VaultUploadTaskStatus.completed,
      );
      expect(repo.uploadCalls.last, 'conflict.bin@:overwrite');

      final skip = await _writeTempFile(sandbox, 'skip.bin', 10);
      repo.uploadErrors['skip.bin'] = const ApiException(
        errorKey: 'files.already_exists',
        statusCode: 409,
      );
      await vault.enqueueUploads([
        VaultUploadSource(fileName: 'skip.bin', localPath: skip.path),
      ]);
      await _waitUntil(() {
        final tasks = container.read(vaultControllerProvider).uploadTasks;
        return tasks.length == 1 &&
            tasks.first.status == VaultUploadTaskStatus.conflict;
      });
      final skipTask = container.read(vaultControllerProvider).uploadTasks.first;
      vault.resolveUploadConflict(skipTask.id, overwrite: false);
      final afterSkip = container.read(vaultControllerProvider).uploadTasks;
      expect(afterSkip.first.status, VaultUploadTaskStatus.cancelled);
      expect(
        repo.uploadCalls.where((call) => call.startsWith('skip.bin')),
        hasLength(1),
      );
      vault.clearFinishedUploads();
      expect(container.read(vaultControllerProvider).uploadTasks, isEmpty);
    });

    test('failed tasks retry and cancelled tasks stop cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final sandbox = await Directory.systemTemp.createTemp('zdir5_uq_retry_');
      addTearDown(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
      });
      final secure = SecureStorageService(_InMemorySecureStore());
      final cache = VaultCacheService(tempDirProvider: () async => sandbox);
      final repo = _FakeVaultRepository(secureStorage: secure, vaultCache: cache);
      final bio = _FakeBiometricService();
      final container = _vaultContainer(
        prefs: prefs,
        secure: secure,
        cache: cache,
        repo: repo,
        bio: bio,
      );
      addTearDown(container.dispose);

      container.read(vaultControllerProvider);
      await Future<void>.delayed(Duration.zero);
      final vault = container.read(vaultControllerProvider.notifier);
      await vault.unlock(password: 'my-secret-pass');

      final fail = await _writeTempFile(sandbox, 'fail.bin', 30);
      repo.uploadErrors['fail.bin'] = const ApiException(
        errorKey: 'ui.errors.network',
      );
      await vault.enqueueUploads([
        VaultUploadSource(fileName: 'fail.bin', localPath: fail.path),
      ]);
      await _waitUntil(() {
        final tasks = container.read(vaultControllerProvider).uploadTasks;
        return tasks.isNotEmpty &&
            tasks.first.status == VaultUploadTaskStatus.failed;
      });
      final failed = container.read(vaultControllerProvider).uploadTasks.first;
      expect(failed.errorKey, 'ui.errors.network');
      vault.retryUploadTask(failed.id);
      await _waitUntil(() {
        final tasks = container.read(vaultControllerProvider).uploadTasks;
        return tasks.isNotEmpty &&
            tasks.first.status == VaultUploadTaskStatus.completed;
      });
      expect(
        repo.uploadCalls.where((call) => call == 'fail.bin@'),
        hasLength(2),
      );

      final slow = await _writeTempFile(sandbox, 'slow.bin', 80);
      final queued = await _writeTempFile(sandbox, 'queued.bin', 40);
      repo.uploadGates['slow.bin'] = Completer<void>();
      await vault.enqueueUploads([
        VaultUploadSource(fileName: 'slow.bin', localPath: slow.path),
        VaultUploadSource(fileName: 'queued.bin', localPath: queued.path),
      ]);
      await _waitUntil(() {
        final tasks = container.read(vaultControllerProvider).uploadTasks;
        return tasks.length == 2 &&
            tasks[0].status == VaultUploadTaskStatus.uploading;
      });
      var tasks = container.read(vaultControllerProvider).uploadTasks;
      vault.cancelUploadTask(tasks[1].id);
      expect(
        container.read(vaultControllerProvider).uploadTasks[1].status,
        VaultUploadTaskStatus.cancelled,
      );
      vault.cancelUploadTask(tasks[0].id);
      expect(
        container.read(vaultControllerProvider).uploadTasks[0].status,
        VaultUploadTaskStatus.cancelled,
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        repo.uploadCalls.where((call) => call.startsWith('queued.bin')),
        isEmpty,
      );
      expect(
        container.read(vaultControllerProvider).uploadTasks[0].status,
        VaultUploadTaskStatus.cancelled,
      );
      expect(
        container.read(vaultControllerProvider).uploadTasks[1].status,
        VaultUploadTaskStatus.cancelled,
      );
    });

    test('locking the vault cancels and clears the upload queue', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final sandbox = await Directory.systemTemp.createTemp('zdir5_uq_lock_');
      addTearDown(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
      });
      final secure = SecureStorageService(_InMemorySecureStore());
      final cache = VaultCacheService(tempDirProvider: () async => sandbox);
      final repo = _FakeVaultRepository(secureStorage: secure, vaultCache: cache);
      final bio = _FakeBiometricService();
      final container = _vaultContainer(
        prefs: prefs,
        secure: secure,
        cache: cache,
        repo: repo,
        bio: bio,
      );
      addTearDown(container.dispose);

      container.read(vaultControllerProvider);
      await Future<void>.delayed(Duration.zero);
      final vault = container.read(vaultControllerProvider.notifier);
      await vault.unlock(password: 'my-secret-pass');

      final lockFile = await _writeTempFile(sandbox, 'lock.bin', 90);
      final waitFile = await _writeTempFile(sandbox, 'wait.bin', 10);
      repo.uploadGates['lock.bin'] = Completer<void>();
      await vault.enqueueUploads([
        VaultUploadSource(fileName: 'lock.bin', localPath: lockFile.path),
        VaultUploadSource(fileName: 'wait.bin', localPath: waitFile.path),
      ]);
      await _waitUntil(() {
        final tasks = container.read(vaultControllerProvider).uploadTasks;
        return tasks.isNotEmpty &&
            tasks.first.status == VaultUploadTaskStatus.uploading;
      });

      await vault.lock();
      var state = container.read(vaultControllerProvider);
      expect(state.isUnlocked, isFalse);
      expect(state.uploadTasks, isEmpty);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      state = container.read(vaultControllerProvider);
      expect(state.isUnlocked, isFalse);
      expect(state.uploadTasks, isEmpty);
      expect(
        repo.uploadCalls.where((call) => call.startsWith('wait.bin')),
        isEmpty,
      );
    });
  });

  group('Vault upload queue UI', () {
    testWidgets('shows summary card and inline conflict actions without toasts',
        (tester) async {
      tester.view.physicalSize = const Size(430, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final secure = SecureStorageService(_InMemorySecureStore());
      final cache = _NoopVaultCache();
      final repo = _FakeVaultRepository(secureStorage: secure, vaultCache: cache);
      final bio = _FakeBiometricService();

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

      final container = ProviderScope.containerOf(
        tester.element(find.byType(VaultPage)),
        listen: false,
      );
      final vault = container.read(vaultControllerProvider.notifier);
      await vault.unlock(password: 'my-secret-pass');
      await tester.pump();
      expect(find.text('Passport.pdf'), findsOneWidget);

      repo.uploadGates['a.bin'] = Completer<void>();
      repo.uploadErrors['conflict.bin'] = const ApiException(
        errorKey: 'files.already_exists',
        statusCode: 409,
      );
      final sourcePath = File('pubspec.yaml').absolute.path;
      await tester.runAsync(() async {
        await vault.enqueueUploads([
          VaultUploadSource(fileName: 'a.bin', localPath: sourcePath),
          VaultUploadSource(fileName: 'conflict.bin', localPath: sourcePath),
        ]);
      });
      await _pumpUntil(
        tester,
        () => container.read(vaultControllerProvider).uploadTasks.isNotEmpty &&
            container.read(vaultControllerProvider).uploadTasks.first.status ==
                VaultUploadTaskStatus.uploading,
      );

      expect(find.text(_enL10n.vaultUploadSummaryUploading(1, 2)), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      await tester.tap(find.text(_enL10n.vaultUploadSummaryUploading(1, 2)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(_enL10n.vaultUploadQueueTitle), findsOneWidget);
      expect(find.text('a.bin'), findsWidgets);
      expect(find.text('conflict.bin'), findsOneWidget);
      expect(find.text('Queued 1'), findsOneWidget);

      await tester.runAsync(() async {
        repo.uploadGates['a.bin']!.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();
      await _pumpUntil(tester, () {
        final tasks = container.read(vaultControllerProvider).uploadTasks;
        return tasks.length == 2 &&
            tasks[1].status == VaultUploadTaskStatus.conflict;
      });
      expect(find.text(_enL10n.transfersStatusConflict), findsWidgets);
      expect(find.text(_enL10n.vaultUploadActionSkip), findsOneWidget);
      expect(find.text(_enL10n.transfersActionOverwrite), findsOneWidget);

      await tester.tap(find.text(_enL10n.transfersActionOverwrite));
      await _pumpUntil(
        tester,
        () => container
            .read(vaultControllerProvider)
            .uploadTasks
            .every((task) => task.status == VaultUploadTaskStatus.completed),
      );
      expect(repo.uploadCalls, contains('conflict.bin@:overwrite'));
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text(_enL10n.vaultUploadSummaryDone(2, 2)), findsOneWidget);
      expect(find.text(_enL10n.transfersStatusCompleted), findsNothing);
      expect(find.text('Tap to view upload details'), findsNothing);

      // Completed summary card is single-line with View queue next to dismiss.
      final viewQueue = find.text(_enL10n.vaultUploadViewQueue);
      final dismiss = find.byTooltip(_enL10n.transfersClearFinished);
      expect(viewQueue, findsOneWidget);
      expect(dismiss, findsOneWidget);
      expect(
        tester.getCenter(viewQueue).dy,
        closeTo(tester.getCenter(dismiss).dy, 0.5),
      );

      await tester.tap(find.text(_enL10n.transfersClearFinished));
      await tester.pump();
      expect(container.read(vaultControllerProvider).uploadTasks, isEmpty);
      expect(find.text(_enL10n.vaultUploadQueueEmpty), findsOneWidget);
      expect(find.text(_enL10n.vaultUploadSummaryDone(2, 2)), findsNothing);

      Navigator.of(tester.element(find.byType(VaultUploadQueueSheet))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await vault.lock();
      await tester.pump();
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

    testWidgets(
      'vaultOnly unlock marks gate passed before slow directory load finishes',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'pref_biometric_lock_mode': 'vaultOnly',
        });
        final prefs = await SharedPreferences.getInstance();
        final secure = SecureStorageService(_InMemorySecureStore());
        final cache = _NoopVaultCache();
        final repo = _FakeVaultRepository(
          secureStorage: secure,
          vaultCache: cache,
        );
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

        final container = ProviderScope.containerOf(
          tester.element(find.byType(VaultPage)),
          listen: false,
        );
        // Simulate a slow/offline directory fetch right after unlock succeeds.
        repo.listGate = Completer<void>();
        final unlockFuture = container
            .read(vaultControllerProvider.notifier)
            .unlock(password: 'my-secret-pass');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Gate must already be passed while entries are still loading so
        // VaultPage does not fire a second biometric prompt.
        expect(container.read(vaultControllerProvider).isUnlocked, isTrue);
        expect(container.read(vaultControllerProvider).entriesLoading, isTrue);
        expect(
          container.read(appLockControllerProvider).requiresVaultBiometricGate,
          isFalse,
        );
        expect(find.text(_enL10n.vaultBiometricGateTitle), findsNothing);
        expect(bio.authCalls, 0);

        repo.listGate!.complete();
        await unlockFuture;
        await tester.pump();
        expect(find.text('Passport.pdf'), findsOneWidget);
        expect(bio.authCalls, 0);

        await container.read(vaultControllerProvider.notifier).lock();
        await tester.pump();
      },
    );

    testWidgets(
      'unlock form clears submitting state if superseded by refreshStatus',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final secure = SecureStorageService(_InMemorySecureStore());
        final cache = _NoopVaultCache();
        final repo = _FakeVaultRepository(
          secureStorage: secure,
          vaultCache: cache,
        );
        final bio = _FakeBiometricService(supported: false);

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

        final container = ProviderScope.containerOf(
          tester.element(find.byType(VaultPage)),
          listen: false,
        );

        repo.unlockGate = Completer<void>();
        await tester.enterText(find.byType(TextField), 'my-secret-pass');
        await tester.tap(find.text(_enL10n.vaultUnlockAction));
        await tester.pump();

        // Supersede the in-flight unlock generation before it completes.
        await container.read(vaultControllerProvider.notifier).refreshStatus();
        repo.unlockGate!.complete();
        await tester.pumpAndSettle();

        // Button must recover cleanly instead of staying stuck in a spinner.
        expect(find.text(_enL10n.vaultUnlockAction), findsOneWidget);
        final unlockButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, _enL10n.vaultUnlockAction),
        );
        expect(unlockButton.onPressed, isNotNull);
      },
    );

    testWidgets(
      'preview download progress dialog cancels on back without popping root route',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final secure = SecureStorageService(_InMemorySecureStore());
        final cache = _NoopVaultCache();
        final repo = _FakeVaultRepository(
          secureStorage: secure,
          vaultCache: cache,
        );
        final bio = _FakeBiometricService(supported: false);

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

        final container = ProviderScope.containerOf(
          tester.element(find.byType(VaultPage)),
          listen: false,
        );
        await container
            .read(vaultControllerProvider.notifier)
            .unlock(password: 'my-secret-pass');
        await tester.pump();
        expect(find.text('Passport.pdf'), findsOneWidget);

        repo.downloadGate = Completer<void>();
        await tester.tap(find.text('Passport.pdf'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(AlertDialog), findsOneWidget);

        // Simulate Android system back while the download dialog is visible.
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Only the dialog closes; VaultPage stays mounted (root route intact).
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(VaultPage), findsOneWidget);
        expect(find.text('Passport.pdf'), findsOneWidget);

        await container.read(vaultControllerProvider.notifier).lock();
        await tester.pump();
      },
    );

    test(
      'wall-clock syncIdleTimeout locks Vault and wipes cache after background suspension',
      () async {
        var now = DateTime(2026, 12, 29, 12, 0, 0);
        VaultController.clock = () => now;
        addTearDown(() => VaultController.clock = DateTime.now);

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final sandbox =
            await Directory.systemTemp.createTemp('zdir5_vclock_');
        addTearDown(() async {
          if (await sandbox.exists()) await sandbox.delete(recursive: true);
        });

        final secure = SecureStorageService(_InMemorySecureStore());
        final cache = VaultCacheService(tempDirProvider: () async => sandbox);
        final repo =
            _FakeVaultRepository(secureStorage: secure, vaultCache: cache);
        final bio = _FakeBiometricService(supported: false);

        final container = _vaultContainer(
          prefs: prefs,
          secure: secure,
          cache: cache,
          repo: repo,
          bio: bio,
        );
        addTearDown(container.dispose);

        container.read(vaultControllerProvider);
        await Future<void>.delayed(Duration.zero);

        final ctrl = container.read(vaultControllerProvider.notifier);
        await ctrl.unlock(password: 'my-secret-pass');
        expect(container.read(vaultControllerProvider).isUnlocked, isTrue);
        expect(
          container.read(vaultControllerProvider).remainingSeconds,
          1800,
        );

        final decrypted = await cache.allocateTempFile(
          serverId: 7,
          vaultPath: 'Passport.pdf',
          fileName: 'Passport.pdf',
        );
        await decrypted.writeAsString('secret');
        expect(await decrypted.exists(), isTrue);

        // Simulate 10 minutes elapsed while app timers were frozen in background.
        now = now.add(const Duration(minutes: 10));
        ctrl.syncIdleTimeout();
        expect(container.read(vaultControllerProvider).isUnlocked, isTrue);
        expect(
          container.read(vaultControllerProvider).remainingSeconds,
          1200,
        );

        // Simulate 21 more minutes elapsed (31 min total > 30 min TTL).
        now = now.add(const Duration(minutes: 21));
        ctrl.syncIdleTimeout();
        await _waitUntil(
          () => !container.read(vaultControllerProvider).isUnlocked,
        );

        expect(container.read(vaultControllerProvider).entries, isEmpty);
        expect(await decrypted.exists(), isFalse);
      },
    );

    testWidgets(
      'open Vault preview route dismisses when vaultOnly biometric gate re-arms or Vault locks',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'pref_biometric_lock_mode': 'vaultOnly',
        });
        final prefs = await SharedPreferences.getInstance();
        final secure = SecureStorageService(_InMemorySecureStore());
        final cache = _NoopVaultCache();
        final repo = _FakeVaultRepository(
          secureStorage: secure,
          vaultCache: cache,
        );
        repo.entries
          ..clear()
          ..add(
            VaultEntry(
              name: 'SecretNote.md',
              path: 'SecretNote.md',
              isDir: false,
              size: 64,
              modifiedAt: DateTime(2026, 12, 29),
              modifiedAtRaw: '2026-12-29T00:00:00Z',
              encrypted: true,
            ),
          );
        final bio = _FakeBiometricService(supported: true, shouldSucceed: false);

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

        final container = ProviderScope.containerOf(
          tester.element(find.byType(VaultPage)),
          listen: false,
        );
        await container
            .read(vaultControllerProvider.notifier)
            .unlock(password: 'my-secret-pass');
        await tester.pumpAndSettle();
        expect(find.text('SecretNote.md'), findsOneWidget);

        // Open Vault text preview on the root navigator.
        await tester.tap(find.text('SecretNote.md'));
        await tester.pumpAndSettle();
        expect(find.text('TOP_SECRET_VAULT_CONTENT'), findsOneWidget);

        // Re-arm vaultOnly biometric gate (simulating background > 15s).
        final lockCtrl = container.read(appLockControllerProvider.notifier);
        final t0 = DateTime(2026, 12, 29, 12, 0, 0);
        lockCtrl.onAppPaused(now: t0);
        lockCtrl.onAppResumed(now: t0.add(const Duration(seconds: 30)));
        await tester.pump();
        // Decrypted text must be hidden immediately on the same frame.
        expect(find.text('TOP_SECRET_VAULT_CONTENT'), findsNothing);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Preview route is popped and Vault biometric gate is active underneath.
        expect(find.byType(VaultPage), findsOneWidget);
        expect(find.text(_enL10n.vaultBiometricGateTitle), findsOneWidget);
        expect(find.text('TOP_SECRET_VAULT_CONTENT'), findsNothing);

        // Pass gate again, re-open preview, then lock Vault -> preview must pop.
        lockCtrl.markVaultGatePassed();
        await tester.pumpAndSettle();
        await tester.tap(find.text('SecretNote.md'));
        await tester.pumpAndSettle();
        expect(find.text('TOP_SECRET_VAULT_CONTENT'), findsOneWidget);

        await container.read(vaultControllerProvider.notifier).lock();
        await tester.pump();
        expect(find.text('TOP_SECRET_VAULT_CONTENT'), findsNothing);
        await tester.pumpAndSettle();
        expect(find.byType(VaultPage), findsOneWidget);
      },
    );
  });
}
