import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/storage_models.dart';
import '../../../shared/models/transfer_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../files/presentation/files_controller.dart';
import '../../share_inbox/data/share_inbox_service.dart';

/// Filter categories shown on the Cloud Air Transfers screen.
enum TransferFilterTab {
  all,
  active,
  uploads,
  downloads,
  completed,
}

/// Immutable UI state mirroring persisted Drift `transfer_tasks` plus real-time
/// in-memory progress overrides for smooth progress bar rendering.
@immutable
class TransferQueueState {
  const TransferQueueState({
    this.tasks = const [],
    this.liveTransferredBytes = const {},
    this.filter = TransferFilterTab.all,
  });

  final List<TransferTask> tasks;

  /// High-frequency progress bytes keyed by task ID to avoid SQLite write thrashing.
  final Map<String, int> liveTransferredBytes;
  final TransferFilterTab filter;

  /// Number of queued or actively transferring tasks (drives nav badge).
  int get activeCount =>
      tasks.where((t) => t.parsedStatus.isActive).length;

  /// Number of finished (completed or cancelled) tasks eligible for clearing.
  int get finishedCount =>
      tasks.where((t) => t.parsedStatus.isTerminal).length;

  /// Tasks filtered by the active [TransferFilterTab].
  List<TransferTask> get filteredTasks {
    return switch (filter) {
      TransferFilterTab.all => tasks,
      TransferFilterTab.active => tasks
          .where((t) =>
              t.parsedStatus.isActive ||
              t.parsedStatus == TransferTaskStatus.paused ||
              t.parsedStatus == TransferTaskStatus.conflict ||
              t.parsedStatus == TransferTaskStatus.failed)
          .toList(growable: false),
      TransferFilterTab.uploads => tasks
          .where((t) => t.parsedDirection == TransferDirection.upload)
          .toList(growable: false),
      TransferFilterTab.downloads => tasks
          .where((t) => t.parsedDirection == TransferDirection.download)
          .toList(growable: false),
      TransferFilterTab.completed => tasks
          .where((t) => t.parsedStatus == TransferTaskStatus.completed)
          .toList(growable: false),
    };
  }

  /// Returns the freshest transferred byte count for [task].
  int transferredBytesFor(TransferTask task) =>
      liveTransferredBytes[task.id] ?? task.transferredBytes;

  /// Returns normalized `[0.0, 1.0]` progress for [task].
  double progressFor(TransferTask task) {
    if (task.parsedStatus == TransferTaskStatus.completed) return 1.0;
    if (task.totalBytes <= 0) return 0.0;
    return (transferredBytesFor(task) / task.totalBytes).clamp(0.0, 1.0);
  }

  TransferQueueState copyWith({
    List<TransferTask>? tasks,
    Map<String, int>? liveTransferredBytes,
    TransferFilterTab? filter,
  }) {
    return TransferQueueState(
      tasks: tasks ?? this.tasks,
      liveTransferredBytes: liveTransferredBytes ?? this.liveTransferredBytes,
      filter: filter ?? this.filter,
    );
  }
}

/// Input descriptor for enqueuing a local file for upload.
class UploadQueueItem {
  const UploadQueueItem({
    required this.localPath,
    required this.fileName,
    required this.sizeBytes,
  });

  final String localPath;
  final String fileName;
  final int sizeBytes;
}

/// Persistent concurrent transfer scheduler backed by Drift SQLite.
///
/// Enforces a concurrency limit of 2 simultaneous transfers, persists chunk
/// progress after every 5 MiB part for resumable uploads, supports HTTP `Range`
/// resumable downloads, and cleanly cancels in-flight jobs on logout or dispose.
class TransferQueueController extends Notifier<TransferQueueState> {
  static const int maxConcurrent = 2;
  static const Duration _uiProgressThrottle = Duration(milliseconds: 90);
  static const Duration _dbProgressThrottle = Duration(milliseconds: 450);
  static final Random _random = Random.secure();

  static String _newTaskId() {
    final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final r1 = _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');
    final r2 = _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');
    return 'tr_$ts$r1$r2';
  }

  StreamSubscription<List<TransferTask>>? _tasksSub;
  final Map<String, CancelToken> _cancelTokens = {};
  final Set<String> _runningIds = {};
  final Set<String> _userPausedIds = {};
  final Set<String> _userCancelledIds = {};
  final Map<String, DateTime> _lastUiProgressEmit = {};
  final Map<String, DateTime> _lastDbProgressWrite = {};

