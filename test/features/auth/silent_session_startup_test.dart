import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/app.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/entitlements/entitlements_repository.dart';
import 'package:zdir5_mobile/core/errors/api_exception.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/router/app_router.dart';
import 'package:zdir5_mobile/core/security/app_lock_controller.dart';
import 'package:zdir5_mobile/core/security/biometric_auth_service.dart';
import 'package:zdir5_mobile/core/storage/preferences_service.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/auth/data/auth_repository.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/files/data/files_repository.dart';
import 'package:zdir5_mobile/features/servers/data/server_repository.dart';
import 'package:zdir5_mobile/features/transfers/data/transfer_repository.dart';
import 'package:zdir5_mobile/features/transfers/presentation/transfer_queue_controller.dart';
import 'package:zdir5_mobile/features/vault/data/vault_cache_service.dart';
import 'package:zdir5_mobile/features/vault/data/vault_repository.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/entitlements_models.dart' as ent;
import 'package:zdir5_mobile/shared/models/file_models.dart';
import 'package:zdir5_mobile/shared/models/storage_models.dart';
import 'package:zdir5_mobile/shared/models/transfer_models.dart';
import 'package:zdir5_mobile/shared/models/vault_models.dart';

class _MemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> values = {};
  bool throwOnRead = false;

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async {
    if (throwOnRead) {
      throw Exception('Keystore unavailable');
    }
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class _ControlledAuthRepository extends AuthRepository {
  _ControlledAuthRepository({
    required super.clientFactory,
    required super.database,
    required super.secureStorage,
    required this.onFetchSession,
  });

  final Future<SessionPayload> Function(Server server, CancelToken? cancelToken)
      onFetchSession;

  int fetchSessionCalls = 0;

  @override
  Future<SessionPayload> fetchSession(
    Server server, {
    CancelToken? cancelToken,
  }) {
    fetchSessionCalls++;
    return onFetchSession(server, cancelToken);
  }

  @override
  Future<CaptchaChallenge> fetchCaptcha(Server server) async {
    return const CaptchaChallenge(id: 'cap-1', imageDataUri: '');
  }
}

class _StubFilesRepository extends FilesRepository {
  _StubFilesRepository({
    required super.clientFactory,
    this.onListStorages,
  });

  final Future<List<StorageInfo>> Function(Server server)? onListStorages;
  int listStoragesCalls = 0;

  @override
  Future<List<StorageInfo>> listStorages(Server server) async {
    listStoragesCalls++;
    if (onListStorages != null) {
      return onListStorages!(server);
    }
    return const [
      StorageInfo(
        id: 1,
        name: 'Local Drive',
        type: 'local',
        enabled: true,
        isDefault: true,
        sortOrder: 0,
        baseUrl: '',
        capabilities: StorageCapabilities(),
      ),
    ];
  }

  @override
  Future<EntitlementsView> fetchEntitlements(Server server) async {
    return const EntitlementsView(pro: false, state: 'free');
  }

  @override
  Future<FileEntryList> listEntries({
    required Server server,
    required int storageId,
    String path = '',
    FileSortField sort = FileSortField.modified,
    SortOrder order = SortOrder.desc,
    int limit = 50,
    String? cursor,
    bool refresh = false,
  }) async {
    return const FileEntryList(
      entries: [],
      total: 0,
    );
  }

  @override
  Future<Map<String, EntryStatusBadge>> fetchAdminStatusMap({
    required Server server,
    required int storageId,
    required bool includePublic,
    required bool includeShares,
  }) async {
    return const {};
  }
}

class _StubBiometricService implements BiometricAuthService {
  bool authenticateResult = true;

  @override
  Future<bool> authenticate({required BiometricPromptMessages messages}) async {
    return authenticateResult;
  }

  @override
  Future<bool> isSupported() async => true;
}

class _NoopVaultCache extends VaultCacheService {
  @override
  Future<void> clearAll() async {}

  @override
  Future<int> calculateBytes() async => 0;
}

class _StubVaultRepository extends VaultRepository {
  _StubVaultRepository({
    required super.clientFactory,
    required super.secureStorage,
    required super.vaultCache,
  });

  @override
  Future<VaultStatus> getStatus(Server server) async => VaultStatus.empty;
}

class _StubEntitlementsRepository extends EntitlementsRepository {
  _StubEntitlementsRepository({required super.clientFactory});

  @override
  Future<ent.EntitlementsView> fetchEntitlements(Server server) async {
    return ent.EntitlementsView.inactive;
  }
}

class _RecordingTransferRepository extends TransferRepository {
  _RecordingTransferRepository({required super.clientFactory});

  int uploadCalls = 0;
  bool failWith401 = false;

  @override
  Future<FileEntry> uploadSingleFile({
    required Server server,
    required int storageId,
    required String directory,
    required String localPath,
    required String fileName,
    required bool overwrite,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploadCalls++;
    if (failWith401) {
      throw const ApiException(
        errorKey: 'auth.unauthenticated',
        statusCode: 401,
      );
    }
    return FileEntry(
      name: fileName,
      path: fileName,
      isDir: false,
      size: 10,
      modifiedAt: DateTime(2026, 12, 29),
      modifiedAtRaw: '2026-12-29T00:00:00Z',
    );
  }
}

Future<Server> _insertServerWithSession({
  required AppDatabase db,
  required SecureStorageService secureStorage,
  required String name,
  required String baseUrl,
  String? username,
  String? role,
  int? boundStorageId,
  String? cookie,
  String? csrf,
}) async {
  final id = await db.insertServer(
    name: name,
    baseUrl: baseUrl,
    username: username,
  );
  if (username != null && role != null) {
    await db.updateServerSessionMetadata(
      id: id,
      username: username,
      role: role,
      boundStorageId: boundStorageId,
    );
  }
  if (cookie != null) {
    await secureStorage.writeSessionCookie(id, cookie);
  }
  if (csrf != null) {
    await secureStorage.writeCsrfToken(id, csrf);
  }
  return (await db.getServerById(id))!;
}

void main() {
  group('resolveInitialAuthState (local startup preload)', () {
    test('returns unauthenticated when no servers exist', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final secureStorage = SecureStorageService(_MemorySecureStore());
      final serverRepo = ServerRepository(
        database: db,
        preferences: PreferencesService(prefs),
        secureStorage: secureStorage,
      );

      final state = await resolveInitialAuthState(
        serverRepository: serverRepo,
        secureStorage: secureStorage,
      );
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.server, isNull);
    });

    test('returns optimistic authenticated state for admin & user and warms CSRF',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = _MemorySecureStore();
      final secureStorage = SecureStorageService(store);
      final serverRepo = ServerRepository(
        database: db,
        preferences: PreferencesService(prefs),
        secureStorage: secureStorage,
      );

      final userServer = await _insertServerWithSession(
        db: db,
        secureStorage: secureStorage,
        name: 'Personal',
        baseUrl: 'http://192.168.1.20:8060',
        username: 'alice',
        role: 'user',
        boundStorageId: 42,
        cookie: 'cookie-alice',
        csrf: 'csrf-alice',
      );
      await serverRepo.setActiveServerId(userServer.id);

      final state = await resolveInitialAuthState(
        serverRepository: serverRepo,
        secureStorage: secureStorage,
      );
      expect(state.status, AuthStatus.authenticated);
      expect(state.server?.id, userServer.id);
      expect(state.user?.username, 'alice');
      expect(state.user?.role, UserRole.user);
      expect(state.user?.storageId, 42);
      expect(state.isAdmin, isFalse);

      // CSRF should be pre-warmed into memory cache (readable even if store throws).
      store.throwOnRead = true;
      expect(await secureStorage.readCsrfToken(userServer.id), 'csrf-alice');
    });

    test('never guesses admin role when cached role metadata is missing',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final secureStorage = SecureStorageService(_MemorySecureStore());
      final serverRepo = ServerRepository(
        database: db,
        preferences: PreferencesService(prefs),
        secureStorage: secureStorage,
      );

      final legacyServer = await _insertServerWithSession(
        db: db,
        secureStorage: secureStorage,
        name: 'Legacy',
        baseUrl: 'http://192.168.1.30:8060',
        username: 'someone',
        role: null,
        cookie: 'legacy-cookie',
      );
      await serverRepo.setActiveServerId(legacyServer.id);

      final state = await resolveInitialAuthState(
        serverRepository: serverRepo,
        secureStorage: secureStorage,
      );
      expect(state.status, AuthStatus.checking);
      expect(state.server?.id, legacyServer.id);
    });

    test('degrades safely to unauthenticated if platform secure storage throws',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = _MemorySecureStore()..throwOnRead = true;
      final secureStorage = SecureStorageService(store);
      final serverRepo = ServerRepository(
        database: db,
        preferences: PreferencesService(prefs),
        secureStorage: secureStorage,
      );

      final server = await _insertServerWithSession(
        db: db,
        secureStorage: SecureStorageService(_MemorySecureStore()),
        name: 'Home NAS',
        baseUrl: 'http://192.168.1.40:8060',
        username: 'admin',
        role: 'admin',
      );
      await serverRepo.setActiveServerId(server.id);

      final state = await resolveInitialAuthState(
        serverRepository: serverRepo,
        secureStorage: secureStorage,
      );
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.server?.id, server.id);
    });
  });

  group('AuthController silent background verification', () {
    test(
      'matching silent verification transitions status to verified with ZERO AuthState rebuilds',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final server = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Home NAS',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'valid-cookie',
          csrf: 'valid-csrf',
        );
        await PreferencesService(prefs).setActiveServerId(server.id);

        final completer = Completer<SessionPayload>();
        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) => completer.future,
        );

        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: server,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        );

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            secureStorageServiceProvider.overrideWithValue(secureStorage),
            authRepositoryProvider.overrideWithValue(authRepo),
            initialAuthStateProvider.overrideWithValue(preloaded),
          ],
        );
        addTearDown(db.close);
        addTearDown(container.dispose);

        var authEmissions = 0;
        container.listen<AuthState>(
          authControllerProvider,
          (_, _) => authEmissions++,
        );

        // Immediately authenticated and verifying silently.
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.authenticated,
        );
        expect(
          container.read(sessionVerificationStatusProvider),
          SessionVerificationStatus.verifying,
        );

        // Let microtask start fetchSession.
        await Future<void>.delayed(Duration.zero);
        expect(authRepo.fetchSessionCalls, 1);

        // Complete silent verification with identical identity.
        completer.complete(
          const SessionPayload(
            initialized: true,
            authenticated: true,
            user: AuthUser(username: 'admin', role: UserRole.admin),
            csrfToken: 'fresh-csrf',
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          container.read(sessionVerificationStatusProvider),
          SessionVerificationStatus.verified,
        );
        // Critical invariant: no AuthState emission so feature controllers never rebuild!
        expect(authEmissions, 0);
        expect(container.read(authFeedbackProvider), isNull);
      },
    );

    test(
      'converges AuthState immediately when server reports a changed role/storage',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final server = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Home NAS',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'alice',
          role: 'admin',
          cookie: 'valid-cookie',
        );

        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) async => const SessionPayload(
            initialized: true,
            authenticated: true,
            user: AuthUser(
              username: 'alice',
              role: UserRole.user,
              storageId: 9,
            ),
          ),
        );

        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: server,
          user: const AuthUser(username: 'alice', role: UserRole.admin),
        );

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            secureStorageServiceProvider.overrideWithValue(secureStorage),
            authRepositoryProvider.overrideWithValue(authRepo),
            initialAuthStateProvider.overrideWithValue(preloaded),
          ],
        );
        addTearDown(db.close);
        addTearDown(container.dispose);

        expect(container.read(authControllerProvider).isAdmin, isTrue);

        await Future<void>.delayed(const Duration(milliseconds: 20));

        final converged = container.read(authControllerProvider);
        expect(converged.isAuthenticated, isTrue);
        expect(converged.isAdmin, isFalse);
        expect(converged.isRegularUser, isTrue);
        expect(converged.user?.storageId, 9);
        expect(
          container.read(sessionVerificationStatusProvider),
          SessionVerificationStatus.verified,
        );
      },
    );

    test(
      'confirmed session expiration clears credentials and deduplicates concurrent 401 race',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final server = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Home NAS',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'expired-cookie',
          csrf: 'expired-csrf',
        );

        final completer = Completer<SessionPayload>();
        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) => completer.future,
        );

        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: server,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        );

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            secureStorageServiceProvider.overrideWithValue(secureStorage),
            authRepositoryProvider.overrideWithValue(authRepo),
            initialAuthStateProvider.overrideWithValue(preloaded),
          ],
        );
        addTearDown(db.close);
        addTearDown(container.dispose);

        final feedbackEvents = <AuthFeedbackEvent?>[];
        container.listen<AuthFeedbackEvent?>(
          authFeedbackProvider,
          (_, next) {
            if (next != null) feedbackEvents.add(next);
          },
        );

        await Future<void>.delayed(Duration.zero);

        // Simulate concurrent 401 callbacks + silent /auth/session returning unauthenticated.
        final f1 = container
            .read(authControllerProvider.notifier)
            .handleSessionExpired(serverId: server.id);
        final f2 = container
            .read(authControllerProvider.notifier)
            .handleSessionExpired(serverId: server.id);
        completer.complete(
          const SessionPayload(initialized: true, authenticated: false),
        );
        await Future.wait([f1, f2]);
        await Future<void>.delayed(Duration.zero);

        final auth = container.read(authControllerProvider);
        expect(auth.status, AuthStatus.unauthenticated);
        expect(auth.sessionExpiredNotice, isTrue);
        expect(auth.server?.id, server.id);
        expect(await secureStorage.readSessionCookie(server.id), isNull);
        expect(await secureStorage.readCsrfToken(server.id), isNull);
        // Only ONE sessionExpired feedback event emitted despite 3 concurrent signals.
        expect(feedbackEvents.length, 1);
        expect(feedbackEvents.first?.kind, AuthFeedbackKind.sessionExpired);
      },
    );

    test(
      'ignores stale 401 from an inactive server after switching servers',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final serverA = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Server A',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'cookie-a',
        );
        final serverB = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Server B',
          baseUrl: 'http://192.168.1.20:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'cookie-b',
        );

        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) async => const SessionPayload(
            initialized: true,
            authenticated: true,
            user: AuthUser(username: 'admin', role: UserRole.admin),
          ),
        );

        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: serverA,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        );

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            secureStorageServiceProvider.overrideWithValue(secureStorage),
            authRepositoryProvider.overrideWithValue(authRepo),
            initialAuthStateProvider.overrideWithValue(preloaded),
          ],
        );
        addTearDown(db.close);
        addTearDown(container.dispose);

        final statuses = <AuthStatus>[];
        container.listen<AuthState>(
          authControllerProvider,
          (_, next) => statuses.add(next.status),
        );

        await container
            .read(authControllerProvider.notifier)
            .selectServer(serverB);
        await Future<void>.delayed(Duration.zero);

        // Switching to Server B with cached metadata never flashes checking.
        expect(statuses, isNot(contains(AuthStatus.checking)));
        expect(container.read(authControllerProvider).server?.id, serverB.id);

        // Late 401 from Server A must NOT sign out Server B.
        await container
            .read(authControllerProvider.notifier)
            .handleSessionExpired(serverId: serverA.id);

        expect(container.read(authControllerProvider).isAuthenticated, isTrue);
        expect(container.read(authControllerProvider).server?.id, serverB.id);
        expect(await secureStorage.readSessionCookie(serverB.id), 'cookie-b');
      },
    );

    test(
      'transient network error keeps session & cookie intact and recovers on retryPendingVerification',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final server = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Home NAS',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'valid-cookie',
        );

        var shouldFailNetwork = true;
        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) async {
            if (shouldFailNetwork) {
              throw const ApiException(errorKey: 'ui.errors.network');
            }
            return const SessionPayload(
              initialized: true,
              authenticated: true,
              user: AuthUser(username: 'admin', role: UserRole.admin),
            );
          },
        );

        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: server,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        );

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            secureStorageServiceProvider.overrideWithValue(secureStorage),
            authRepositoryProvider.overrideWithValue(authRepo),
            initialAuthStateProvider.overrideWithValue(preloaded),
          ],
        );
        addTearDown(db.close);
        addTearDown(container.dispose);

        // Activate authControllerProvider so its startup silent check runs.
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // Still authenticated, cookie preserved, marked networkError with feedback.
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);
        expect(
          await secureStorage.readSessionCookie(server.id),
          'valid-cookie',
        );
        expect(
          container.read(sessionVerificationStatusProvider),
          SessionVerificationStatus.networkError,
        );
        expect(
          container.read(authFeedbackProvider)?.kind,
          AuthFeedbackKind.verificationNetworkError,
        );

        // Network comes back and retryPendingVerification succeeds silently.
        shouldFailNetwork = false;
        await container
            .read(authControllerProvider.notifier)
            .retryPendingVerification();

        expect(
          container.read(sessionVerificationStatusProvider),
          SessionVerificationStatus.verified,
        );
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);
      },
    );
  });

  group('TransferQueueController verification guard', () {
    test(
      'defers persisted queued transfers until silent verification completes',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final server = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Home NAS',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'valid-cookie',
        );

        await db.insertTransferTask(
          TransferTasksCompanion.insert(
            id: 'tr-persisted-1',
            serverId: server.id,
            direction: TransferDirection.upload.wireValue,
            storageId: 1,
            remotePath: '',
            localPath: '/tmp/nonexistent-upload-placeholder.txt',
            fileName: 'queued.txt',
          ),
        );

        final completer = Completer<SessionPayload>();
        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) => completer.future,
        );
        final transferRepo = _RecordingTransferRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
        );
        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: server,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        );

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            secureStorageServiceProvider.overrideWithValue(secureStorage),
            authRepositoryProvider.overrideWithValue(authRepo),
            transferRepositoryProvider.overrideWithValue(transferRepo),
            initialAuthStateProvider.overrideWithValue(preloaded),
          ],
        );
        addTearDown(db.close);
        addTearDown(container.dispose);

        container.read(transferQueueControllerProvider);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        // While verifying, persisted queued task must remain queued (not run/failed).
        final taskWhileVerifying =
            await db.getTransferTaskById('tr-persisted-1');
        expect(taskWhileVerifying?.parsedStatus, TransferTaskStatus.queued);

        // Once silent verification confirms the session, the queue resumes.
        completer.complete(
          const SessionPayload(
            initialized: true,
            authenticated: true,
            user: AuthUser(username: 'admin', role: UserRole.admin),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 80));

        final taskAfterVerify = await db.getTransferTaskById('tr-persisted-1');
        expect(
          taskAfterVerify?.parsedStatus,
          isNot(TransferTaskStatus.queued),
        );
      },
    );
  });

  group('Zdir5App silent startup widget integration', () {
    testWidgets(
      'lands straight on /files on frame 1 without showing sessionRestoring spinner',
      (tester) async {
        SharedPreferences.setMockInitialValues({'pref_locale_mode': 'en'});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final server = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Home NAS',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'valid-cookie',
        );

        final verifyCompleter = Completer<SessionPayload>();
        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) => verifyCompleter.future,
        );
        final filesRepo = _StubFilesRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
        );
        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: server,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              appDatabaseProvider.overrideWithValue(db),
              secureStorageServiceProvider.overrideWithValue(secureStorage),
              authRepositoryProvider.overrideWithValue(authRepo),
              filesRepositoryProvider.overrideWithValue(filesRepo),
              vaultCacheServiceProvider.overrideWithValue(_NoopVaultCache()),
              vaultRepositoryProvider.overrideWithValue(
                _StubVaultRepository(
                  clientFactory: ZdirApiClientFactory(secureStorage),
                  secureStorage: secureStorage,
                  vaultCache: _NoopVaultCache(),
                ),
              ),
              entitlementsRepositoryProvider.overrideWithValue(
                _StubEntitlementsRepository(
                  clientFactory: ZdirApiClientFactory(secureStorage),
                ),
              ),
              initialAuthStateProvider.overrideWithValue(preloaded),
            ],
            child: const Zdir5App(),
          ),
        );

        // Even on the very first frame (before /auth/session finishes), /splash never appears.
        expect(find.text('Checking session...'), findsNothing);
        await tester.pump();
        expect(find.text('Checking session...'), findsNothing);
        expect(find.text('Local Drive'), findsOneWidget);

        // Finish silent verification cleanly -> no SnackBar, no duplicate listStorages call.
        verifyCompleter.complete(
          const SessionPayload(
            initialized: true,
            authenticated: true,
            user: AuthUser(username: 'admin', role: UserRole.admin),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Local Drive'), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        expect(filesRepo.listStoragesCalls, 1);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      },
    );

    testWidgets(
      'redirects to /login and shows banner + SnackBar when silent check detects expired session',
      (tester) async {
        SharedPreferences.setMockInitialValues({'pref_locale_mode': 'en'});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final server = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Home NAS',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'expired-cookie',
        );

        final verifyCompleter = Completer<SessionPayload>();
        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) => verifyCompleter.future,
        );
        final filesRepo = _StubFilesRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
        );
        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: server,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              appDatabaseProvider.overrideWithValue(db),
              secureStorageServiceProvider.overrideWithValue(secureStorage),
              authRepositoryProvider.overrideWithValue(authRepo),
              filesRepositoryProvider.overrideWithValue(filesRepo),
              vaultCacheServiceProvider.overrideWithValue(_NoopVaultCache()),
              vaultRepositoryProvider.overrideWithValue(
                _StubVaultRepository(
                  clientFactory: ZdirApiClientFactory(secureStorage),
                  secureStorage: secureStorage,
                  vaultCache: _NoopVaultCache(),
                ),
              ),
              entitlementsRepositoryProvider.overrideWithValue(
                _StubEntitlementsRepository(
                  clientFactory: ZdirApiClientFactory(secureStorage),
                ),
              ),
              initialAuthStateProvider.overrideWithValue(preloaded),
            ],
            child: const Zdir5App(),
          ),
        );
        await tester.pump();
        expect(find.text('Checking session...'), findsNothing);

        // Silent check returns authenticated: false -> redirects to /login with notice + SnackBar.
        verifyCompleter.complete(
          const SessionPayload(initialized: true, authenticated: false),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sign in to Zdir5'), findsOneWidget);
        expect(
          find.text('Your session has expired. Please sign in again.'),
          findsNWidgets(2), // Persistent LoginPage banner + SnackBar
        );
        expect(find.byType(SnackBar), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      },
    );

    testWidgets(
      'suppresses redundant network SnackBar on /files when CloudAirErrorState is shown, '
      'but shows SnackBar with Retry on other tabs',
      (tester) async {
        SharedPreferences.setMockInitialValues({'pref_locale_mode': 'en'});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final server = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Home NAS',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'valid-cookie',
        );

        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) async {
            throw const ApiException(errorKey: 'ui.errors.network');
          },
        );
        final filesRepo = _StubFilesRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          onListStorages: (_) async {
            throw const ApiException(errorKey: 'ui.errors.network');
          },
        );
        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: server,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              appDatabaseProvider.overrideWithValue(db),
              secureStorageServiceProvider.overrideWithValue(secureStorage),
              authRepositoryProvider.overrideWithValue(authRepo),
              filesRepositoryProvider.overrideWithValue(filesRepo),
              vaultCacheServiceProvider.overrideWithValue(_NoopVaultCache()),
              vaultRepositoryProvider.overrideWithValue(
                _StubVaultRepository(
                  clientFactory: ZdirApiClientFactory(secureStorage),
                  secureStorage: secureStorage,
                  vaultCache: _NoopVaultCache(),
                ),
              ),
              entitlementsRepositoryProvider.overrideWithValue(
                _StubEntitlementsRepository(
                  clientFactory: ZdirApiClientFactory(secureStorage),
                ),
              ),
              initialAuthStateProvider.overrideWithValue(preloaded),
            ],
            child: const Zdir5App(),
          ),
        );
        await tester.pumpAndSettle();

        // Remains authenticated on /files showing CloudAirErrorState without duplicate SnackBar.
        expect(find.text('Unable to load files'), findsOneWidget);
        expect(find.text('Sign in to Zdir5'), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(
          await secureStorage.readSessionCookie(server.id),
          'valid-cookie',
        );

        // Now navigate to Settings and trigger another network verification failure -> shows SnackBar.
        final element = tester.element(find.byType(Zdir5App));
        final container = ProviderScope.containerOf(element);
        container.read(appRouterProvider).go('/settings');
        await tester.pumpAndSettle();

        await container
            .read(authControllerProvider.notifier)
            .retryPendingVerification(emitNetworkFeedback: true);
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      },
    );

    testWidgets(
      'holds expiration SnackBar until full-app biometric lock is unlocked',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'pref_locale_mode': 'en',
          'pref_biometric_lock_mode': 'appWide',
        });
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase(NativeDatabase.memory());
        final secureStorage = SecureStorageService(_MemorySecureStore());
        final server = await _insertServerWithSession(
          db: db,
          secureStorage: secureStorage,
          name: 'Home NAS',
          baseUrl: 'http://192.168.1.10:8060',
          username: 'admin',
          role: 'admin',
          cookie: 'expired-cookie',
        );

        final biometric = _StubBiometricService()..authenticateResult = false;
        final authRepo = _ControlledAuthRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
          database: db,
          secureStorage: secureStorage,
          onFetchSession: (_, _) async =>
              const SessionPayload(initialized: true, authenticated: false),
        );
        final filesRepo = _StubFilesRepository(
          clientFactory: ZdirApiClientFactory(secureStorage),
        );
        final preloaded = AuthState(
          status: AuthStatus.authenticated,
          server: server,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              appDatabaseProvider.overrideWithValue(db),
              secureStorageServiceProvider.overrideWithValue(secureStorage),
              authRepositoryProvider.overrideWithValue(authRepo),
              filesRepositoryProvider.overrideWithValue(filesRepo),
              vaultCacheServiceProvider.overrideWithValue(_NoopVaultCache()),
              vaultRepositoryProvider.overrideWithValue(
                _StubVaultRepository(
                  clientFactory: ZdirApiClientFactory(secureStorage),
                  secureStorage: secureStorage,
                  vaultCache: _NoopVaultCache(),
                ),
              ),
              entitlementsRepositoryProvider.overrideWithValue(
                _StubEntitlementsRepository(
                  clientFactory: ZdirApiClientFactory(secureStorage),
                ),
              ),
              biometricAuthServiceProvider.overrideWithValue(biometric),
              initialAuthStateProvider.overrideWithValue(preloaded),
            ],
            child: const Zdir5App(),
          ),
        );
        await tester.pumpAndSettle();

        // While app lock overlay is active, SnackBar is held back.
        expect(find.byType(SnackBar), findsNothing);

        // Unlock the app -> SnackBar appears cleanly on the login page.
        biometric.authenticateResult = true;
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Zdir5App)),
        );
        await container.read(appLockControllerProvider.notifier).unlockApp(
              messages: const BiometricPromptMessages(
                reason: 'Unlock',
                signInTitle: 'Unlock',
                biometricHint: '',
                biometricNotRecognized: 'Not recognized',
                biometricSuccess: 'Unlocked',
                cancelButton: 'Cancel',
                biometricRequiredTitle: 'Biometric required',
                deviceCredentialsRequiredTitle: 'Passcode required',
                deviceCredentialsSetupDescription: 'Set up passcode',
                goToSettingsButton: 'Settings',
                goToSettingsDescription: 'Open settings',
                lockOut: 'Locked out',
                iOSGoToSettingsDescription: 'Open settings',
                fallbackTitle: 'Use passcode',
                okButton: 'OK',
              ),
            );
        await tester.pumpAndSettle();

        expect(find.text('Sign in to Zdir5'), findsOneWidget);
        expect(find.byType(SnackBar), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      },
    );
  });
}
