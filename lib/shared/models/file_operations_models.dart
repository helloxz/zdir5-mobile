import 'file_models.dart';
import 'storage_models.dart';

/// Temporary 24-hour read-only direct link returned by
/// `POST /api/v1/storages/{storageID}/file-links`.
class FileLinkResult {
  const FileLinkResult({
    required this.url,
    required this.expiresAt,
  });

  final String url;
  final DateTime expiresAt;

  factory FileLinkResult.fromJson(Map<String, dynamic> json) {
    final rawExpires = json['expires_at'] as String? ?? '';
    return FileLinkResult(
      url: json['url'] as String? ?? '',
      expiresAt: DateTime.tryParse(rawExpires)?.toLocal() ??
          DateTime.now().add(const Duration(hours: 24)),
    );
  }
}

/// Supported batch transfer operations.
enum BatchTransferOperation {
  move('move'),
  copy('copy');

  const BatchTransferOperation(this.wireValue);

  final String wireValue;
}

/// Individual item outcome inside a batch move/copy or batch delete response.
class BatchItemOutcome {
  const BatchItemOutcome({
    required this.source,
    required this.success,
    this.destination,
    this.errorKey,
  });

  final String source;
  final String? destination;
  final bool success;
  final String? errorKey;

  factory BatchItemOutcome.fromJson(Map<String, dynamic> json) {
    final errRaw = json['error_key'] as String?;
    return BatchItemOutcome(
      source: json['source'] as String? ?? '',
      destination: json['destination'] as String?,
      success: json['success'] == true,
      errorKey: (errRaw != null && errRaw.isNotEmpty) ? errRaw : null,
    );
  }
}

/// Aggregated result returned by `/entries/batch` and `/entries/batch-delete`.
class BatchOperationResult {
  const BatchOperationResult({
    required this.succeeded,
    required this.failed,
    required this.results,
  });

  final int succeeded;
  final int failed;
  final List<BatchItemOutcome> results;

  bool get hasFailures => failed > 0;

  List<BatchItemOutcome> get failedItems =>
      results.where((item) => !item.success).toList(growable: false);

