import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/file_operations_models.dart';
import '../../../shared/models/storage_models.dart';

/// Repository encapsulating Zdir5 storage discovery, cursor-paginated directory
/// listings, recursive search, thumbnails, and administrator status lookups.
class FilesRepository {
  FilesRepository({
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

  /// Fetches accessible storages for the authenticated account.
  ///
  /// For regular users, the backend returns only their bound storage.
  Future<List<StorageInfo>> listStorages(Server server) async {
    final client = _clientFor(server);
    return client.getJson(
      '/storages',
      parseData: (raw) {
        final list = raw as List<dynamic>? ?? const [];
        return list
            .whereType<Map<String, dynamic>>()
            .map(StorageInfo.fromJson)
            .where((s) => s.enabled)
            .toList(growable: false);
      },
    );
  }

  /// Fetches Pro entitlement state. Must only be called for administrator sessions.
  Future<EntitlementsView> fetchEntitlements(Server server) async {
    final client = _clientFor(server);
    return client.getJson(
      '/entitlements',
      parseData: (raw) =>
          EntitlementsView.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Lists entries inside [path] of [storageId] with cursor pagination and sorting.
  Future<FileEntryList> listEntries({
    required Server server,
    required int storageId,
    String path = '',
    FileSortField sort = FileSortField.modified,
    SortOrder order = SortOrder.desc,
    int limit = 50,
    String? cursor,
    bool refresh = false,
  }) async {
    final client = _clientFor(server);
    final query = <String, dynamic>{
      'path': path,
      'sort': sort.wireValue,
      'order': order.wireValue,
      'limit': limit,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      if (refresh) 'refresh': true,
    };

    return client.getJson(
      '/storages/$storageId/entries',
      queryParameters: query,
      parseData: (raw) => FileEntryList.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Recursively searches [storageId] (optionally scoped to [path]) for [query].
  ///
  /// Recursive searches may scan large trees, so they use a longer receive
  /// timeout than regular JSON requests. Pass [cancelToken] to abort stale
  /// searches when the query changes or the search page closes.
  Future<FileSearchResult> searchEntries({
    required Server server,
    required int storageId,
    required String query,
    String path = '',
    int limit = 100,
    CancelToken? cancelToken,
  }) async {
    final client = _clientFor(server);
    return client.getJson(
      '/storages/$storageId/search',
      queryParameters: {
        'q': query.trim(),
        if (path.isNotEmpty) 'path': path,
        'limit': limit,
      },
      cancelToken: cancelToken,
      options: Options(receiveTimeout: AppConstants.searchReceiveTimeout),
      parseData: (raw) =>
          FileSearchResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Best-effort fetch of administrator publication and active share indicators
  /// indexed by relative entry path within [storageId].
  ///
  /// Never throws on non-Pro or unsupported storages so file browsing stays resilient.
  Future<Map<String, EntryStatusBadge>> fetchAdminStatusMap({
    required Server server,
    required int storageId,
    required bool includePublic,
    required bool includeShares,
  }) async {
    final result = <String, EntryStatusBadge>{};
    final client = _clientFor(server);

    Future<void> loadPublic() async {
      if (!includePublic) return;
      try {
        final entries = await client.getJson<List<Map<String, dynamic>>>(
          '/public-entries',
          parseData: (raw) => (raw as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .toList(growable: false),
        );
        for (final item in entries) {
          final sid = (item['storage_id'] as num?)?.toInt();
          if (sid != storageId) continue;
          final dirPath = _normalizeRelativePath(item['dir_path'] as String?);
          if (dirPath.isEmpty) continue;
          final valid = item['valid'] != false;
          if (!valid) continue;
          final existing = result[dirPath] ?? const EntryStatusBadge();
          result[dirPath] = existing.copyWith(
            isPublic: true,
            publicHasPassword: item['has_password'] == true,
          );
        }
      } catch (_) {
        // Status badges are supplementary; ignore transient/permission failures.
      }
    }

    Future<void> loadShares() async {
      if (!includeShares) return;
      try {
        final items = await client.getJson<List<Map<String, dynamic>>>(
          '/shares',
          queryParameters: {
            'storage_id': storageId,
            'status': 'unexpired',
            'skip_check': true,
            'page_size': 200,
          },
          parseData: (raw) {
            if (raw is Map<String, dynamic>) {
              return (raw['items'] as List<dynamic>? ?? const [])
                  .whereType<Map<String, dynamic>>()
                  .toList(growable: false);
            }
            return const <Map<String, dynamic>>[];
          },
        );
        for (final item in items) {
          final targetPath =
              _normalizeRelativePath(item['target_path'] as String?);
          if (targetPath.isEmpty) continue;
          final existing = result[targetPath] ?? const EntryStatusBadge();
          result[targetPath] = existing.copyWith(
            shareCount: existing.shareCount + 1,
          );
        }
      } catch (_) {
        // Non-Pro admins receive 403 for shares; silently omit share badges.
      }
    }

    await Future.wait([loadPublic(), loadShares()]);
    return result;
  }

  /// Downloads thumbnail image bytes for [entry] from Zdir5's server-side cache
  /// at the requested [thumbnailSize] tier (`128`, `256`, or `384` px).
  ///
  /// Returns `null` when thumbnail generation is unsupported or fails.
  Future<Uint8List?> fetchThumbnailBytes({
    required Server server,
    required int storageId,
    required FileEntry entry,
    ThumbnailSize thumbnailSize = ThumbnailSize.large,
  }) async {
    final client = _clientFor(server);
    try {
      final response = await client.dio.get<List<int>>(
        '/storages/$storageId/thumbnail',
        queryParameters: {
          'path': entry.path,
          'size': thumbnailSize.pixels,
          'v': '${entry.size}-${entry.modifiedAtRaw}',
        },
        options: Options(
          responseType: ResponseType.bytes,
          headers: const {'Accept': 'image/jpeg, image/*'},
          connectTimeout: AppConstants.thumbnailConnectTimeout,
          receiveTimeout: AppConstants.thumbnailReceiveTimeout,
        ),
      );
      final data = response.data;
      if (response.statusCode == 200 && data != null && data.isNotEmpty) {
        return Uint8List.fromList(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Creates a new directory at relative [path] inside [storageId].
  Future<FileEntry> createDirectory({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/directories',
      body: {'path': path},
      parseData: (raw) => FileEntry.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Creates an empty file at relative [path] inside [storageId].
  Future<FileEntry> createFile({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/files',
      body: {'path': path},
      parseData: (raw) => FileEntry.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Moves or renames [source] to [destination] within [storageId].
  Future<FileEntry> moveEntry({
    required Server server,
    required int storageId,
    required String source,
    required String destination,
    bool confirmUnpublish = false,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/entries/move',
      body: {
        'source': source,
        'destination': destination,
        if (confirmUnpublish) 'confirm_unpublish': true,
      },
      parseData: (raw) => FileEntry.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Copies [source] to [destination] within [storageId].
  Future<FileEntry> copyEntry({
    required Server server,
    required int storageId,
    required String source,
    required String destination,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/entries/copy',
      body: {
        'source': source,
        'destination': destination,
      },
      parseData: (raw) => FileEntry.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Deletes a single file or directory ([recursive] required for directories).
  Future<void> deleteEntry({
    required Server server,
    required int storageId,
    required String path,
    required bool recursive,
  }) async {
    final client = _clientFor(server);
    await client.deleteJson<void>(
      '/storages/$storageId/entries',
      queryParameters: {
        'path': path,
        'recursive': recursive,
      },
      parseData: (_) {},
    );
  }

  /// Executes a batch move or copy of [sources] into [destination] directory.
  Future<BatchOperationResult> batchTransfer({
    required Server server,
    required int storageId,
    required BatchTransferOperation operation,
    required List<String> sources,
    required String destination,
    bool confirmUnpublish = false,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/entries/batch',
      body: {
        'operation': operation.wireValue,
        'sources': sources,
        'destination': destination,
        if (confirmUnpublish) 'confirm_unpublish': true,
      },
      parseData: (raw) =>
          BatchOperationResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Executes a batch delete of [sources].
  Future<BatchOperationResult> batchDelete({
    required Server server,
    required int storageId,
    required List<String> sources,
    required bool recursive,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/entries/batch-delete',
      body: {
        'sources': sources,
        'recursive': recursive,
      },
      parseData: (raw) =>
          BatchOperationResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Generates a 24-hour temporary read-only direct link for a single file.
  Future<FileLinkResult> createFileLink({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/file-links',
      body: {'path': path},
      parseData: (raw) => FileLinkResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Starts an asynchronous archive extraction task on a local storage.
  Future<ArchiveTask> extractArchive({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/archives/extract',
      body: {'path': path},
      parseData: (raw) => ArchiveTask.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Starts an asynchronous single-entry ZIP compression task.
  Future<ArchiveTask> compressArchive({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/archives/compress',
      body: {'path': path},
      parseData: (raw) => ArchiveTask.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Starts an asynchronous batch ZIP compression task producing [name].
  Future<ArchiveTask> compressArchiveBatch({
    required Server server,
    required int storageId,
    required List<String> sources,
    required String name,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/archives/compress-batch',
      body: {
        'sources': sources,
        'name': name,
      },
      parseData: (raw) => ArchiveTask.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Polls the latest progress and terminal state of an archive task.
  Future<ArchiveTask> getArchiveTask({
    required Server server,
    required int storageId,
    required String taskId,
  }) async {
    final client = _clientFor(server);
    return client.getJson(
      '/storages/$storageId/archive-tasks/$taskId',
      parseData: (raw) => ArchiveTask.fromJson(raw as Map<String, dynamic>),
    );
  }

  static String _normalizeRelativePath(String? raw) {
    if (raw == null) return '';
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
