import 'dart:convert';

import '../../core/config/app_constants.dart';
import '../../core/database/app_database.dart';
import 'storage_models.dart';

/// Direction of a persisted transfer queue item.
enum TransferDirection {
  upload('upload'),
  download('download');

  const TransferDirection(this.wireValue);

  final String wireValue;

  static TransferDirection fromRaw(String raw) =>
      raw == 'download' ? TransferDirection.download : TransferDirection.upload;
}

/// Upload transport mode selected according to storage capabilities & file size.
enum UploadTransportMode {
  single('single'),
  chunked('chunked'),
  direct('direct');

  const UploadTransportMode(this.wireValue);

  final String wireValue;

  static UploadTransportMode fromRaw(String raw) {
    return switch (raw) {
      'chunked' => UploadTransportMode.chunked,
      'direct' => UploadTransportMode.direct,
      _ => UploadTransportMode.single,
    };
  }
}

/// Lifecycle state of a transfer queue task persisted in Drift SQLite.
enum TransferTaskStatus {
  queued('queued'),
  running('running'),
  paused('paused'),
  conflict('conflict'),
  completed('completed'),
  failed('failed'),
  cancelled('cancelled');

  const TransferTaskStatus(this.wireValue);

  final String wireValue;

  bool get isActive => this == queued || this == running;
  bool get isTerminal => this == completed || this == cancelled;

  static TransferTaskStatus fromRaw(String raw) {
    return switch (raw) {
      'queued' => TransferTaskStatus.queued,
      'running' => TransferTaskStatus.running,
      'paused' => TransferTaskStatus.paused,
      'conflict' => TransferTaskStatus.conflict,
      'completed' => TransferTaskStatus.completed,
      'failed' => TransferTaskStatus.failed,
      'cancelled' => TransferTaskStatus.cancelled,
      _ => TransferTaskStatus.queued,
    };
  }
}

/// Routing rule helper choosing between S3 direct upload, single multipart
/// upload (≤ 5 MiB), and 5 MiB chunked upload (> 5 MiB).
abstract final class UploadRouteSelector {
  /// Default S3 direct upload ceiling (4 GiB) matching `storage.MaxDirectUploadBytes`.
  static const int defaultDirectUploadMaxBytes = 4 * 1024 * 1024 * 1024;

  /// Selects the optimal [UploadTransportMode] for a file of [fileSizeBytes].
  static UploadTransportMode select({
    required StorageCapabilities capabilities,
    required int fileSizeBytes,
  }) {
    if (capabilities.directUpload) {
      final limit = capabilities.directUploadMaxBytes > 0
          ? capabilities.directUploadMaxBytes
          : defaultDirectUploadMaxBytes;
      if (fileSizeBytes <= limit) {
        return UploadTransportMode.direct;
      }
    }
    if (fileSizeBytes > AppConstants.singleUploadLimitBytes &&
        capabilities.chunkedUpload) {
      return UploadTransportMode.chunked;
    }
    return UploadTransportMode.single;
  }
}

/// Server-side chunked upload session returned by `/storages/{id}/uploads`.
class RemoteUploadSession {
  const RemoteUploadSession({
    required this.uploadId,
    required this.storageId,
    required this.path,
    required this.size,
    required this.chunkSize,
    required this.chunkCount,
    required this.overwrite,
    required this.status,
    required this.receivedBytes,
    required this.uploadedParts,
  });

  final String uploadId;
  final int storageId;
  final String path;
  final int size;
  final int chunkSize;
  final int chunkCount;
  final bool overwrite;
  final String status;
  final int receivedBytes;
  final List<int> uploadedParts;

  factory RemoteUploadSession.fromJson(Map<String, dynamic> json) {
    final rawParts = json['uploaded_parts'] as List<dynamic>? ?? const [];
    return RemoteUploadSession(
      uploadId: json['upload_id'] as String? ?? '',
      storageId: (json['storage_id'] as num?)?.toInt() ?? 0,
      path: json['path'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      chunkSize: (json['chunk_size'] as num?)?.toInt() ??
          AppConstants.singleUploadLimitBytes,
      chunkCount: (json['chunk_count'] as num?)?.toInt() ?? 1,
      overwrite: json['overwrite'] == true,
      status: json['status'] as String? ?? 'active',
      receivedBytes: (json['received_bytes'] as num?)?.toInt() ?? 0,
      uploadedParts: rawParts
          .whereType<num>()
          .map((e) => e.toInt())
          .toList(growable: false),
    );
  }
}

/// Server-side S3 presigned direct upload session returned by `/direct-uploads`.
class RemoteDirectUploadSession {
  const RemoteDirectUploadSession({
    required this.uploadId,
    required this.storageId,
    required this.path,
    required this.size,
    required this.overwrite,
    required this.status,
    required this.uploadUrl,
    required this.uploadMethod,
    required this.headers,
  });

  final String uploadId;
  final int storageId;
  final String path;
  final int size;
  final bool overwrite;
  final String status;
  final String uploadUrl;
  final String uploadMethod;
  final Map<String, String> headers;

  factory RemoteDirectUploadSession.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['headers'];
    final headers = <String, String>{};
    if (rawHeaders is Map) {
      for (final entry in rawHeaders.entries) {
        if (entry.key is String && entry.value is String) {
          headers[entry.key as String] = entry.value as String;
        }
      }
    }
    return RemoteDirectUploadSession(
      uploadId: json['upload_id'] as String? ?? '',
      storageId: (json['storage_id'] as num?)?.toInt() ?? 0,
      path: json['path'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      overwrite: json['overwrite'] == true,
      status: json['status'] as String? ?? 'active',
      uploadUrl: json['upload_url'] as String? ?? '',
      uploadMethod: (json['upload_method'] as String? ?? 'PUT').toUpperCase(),
      headers: headers,
    );
  }
}

/// Typed convenience helpers over Drift's generated [TransferTask] row.
extension TransferTaskX on TransferTask {
  TransferDirection get parsedDirection => TransferDirection.fromRaw(direction);

  UploadTransportMode get parsedUploadMode =>
      UploadTransportMode.fromRaw(uploadMode);

  TransferTaskStatus get parsedStatus => TransferTaskStatus.fromRaw(status);

  /// Parsed set of 0-based uploaded chunk indices stored in [uploadedPartsJson].
  Set<int> get uploadedParts {
    try {
      final decoded = jsonDecode(uploadedPartsJson);
      if (decoded is List) {
        return decoded.whereType<num>().map((e) => e.toInt()).toSet();
      }
    } catch (_) {}
    return const {};
  }

  /// Total number of chunks expected for chunked upload progress display.
  int get totalChunks {
    if (totalBytes <= 0 || chunkSize <= 0) return 1;
    return ((totalBytes + chunkSize - 1) ~/ chunkSize).clamp(1, 1 << 20);
  }

  /// Normalized progress ratio in `[0.0, 1.0]`.
  double get progress {
    if (parsedStatus == TransferTaskStatus.completed) return 1.0;
    if (totalBytes <= 0) return 0.0;
    return (transferredBytes / totalBytes).clamp(0.0, 1.0);
  }
}