  int? _boundServerId;
  bool _disposed = false;

  @override
  TransferQueueState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _cleanupAll();
    });
    ref.listen<SessionVerificationStatus>(
      sessionVerificationStatusProvider,
      (previous, next) {
        if (next == SessionVerificationStatus.verified &&
            previous != SessionVerificationStatus.verified) {
          _pumpQueue();
        }
      },
    );
    final auth = ref.watch(authControllerProvider);
    final server = auth.isAuthenticated ? auth.server : null;

    if (server == null) {
      _cleanupAll();
      _boundServerId = null;
      return const TransferQueueState();
    }

    if (_boundServerId != server.id) {
      _cleanupAll();
      _boundServerId = server.id;
      final db = ref.read(appDatabaseProvider);
      Future.microtask(() => _bindServer(server.id, db));
    }

    return const TransferQueueState();
  }

  void _cleanupAll() {
    _tasksSub?.cancel();
    _tasksSub = null;
    for (final token in _cancelTokens.values) {
      if (!token.isCancelled) token.cancel('session_changed');
    }
    _cancelTokens.clear();
    _runningIds.clear();
    _userPausedIds.clear();
    _userCancelledIds.clear();
    _lastUiProgressEmit.clear();
    _lastDbProgressWrite.clear();
  }

  Future<void> _bindServer(int serverId, AppDatabase db) async {
    if (_disposed || _boundServerId != serverId) return;
    await db.pauseInterruptedRunningTasks(serverId);
    if (_disposed || _boundServerId != serverId) return;

    _tasksSub?.cancel();
    _tasksSub = db.watchTransferTasks(serverId).listen((tasks) {
      if (_disposed || _boundServerId != serverId) return;
      state = state.copyWith(tasks: tasks);
      _pumpQueue(allowWhileVerifying: false);
    });
  }

  /// Updates the active UI filter tab.
  void setFilter(TransferFilterTab filter) {
    state = state.copyWith(filter: filter);
  }

  /// Cancels all active in-flight transfers cleanly (called prior to sign-out).
  void cancelAllActive() {
    for (final token in _cancelTokens.values) {
      if (!token.isCancelled) token.cancel('logout');
    }
  }

  /// Enqueues local [items] for upload into [directory] of [storage].
  ///
  /// Automatically routes each file to S3 direct upload, single multipart
  /// upload (≤ 5 MiB), or 5 MiB chunked upload (> 5 MiB).
  Future<int> enqueueUploads({
    required StorageInfo storage,
    required String directory,
    required List<UploadQueueItem> items,
  }) async {
    final server = ref.read(authControllerProvider).server;
    if (server == null || items.isEmpty) return 0;

    final db = ref.read(appDatabaseProvider);
    final cleanDir = _trimSlashes(directory);
    var added = 0;

    for (final item in items) {
      final mode = UploadRouteSelector.select(
        capabilities: storage.capabilities,
        fileSizeBytes: item.sizeBytes,
      );
      await db.insertTransferTask(
        TransferTasksCompanion.insert(
          id: _newTaskId(),
          serverId: server.id,
          direction: TransferDirection.upload.wireValue,
          storageId: storage.id,
          remotePath: cleanDir,
          localPath: item.localPath,
          fileName: item.fileName,
          totalBytes: Value(item.sizeBytes),
          transferredBytes: const Value(0),
          uploadMode: Value(mode.wireValue),
          chunkSize: const Value(AppConstants.singleUploadLimitBytes),
          uploadedPartsJson: const Value('[]'),
          status: Value(TransferTaskStatus.queued.wireValue),
          overwrite: const Value(false),
        ),
      );
      added++;
    }

    _pumpQueue();
    return added;
  }

  /// Enqueues one or more remote files for persistent resumable download.
  Future<int> enqueueDownloads({
    required StorageInfo storage,
    required List<FileEntry> entries,
  }) async {
    final server = ref.read(authControllerProvider).server;
    if (server == null) return 0;

    final filesOnly = entries.where((e) => !e.isDir).toList(growable: false);
    if (filesOnly.isEmpty) return 0;

    final db = ref.read(appDatabaseProvider);
    final repo = ref.read(transferRepositoryProvider);
    final existingTasks = await db.getTransferTasks(server.id);
    final reservedPaths = <String>{
      for (final task in existingTasks)
        if (task.parsedDirection == TransferDirection.download &&
            task.parsedStatus != TransferTaskStatus.cancelled)
          task.localPath,
    };
    var added = 0;

    for (final entry in filesOnly) {
      final localPath = await repo.allocateDownloadPath(
        server: server,
        fileName: entry.name,
        reservedPaths: reservedPaths,
      );
      reservedPaths.add(localPath);
      await db.insertTransferTask(
        TransferTasksCompanion.insert(
          id: _newTaskId(),
          serverId: server.id,
          direction: TransferDirection.download.wireValue,
          storageId: storage.id,
          remotePath: entry.path,
          localPath: localPath,
          fileName: entry.name,
          totalBytes: Value(entry.size),
          transferredBytes: const Value(0),
          uploadMode: const Value('single'),
          status: Value(TransferTaskStatus.queued.wireValue),
        ),
      );
      added++;
    }

    _pumpQueue();
    return added;
  }

  /// Pauses a queued or running transfer task while retaining resume state.
  Future<void> pauseTask(String taskId) async {
    _userPausedIds.add(taskId);
    final token = _cancelTokens[taskId];
    if (token != null && !token.isCancelled) {
      token.cancel('paused_by_user');
    }
    await ref.read(appDatabaseProvider).updateTransferTask(
          taskId,
          TransferTasksCompanion(
            status: Value(TransferTaskStatus.paused.wireValue),
            errorKey: const Value(null),
          ),
        );
  }

  /// Resumes a paused task, retries a failed task, or confirms overwrite on conflict.
  Future<void> resumeOrRetryTask(
    String taskId, {
    bool overwrite = false,
  }) async {
    _userPausedIds.remove(taskId);
    _userCancelledIds.remove(taskId);
    await ref.read(appDatabaseProvider).updateTransferTask(
          taskId,
          TransferTasksCompanion(
            status: Value(TransferTaskStatus.queued.wireValue),
            errorKey: const Value(null),
            overwrite: overwrite ? const Value(true) : const Value.absent(),
          ),
        );
    _pumpQueue();
  }

  /// Cancels a task, cleaning up remote upload sessions or local `.part` files.
  Future<void> cancelTask(TransferTask task) async {
    _userCancelledIds.add(task.id);
    final token = _cancelTokens[task.id];
    if (token != null && !token.isCancelled) {
      token.cancel('cancelled_by_user');
    }

    final server = ref.read(authControllerProvider).server;
    final repo = ref.read(transferRepositoryProvider);

    if (task.parsedDirection == TransferDirection.upload &&
        server != null &&
        task.remoteUploadId != null &&
        task.remoteUploadId!.isNotEmpty) {
      if (task.parsedUploadMode == UploadTransportMode.chunked) {
        await repo.cancelChunkedUpload(
          server: server,
          storageId: task.storageId,
          uploadId: task.remoteUploadId!,
        );
      } else if (task.parsedUploadMode == UploadTransportMode.direct) {
        await repo.cancelDirectUpload(
          server: server,
          storageId: task.storageId,
          uploadId: task.remoteUploadId!,
        );
      }
    } else if (task.parsedDirection == TransferDirection.download) {
      final partFile = File('${task.localPath}.part');
      if (await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
    }

    _clearLiveBytes(task.id);
    if (task.parsedDirection == TransferDirection.upload) {
      unawaited(ShareInboxService.cleanupStagedFile(task.localPath));
    }
    await ref.read(appDatabaseProvider).updateTransferTask(
          task.id,
          TransferTasksCompanion(
            status: Value(TransferTaskStatus.cancelled.wireValue),
            remoteUploadId: const Value(null),
            errorKey: const Value(null),
          ),
        );
  }

  /// Deletes a task row from Drift and optionally removes the local downloaded file.
  Future<void> removeTask(
    TransferTask task, {
    bool deleteLocalFile = false,
  }) async {
    if (task.parsedStatus.isActive) {
      await cancelTask(task);
    }
    if (deleteLocalFile &&
        task.parsedDirection == TransferDirection.download) {
      final file = File(task.localPath);
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
    if (task.parsedDirection == TransferDirection.upload) {
      unawaited(ShareInboxService.cleanupStagedFile(task.localPath));
    }
    _clearLiveBytes(task.id);
    await ref.read(appDatabaseProvider).deleteTransferTaskById(task.id);
  }

  /// Clears all completed and cancelled records for the active server.
  Future<void> clearFinished() async {
    final serverId = _boundServerId;
    if (serverId == null) return;
    await ref.read(appDatabaseProvider).clearFinishedTransferTasks(serverId);
  }

  void _pumpQueue({bool allowWhileVerifying = true}) {
    if (_runningIds.length >= maxConcurrent) return;
    if (!allowWhileVerifying &&
        ref.read(sessionVerificationStatusProvider) !=
            SessionVerificationStatus.verified) {
      return;
    }
    final server = ref.read(authControllerProvider).server;
    if (server == null || server.id != _boundServerId) return;

    // Schedule oldest queued tasks first
    final queued = state.tasks
        .where((t) =>
            t.parsedStatus == TransferTaskStatus.queued &&
            !_runningIds.contains(t.id))
        .toList()
        .reversed;

    for (final task in queued) {
      if (_runningIds.length >= maxConcurrent) break;
      _runningIds.add(task.id);
      unawaited(_runTask(server, task));
    }
  }

  Future<void> _runTask(Server server, TransferTask initialTask) async {
    final db = ref.read(appDatabaseProvider);
    final cancelToken = CancelToken();
    _cancelTokens[initialTask.id] = cancelToken;

    try {
      await db.updateTransferTask(
        initialTask.id,
        TransferTasksCompanion(
          status: Value(TransferTaskStatus.running.wireValue),
          errorKey: const Value(null),
        ),
      );

      final task = await db.getTransferTaskById(initialTask.id) ?? initialTask;

      if (task.parsedDirection == TransferDirection.upload) {
        await _executeUpload(server, task, cancelToken);
      } else {
        await _executeDownload(server, task, cancelToken);
      }

      if (_userPausedIds.contains(task.id) ||
          _userCancelledIds.contains(task.id)) {
        return;
      }

      _clearLiveBytes(task.id);
      await db.updateTransferTask(
        task.id,
        TransferTasksCompanion(
          status: Value(TransferTaskStatus.completed.wireValue),
          transferredBytes: Value(task.totalBytes),
          errorKey: const Value(null),
        ),
      );

      // Invalidate cached listing for uploaded folder; refresh immediately if active.
      if (task.parsedDirection == TransferDirection.upload) {
        unawaited(ShareInboxService.cleanupStagedFile(task.localPath));
        final filesNotifier = ref.read(filesControllerProvider.notifier);
        filesNotifier.invalidateDirectoryCache(
          storageId: task.storageId,
          path: task.remotePath,
        );
        final filesState = ref.read(filesControllerProvider);
        if (filesState.selectedStorage?.id == task.storageId &&
            _trimSlashes(filesState.currentPath) ==
                _trimSlashes(task.remotePath)) {
          unawaited(filesNotifier.refresh());
        }
      }
    } on DioException catch (err) {
      if (CancelToken.isCancel(err)) {
        await _handleInterruptedOutcome(initialTask.id);
        return;
      }
      await _markFailed(initialTask.id, 'ui.errors.network');
    } on ApiException catch (err) {
      if (err.errorKey == 'ui.errors.aborted' || err.statusCode == 401) {
        await _handleInterruptedOutcome(initialTask.id);
        return;
      }
      if (err.statusCode == 409 || err.errorKey == 'files.already_exists') {
        _clearLiveBytes(initialTask.id);
        await db.updateTransferTask(
          initialTask.id,
          TransferTasksCompanion(
            status: Value(TransferTaskStatus.conflict.wireValue),
            errorKey: Value(err.errorKey),
          ),
        );
        return;
      }
      await _markFailed(initialTask.id, err.errorKey);
    } catch (_) {
      await _markFailed(initialTask.id, 'ui.errors.unknown');
    } finally {
      _cancelTokens.remove(initialTask.id);
      _runningIds.remove(initialTask.id);
      _lastUiProgressEmit.remove(initialTask.id);
      _lastDbProgressWrite.remove(initialTask.id);
      _userPausedIds.remove(initialTask.id);
      _userCancelledIds.remove(initialTask.id);
      _pumpQueue();
    }
  }

  Future<void> _handleInterruptedOutcome(String taskId) async {
    final db = ref.read(appDatabaseProvider);
    if (_userCancelledIds.contains(taskId)) {
      await db.updateTransferTask(
        taskId,
        TransferTasksCompanion(
          status: Value(TransferTaskStatus.cancelled.wireValue),
        ),
      );
      return;
    }
    await db.updateTransferTask(
      taskId,
      TransferTasksCompanion(
        status: Value(TransferTaskStatus.paused.wireValue),
      ),
    );
  }

  Future<void> _markFailed(String taskId, String errorKey) async {
    _clearLiveBytes(taskId);
    await ref.read(appDatabaseProvider).updateTransferTask(
          taskId,
          TransferTasksCompanion(
            status: Value(TransferTaskStatus.failed.wireValue),
            errorKey: Value(errorKey),
          ),
        );
  }

  Future<void> _executeUpload(
    Server server,
    TransferTask task,
    CancelToken cancelToken,
  ) async {
    final file = File(task.localPath);
    if (!await file.exists()) {
      throw const ApiException(errorKey: 'files.not_found');
    }

    switch (task.parsedUploadMode) {
      case UploadTransportMode.single:
        await ref.read(transferRepositoryProvider).uploadSingleFile(
              server: server,
              storageId: task.storageId,
              directory: task.remotePath,
              localPath: task.localPath,
              fileName: task.fileName,
              overwrite: task.overwrite,
              cancelToken: cancelToken,
              onProgress: (sent, total) => _reportProgress(task.id, sent),
            );
      case UploadTransportMode.chunked:
        await _executeChunkedUpload(server, task, cancelToken);
      case UploadTransportMode.direct:
        await _executeDirectUpload(server, task, cancelToken);
    }
  }

  Future<void> _executeChunkedUpload(
    Server server,
    TransferTask task,
    CancelToken cancelToken,
  ) async {
    final db = ref.read(appDatabaseProvider);
    final repo = ref.read(transferRepositoryProvider);

    RemoteUploadSession? session;
    final savedUploadId = task.remoteUploadId;
    if (savedUploadId != null && savedUploadId.isNotEmpty) {
      try {
        final existing = await repo.getChunkedUpload(
          server: server,
          storageId: task.storageId,
          uploadId: savedUploadId,
        );
        if (existing.status == 'active') {
          session = existing;
        }
      } catch (_) {
        session = null;
      }
    }

    if (session == null) {
      session = await repo.createChunkedUpload(
        server: server,
        storageId: task.storageId,
        directory: task.remotePath,
        fileName: task.fileName,
        size: task.totalBytes,
        overwrite: task.overwrite,
      );
      await db.updateTransferTask(
        task.id,
        TransferTasksCompanion(
          remoteUploadId: Value(session.uploadId),
          chunkSize: Value(session.chunkSize),
          uploadedPartsJson: Value(jsonEncode(session.uploadedParts)),
          transferredBytes: Value(session.receivedBytes),
        ),
      );
    }

    final uploadedSet = session.uploadedParts.toSet();
    final chunkSize = session.chunkSize;
    final chunkCount = session.chunkCount;
    var committedBytes = session.receivedBytes;

    for (var partIndex = 0; partIndex < chunkCount; partIndex++) {
      if (cancelToken.isCancelled) {
        throw const ApiException(errorKey: 'ui.errors.aborted');
      }
      if (uploadedSet.contains(partIndex)) continue;

      final startOffset = partIndex * chunkSize;
      final remaining = task.totalBytes - startOffset;
      final partLength = remaining < chunkSize ? remaining : chunkSize;

      final updatedSession = await repo.uploadChunkPart(
        server: server,
        storageId: task.storageId,
        uploadId: session.uploadId,
        partIndex: partIndex,
        localPath: task.localPath,
        startOffset: startOffset,
        length: partLength,
        cancelToken: cancelToken,
        onProgress: (sent, _) {
          _reportProgress(task.id, committedBytes + sent);
        },
      );

      uploadedSet
        ..clear()
        ..addAll(updatedSession.uploadedParts);
      committedBytes = updatedSession.receivedBytes;

      await db.updateTransferTask(
        task.id,
        TransferTasksCompanion(
          uploadedPartsJson: Value(jsonEncode(uploadedSet.toList()..sort())),
          transferredBytes: Value(committedBytes),
        ),
      );
    }

    await repo.completeChunkedUpload(
      server: server,
      storageId: task.storageId,
      uploadId: session.uploadId,
      overwrite: task.overwrite,
    );
  }

  Future<void> _executeDirectUpload(
    Server server,
    TransferTask task,
    CancelToken cancelToken,
  ) async {
    final db = ref.read(appDatabaseProvider);
    final repo = ref.read(transferRepositoryProvider);

    // If a direct upload already finished PUT and paused on a 409 name conflict,
    // retry complete directly with overwrite=true without re-uploading bytes!
    if (task.overwrite &&
        task.remoteUploadId != null &&
        task.remoteUploadId!.isNotEmpty &&
        task.transferredBytes >= task.totalBytes) {
      await repo.completeDirectUpload(
        server: server,
        storageId: task.storageId,
        uploadId: task.remoteUploadId!,
        overwrite: true,
      );
      return;
    }

    final session = await repo.createDirectUpload(
      server: server,
      storageId: task.storageId,
      directory: task.remotePath,
      fileName: task.fileName,
      size: task.totalBytes,
      overwrite: task.overwrite,
    );
    await db.updateTransferTask(
      task.id,
      TransferTasksCompanion(
        remoteUploadId: Value(session.uploadId),
      ),
    );

    await repo.uploadDirectPut(
      session: session,
      localPath: task.localPath,
      fileSize: task.totalBytes,
      cancelToken: cancelToken,
      onProgress: (sent, _) => _reportProgress(task.id, sent),
    );

    await db.updateTransferTask(
      task.id,
      TransferTasksCompanion(transferredBytes: Value(task.totalBytes)),
    );

    await repo.completeDirectUpload(
      server: server,
      storageId: task.storageId,
      uploadId: session.uploadId,
      overwrite: task.overwrite,
    );
  }

  Future<void> _executeDownload(
    Server server,
    TransferTask task,
    CancelToken cancelToken,
  ) async {
    await ref.read(transferRepositoryProvider).downloadFileResumable(
          server: server,
          storageId: task.storageId,
          remotePath: task.remotePath,
          localPath: task.localPath,
          expectedTotalBytes: task.totalBytes,
          cancelToken: cancelToken,
          onProgress: (received, total) {
            _reportProgress(task.id, received, totalOverride: total);
          },
        );
  }

  /// Throttles both high-frequency UI state emissions and SQLite writes so
  /// fast LAN transfers do not flood the UI isolate with per-chunk rebuilds.
  void _reportProgress(
    String taskId,
    int transferredBytes, {
    int? totalOverride,
  }) {
    final now = DateTime.now();
    final lastUiEmit = _lastUiProgressEmit[taskId];
    final reachedTotal = totalOverride != null &&
        totalOverride > 0 &&
        transferredBytes >= totalOverride;
    if (lastUiEmit == null ||
        reachedTotal ||
        now.difference(lastUiEmit) >= _uiProgressThrottle) {
      _lastUiProgressEmit[taskId] = now;
      final nextMap = Map<String, int>.from(state.liveTransferredBytes)
        ..[taskId] = transferredBytes;
      state = state.copyWith(liveTransferredBytes: nextMap);
    }

    final lastWrite = _lastDbProgressWrite[taskId];
    if (lastWrite == null || now.difference(lastWrite) >= _dbProgressThrottle) {
      _lastDbProgressWrite[taskId] = now;
      unawaited(
        ref.read(appDatabaseProvider).updateTransferTask(
              taskId,
              TransferTasksCompanion(
                transferredBytes: Value(transferredBytes),
                totalBytes: (totalOverride != null && totalOverride > 0)
                    ? Value(totalOverride)
                    : const Value.absent(),
              ),
            ),
      );
    }
  }

  void _clearLiveBytes(String taskId) {
    if (!state.liveTransferredBytes.containsKey(taskId)) return;
    final next = Map<String, int>.from(state.liveTransferredBytes)
      ..remove(taskId);
    state = state.copyWith(liveTransferredBytes: next);
  }

  static String _trimSlashes(String raw) {
    var p = raw.trim();
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    while (p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}

final transferQueueControllerProvider =
    NotifierProvider<TransferQueueController, TransferQueueState>(
  TransferQueueController.new,
);
