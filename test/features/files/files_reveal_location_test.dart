import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/errors/api_exception.dart';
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

class _FakeRevealRepository extends FilesRepository {
  _FakeRevealRepository()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
        );

  static const fakeStorages = [
    StorageInfo(
      id: 1,
      name: 'Local',
      type: 'local',
      enabled: true,
      isDefault: true,
      sortOrder: 0,
      baseUrl: '',
      capabilities: StorageCapabilities(search: true),
    ),
    StorageInfo(
      id: 2,
      name: 'S3 Bucket',
      type: 's3',
      enabled: true,
      isDefault: false,
      sortOrder: 1,
      baseUrl: '',
      capabilities: StorageCapabilities(),
    ),
  ];

  final Map<String, FileEntryList Function()> pages = {};
  final Set<String> failingPaths = {};
  final List<String> calls = [];
  Completer<void>? gate;

  @override
  Future<List<StorageInfo>> listStorages(Server server) async => fakeStorages;

  @override
  Future<EntitlementsView> fetchEntitlements(Server server) async =>
      const EntitlementsView(pro: true, state: 'active');

  @override
  Future<Map<String, EntryStatusBadge>> fetchAdminStatusMap({
    required Server server,
    required int storageId,
    required bool includePublic,
    required bool includeShares,
  }) async =>
      const {};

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
    calls.add('$storageId|$path|${cursor ?? ''}');
    final currentGate = gate;
    if (currentGate != null) await currentGate.future;
    if (failingPaths.contains('$storageId|$path')) {
      throw const ApiException(errorKey: 'files.not_found');
    }
    final key = '$storageId|$path|${cursor ?? ''}';
    return pages[key]?.call() ??
        const FileEntryList(entries: [], total: 0);
  }
}

FileEntry _entry(String name, String path, {bool isDir = false}) {
  return FileEntry(
    name: name,
    path: path,
    isDir: isDir,
    size: isDir ? 0 : 42,
    modifiedAt: DateTime(2026, 12, 27),
    modifiedAtRaw: '2026-12-27T10:00:00Z',
  );
}

Server _testServer() {
  return Server(
    id: 1,
    name: 'Home NAS',
    baseUrl: 'http://192.168.1.10:8060',
    createdAt: DateTime(2026, 12, 27),
  );
}

