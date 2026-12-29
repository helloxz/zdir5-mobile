import '../../../core/database/app_database.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../shared/models/share_models.dart';

/// Repository for administrator share link lifecycle APIs (`/api/v1/shares`).
///
/// Must only be called for authenticated administrator sessions.
class SharesRepository {
  SharesRepository({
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

  /// Lists shares with optional status and storage filtering.
  Future<ShareListResult> listShares({
    required Server server,
    int? storageId,
    ShareStatusFilter status = ShareStatusFilter.all,
    int page = 1,
    int pageSize = 30,
  }) async {
    final client = _clientFor(server);
    return client.getJson(
      '/shares',
      queryParameters: {
        'storage_id': ?storageId,
        'status': status.wireValue,
        'page': page,
        'page_size': pageSize,
      },
      parseData: (raw) => ShareListResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Creates a new share link targeting [targetPath] inside [storageId].
  Future<ShareItem> createShare({
    required Server server,
    required int storageId,
    required String targetPath,
    String? name,
    String? description,
    String? password,
    DateTime? expiresAt,
  }) async {
    final client = _clientFor(server);
    final body = <String, dynamic>{
      'storage_id': storageId,
      'target_path': targetPath,
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
      if (password != null && password.isNotEmpty) 'password': password,
      if (expiresAt != null) 'expires_at': expiresAt.toUtc().toIso8601String(),
    };
    return client.postJson(
      '/shares',
      body: body,
      parseData: (raw) => ShareItem.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Updates an existing share's metadata, password, or expiration timestamp.
  ///
  /// Passing `password: ''` clears password protection; passing
  /// `includeExpiresAt: true` with `expiresAt: null` converts it to permanent.
  Future<ShareItem> updateShare({
    required Server server,
    required int id,
    String? name,
    String? description,
    String? password,
    DateTime? expiresAt,
    bool includeExpiresAt = false,
  }) async {
    final client = _clientFor(server);
    final body = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (description != null) 'description': description.trim(),
      'password': ?password,
      if (includeExpiresAt)
        'expires_at': expiresAt?.toUtc().toIso8601String(),
    };
    return client.patchJson(
      '/shares/$id',
      body: body,
      parseData: (raw) => ShareItem.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Permanently deletes share [id].
  Future<void> deleteShare({
    required Server server,
    required int id,
  }) async {
    final client = _clientFor(server);
    await client.deleteJson<void>(
      '/shares/$id',
      parseData: (_) {},
    );
  }

  /// Removes all expired share records and returns the count deleted.
  Future<int> cleanupExpiredShares(Server server) async {
    final client = _clientFor(server);
    return client.postJson<int>(
      '/shares/cleanup-expired',
      parseData: (raw) {
        if (raw is Map<String, dynamic>) {
          return (raw['deleted'] as num?)?.toInt() ?? 0;
        }
        return 0;
      },
    );
  }
}
