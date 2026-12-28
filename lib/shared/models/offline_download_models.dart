/// Status filter tabs for the Offline Downloads (aria2-next) view.
enum OfflineDownloadFilter {
  all,
  active,
  completed,
  failed,
}

/// Engine status returned by `GET /api/v1/downloads/engine`.
///
/// Mirrors `service.DownloadEngineStatus` in
/// `zdir5/internal/service/download_engine.go`.
class DownloadEngineStatus {
  const DownloadEngineStatus({
    required this.installed,
    required this.running,
    required this.version,
    required this.installSupported,
  });

  final bool installed;
  final bool running;
  final String version;
  final bool installSupported;

  static const DownloadEngineStatus unknown = DownloadEngineStatus(
    installed: false,
    running: false,
    version: '',
    installSupported: false,
  );

  factory DownloadEngineStatus.fromJson(Map<String, dynamic> json) {
    return DownloadEngineStatus(
      installed: json['installed'] == true,
      running: json['running'] == true,
      version: json['version'] as String? ?? '',
      installSupported: json['install_supported'] == true,
    );
  }
}

/// Normalized lifecycle state of a server-side offline download task.
enum OfflineDownloadStatus {
  pending('pending'),
  active('active'),
  waiting('waiting'),
  paused('paused'),
  completed('completed'),
  failed('failed'),
  unknown('unknown');

  const OfflineDownloadStatus(this.wireValue);

  final String wireValue;

  /// Whether this task requires active progress polling.
  bool get isInFlight =>
      this == pending || this == active || this == waiting || this == paused;

  /// Whether this task is actively running or queued (counts toward badge).
  bool get isRunningOrQueued =>
      this == pending || this == active || this == waiting;

  static OfflineDownloadStatus fromWire(String? raw) {
    return switch (raw?.toLowerCase()) {
      'pending' => pending,
      'active' => active,
      'waiting' => waiting,
      'paused' => paused,
      'completed' || 'complete' => completed,
      'failed' || 'error' => failed,
      _ => unknown,
    };
  }
}

/// Offline download task view returned by `/api/v1/downloads/tasks`.
///
/// Mirrors `service.DownloadTask` in `zdir5/internal/service/download.go`.
class OfflineDownloadTask {
  const OfflineDownloadTask({
    required this.gid,
    required this.name,
    required this.source,
    required this.sourceUrl,
    required this.sourceKind,
    required this.status,
    required this.storageId,
    required this.targetPath,
    required this.savedPaths,
    required this.totalBytes,
    required this.completedBytes,
    required this.downloadSpeed,
    required this.uploadSpeed,
    required this.connections,
    required this.errorCode,
    required this.errorKey,
    required this.createdAt,
    this.finishedAt,
  });

  final String gid;
  final String name;
  final String source;
  final String sourceUrl;
  final String sourceKind;
  final OfflineDownloadStatus status;
  final int storageId;
  final String targetPath;
  final List<String> savedPaths;
  final int totalBytes;
  final int completedBytes;
  final int downloadSpeed;
  final int uploadSpeed;
  final int connections;
  final String errorCode;
  final String errorKey;
  final DateTime createdAt;
  final DateTime? finishedAt;

  /// Display title prioritizing resolved filename, then masked source, then GID.
  String get displayName {
    if (name.trim().isNotEmpty) return name.trim();
    if (source.trim().isNotEmpty) return source.trim();
    return gid;
  }

  /// Fractional completion in `[0.0, 1.0]`.
  double get progress {
    if (status == OfflineDownloadStatus.completed) return 1.0;
    if (totalBytes <= 0) return 0.0;
    return (completedBytes / totalBytes).clamp(0.0, 1.0);
  }

  bool get canPause =>
      status == OfflineDownloadStatus.active ||
      status == OfflineDownloadStatus.waiting ||
      status == OfflineDownloadStatus.pending;

  bool get canResume => status == OfflineDownloadStatus.paused;

  bool get canRetry => status == OfflineDownloadStatus.failed;

