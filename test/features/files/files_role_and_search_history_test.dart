import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/files/data/files_repository.dart';
import 'package:zdir5_mobile/features/files/presentation/files_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';
import 'package:zdir5_mobile/shared/models/storage_models.dart';

class _EmptySecureStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _FixedAuthController extends AuthController {
  _FixedAuthController(this._fixedState);

  final AuthState _fixedState;

  @override
  AuthState build() => _fixedState;
}

class _FakeFilesRepository extends FilesRepository {
  _FakeFilesRepository()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
        );

  int entitlementsCalls = 0;
  int statusMapCalls = 0;
  final List<String> requestedPaths = [];

  final List<StorageInfo> fakeStorages = const [
    StorageInfo(
      id: 1,
      name: 'Local',
      type: 'local',
      enabled: true,
      isDefault: true,
      sortOrder: 0,
      baseUrl: '',
      capabilities: StorageCapabilities(
        search: true,
        public: true,
        share: true,
        trash: true,
      ),
    ),
    StorageInfo(
      id: 2,
      name: 'S3 Bucket',
      type: 's3',
      enabled: true,
      isDefault: false,
      sortOrder: 1,
      baseUrl: '',
      capabilities: StorageCapabilities(
        search: false,
        public: false,
        share: true,
      ),
    ),
  ];

  @override
  Future<List<StorageInfo>> listStorages(Server server) async => fakeStorages;

  @override
  Future<EntitlementsView> fetchEntitlements(Server server) async {
    entitlementsCalls++;
    return const EntitlementsView(pro: true, state: 'active');
  }

  @override
  Future<Map<String, EntryStatusBadge>> fetchAdminStatusMap({
    required Server server,
    required int storageId,
    required bool includePublic,
    required bool includeShares,
  }) async {
    statusMapCalls++;
    return const {
      'docs': EntryStatusBadge(isPublic: true),
    };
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
    requestedPaths.add('$storageId:$path:${cursor ?? 'p1'}');
    if (cursor == 'next_page') {
      return FileEntryList(
        total: 2,
        nextCursor: null,
        entries: [
          FileEntry(
            name: 'page2.txt',
            path: path.isEmpty ? 'page2.txt' : '$path/page2.txt',
            isDir: false,
            size: 42,
            modifiedAt: DateTime(2026, 12, 26),
            modifiedAtRaw: '2026-12-26T10:00:00Z',
          ),
        ],
      );
    }
    return FileEntryList(
      total: 2,
      nextCursor: 'next_page',
      entries: [
        FileEntry(
          name: 'docs',
          path: path.isEmpty ? 'docs' : '$path/docs',
          isDir: true,
          size: 0,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T10:00:00Z',
        ),
      ],
    );
  }
}

