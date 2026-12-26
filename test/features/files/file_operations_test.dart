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

class _MockM3FilesRepository extends FilesRepository {
  _MockM3FilesRepository()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
        );

  final List<String> calls = [];
  int _archivePollCount = 0;

  static const _localStorage = StorageInfo(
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
      archiveExtract: true,
      archiveCompress: true,
      search: true,
      trash: true,
    ),
  );

  @override
  Future<List<StorageInfo>> listStorages(Server server) async =>
      const [_localStorage];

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
    return FileEntryList(
      total: 2,
      entries: [
        FileEntry(
          name: 'docs',
          path: 'docs',
          isDir: true,
          size: 0,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T10:00:00Z',
        ),
        FileEntry(
          name: 'bundle.tar.gz',
          path: 'bundle.tar.gz',
          isDir: false,
          size: 4096,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T10:00:00Z',
        ),
      ],
    );
  }

  @override
  Future<FileEntry> createDirectory({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    calls.add('mkdir:$path');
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
  Future<FileEntry> createFile({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    calls.add('createFile:$path');
    return FileEntry(
      name: path.split('/').last,
      path: path,
      isDir: false,
      size: 0,
      modifiedAt: DateTime(2026, 12, 26),
      modifiedAtRaw: '2026-12-26T10:00:00Z',
    );
  }

  @override
  Future<FileEntry> moveEntry({
    required Server server,
    required int storageId,
    required String source,
    required String destination,
    bool confirmUnpublish = false,
  }) async {
    calls.add('move:$source->$destination:$confirmUnpublish');
    return FileEntry(
      name: destination.split('/').last,
      path: destination,
      isDir: false,
      size: 4096,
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
    calls.add('batch:${operation.wireValue}:${sources.join(",")}->$destination');
    return BatchOperationResult(
      succeeded: sources.length,
      failed: 0,
      results: [
        for (final s in sources)
          BatchItemOutcome(source: s, destination: destination, success: true),
      ],
    );
  }

  @override
  Future<BatchOperationResult> batchDelete({
    required Server server,
    required int storageId,
    required List<String> sources,
    required bool recursive,
  }) async {
    calls.add('batchDelete:${sources.join(",")}:recursive=$recursive');
    return BatchOperationResult(
      succeeded: sources.length,
      failed: 0,
      results: [
        for (final s in sources) BatchItemOutcome(source: s, success: true),
      ],
    );
  }

  @override
  Future<FileLinkResult> createFileLink({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    calls.add('fileLink:$path');
    return FileLinkResult(
      url: 'http://192.168.1.10:8060/api/v1/file-links/tok_demo/$path',
      expiresAt: DateTime(2026, 12, 27, 12),
    );
  }

  @override
  Future<ArchiveTask> extractArchive({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    calls.add('extract:$path');
    return ArchiveTask(
      id: 'task_1',
      storageId: storageId,
      operation: ArchiveOperation.extract,
      source: path,
      target: 'bundle',
      status: ArchiveTaskStatus.running,
      processedBytes: 1024,
    );
  }

  @override
  Future<ArchiveTask> getArchiveTask({
    required Server server,
    required int storageId,
    required String taskId,
  }) async {
    _archivePollCount++;
    return ArchiveTask(
      id: taskId,
      storageId: storageId,
      operation: ArchiveOperation.extract,
      source: 'bundle.tar.gz',
      target: 'bundle',
      status: _archivePollCount >= 1
          ? ArchiveTaskStatus.completed
          : ArchiveTaskStatus.running,
      processedBytes: 4096,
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

  group('EntryActionGuard & Archive detection', () {
    test('detects supported archive suffixes accurately', () {
      FileEntry make(String name, {bool isDir = false}) => FileEntry(
            name: name,
            path: name,
            isDir: isDir,
            size: 100,
            modifiedAt: DateTime(2026),
            modifiedAtRaw: '2026-01-01T00:00:00Z',
          );

      expect(make('backup.zip').isExtractableArchive, isTrue);
      expect(make('site.TAR.GZ').isExtractableArchive, isTrue);
      expect(make('logs.tgz').isExtractableArchive, isTrue);
      expect(make('data.tar.bz2').isExtractableArchive, isTrue);
      expect(make('archive.rar').isExtractableArchive, isFalse);
      expect(make('.zip').isExtractableArchive, isFalse);
      expect(make('folder.zip', isDir: true).isExtractableArchive, isFalse);

      // Single-entry compression is suppressed for already-compressed archives.
      const localCaps = StorageCapabilities(archiveCompress: true);
      expect(make('backup.zip').isArchive, isTrue);
      expect(make('archive.rar').isArchive, isTrue);
      expect(make('bundle.7z').isArchive, isTrue);
      expect(make('report.pdf').isArchive, isFalse);
      expect(
        EntryActionGuard.canCompressEntry(make('backup.zip'), localCaps),
        isFalse,
      );
      expect(
        EntryActionGuard.canCompressEntry(make('archive.rar'), localCaps),
        isFalse,
      );
      expect(
        EntryActionGuard.canCompressEntry(make('report.pdf'), localCaps),
        isTrue,
      );
      expect(
        EntryActionGuard.canCompressEntry(
          make('docs', isDir: true),
          localCaps,
        ),
        isTrue,
      );
    });

    test('enforces S3 directory capability restrictions', () {
      const s3Caps = StorageCapabilities(
        rename: true,
        move: true,
        copy: true,
        delete: true,
        directoryRename: false,
        directoryMove: false,
        directoryCopy: false,
        archiveExtract: false,
        archiveCompress: false,
      );
      final folder = FileEntry(
        name: 'photos',
        path: 'photos',
        isDir: true,
        size: 0,
        modifiedAt: DateTime(2026),
        modifiedAtRaw: '2026-01-01T00:00:00Z',
      );
      final file = FileEntry(
        name: 'demo.zip',
        path: 'demo.zip',
        isDir: false,
        size: 512,
        modifiedAt: DateTime(2026),
        modifiedAtRaw: '2026-01-01T00:00:00Z',
      );

      expect(EntryActionGuard.canRename(folder, s3Caps), isFalse);
      expect(EntryActionGuard.canMove(folder, s3Caps), isFalse);
      expect(EntryActionGuard.canRename(file, s3Caps), isTrue);
      expect(EntryActionGuard.canExtract(file, s3Caps), isFalse);
      expect(EntryActionGuard.canCompress(s3Caps), isFalse);
    });
  });

  group('FileClipboard paste validation', () {
    final docsDir = FileEntry(
      name: 'docs',
      path: 'docs',
      isDir: true,
      size: 0,
      modifiedAt: DateTime(2026),
      modifiedAtRaw: '2026-01-01T00:00:00Z',
    );

    test('blocks moving into same dir, self, or descendant; allows copy', () {
      final moveClip = FileClipboard(
        storageId: 1,
        storageName: 'Local',
        operation: BatchTransferOperation.move,
        sourceDir: '',
        entries: [docsDir],
      );

      expect(
        moveClip.canPasteInto(targetStorageId: 1, destinationDir: ''),
        isFalse,
      );
      expect(
        moveClip.canPasteInto(targetStorageId: 1, destinationDir: 'docs'),
        isFalse,
      );
      expect(
        moveClip.canPasteInto(targetStorageId: 1, destinationDir: 'docs/sub'),
        isFalse,
      );
      expect(
        moveClip.canPasteInto(targetStorageId: 2, destinationDir: 'other'),
        isFalse,
      );
      expect(
        moveClip.canPasteInto(targetStorageId: 1, destinationDir: 'docs2'),
        isTrue,
      );

      final copyClip = FileClipboard(
        storageId: 1,
        storageName: 'Local',
        operation: BatchTransferOperation.copy,
        sourceDir: '',
        entries: [docsDir],
      );
      expect(
        copyClip.canPasteInto(targetStorageId: 1, destinationDir: ''),
        isTrue,
      );
    });
  });

  group('FilesController M3 operations', () {
    test('handles create, rename, clipboard paste, batch delete, file link, and archive poll',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _MockM3FilesRepository();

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
      addTearDown(container.dispose);

      container.read(filesControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final notifier = container.read(filesControllerProvider.notifier);

      await notifier.createDirectory('new_folder');
      await notifier.createFile('hello.md');
      expect(repo.calls, contains('mkdir:new_folder'));
      expect(repo.calls, contains('createFile:hello.md'));

      final archiveEntry = container
          .read(filesControllerProvider)
          .entries
          .firstWhere((e) => !e.isDir);
      await notifier.renameEntry(archiveEntry, 'renamed.tar.gz');
      expect(
        repo.calls,
        contains('move:bundle.tar.gz->renamed.tar.gz:false'),
      );

      final link = await notifier.createFileLink(archiveEntry);
      expect(link.url, contains('/api/v1/file-links/'));

      // Stage clipboard copy and paste in root
      notifier.stageClipboard(BatchTransferOperation.copy, [archiveEntry]);
      expect(container.read(filesControllerProvider).canPasteHere, isTrue);
      final pasteRes = await notifier.pasteClipboard();
      expect(pasteRes.succeeded, 1);
      expect(container.read(filesControllerProvider).clipboard, isNull);

      // Multi-select + batch delete
      notifier.toggleSelectAllLoaded();
      expect(container.read(filesControllerProvider).selectedPaths.length, 2);
      final delRes = await notifier.deleteSelectedEntries();
      expect(delRes.succeeded, 2);
      expect(container.read(filesControllerProvider).selectionMode, isFalse);

      // Archive extract + poll completion
      await notifier.extractArchive(archiveEntry);
      expect(
        container.read(filesControllerProvider).activeArchiveTask?.status,
        ArchiveTaskStatus.running,
      );
      await Future<void>.delayed(const Duration(milliseconds: 1400));
      expect(
        container.read(filesControllerProvider).activeArchiveTask?.status,
        ArchiveTaskStatus.completed,
      );
    });
  });
}
