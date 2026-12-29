import '../../../core/database/app_database.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../shared/models/offline_download_models.dart';

/// Repository for administrator offline download (aria2-next) APIs
/// (`/api/v1/downloads/*`).
///
/// Must ONLY be called for authenticated administrator sessions.
class OfflineDownloadsRepository {
  OfflineDownloadsRepository({
    required this._clientFactory,
    this._onUnauthorized,
  });

  final ZdirApiClientFactory _clientFactory;
  final void Function(int serverId)? _onUnauthorized;

  ZdirApiClient _clientFor(Server server) {
    return _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
      onUnauthorized: _onUnauthorized == null
          ? null
          : () => _onUnauthorized(server.id),
    );
  }

  /// Queries whether `aria2-next` is installed and currently running.
  Future<DownloadEngineStatus> getEngineStatus(Server server) async {
    final client = _clientFor(server);
    return client.getJson(
      '/downloads/engine',
      parseData: (raw) =>
          DownloadEngineStatus.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Starts the managed `aria2-next` engine (requires Pro on server).
  Future<DownloadEngineStatus> startEngine(Server server) async {
    final client = _clientFor(server);
    return client.postJson(
      '/downloads/engine/start',
      parseData: (raw) =>
          DownloadEngineStatus.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Stops the managed `aria2-next` engine.
  Future<DownloadEngineStatus> stopEngine(Server server) async {
    final client = _clientFor(server);
    return client.postJson(
      '/downloads/engine/stop',
      parseData: (raw) =>
          DownloadEngineStatus.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Lists all offline download tasks with live aria2 progress snapshots.
  Future<List<OfflineDownloadTask>> listTasks(Server server) async {
    final client = _clientFor(server);
    return client.getJson(
      '/downloads/tasks',
      parseData: (raw) => (raw as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OfflineDownloadTask.fromJson)
          .toList(growable: false),
    );
  }

  /// Creates an offline download task from either a URI/magnet [source] or a
  /// Base64-encoded `.torrent` payload [torrentBase64].
  ///
  /// [storageId] must refer to a local storage. [targetPath] may be an empty
  /// string to target the storage root (`/`), otherwise it must be a
  /// single-segment top-level directory name.
  Future<OfflineDownloadTask> createTask({
    required Server server,
    String source = '',
    String torrentBase64 = '',
    required int storageId,
    required String targetPath,
  }) async {
    final client = _clientFor(server);
    final body = <String, dynamic>{
      'storage_id': storageId,
      'target_path': targetPath.trim(),
      if (source.trim().isNotEmpty) 'source': source.trim(),
      if (torrentBase64.trim().isNotEmpty)
        'torrent_base64': torrentBase64.trim(),
    };
    return client.postJson(
      '/downloads/tasks',
      body: body,
      parseData: (raw) =>
          OfflineDownloadTask.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Pauses an active or queued task identified by [gid].
  Future<void> pauseTask({
    required Server server,
    required String gid,
  }) async {
    final client = _clientFor(server);
    await client.postJson<void>(
      '/downloads/tasks/${Uri.encodeComponent(gid)}/pause',
      parseData: (_) {},
    );
  }

  /// Resumes a paused task identified by [gid].
  Future<void> resumeTask({
    required Server server,
    required String gid,
  }) async {
    final client = _clientFor(server);
    await client.postJson<void>(
      '/downloads/tasks/${Uri.encodeComponent(gid)}/resume',
      parseData: (_) {},
    );
  }

  /// Retries a failed task identified by [gid].
  Future<void> retryTask({
    required Server server,
    required String gid,
  }) async {
    final client = _clientFor(server);
    await client.postJson<void>(
      '/downloads/tasks/${Uri.encodeComponent(gid)}/retry',
      parseData: (_) {},
    );
  }

  /// Deletes a task record and optionally deletes its downloaded files.
  Future<void> deleteTask({
    required Server server,
    required String gid,
    bool deleteFiles = false,
  }) async {
    final client = _clientFor(server);
    await client.deleteJson<void>(
      '/downloads/tasks/${Uri.encodeComponent(gid)}',
      queryParameters: {
        if (deleteFiles) 'delete_files': true,
      },
      parseData: (_) {},
    );
  }
}