  bool get hasCopyableSource => sourceUrl.trim().isNotEmpty;

  /// Directory to open in the built-in file browser for "Open location".
  ///
  /// Completed tasks prefer the parent directory of the first saved path,
  /// matching the web admin behavior; tasks without saved paths fall back to
  /// [targetPath].
  String get revealDirectory {
    final first = _cleanRelativePath(
      savedPaths.isEmpty ? '' : savedPaths.first,
    );
    if (first.isEmpty) return _cleanRelativePath(targetPath);
    final slash = first.lastIndexOf('/');
    return slash < 0 ? '' : first.substring(0, slash);
  }

  /// Entry name to highlight for "Open location", or `null` when only the
  /// destination directory is known.
  String? get revealEntryName {
    if (savedPaths.isEmpty) return null;
    final first = _cleanRelativePath(savedPaths.first);
    if (first.isEmpty) return null;
    final slash = first.lastIndexOf('/');
    final name = slash < 0 ? first : first.substring(slash + 1);
    return name.isEmpty ? null : name;
  }

  factory OfflineDownloadTask.fromJson(Map<String, dynamic> json) {
    final finishedRaw = json['finished_at'] as String?;
    return OfflineDownloadTask(
      gid: json['gid'] as String? ?? '',
      name: json['name'] as String? ?? '',
      source: json['source'] as String? ?? '',
      sourceUrl: json['source_url'] as String? ?? '',
      sourceKind: json['source_kind'] as String? ?? 'uri',
      status: OfflineDownloadStatus.fromWire(json['status'] as String?),
      storageId: (json['storage_id'] as num?)?.toInt() ?? 0,
      targetPath: json['target_path'] as String? ?? '',
      savedPaths: (json['saved_paths'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
      completedBytes: (json['completed_bytes'] as num?)?.toInt() ?? 0,
      downloadSpeed: (json['download_speed'] as num?)?.toInt() ?? 0,
      uploadSpeed: (json['upload_speed'] as num?)?.toInt() ?? 0,
      connections: (json['connections'] as num?)?.toInt() ?? 0,
      errorCode: json['error_code'] as String? ?? '',
      errorKey: json['error_key'] as String? ?? '',
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')
              ?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      finishedAt: finishedRaw != null && finishedRaw.isNotEmpty
          ? DateTime.tryParse(finishedRaw)?.toLocal()
          : null,
    );
  }
}

/// Detects downloadable URLs (magnet links or HTTP/HTTPS/FTP URLs) from
/// arbitrary clipboard text for quick offline task creation.
abstract final class DownloadLinkDetector {
  static final RegExp _magnetPattern = RegExp(
    r'magnet:\?[^\s]+',
    caseSensitive: false,
  );
  static final RegExp _httpPattern = RegExp(
    r'(?:https?|ftp)://[^\s<>"]+',
    caseSensitive: false,
  );

  /// Extracts the first supported download link from [raw], or returns `null`.
  static String? extractLink(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > 8192) return null;

    final magnetMatch = _magnetPattern.firstMatch(trimmed);
    if (magnetMatch != null) {
      final candidate = magnetMatch.group(0)!;
      if (candidate.toLowerCase().contains('xt=urn:btih:') ||
          candidate.length > 16) {
        return candidate;
      }
    }

    final urlMatch = _httpPattern.firstMatch(trimmed);
    if (urlMatch != null) {
      final candidate = urlMatch.group(0)!;
      final uri = Uri.tryParse(candidate);
      if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
        return candidate;
      }
    }
    return null;
  }

  /// Validates an offline download target on a local storage.
  ///
  /// An empty string targets the storage root (`/`). Any non-empty value must
  /// be a single top-level folder name (no slashes, no parent traversal).
  static bool isValidTarget(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return true;
    if (trimmed == '.' || trimmed == '..') return false;
    if (trimmed.contains('/') || trimmed.contains('\\')) return false;
    return true;
  }
}

String _cleanRelativePath(String raw) {
  var value = raw.trim();
  while (value.startsWith('/')) {
    value = value.substring(1);
  }
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}