Future<ProviderContainer> _createContainer({
  required _FakeRevealRepository repo,
  required SharedPreferences prefs,
  UserRole role = UserRole.admin,
  int? boundStorageId,
}) async {
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      filesRepositoryProvider.overrideWithValue(repo),
      authControllerProvider.overrideWith(
        () => _FixedAuthController(
          AuthState(
            status: AuthStatus.authenticated,
            server: _testServer(),
            user: AuthUser(
              username: role == UserRole.admin ? 'admin' : 'alice',
              role: role,
              storageId: boundStorageId,
            ),
          ),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.read(filesControllerProvider);
  await Future<void>.delayed(const Duration(milliseconds: 30));
  repo.calls.clear();
  return container;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FilesController.clock = DateTime.now;
    FilesController.revealHighlightDuration = const Duration(seconds: 3);
  });

  tearDown(() {
    FilesController.clock = DateTime.now;
    FilesController.revealHighlightDuration = const Duration(seconds: 3);
  });

  group('FilesController.revealEntry (Open location)', () {
    test('admin switches storage and directory, then highlights the entry',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeRevealRepository();
      repo.pages['2|uploads/2026|'] = () => FileEntryList(
            total: 1,
            entries: [
              _entry('photo.jpg', 'uploads/2026/photo.jpg'),
            ],
          );
      final container = await _createContainer(repo: repo, prefs: prefs);
      final notifier = container.read(filesControllerProvider.notifier);

      final result = await notifier.revealEntry(
        storageId: 2,
        directoryPath: '/uploads/2026/',
        entryName: 'photo.jpg',
      );

      expect(result, FileRevealResult.found);
      final state = container.read(filesControllerProvider);
      expect(state.selectedStorage?.id, 2);
      expect(state.currentPath, 'uploads/2026');
      expect(state.entries.map((e) => e.name), ['photo.jpg']);
      expect(state.revealedEntryPath, 'uploads/2026/photo.jpg');
      expect(state.revealScrollToken, 1);
      expect(state.revealFeedback, isNull);
      expect(
        prefs.getInt('pref_last_storage_id_${_testServer().id}'),
        2,
      );

      // The transient highlight clears automatically after the timer.
      FilesController.revealHighlightDuration =
          const Duration(milliseconds: 20);
      final result2 = await notifier.revealEntry(
        storageId: 2,
        directoryPath: 'uploads/2026',
        entryName: 'photo.jpg',
      );
      expect(result2, FileRevealResult.found);
      expect(
        container.read(filesControllerProvider).revealedEntryPath,
        'uploads/2026/photo.jpg',
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final cleared = container.read(filesControllerProvider);
      expect(cleared.revealedEntryPath, isNull);
      expect(cleared.revealScrollToken, 2);
    });

    test('follows cursor pages until the target entry is found', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeRevealRepository();
      repo.pages['1|docs|'] = () => FileEntryList(
            total: 3,
            nextCursor: 'p1',
            entries: [_entry('a.txt', 'docs/a.txt')],
          );
      repo.pages['1|docs|p1'] = () => FileEntryList(
            total: 3,
            nextCursor: 'p2',
            entries: [_entry('b.txt', 'docs/b.txt')],
          );
      repo.pages['1|docs|p2'] = () => FileEntryList(
            total: 3,
            entries: [_entry('target.txt', 'docs/target.txt')],
          );
      final container = await _createContainer(repo: repo, prefs: prefs);
      final notifier = container.read(filesControllerProvider.notifier);

      final result = await notifier.revealEntry(
        storageId: 1,
        directoryPath: 'docs',
        entryName: 'target.txt',
      );

      expect(result, FileRevealResult.found);
      final state = container.read(filesControllerProvider);
      expect(state.entries.length, 3);
      expect(state.revealedEntryPath, 'docs/target.txt');
      expect(
        repo.calls.where((call) => call.startsWith('1|docs|')),
        ['1|docs|', '1|docs|p1', '1|docs|p2'],
      );
    });

    test('opens the directory and reports feedback when entry is missing',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeRevealRepository();
      repo.pages['1|docs|'] = () => FileEntryList(
            total: 1,
            entries: [_entry('a.txt', 'docs/a.txt')],
          );
      final container = await _createContainer(repo: repo, prefs: prefs);
      final notifier = container.read(filesControllerProvider.notifier);

      final result = await notifier.revealEntry(
        storageId: 1,
        directoryPath: 'docs',
        entryName: 'missing.txt',
      );

      expect(result, FileRevealResult.notFound);
      final state = container.read(filesControllerProvider);
      expect(state.currentPath, 'docs');
      expect(state.revealedEntryPath, isNull);
      expect(state.revealFeedback?.outcome, FileRevealOutcome.notFound);
      expect(state.revealFeedback?.entryName, 'missing.txt');

      notifier.consumeRevealFeedback();
      expect(container.read(filesControllerProvider).revealFeedback, isNull);
    });

    test('stops after 20 cursor pages when the entry is not found', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeRevealRepository();
      repo.pages['1|big|'] = () => FileEntryList(
            total: 1000,
            nextCursor: 'c1',
            entries: [_entry('other0.txt', 'big/other0.txt')],
          );
      for (var i = 1; i < 25; i++) {
        final cursor = 'c$i';
        final next = 'c${i + 1}';
        repo.pages['1|big|$cursor'] = () => FileEntryList(
              total: 1000,
              nextCursor: next,
              entries: [_entry('other$i.txt', 'big/other$i.txt')],
            );
      }
      final container = await _createContainer(repo: repo, prefs: prefs);
      final notifier = container.read(filesControllerProvider.notifier);

      final result = await notifier.revealEntry(
        storageId: 1,
        directoryPath: 'big',
        entryName: 'missing.txt',
      );

      expect(result, FileRevealResult.notFound);
      expect(
        repo.calls.where((call) => call.startsWith('1|big|')).length,
        FilesController.maxRevealPages,
      );
      final state = container.read(filesControllerProvider);
      expect(state.entries.length, FilesController.maxRevealPages);
      expect(state.revealFeedback?.outcome, FileRevealOutcome.notFound);
    });

    test('regular user cannot locate entries outside the bound storage',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeRevealRepository();
      repo.pages['1|docs|'] = () => FileEntryList(
            total: 1,
            entries: [_entry('a.txt', 'docs/a.txt')],
          );
      repo.pages['2|secret|'] = () => FileEntryList(
            total: 1,
            entries: [_entry('secret.txt', 'secret/secret.txt')],
          );
      final container = await _createContainer(
        repo: repo,
        prefs: prefs,
        role: UserRole.user,
        boundStorageId: 1,
      );
      final notifier = container.read(filesControllerProvider.notifier);

      final blocked = await notifier.revealEntry(
        storageId: 2,
        directoryPath: 'secret',
        entryName: 'secret.txt',
      );
      expect(blocked, FileRevealResult.storageUnavailable);
      expect(
        repo.calls.where((call) => call.startsWith('2|')),
        isEmpty,
      );
      expect(
        container.read(filesControllerProvider).revealFeedback?.outcome,
        FileRevealOutcome.storageUnavailable,
      );

      final allowed = await notifier.revealEntry(
        storageId: 1,
        directoryPath: 'docs',
        entryName: 'a.txt',
      );
      expect(allowed, FileRevealResult.found);
      expect(
        container.read(filesControllerProvider).revealedEntryPath,
        'docs/a.txt',
      );
    });

    test('missing storage and failed directory load emit specific feedback',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeRevealRepository();
      repo.failingPaths.add('1|broken');
      final container = await _createContainer(repo: repo, prefs: prefs);
      final notifier = container.read(filesControllerProvider.notifier);

      final missingStorage = await notifier.revealEntry(
        storageId: 99,
        directoryPath: '',
        entryName: 'a.txt',
      );
      expect(missingStorage, FileRevealResult.storageUnavailable);
      expect(
        container.read(filesControllerProvider).revealFeedback?.outcome,
        FileRevealOutcome.storageUnavailable,
      );
      expect(repo.calls, isEmpty);

      final failedDir = await notifier.revealEntry(
        storageId: 1,
        directoryPath: 'broken',
        entryName: 'a.txt',
      );
      expect(failedDir, FileRevealResult.directoryUnavailable);
      final state = container.read(filesControllerProvider);
      expect(state.revealFeedback?.outcome, FileRevealOutcome.directoryUnavailable);
      expect(state.revealedEntryPath, isNull);
    });

    test('null entry name opens the directory without highlighting', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeRevealRepository();
      repo.pages['1|downloads|'] = () => FileEntryList(
            total: 1,
            entries: [_entry('file.iso', 'downloads/file.iso')],
          );
      final container = await _createContainer(repo: repo, prefs: prefs);
      final notifier = container.read(filesControllerProvider.notifier);

      final result = await notifier.revealEntry(
        storageId: 1,
        directoryPath: '/downloads/',
        entryName: null,
      );

      expect(result, FileRevealResult.openedDirectory);
      final state = container.read(filesControllerProvider);
      expect(state.currentPath, 'downloads');
      expect(state.entries.length, 1);
      expect(state.revealedEntryPath, isNull);
      expect(state.revealScrollToken, 0);
      expect(state.revealFeedback, isNull);
    });

    test('manual navigation cancels an in-flight locate request', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeRevealRepository();
      repo.pages['1|docs|'] = () => FileEntryList(
            total: 1,
            entries: [_entry('target.txt', 'docs/target.txt')],
          );
      repo.pages['1|other|'] = () => FileEntryList(
            total: 1,
            entries: [_entry('other.txt', 'other/other.txt')],
          );
      final container = await _createContainer(repo: repo, prefs: prefs);
      final notifier = container.read(filesControllerProvider.notifier);
      final gate = Completer<void>();
      repo.gate = gate;

      final revealFuture = notifier.revealEntry(
        storageId: 1,
        directoryPath: 'docs',
        entryName: 'target.txt',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final navigateFuture = notifier.openDirectory('other');
      gate.complete();

      expect(await revealFuture, FileRevealResult.cancelled);
      await navigateFuture;
      final state = container.read(filesControllerProvider);
      expect(state.currentPath, 'other');
      expect(state.revealedEntryPath, isNull);
      expect(state.revealFeedback, isNull);
    });
  });
}