  factory BatchOperationResult.fromJson(Map<String, dynamic> json) {
    final rawList = json['results'] as List<dynamic>? ?? const [];
    return BatchOperationResult(
      succeeded: (json['succeeded'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
      results: rawList
          .whereType<Map<String, dynamic>>()
          .map(BatchItemOutcome.fromJson)
          .toList(growable: false),
    );
  }
}

/// Asynchronous archive operation kind.
enum ArchiveOperation {
  extract('extract'),
  compress('compress');

  const ArchiveOperation(this.wireValue);

  final String wireValue;

  static ArchiveOperation fromRaw(String? raw) =>
      raw == 'extract' ? ArchiveOperation.extract : ArchiveOperation.compress;
}

/// Lifecycle state of a server-side archive task.
enum ArchiveTaskStatus {
  queued,
  running,
  completed,
  failed;

  bool get isActive => this == queued || this == running;
  bool get isTerminal => this == completed || this == failed;

  static ArchiveTaskStatus fromRaw(String? raw) {
    return switch (raw) {
      'queued' => ArchiveTaskStatus.queued,
      'running' => ArchiveTaskStatus.running,
      'completed' => ArchiveTaskStatus.completed,
      'failed' => ArchiveTaskStatus.failed,
      _ => ArchiveTaskStatus.running,
    };
  }
}

/// Server-side archive task state returned by `/archives/*` and `/archive-tasks/{taskID}`.
class ArchiveTask {
  const ArchiveTask({
    required this.id,
    required this.storageId,
    required this.operation,
    required this.source,
    required this.target,
    required this.status,
    required this.processedBytes,
    this.sources = const [],
    this.errorKey,
    this.result,
  });

  final String id;
  final int storageId;
  final ArchiveOperation operation;
  final String source;
  final List<String> sources;
  final String target;
  final ArchiveTaskStatus status;
  final int processedBytes;
  final String? errorKey;
  final FileEntry? result;

  factory ArchiveTask.fromJson(Map<String, dynamic> json) {
    final rawSources = json['sources'] as List<dynamic>? ?? const [];
    final rawResult = json['result'];
    final errRaw = json['error_key'] as String?;
    return ArchiveTask(
      id: json['id'] as String? ?? '',
      storageId: (json['storage_id'] as num?)?.toInt() ?? 0,
      operation: ArchiveOperation.fromRaw(json['operation'] as String?),
      source: json['source'] as String? ?? '',
      sources: rawSources.whereType<String>().toList(growable: false),
      target: json['target'] as String? ?? '',
      status: ArchiveTaskStatus.fromRaw(json['status'] as String?),
      processedBytes: (json['processed_bytes'] as num?)?.toInt() ?? 0,
      errorKey: (errRaw != null && errRaw.isNotEmpty) ? errRaw : null,
      result: rawResult is Map<String, dynamic>
          ? FileEntry.fromJson(rawResult)
          : null,
    );
  }
}

/// Client-side staging clipboard for single or batch move/copy across folders
/// within the same storage.
class FileClipboard {
  const FileClipboard({
    required this.storageId,
    required this.storageName,
    required this.operation,
    required this.sourceDir,
    required this.entries,
  });

  final int storageId;
  final String storageName;
  final BatchTransferOperation operation;
  final String sourceDir;
  final List<FileEntry> entries;

  int get count => entries.length;

  /// Checks whether pasting into [destinationDir] is valid (prevents no-op
  /// same-folder moves and moving/copying a directory into itself).
  bool canPasteInto({
    required int targetStorageId,
    required String destinationDir,
  }) {
    if (targetStorageId != storageId || entries.isEmpty) return false;
    final cleanDest = _trimSlashes(destinationDir);
    if (operation == BatchTransferOperation.move &&
        cleanDest == _trimSlashes(sourceDir)) {
      return false;
    }
    for (final item in entries) {
      if (!item.isDir) continue;
      final cleanSrc = _trimSlashes(item.path);
      if (cleanDest == cleanSrc || cleanDest.startsWith('$cleanSrc/')) {
        return false;
      }
    }
    return true;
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

/// Centralized capability helper checking whether a specific entry action is
/// allowed by the active storage's [StorageCapabilities].
abstract final class EntryActionGuard {
  static bool canCreateDirectory(StorageCapabilities caps) => caps.mkdir;

  /// Creating an empty file requires write capability (`upload` or `mkdir`).
  static bool canCreateFile(StorageCapabilities caps) => caps.upload;

  static bool canRename(FileEntry entry, StorageCapabilities caps) =>
      entry.isDir ? (caps.rename && caps.directoryRename) : caps.rename;

  static bool canMove(FileEntry entry, StorageCapabilities caps) =>
      entry.isDir ? (caps.move && caps.directoryMove) : caps.move;

  static bool canCopy(FileEntry entry, StorageCapabilities caps) =>
      entry.isDir ? (caps.copy && caps.directoryCopy) : caps.copy;

  static bool canDelete(StorageCapabilities caps) => caps.delete;

  static bool canExtract(FileEntry entry, StorageCapabilities caps) =>
      !entry.isDir && caps.archiveExtract && entry.isExtractableArchive;

  static bool canCompress(StorageCapabilities caps) => caps.archiveCompress;

  /// Checks whether single-entry compression should be offered for [entry]
  /// (hidden when [entry] is already a compressed archive).
  static bool canCompressEntry(FileEntry entry, StorageCapabilities caps) =>
      caps.archiveCompress && !entry.isArchive;

  static bool canCreateFileLink(FileEntry entry, StorageCapabilities caps) =>
      !entry.isDir && caps.read;

  static bool canBatchMove(
    Iterable<FileEntry> entries,
    StorageCapabilities caps,
  ) =>
      entries.isNotEmpty && entries.every((e) => canMove(e, caps));

  static bool canBatchCopy(
    Iterable<FileEntry> entries,
    StorageCapabilities caps,
  ) =>
      entries.isNotEmpty && entries.every((e) => canCopy(e, caps));
}