void main() {
  final sampleServer = Server(
    id: 1,
    name: 'Home NAS',
    baseUrl: 'http://192.168.1.10:8060',
    createdAt: DateTime(2026),
  );

  group('Drift SearchHistories', () {
    test('records, deduplicates, and clears per-server search history',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final serverId = await db.insertServer(
        name: 'NAS',
        baseUrl: 'http://192.168.1.10:8060',
      );
      await db.recordSearchQuery(serverId, 'invoice');
      await db.recordSearchQuery(serverId, 'photo');
      await db.recordSearchQuery(serverId, 'invoice');

      final items = await db.watchSearchHistory(serverId).first;
      expect(items.length, 2);
      expect(items.map((e) => e.query).toSet(), {'invoice', 'photo'});

      await db.clearSearchHistory(serverId);
      final cleared = await db.watchSearchHistory(serverId).first;
      expect(cleared, isEmpty);
    });
  });

  group('FilesController role isolation & browsing', () {
    test('regular user locks onto bound storage and never calls admin endpoints',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeRepo = _FakeFilesRepository();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          filesRepositoryProvider.overrideWithValue(fakeRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: sampleServer,
                user: const AuthUser(
                  username: 'alice',
                  role: UserRole.user,
                  storageId: 2,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(filesControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final state = container.read(filesControllerProvider);
      expect(state.selectedStorage?.id, 2);
      expect(state.isPro, isNull);
      expect(state.statusByPath, isEmpty);
      expect(fakeRepo.entitlementsCalls, 0);
      expect(fakeRepo.statusMapCalls, 0);

      // Attempting to switch storage as a regular user must be ignored.
      await container
          .read(filesControllerProvider.notifier)
          .selectStorage(fakeRepo.fakeStorages.first);
      expect(container.read(filesControllerProvider).selectedStorage?.id, 2);
    });

    test('admin loads entitlements, paginates cursor, and navigates breadcrumbs',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeRepo = _FakeFilesRepository();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          filesRepositoryProvider.overrideWithValue(fakeRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: sampleServer,
                user: const AuthUser(
                  username: 'admin',
                  role: UserRole.admin,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(filesControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      var state = container.read(filesControllerProvider);
      expect(state.selectedStorage?.id, 1);
      expect(state.isPro, isTrue);
      expect(state.statusByPath['docs']?.isPublic, isTrue);
      expect(fakeRepo.entitlementsCalls, 1);
      expect(fakeRepo.statusMapCalls, 1);
      expect(state.entries.length, 1);
      expect(state.hasMore, isTrue);

      // Load cursor page 2
      await container.read(filesControllerProvider.notifier).loadMore();
      state = container.read(filesControllerProvider);
      expect(state.entries.length, 2);
      expect(state.hasMore, isFalse);

      // Navigate into nested directory and back up via breadcrumb
      await container
          .read(filesControllerProvider.notifier)
          .openDirectory('docs/2026');
      expect(container.read(filesControllerProvider).breadcrumbs, ['docs', '2026']);

      await container.read(filesControllerProvider.notifier).goUp();
      expect(container.read(filesControllerProvider).currentPath, 'docs');

      await container.read(filesControllerProvider.notifier).jumpToBreadcrumb(-1);
      expect(container.read(filesControllerProvider).currentPath, '');
    });

    test(
        'uses 10-minute LRU directory cache, bypasses on refresh, and revalidates after expiry',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeRepo = _FakeFilesRepository();
      var fakeNow = DateTime(2026, 12, 26, 12, 0, 0);
      FilesController.clock = () => fakeNow;
      addTearDown(() => FilesController.clock = DateTime.now);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          filesRepositoryProvider.overrideWithValue(fakeRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: sampleServer,
                user: const AuthUser(
                  username: 'admin',
                  role: UserRole.admin,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(filesControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final notifier = container.read(filesControllerProvider.notifier);

      expect(fakeRepo.requestedPaths, ['1::p1']);
      await notifier.loadMore();
      expect(container.read(filesControllerProvider).entries.length, 2);

      // Visit child folder, then return to root within 10 minutes -> fresh cache hit.
      await notifier.openDirectory('docs');
      expect(fakeRepo.requestedPaths, ['1::p1', '1::next_page', '1:docs:p1']);

      fakeNow = fakeNow.add(const Duration(minutes: 5));
      await notifier.goUp();
      expect(container.read(filesControllerProvider).currentPath, '');
      // No additional network call for root, and paginated items stay intact.
      expect(fakeRepo.requestedPaths, ['1::p1', '1::next_page', '1:docs:p1']);
      expect(container.read(filesControllerProvider).entries.length, 2);

      // Pull-to-refresh forces a fresh backend call for the active path.
      await notifier.refresh();
      expect(
        fakeRepo.requestedPaths,
        ['1::p1', '1::next_page', '1:docs:p1', '1::p1'],
      );

      // After 10 minutes TTL expires, revisiting `docs` triggers SWR revalidation.
      fakeNow = fakeNow.add(const Duration(minutes: 11));
      await notifier.openDirectory('docs');
      expect(
        fakeRepo.requestedPaths,
        ['1::p1', '1::next_page', '1:docs:p1', '1::p1', '1:docs:p1'],
      );
    });

    test(
        'remembers last selected storage per server on cold restart and falls back safely',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeRepo = _FakeFilesRepository();

      // Session 1: admin switches from default storage 1 to storage 2.
      final container1 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          filesRepositoryProvider.overrideWithValue(fakeRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: sampleServer,
                user: const AuthUser(
                  username: 'admin',
                  role: UserRole.admin,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container1.dispose);

      container1.read(filesControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container1.read(filesControllerProvider).selectedStorage?.id, 1);

      await container1
          .read(filesControllerProvider.notifier)
          .selectStorage(fakeRepo.fakeStorages[1]);
      expect(container1.read(filesControllerProvider).selectedStorage?.id, 2);

      // Session 2 (cold restart): automatically restores storage 2 at root.
      final container2 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          filesRepositoryProvider.overrideWithValue(fakeRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: sampleServer,
                user: const AuthUser(
                  username: 'admin',
                  role: UserRole.admin,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container2.dispose);

      container2.read(filesControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container2.read(filesControllerProvider).selectedStorage?.id, 2);
      expect(container2.read(filesControllerProvider).currentPath, '');

      // If saved storage ID no longer exists, safely falls back to default (1).
      await prefs.setInt('pref_last_storage_id_${sampleServer.id}', 999);
      final container3 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          filesRepositoryProvider.overrideWithValue(fakeRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: sampleServer,
                user: const AuthUser(
                  username: 'admin',
                  role: UserRole.admin,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container3.dispose);

      container3.read(filesControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container3.read(filesControllerProvider).selectedStorage?.id, 1);
    });
  });
}
