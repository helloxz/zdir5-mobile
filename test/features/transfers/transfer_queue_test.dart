import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zdir5_mobile/core/config/app_constants.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/errors/api_exception.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/files/presentation/files_controller.dart';
import 'package:zdir5_mobile/features/transfers/data/transfer_repository.dart';
import 'package:zdir5_mobile/features/transfers/presentation/transfer_queue_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';
import 'package:zdir5_mobile/shared/models/storage_models.dart';
import 'package:zdir5_mobile/shared/models/transfer_models.dart';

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

class _IdleFilesController extends FilesController {
  @override
  FilesState build() => const FilesState();

  @override
  Future<void> refresh() async {}
}

class _FakeTransferRepository extends TransferRepository {
  _FakeTransferRepository({required this.tempRoot})
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
          downloadsDirProvider: () async => tempRoot,
        );

  final Directory tempRoot;
  final List<String> calls = [];
  final List<int> uploadedPartIndices = [];

  int directPutCount = 0;
  bool failDirectCompleteWithConflict = false;
  Set<int> preUploadedParts = {};
  int chunkSizeOverride = 1024;

  final Map<String, Set<int>> _sessionParts = {};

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
    calls.add('single:$fileName:overwrite=$overwrite');
    final len = await File(localPath).length();
    onProgress?.call(len, len);
    return FileEntry(
      name: fileName,
      path: directory.isEmpty ? fileName : '$directory/$fileName',
      isDir: false,
      size: len,
      modifiedAt: DateTime(2026, 12, 26),
      modifiedAtRaw: '2026-12-26T12:00:00Z',
    );
  }

  @override
  Future<RemoteUploadSession> createChunkedUpload({
    required Server server,
    required int storageId,
    required String directory,
    required String fileName,
    required int size,
    required bool overwrite,
  }) async {
    calls.add('chunked:create:$fileName');
    const id = 'upl_test_1';
    final parts = Set<int>.from(preUploadedParts);
    _sessionParts[id] = parts;
    final count = ((size + chunkSizeOverride - 1) ~/ chunkSizeOverride);
    return RemoteUploadSession(
      uploadId: id,
      storageId: storageId,
      path: directory.isEmpty ? fileName : '$directory/$fileName',
      size: size,
      chunkSize: chunkSizeOverride,
      chunkCount: count,
      overwrite: overwrite,
      status: 'active',
      receivedBytes: parts.length * chunkSizeOverride,
      uploadedParts: parts.toList()..sort(),
    );
  }

  @override
  Future<RemoteUploadSession> getChunkedUpload({
    required Server server,
    required int storageId,
    required String uploadId,
  }) async {
    calls.add('chunked:get:$uploadId');
    final parts =
        _sessionParts.putIfAbsent(uploadId, () => Set<int>.from(preUploadedParts));
    final total = 3 * chunkSizeOverride;
    return RemoteUploadSession(
      uploadId: uploadId,
      storageId: storageId,
      path: 'big.bin',
      size: total,
      chunkSize: chunkSizeOverride,
      chunkCount: 3,
      overwrite: false,
      status: 'active',
      receivedBytes: parts.length * chunkSizeOverride,
      uploadedParts: parts.toList()..sort(),
    );
  }

  @override
  Future<RemoteUploadSession> uploadChunkPart({
    required Server server,
    required int storageId,
    required String uploadId,
    required int partIndex,
    required String localPath,
    required int startOffset,
    required int length,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    calls.add('chunked:part:$partIndex');
    uploadedPartIndices.add(partIndex);
    onProgress?.call(length, length);
    final parts = _sessionParts.putIfAbsent(uploadId, () => <int>{});
    parts.add(partIndex);
    final total = await File(localPath).length();
    final count = ((total + chunkSizeOverride - 1) ~/ chunkSizeOverride);
    return RemoteUploadSession(
      uploadId: uploadId,
      storageId: storageId,
      path: p.basename(localPath),
      size: total,
      chunkSize: chunkSizeOverride,
      chunkCount: count,
      overwrite: false,
      status: 'active',
      receivedBytes: (parts.length * chunkSizeOverride).clamp(0, total),
      uploadedParts: parts.toList()..sort(),
    );
  }

  @override
  Future<FileEntry> completeChunkedUpload({
    required Server server,
    required int storageId,
    required String uploadId,
    required bool overwrite,
  }) async {
    calls.add('chunked:complete:$uploadId:overwrite=$overwrite');
    return FileEntry(
      name: 'big.bin',
      path: 'big.bin',
      isDir: false,
      size: 3 * chunkSizeOverride,
      modifiedAt: DateTime(2026, 12, 26),
      modifiedAtRaw: '2026-12-26T12:00:00Z',
    );
  }

  @override
  Future<RemoteDirectUploadSession> createDirectUpload({
    required Server server,
    required int storageId,
    required String directory,
    required String fileName,
    required int size,
    required bool overwrite,
  }) async {
    calls.add('direct:create:$fileName');
    return RemoteDirectUploadSession(
      uploadId: 'dupl_test_1',
      storageId: storageId,
      path: directory.isEmpty ? fileName : '$directory/$fileName',
      size: size,
      overwrite: overwrite,
      status: 'active',
      uploadUrl: 'https://s3.example.invalid/presigned',
      uploadMethod: 'PUT',
      headers: const {'Content-Type': 'application/octet-stream'},
    );
  }

  @override
  Future<void> uploadDirectPut({
    required RemoteDirectUploadSession session,
    required String localPath,
    required int fileSize,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    directPutCount++;
    calls.add('direct:put:${session.uploadId}');
    onProgress?.call(fileSize, fileSize);
  }

  @override
  Future<FileEntry> completeDirectUpload({
    required Server server,
    required int storageId,
    required String uploadId,
    required bool overwrite,
  }) async {
    calls.add('direct:complete:$uploadId:overwrite=$overwrite');
    if (failDirectCompleteWithConflict && !overwrite) {
      throw const ApiException(
        errorKey: 'files.already_exists',
        statusCode: 409,
      );
    }
    return FileEntry(
      name: 's3file.bin',
      path: 's3file.bin',
      isDir: false,
      size: 2048,
      modifiedAt: DateTime(2026, 12, 26),
      modifiedAtRaw: '2026-12-26T12:00:00Z',
    );
  }

  @override
  Future<File> downloadFileResumable({
    required Server server,
    required int storageId,
    required String remotePath,
    required String localPath,
    required int expectedTotalBytes,
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  }) async {
    calls.add('download:$remotePath');
    final file = File(localPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(List<int>.filled(expectedTotalBytes, 42));
    onProgress?.call(expectedTotalBytes, expectedTotalBytes);
    return file;
  }
}

Future<void> _waitUntil(
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  group('UploadRouteSelector', () {
    test('prefers S3 direct upload within ceiling and falls back above limit',
        () {
      const caps = StorageCapabilities(
        upload: true,
        chunkedUpload: true,
        directUpload: true,
        directUploadMaxBytes: 100 * 1024 * 1024,
      );

      expect(
        UploadRouteSelector.select(
          capabilities: caps,
          fileSizeBytes: 50 * 1024 * 1024,
        ),
        UploadTransportMode.direct,
      );
      expect(
        UploadRouteSelector.select(
          capabilities: caps,
          fileSizeBytes: 200 * 1024 * 1024,
        ),
        UploadTransportMode.chunked,
      );
    });

    test('routes <= 5 MiB to single and > 5 MiB to chunked when enabled', () {
      const chunkedCaps = StorageCapabilities(
        upload: true,
        chunkedUpload: true,
        directUpload: false,
      );
      const singleOnlyCaps = StorageCapabilities(
        upload: true,
        chunkedUpload: false,
        directUpload: false,
      );

      expect(
        UploadRouteSelector.select(
          capabilities: chunkedCaps,
          fileSizeBytes: AppConstants.singleUploadLimitBytes,
        ),
        UploadTransportMode.single,
      );
      expect(
        UploadRouteSelector.select(
          capabilities: chunkedCaps,
          fileSizeBytes: AppConstants.singleUploadLimitBytes + 1,
        ),
        UploadTransportMode.chunked,
      );
      expect(
        UploadRouteSelector.select(
          capabilities: singleOnlyCaps,
          fileSizeBytes: AppConstants.singleUploadLimitBytes + 1,
        ),
        UploadTransportMode.single,
      );
    });
  });

  group('AppDatabase TransferTasks DAO', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('pauses interrupted running tasks, clears finished, cascades on server delete',
        () async {
      final serverId = await db.insertServer(
        name: 'NAS',
        baseUrl: 'http://192.168.1.5:8060',
      );

      await db.insertTransferTask(
        TransferTasksCompanion.insert(
          id: 't-running',
          serverId: serverId,
          direction: 'upload',
          storageId: 1,
          remotePath: 'docs',
          localPath: '/tmp/a.txt',
          fileName: 'a.txt',
          totalBytes: const Value(100),
          status: const Value('running'),
        ),
      );
      await db.insertTransferTask(
        TransferTasksCompanion.insert(
          id: 't-done',
          serverId: serverId,
          direction: 'download',
          storageId: 1,
          remotePath: 'docs/b.txt',
          localPath: '/tmp/b.txt',
          fileName: 'b.txt',
          totalBytes: const Value(200),
          status: const Value('completed'),
        ),
      );

      await db.pauseInterruptedRunningTasks(serverId);
      final runningRow = await db.getTransferTaskById('t-running');
      expect(runningRow?.status, 'paused');

      final cleared = await db.clearFinishedTransferTasks(serverId);
      expect(cleared, 1);
      final remaining = await db.getTransferTasks(serverId);
      expect(remaining.map((t) => t.id), ['t-running']);

      await db.deleteServerById(serverId);
      expect(await db.getTransferTasks(serverId), isEmpty);
    });
  });

  group('TransferQueueController flows', () {
    late AppDatabase db;
    late Directory tempDir;
    late _FakeTransferRepository fakeRepo;
    late ProviderContainer container;
    late Server server;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      tempDir = await Directory.systemTemp.createTemp('zdir5_transfer_test_');
      fakeRepo = _FakeTransferRepository(tempRoot: tempDir);

      final serverId = await db.insertServer(
        name: 'Test NAS',
        baseUrl: 'http://127.0.0.1:8060',
      );
      server = (await db.getServerById(serverId))!;

      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          transferRepositoryProvider.overrideWithValue(fakeRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: server,
                user: const AuthUser(
                  username: 'admin',
                  role: UserRole.admin,
                ),
              ),
            ),
          ),
          filesControllerProvider.overrideWith(_IdleFilesController.new),
        ],
      );

      // Trigger subscription binding.
      container.read(transferQueueControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });

    tearDown(() async {
      container.dispose();
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('completes single multipart upload', () async {
      final localFile = File(p.join(tempDir.path, 'hello.txt'));
      await localFile.writeAsString('Hello Zdir5');

      const storage = StorageInfo(
        id: 1,
        name: 'Local',
        type: 'local',
        enabled: true,
        isDefault: true,
        sortOrder: 0,
        baseUrl: '',
        capabilities: StorageCapabilities(upload: true, chunkedUpload: true),
      );

      final added = await container
          .read(transferQueueControllerProvider.notifier)
          .enqueueUploads(
        storage: storage,
        directory: 'notes',
        items: [
          UploadQueueItem(
            localPath: localFile.path,
            fileName: 'hello.txt',
            sizeBytes: await localFile.length(),
          ),
        ],
      );
      expect(added, 1);

      await _waitUntil(() {
        final tasks = container.read(transferQueueControllerProvider).tasks;
        return tasks.isNotEmpty &&
            tasks.first.parsedStatus == TransferTaskStatus.completed;
      });

      expect(fakeRepo.calls, contains('single:hello.txt:overwrite=false'));
      expect(container.read(transferQueueControllerProvider).activeCount, 0);
    });

    test('chunked upload resumes skipping already-uploaded parts and persists JSON',
        () async {
      fakeRepo.chunkSizeOverride = 1024;
      fakeRepo.preUploadedParts = {0};

      final localFile = File(p.join(tempDir.path, 'big.bin'));
      await localFile.writeAsBytes(List<int>.filled(3072, 7));

      await db.insertTransferTask(
        TransferTasksCompanion.insert(
          id: 'chunk-resume-1',
          serverId: server.id,
          direction: 'upload',
          storageId: 1,
          remotePath: '',
          localPath: localFile.path,
          fileName: 'big.bin',
          totalBytes: const Value(3072),
          uploadMode: const Value('chunked'),
          chunkSize: const Value(1024),
          remoteUploadId: const Value('upl_existing'),
          uploadedPartsJson: const Value('[0]'),
          status: const Value('queued'),
        ),
      );

      await _waitUntil(() {
        final tasks = container.read(transferQueueControllerProvider).tasks;
        return tasks.any(
          (t) =>
              t.id == 'chunk-resume-1' &&
              t.parsedStatus == TransferTaskStatus.completed,
        );
      });

      // Part 0 was already uploaded on the server, so only parts 1 and 2 were sent.
      expect(fakeRepo.uploadedPartIndices, [1, 2]);
      final saved = await db.getTransferTaskById('chunk-resume-1');
      expect(jsonDecode(saved!.uploadedPartsJson), [0, 1, 2]);
    });

    test('S3 direct upload handles 409 conflict and overwrites without re-PUT',
        () async {
      fakeRepo.failDirectCompleteWithConflict = true;

      final localFile = File(p.join(tempDir.path, 's3file.bin'));
      await localFile.writeAsBytes(List<int>.filled(2048, 9));

      const s3Storage = StorageInfo(
        id: 2,
        name: 'S3',
        type: 's3',
        enabled: true,
        isDefault: false,
        sortOrder: 1,
        baseUrl: '',
        capabilities: StorageCapabilities(
          upload: true,
          directUpload: true,
          directUploadMaxBytes: 10 * 1024 * 1024,
        ),
      );

      await container
          .read(transferQueueControllerProvider.notifier)
          .enqueueUploads(
        storage: s3Storage,
        directory: '',
        items: [
          UploadQueueItem(
            localPath: localFile.path,
            fileName: 's3file.bin',
            sizeBytes: 2048,
          ),
        ],
      );

      await _waitUntil(() {
        final tasks = container.read(transferQueueControllerProvider).tasks;
        return tasks.isNotEmpty &&
            tasks.first.parsedStatus == TransferTaskStatus.conflict;
      });

      expect(fakeRepo.directPutCount, 1);
      final conflictTask =
          container.read(transferQueueControllerProvider).tasks.first;

      await container
          .read(transferQueueControllerProvider.notifier)
          .resumeOrRetryTask(conflictTask.id, overwrite: true);

      await _waitUntil(() {
        final tasks = container.read(transferQueueControllerProvider).tasks;
        return tasks.first.parsedStatus == TransferTaskStatus.completed;
      });

      // PUT must NOT be repeated when confirming overwrite after 409.
      expect(fakeRepo.directPutCount, 1);
      expect(
        fakeRepo.calls,
        contains('direct:complete:dupl_test_1:overwrite=true'),
      );
    });

    test('completes download and deletes local file when requested on remove',
        () async {
      const storage = StorageInfo(
        id: 1,
        name: 'Local',
        type: 'local',
        enabled: true,
        isDefault: true,
        sortOrder: 0,
        baseUrl: '',
        capabilities: StorageCapabilities(download: true),
      );

      final entry = FileEntry(
        name: 'report.pdf',
        path: 'docs/report.pdf',
        isDir: false,
        size: 512,
        modifiedAt: DateTime(2026, 12, 26),
        modifiedAtRaw: '2026-12-26T12:00:00Z',
      );

      await container
          .read(transferQueueControllerProvider.notifier)
          .enqueueDownloads(storage: storage, entries: [entry]);

      await _waitUntil(() {
        final tasks = container.read(transferQueueControllerProvider).tasks;
        return tasks.isNotEmpty &&
            tasks.first.parsedStatus == TransferTaskStatus.completed;
      });

      final completedTask =
          container.read(transferQueueControllerProvider).tasks.first;
      final downloadedFile = File(completedTask.localPath);
      expect(await downloadedFile.exists(), isTrue);
      expect(await downloadedFile.length(), 512);

      await container
          .read(transferQueueControllerProvider.notifier)
          .removeTask(completedTask, deleteLocalFile: true);

      expect(await downloadedFile.exists(), isFalse);
      expect(await db.getTransferTaskById(completedTask.id), isNull);
    });

    test(
      'allocateDownloadPath avoids .part files, reserved paths, and traversal names',
      () async {
        final first = await fakeRepo.allocateDownloadPath(
          server: server,
          fileName: 'dup.bin',
        );
        // Create an active .part file without the final file existing yet.
        await File('$first.part').writeAsBytes(const [1, 2, 3]);

        final second = await fakeRepo.allocateDownloadPath(
          server: server,
          fileName: 'dup.bin',
        );
        expect(second, isNot(first));
        expect(p.basename(second), 'dup (1).bin');

        final third = await fakeRepo.allocateDownloadPath(
          server: server,
          fileName: 'dup.bin',
          reservedPaths: {second},
        );
        expect(p.basename(third), 'dup (2).bin');

        final parentEscape = await fakeRepo.allocateDownloadPath(
          server: server,
          fileName: '..',
        );
        expect(p.basename(parentEscape), 'download');
        expect(p.dirname(parentEscape), p.dirname(first));
      },
    );

    test(
      'enqueueDownloads assigns distinct local paths for concurrent same-name files',
      () async {
        const storage = StorageInfo(
          id: 1,
          name: 'Local',
          type: 'local',
          enabled: true,
          isDefault: true,
          sortOrder: 0,
          baseUrl: '',
          capabilities: StorageCapabilities(download: true),
        );

        final entryA = FileEntry(
          name: 'report.pdf',
          path: 'dirA/report.pdf',
          isDir: false,
          size: 256,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T12:00:00Z',
        );
        final entryB = FileEntry(
          name: 'report.pdf',
          path: 'dirB/report.pdf',
          isDir: false,
          size: 512,
          modifiedAt: DateTime(2026, 12, 26),
          modifiedAtRaw: '2026-12-26T12:00:00Z',
        );

        await container
            .read(transferQueueControllerProvider.notifier)
            .enqueueDownloads(storage: storage, entries: [entryA, entryB]);

        await _waitUntil(() {
          final tasks = container.read(transferQueueControllerProvider).tasks;
          return tasks.length == 2 &&
              tasks.every((t) => t.parsedStatus == TransferTaskStatus.completed);
        });

        final tasks = container.read(transferQueueControllerProvider).tasks;
        final paths = tasks.map((t) => t.localPath).toSet();
        expect(paths.length, 2);

        final byRemote = {for (final t in tasks) t.remotePath: t};
        expect(await File(byRemote['dirA/report.pdf']!.localPath).length(), 256);
        expect(await File(byRemote['dirB/report.pdf']!.localPath).length(), 512);
      },
    );
  });
}
