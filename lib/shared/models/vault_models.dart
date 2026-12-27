import 'file_models.dart';

/// Vault initialization, entitlement, read-only downgrade, and idle unlock
/// state returned by `/api/v1/vault/status`, `/init`, `/unlock`, and `/password`.
///
/// Mirrors `service.VaultStatus` in `zdir5/internal/service/vault.go`.
class VaultStatus {
  const VaultStatus({
    required this.initialized,
    required this.unlocked,
    required this.pro,
    required this.readOnly,
    required this.idleTimeoutSeconds,
    required this.remainingSeconds,
  });

  final bool initialized;
  final bool unlocked;
  final bool pro;

  /// When `true` (e.g. previously initialized vault after Pro downgrade),
  /// browsing/preview/download remain permitted while writes are disabled.
  final bool readOnly;

  final int idleTimeoutSeconds;
  final int remainingSeconds;

  static const VaultStatus empty = VaultStatus(
    initialized: false,
    unlocked: false,
    pro: false,
    readOnly: false,
    idleTimeoutSeconds: 1800,
    remainingSeconds: 0,
  );

  /// Whether write operations (upload, mkdir, rename/move/copy, delete, password
  /// change) are permitted right now.
  bool get canWrite => unlocked && !readOnly && pro;

  factory VaultStatus.fromJson(Map<String, dynamic> json) {
    return VaultStatus(
      initialized: json['initialized'] == true,
      unlocked: json['unlocked'] == true,
      pro: json['pro'] == true,
      readOnly: json['read_only'] == true,
      idleTimeoutSeconds:
          (json['idle_timeout_seconds'] as num?)?.toInt() ?? 1800,
      remainingSeconds: (json['remaining_seconds'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Encrypted file or directory entry inside the Vault.
///
/// Mirrors `service.VaultEntry` in `zdir5/internal/service/vault.go`.
class VaultEntry {
  const VaultEntry({
    required this.name,
    required this.path,
    required this.isDir,
    required this.size,
    required this.modifiedAt,
    required this.modifiedAtRaw,
    required this.encrypted,
    this.corrupted = false,
  });

  final String name;
  final String path;
  final bool isDir;
  final int size;
  final DateTime modifiedAt;
  final String modifiedAtRaw;
  final bool encrypted;
  final bool corrupted;

  /// Lowercase file extension without leading dot, or empty string.
  String get extension {
    if (isDir) return '';
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  /// Parent directory path relative to vault root, or empty string for root items.
  String get parentPath {
    final clean = path.startsWith('/') ? path.substring(1) : path;
    final slash = clean.lastIndexOf('/');
    if (slash <= 0) return '';
    return clean.substring(0, slash);
  }

  /// Converts into a [FileEntry] for reusing [PreviewClassifier] and shared icons.
  FileEntry toFileEntry() {
    return FileEntry(
      name: name,
      path: path,
      isDir: isDir,
      size: size,
      modifiedAt: modifiedAt,
      modifiedAtRaw: modifiedAtRaw,
    );
  }

  factory VaultEntry.fromJson(Map<String, dynamic> json) {
    final rawTime = json['modified_at'] as String? ?? '';
    return VaultEntry(
      name: json['name'] as String? ?? '',
      path: json['path'] as String? ?? '',
      isDir: json['is_dir'] == true,
      size: (json['size'] as num?)?.toInt() ?? 0,
      modifiedAt: DateTime.tryParse(rawTime)?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      modifiedAtRaw: rawTime,
      encrypted: json['encrypted'] != false,
      corrupted: json['corrupted'] == true,
    );
  }
}

/// Paginated directory listing returned by `GET /api/v1/vault/entries`.
class VaultListResult {
  const VaultListResult({
    required this.path,
    required this.entries,
    this.nextCursor,
  });

  final String path;
  final List<VaultEntry> entries;
  final String? nextCursor;

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  factory VaultListResult.fromJson(Map<String, dynamic> json) {
    final rawEntries = json['entries'] as List<dynamic>? ?? const [];
    final cursor = json['next_cursor'] as String?;
    return VaultListResult(
      path: json['path'] as String? ?? '',
      entries: rawEntries
          .whereType<Map<String, dynamic>>()
          .map(VaultEntry.fromJson)
          .toList(growable: false),
      nextCursor: (cursor != null && cursor.isNotEmpty) ? cursor : null,
    );
  }
}

/// Recursive vault search result returned by `GET /api/v1/vault/search`.
class VaultSearchResult {
  const VaultSearchResult({
    required this.query,
    required this.entries,
    required this.truncated,
  });

  final String query;
  final List<VaultEntry> entries;
  final bool truncated;

  factory VaultSearchResult.fromJson(Map<String, dynamic> json) {
    final rawEntries = json['entries'] as List<dynamic>? ?? const [];
    return VaultSearchResult(
      query: json['query'] as String? ?? '',
      entries: rawEntries
          .whereType<Map<String, dynamic>>()
          .map(VaultEntry.fromJson)
          .toList(growable: false),
      truncated: json['truncated'] == true,
    );
  }
}

/// Chunked upload session returned by `/api/v1/vault/uploads`.
class VaultUploadSession {
  const VaultUploadSession({
    required this.uploadId,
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
  final String path;
  final int size;
  final int chunkSize;
  final int chunkCount;
  final bool overwrite;
  final String status;
  final int receivedBytes;
  final List<int> uploadedParts;

  factory VaultUploadSession.fromJson(Map<String, dynamic> json) {
    return VaultUploadSession(
      uploadId: json['upload_id'] as String? ?? '',
      path: json['path'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      chunkSize: (json['chunk_size'] as num?)?.toInt() ?? (5 * 1024 * 1024),
      chunkCount: (json['chunk_count'] as num?)?.toInt() ?? 1,
      overwrite: json['overwrite'] == true,
      status: json['status'] as String? ?? '',
      receivedBytes: (json['received_bytes'] as num?)?.toInt() ?? 0,
      uploadedParts: (json['uploaded_parts'] as List<dynamic>? ?? const [])
          .whereType<num>()
          .map((n) => n.toInt())
          .toList(growable: false),
    );
  }
}

/// Clipboard mode for in-vault copy / move paste flow.
enum VaultClipboardOperation { copy, move }

/// In-progress upload item displayed inline in the Vault header banner.
class VaultUploadProgress {
  const VaultUploadProgress({
    required this.fileName,
    required this.sentBytes,
    required this.totalBytes,
  });

  final String fileName;
  final int sentBytes;
  final int totalBytes;

  double get fraction =>
      totalBytes > 0 ? (sentBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
}
