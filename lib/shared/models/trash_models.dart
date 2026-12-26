/// Conflict resolution policy accepted by trash restore endpoints.
enum TrashConflictPolicy {
  fail('fail'),
  rename('rename');

  const TrashConflictPolicy(this.wireValue);

  final String wireValue;
}

/// Trash record returned by `GET /api/v1/trash`.
class TrashItem {
  const TrashItem({
    required this.id,
    required this.storageId,
    required this.storageName,
    required this.originalPath,
    required this.name,
    required this.isDir,
    required this.size,
    required this.deletedByRole,
    required this.deletedByName,
    required this.deletedAt,
    required this.expiresAt,
  });

  final String id;
  final int storageId;
  final String storageName;
  final String originalPath;
  final String name;
  final bool isDir;
  final int size;
  final String deletedByRole;
  final String deletedByName;
  final DateTime deletedAt;
  final DateTime expiresAt;

  factory TrashItem.fromJson(Map<String, dynamic> json) {
    return TrashItem(
      id: json['id'] as String? ?? '',
      storageId: (json['storage_id'] as num?)?.toInt() ?? 0,
      storageName: json['storage_name'] as String? ?? '',
      originalPath: json['original_path'] as String? ?? '',
      name: json['name'] as String? ?? '',
      isDir: json['is_dir'] == true,
      size: (json['size'] as num?)?.toInt() ?? 0,
      deletedByRole: json['deleted_by_role'] as String? ?? 'admin',
      deletedByName: json['deleted_by_name'] as String? ?? '',
      deletedAt: DateTime.tryParse(json['deleted_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      expiresAt: DateTime.tryParse(json['expires_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// Paginated response envelope from `GET /api/v1/trash`.
class TrashListResult {
  const TrashListResult({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
    required this.retentionDays,
  });

  final List<TrashItem> items;
  final int total;
  final int page;
  final int pageSize;
  final int retentionDays;

  bool get hasMore => page * pageSize < total;

  factory TrashListResult.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return TrashListResult(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(TrashItem.fromJson)
          .toList(growable: false),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      pageSize: (json['page_size'] as num?)?.toInt() ?? 30,
      retentionDays: (json['retention_days'] as num?)?.toInt() ?? 30,
    );
  }
}

/// Result returned by `POST /api/v1/trash/{id}/restore`.
class TrashRestoreResult {
  const TrashRestoreResult({
    required this.id,
    required this.storageId,
    required this.restoredPath,
    required this.renamed,
  });

  final String id;
  final int storageId;
  final String restoredPath;
  final bool renamed;

  factory TrashRestoreResult.fromJson(Map<String, dynamic> json) {
    return TrashRestoreResult(
      id: json['id'] as String? ?? '',
      storageId: (json['storage_id'] as num?)?.toInt() ?? 0,
      restoredPath: json['restored_path'] as String? ?? '',
      renamed: json['renamed'] == true,
    );
  }
}

/// Per-item status inside a batch restore or batch permanent delete response.
class TrashBatchItemResult {
  const TrashBatchItemResult({
    required this.id,
    required this.success,
    this.restoredPath,
    this.renamed = false,
    this.errorKey,
  });

  final String id;
  final bool success;
  final String? restoredPath;
  final bool renamed;
  final String? errorKey;

  factory TrashBatchItemResult.fromJson(Map<String, dynamic> json) {
    return TrashBatchItemResult(
      id: json['id'] as String? ?? '',
      success: json['success'] == true,
      restoredPath: json['restored_path'] as String?,
      renamed: json['renamed'] == true,
      errorKey: json['error_key'] as String?,
    );
  }
}

/// Aggregated response from `/trash/batch-restore` and `/trash/batch-delete`.
class TrashBatchResult {
  const TrashBatchResult({
    required this.succeeded,
    required this.failed,
    required this.results,
  });

  final int succeeded;
  final int failed;
  final List<TrashBatchItemResult> results;

  bool get hasFailures => failed > 0;

  factory TrashBatchResult.fromJson(Map<String, dynamic> json) {
    final raw = json['results'] as List<dynamic>? ?? const [];
    return TrashBatchResult(
      succeeded: (json['succeeded'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
      results: raw
          .whereType<Map<String, dynamic>>()
          .map(TrashBatchItemResult.fromJson)
          .toList(growable: false),
    );
  }
}

/// Summary returned by `POST /api/v1/trash/empty`.
class TrashEmptyResult {
  const TrashEmptyResult({
    required this.deleted,
    required this.failed,
  });

  final int deleted;
  final int failed;

  factory TrashEmptyResult.fromJson(Map<String, dynamic> json) {
    return TrashEmptyResult(
      deleted: (json['deleted'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
    );
  }
}
