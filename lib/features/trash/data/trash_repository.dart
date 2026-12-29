import '../../../core/database/app_database.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../shared/models/trash_models.dart';

/// Repository for administrator local-storage Trash APIs (`/api/v1/trash`).
///
/// Must only be called for authenticated administrator sessions.
class TrashRepository {
  TrashRepository({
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

  /// Lists trash items across all local storages (or scoped to [storageId]).
  Future<TrashListResult> listTrash({
    required Server server,
    int? storageId,
    int page = 1,
    int pageSize = 30,
  }) async {
    final client = _clientFor(server);
    return client.getJson(
      '/trash',
      queryParameters: {
        'storage_id': ?storageId,
        'page': page,
        'page_size': pageSize,
      },
      parseData: (raw) => TrashListResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Restores a single trash record [id] with conflict policy [conflict].
  Future<TrashRestoreResult> restoreItem({
    required Server server,
    required String id,
    TrashConflictPolicy conflict = TrashConflictPolicy.fail,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/trash/$id/restore',
      body: {'conflict': conflict.wireValue},
      parseData: (raw) =>
          TrashRestoreResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Permanently purges a single trash record [id].
  Future<void> purgeItem({
    required Server server,
    required String id,
  }) async {
    final client = _clientFor(server);
    await client.deleteJson<void>(
      '/trash/$id',
      parseData: (_) {},
    );
  }

  /// Restores multiple trash items with conflict policy [conflict].
  Future<TrashBatchResult> batchRestore({
    required Server server,
    required List<String> ids,
    TrashConflictPolicy conflict = TrashConflictPolicy.fail,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/trash/batch-restore',
      body: {
        'ids': ids,
        'conflict': conflict.wireValue,
      },
      parseData: (raw) => TrashBatchResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Permanently deletes multiple trash items.
  Future<TrashBatchResult> batchPurge({
    required Server server,
    required List<String> ids,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/trash/batch-delete',
      body: {'ids': ids},
      parseData: (raw) => TrashBatchResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Empties all trash items (or all items belonging to [storageId]).
  Future<TrashEmptyResult> emptyTrash({
    required Server server,
    int? storageId,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/trash/empty',
      body: storageId != null ? {'storage_id': storageId} : const {},
      parseData: (raw) => TrashEmptyResult.fromJson(raw as Map<String, dynamic>),
    );
  }
}
