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
import 'package:zdir5_mobile/shared/models/file_operations_models.dart';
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

class _ControlledFilesRepository extends FilesRepository {
  _ControlledFilesRepository()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
        );

  Completer<FileEntry>? moveCompleter;
  Completer<FileEntry>? createCompleter;
  Completer<BatchOperationResult>? transferCompleter;
  Completer<void>? deleteCompleter;
  Completer<FileEntryList>? refreshCompleter;
  BatchOperationResult? batchDeleteResult;
  int refreshCalls = 0;

  static const _storage = StorageInfo(
    id: 1,
    name: 'Local',
    type: 'local',
    enabled: true,
    isDefault: true,
    sortOrder: 0,
    baseUrl: '',
    capabilities: StorageCapabilities(
      list: true,
      read: true,
      download: true,
      upload: true,
      mkdir: true,
      rename: true,
      move: true,
      copy: true,
      delete: true,
      directoryRename: true,
      directoryMove: true,
      directoryCopy: true,
      search: true,
      trash: true,
    ),
  );

  static List<FileEntry> initialEntries() => [
        FileEntry(
          name: 'docs',
          path: 'docs',
          isDir: true,
          size: 0,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T10:00:00Z',
        ),
        FileEntry(
          name: 'note.txt',
          path: 'note.txt',
          isDir: false,
          size: 120,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T10:00:00Z',
        ),
        FileEntry(
          name: 'other.txt',
          path: 'other.txt',
          isDir: false,
          size: 80,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T10:00:00Z',
        ),
      ];

  @override
  Future<List<StorageInfo>> listStorages(Server server) async =>
      const [_storage];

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
    if (refresh) {
      refreshCalls++;
      if (refreshCompleter != null) {
        return refreshCompleter!.future;
      }
    }
    return FileEntryList(
      total: initialEntries().length,
      entries: initialEntries(),
    );
  }

  @override
  Future<FileEntry> createDirectory({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    if (createCompleter != null) return createCompleter!.future;
    return FileEntry(
      name: path.split('/').last,
      path: path,
      isDir: true,
      size: 0,
      modifiedAt: DateTime(2026, 12, 26),
      modifiedAtRaw: '2026-12-26T10:00:00Z',
    );
  }

  @override
  Future<BatchOperationResult> batchTransfer({
    required Server server,
    required int storageId,
    required BatchTransferOperation operation,
    required List<String> sources,
    required String destination,
    bool confirmUnpublish = false,
  }) async {
    if (transferCompleter != null) return transferCompleter!.future;
    return BatchOperationResult(
      succeeded: sources.length,
      failed: 0,
      results: [
        for (final source in sources)
          BatchItemOutcome(
            source: source,
            destination: destination,
            success: true,
          ),
      ],
    );
  }

  @override
  Future<FileEntry> moveEntry({
    required Server server,
    required int storageId,
    required String source,
    required String destination,
    bool confirmUnpublish = false,
  }) {
    if (moveCompleter != null) return moveCompleter!.future;
    return Future.value(
      FileEntry(
        name: destination.split('/').last,
        path: destination,
        isDir: false,
        size: 120,
        modifiedAt: DateTime(2026, 12, 26),
        modifiedAtRaw: '2026-12-26T10:00:00Z',
      ),
    );
  }

  @override
  Future<void> deleteEntry({
    required Server server,
    required int storageId,
    required String path,
    bool recursive = false,
  }) async {
    if (deleteCompleter != null) {
      await deleteCompleter!.future;
    }
  }

  @override
  Future<BatchOperationResult> batchDelete({
    required Server server,
    required int storageId,
    required List<String> sources,
    required bool recursive,
  }) async {
    return batchDeleteResult ??
        BatchOperationResult(
          succeeded: sources.length,
          failed: 0,
          results: [
            for (final source in sources)
              BatchItemOutcome(source: source, success: true),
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

  Future<ProviderContainer> createContainer(
    _ControlledFilesRepository repo,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        filesRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(
          () => _FixedAuthController(
            AuthState(
              status: AuthStatus.authenticated,
              server: sampleServer,
              user: const AuthUser(username: 'admin', role: UserRole.admin),
            ),
          ),
        ),
      ],
    );
    container.read(filesControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return container;
  }

  group('Files operation loading & immediate local updates', () {
    test(
        'rename shows active operation, patches entry immediately, and keeps it after silent refresh failure',
        () async {
      final repo = _ControlledFilesRepository();
      final container = await createContainer(repo);
      addTearDown(container.dispose);

      final notifier = container.read(filesControllerProvider.notifier);
      final note = container
          .read(filesControllerProvider)
          .entries
          .firstWhere((e) => e.name == 'note.txt');

      repo.moveCompleter = Completer<FileEntry>();
      repo.refreshCompleter = Completer<FileEntryList>();
      final future = notifier.renameEntry(note, 'renamed.txt');

      var state = container.read(filesControllerProvider);
      expect(state.operating, isTrue);
      expect(state.activeOperation, FileOperationKind.rename);

      repo.moveCompleter!.complete(
        FileEntry(
          name: 'renamed.txt',
          path: 'renamed.txt',
          isDir: false,
          size: 120,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T10:00:00Z',
        ),
      );
      final renamed = await future;
      expect(renamed.name, 'renamed.txt');

      state = container.read(filesControllerProvider);
      expect(state.operating, isFalse);
      expect(state.activeOperation, isNull);
      expect(state.loadingEntries, isFalse);
      expect(state.entries.any((e) => e.name == 'renamed.txt'), isTrue);
      expect(state.entries.any((e) => e.name == 'note.txt'), isFalse);

      repo.refreshCompleter!.completeError(
        const ApiException(errorKey: 'ui.errors.network'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      state = container.read(filesControllerProvider);
      expect(state.entries.any((e) => e.name == 'renamed.txt'), isTrue);
      expect(state.errorKey, isNull);
    });

    test(
        'delete shows active operation, removes entry immediately, and keeps local result on refresh failure',
        () async {
      final repo = _ControlledFilesRepository();
      final container = await createContainer(repo);
      addTearDown(container.dispose);

      final notifier = container.read(filesControllerProvider.notifier);
      final note = container
          .read(filesControllerProvider)
          .entries
          .firstWhere((e) => e.name == 'note.txt');
      notifier.selectEntry(note);

      repo.deleteCompleter = Completer<void>();
      repo.refreshCompleter = Completer<FileEntryList>();
      final future = notifier.deleteSingleEntry(note);

      var state = container.read(filesControllerProvider);
      expect(state.operating, isTrue);
      expect(state.activeOperation, FileOperationKind.delete);

      repo.deleteCompleter!.complete();
      await future;

      state = container.read(filesControllerProvider);
      expect(state.operating, isFalse);
      expect(state.activeOperation, isNull);
      expect(state.loadingEntries, isFalse);
      expect(state.entries.any((e) => e.name == 'note.txt'), isFalse);
      expect(state.total, 2);
      expect(state.selectedEntry, isNull);

      repo.refreshCompleter!.completeError(
        const ApiException(errorKey: 'ui.errors.network'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      state = container.read(filesControllerProvider);
      expect(state.entries.any((e) => e.name == 'note.txt'), isFalse);
      expect(state.total, 2);
      expect(state.errorKey, isNull);
    });

    test('batch delete removes succeeded items and preserves failed ones', () async {
      final repo = _ControlledFilesRepository();
      final container = await createContainer(repo);
      addTearDown(container.dispose);

      final notifier = container.read(filesControllerProvider.notifier);
      notifier.toggleSelectAllLoaded();
      expect(container.read(filesControllerProvider).selectionMode, isTrue);

      repo.batchDeleteResult = const BatchOperationResult(
        succeeded: 2,
        failed: 1,
        results: [
          BatchItemOutcome(source: 'docs', success: true),
          BatchItemOutcome(source: 'note.txt', success: true),
          BatchItemOutcome(
            source: 'other.txt',
            success: false,
            errorKey: 'storage.permission_denied',
          ),
        ],
      );
      repo.refreshCompleter = Completer<FileEntryList>();
      final result = await notifier.deleteSelectedEntries();
      expect(result.failed, 1);

      var state = container.read(filesControllerProvider);
      expect(state.operating, isFalse);
      expect(state.activeOperation, isNull);
      expect(state.selectionMode, isFalse);
      expect(state.entries.map((e) => e.name), ['other.txt']);
      expect(state.total, 1);

      repo.refreshCompleter!.completeError(
        const ApiException(errorKey: 'ui.errors.network'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      state = container.read(filesControllerProvider);
      expect(state.entries.map((e) => e.name), ['other.txt']);
      expect(state.errorKey, isNull);
    });

    test('rename timeout clears loading and reconciles with silent refresh',
        () async {
      final repo = _ControlledFilesRepository();
      final container = await createContainer(repo);
      addTearDown(container.dispose);

      final notifier = container.read(filesControllerProvider.notifier);
      final note = container
          .read(filesControllerProvider)
          .entries
          .firstWhere((e) => e.name == 'note.txt');
      repo.moveCompleter = Completer<FileEntry>();
      repo.refreshCompleter = Completer<FileEntryList>();

      final future = notifier.renameEntry(note, 'renamed.txt');
      repo.moveCompleter!.completeError(
        const ApiException(errorKey: 'ui.errors.timeout'),
      );
      await expectLater(future, throwsA(isA<ApiException>()));
      await Future<void>.delayed(Duration.zero);

      var state = container.read(filesControllerProvider);
      expect(state.operating, isFalse);
      expect(state.activeOperation, isNull);
      expect(repo.refreshCalls, 1);
      // The server may have applied the rename despite the client timeout.
      expect(state.entries.any((e) => e.name == 'renamed.txt'), isFalse);

      repo.refreshCompleter!.complete(
        FileEntryList(
          total: 3,
          entries: [
            for (final entry in _ControlledFilesRepository.initialEntries())
              if (entry.name == 'note.txt')
                FileEntry(
                  name: 'renamed.txt',
                  path: 'renamed.txt',
                  isDir: false,
                  size: entry.size,
                  modifiedAt: entry.modifiedAt,
                  modifiedAtRaw: entry.modifiedAtRaw,
                )
              else
                entry,
          ],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      state = container.read(filesControllerProvider);
      expect(state.entries.any((e) => e.name == 'renamed.txt'), isTrue);
      expect(state.entries.any((e) => e.name == 'note.txt'), isFalse);
      expect(state.errorKey, isNull);
    });

    test('unpublish confirmation error does not trigger reconcile refresh',
        () async {
      final repo = _ControlledFilesRepository();
      final container = await createContainer(repo);
      addTearDown(container.dispose);

      final notifier = container.read(filesControllerProvider.notifier);
      final entry = container
          .read(filesControllerProvider)
          .entries
          .firstWhere((e) => e.name == 'note.txt');
      repo.moveCompleter = Completer<FileEntry>();

      final future = notifier.renameEntry(entry, 'renamed.txt');
      repo.moveCompleter!.completeError(
        const ApiException(
          errorKey: 'validation.public_unpublish_required',
        ),
      );
      await expectLater(future, throwsA(isA<ApiException>()));
      await Future<void>.delayed(Duration.zero);
      expect(repo.refreshCalls, 0);
      expect(container.read(filesControllerProvider).activeOperation, isNull);
    });

    test('create updates list immediately and does not wait for refresh',
        () async {
      final repo = _ControlledFilesRepository();
      final container = await createContainer(repo);
      addTearDown(container.dispose);

      final notifier = container.read(filesControllerProvider.notifier);
      repo.createCompleter = Completer<FileEntry>();
      repo.refreshCompleter = Completer<FileEntryList>();

      final future = notifier.createDirectory('new_folder');
      var state = container.read(filesControllerProvider);
      expect(state.operating, isTrue);
      expect(state.activeOperation, FileOperationKind.create);

      repo.createCompleter!.complete(
        FileEntry(
          name: 'new_folder',
          path: 'new_folder',
          isDir: true,
          size: 0,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T10:00:00Z',
        ),
      );
      await future;

      state = container.read(filesControllerProvider);
      expect(state.operating, isFalse);
      expect(state.activeOperation, isNull);
      expect(state.loadingEntries, isFalse);
      expect(state.entries.any((e) => e.name == 'new_folder'), isTrue);
      expect(state.total, 4);
      expect(repo.refreshCalls, 1);

      repo.refreshCompleter!.completeError(
        const ApiException(errorKey: 'ui.errors.network'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      state = container.read(filesControllerProvider);
      expect(state.entries.any((e) => e.name == 'new_folder'), isTrue);
      expect(state.errorKey, isNull);
    });

    test('paste returns before background refresh completes', () async {
      final repo = _ControlledFilesRepository();
      final container = await createContainer(repo);
      addTearDown(container.dispose);

      final notifier = container.read(filesControllerProvider.notifier);
      final note = container
          .read(filesControllerProvider)
          .entries
          .firstWhere((e) => e.name == 'note.txt');
      notifier.stageClipboard(BatchTransferOperation.copy, [note]);
      expect(container.read(filesControllerProvider).canPasteHere, isTrue);

      repo.transferCompleter = Completer<BatchOperationResult>();
      repo.refreshCompleter = Completer<FileEntryList>();
      final future = notifier.pasteClipboard();
      expect(
        container.read(filesControllerProvider).activeOperation,
        FileOperationKind.paste,
      );

      repo.transferCompleter!.complete(
        const BatchOperationResult(
          succeeded: 1,
          failed: 0,
          results: [
            BatchItemOutcome(
              source: 'note.txt',
              destination: 'note copy.txt',
              success: true,
            ),
          ],
        ),
      );
      await future;

      var state = container.read(filesControllerProvider);
      expect(state.operating, isFalse);
      expect(state.activeOperation, isNull);
      expect(state.clipboard, isNull);
      expect(state.loadingEntries, isFalse);
      expect(repo.refreshCalls, 1);

      repo.refreshCompleter!.completeError(
        const ApiException(errorKey: 'ui.errors.network'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      state = container.read(filesControllerProvider);
      expect(state.errorKey, isNull);
    });
  });
}
