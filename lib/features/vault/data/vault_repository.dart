import 'dart:io';

import 'package:dio/dio.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/errors/preview_download_too_large_exception.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/file_operations_models.dart';
import '../../../shared/models/vault_models.dart';
import 'vault_cache_service.dart';

/// Repository for administrator Encrypted Vault APIs (`/api/v1/vault/*`).
///
/// All endpoints use the administrator `zdir_session` + `X-CSRF-Token` channel
/// alongside the independent `zdir_vault_session` HttpOnly cookie automatically
/// managed by [SessionCookieAuthStrategy].
///
/// Decrypted downloads/previews are streamed exclusively into [VaultCacheService]
/// and never touch standard file caches.
class VaultRepository {
  VaultRepository({
    required this._clientFactory,
    required this._secureStorage,
    required this._vaultCache,
    this._onUnauthorized,
  });

  final ZdirApiClientFactory _clientFactory;
  final SecureStorageService _secureStorage;
  final VaultCacheService _vaultCache;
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

  /// Queries initialization, Pro/read-only, and unlock status without extending
  /// the server's 30-minute idle timer.
  Future<VaultStatus> getStatus(Server server) async {
    return _clientFor(server).getJson(
      '/vault/status',
      parseData: (raw) => VaultStatus.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Initializes the Vault with [password] (6–128 chars) and unlocks it.
  Future<VaultStatus> initVault({
    required Server server,
    required String password,
  }) async {
    return _clientFor(server).postJson(
      '/vault/init',
      body: {'password': password},
      parseData: (raw) => VaultStatus.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Unlocks the Vault with [password] and stores the returned session cookie.
  Future<VaultStatus> unlock({
    required Server server,
    required String password,
  }) async {
    return _clientFor(server).postJson(
      '/vault/unlock',
      body: {'password': password},
      parseData: (raw) => VaultStatus.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Destroys the server-side unlocked Vault session, clears the local cookie,
  /// and wipes all decrypted local cache files immediately.
  Future<void> lock(Server server) async {
    try {
      await _clientFor(server).postJson<void>(
        '/vault/lock',
        parseData: (_) {},
      );
    } finally {
      await _secureStorage.clearVaultCookie(server.id);
      await _vaultCache.clearAll();
    }
  }

  /// Changes the Vault master password without re-encrypting stored files.
  Future<VaultStatus> changePassword({
    required Server server,
    required String currentPassword,
    required String newPassword,
  }) async {
    return _clientFor(server).postJson(
      '/vault/password',
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
      },
      parseData: (raw) => VaultStatus.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Maps [FileSortField] to the `/api/v1/vault/entries` wire value.
  ///
  /// Unlike `/storages/{id}/entries` (which uses `modified`), the Vault API
  /// expects `modified_at`.
  static String wireSortField(FileSortField field) {
    return switch (field) {
      FileSortField.name => 'name',
      FileSortField.size => 'size',
      FileSortField.modified => 'modified_at',
    };
  }

  /// Lists entries in [path] with cursor pagination and server-side sorting.
  Future<VaultListResult> listEntries({
    required Server server,
    String path = '',
    FileSortField sort = FileSortField.modified,
    SortOrder order = SortOrder.desc,
    int limit = 100,
    String? cursor,
  }) async {
    return _clientFor(server).getJson(
      '/vault/entries',
      queryParameters: {
        if (path.isNotEmpty) 'path': path,
        'sort': wireSortField(sort),
        'order': order.wireValue,
        'limit': limit,
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      },
      parseData: (raw) => VaultListResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Searches decrypted filenames across the entire Vault.
  Future<VaultSearchResult> searchEntries({
    required Server server,
    required String query,
    int limit = 100,
  }) async {
    return _clientFor(server).getJson(
      '/vault/search',
      queryParameters: {
        'q': query,
        'limit': limit,
      },
      parseData: (raw) =>
          VaultSearchResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Creates a directory at [path] relative to the Vault root.
  Future<VaultEntry> createDirectory({
    required Server server,
    required String path,
  }) async {
    return _clientFor(server).postJson(
      '/vault/directories',
      body: {'path': path},
      parseData: (raw) => VaultEntry.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Moves or renames [source] to [destination] inside the Vault.
  Future<VaultEntry> moveEntry({
    required Server server,
    required String source,
    required String destination,
  }) async {
    return _clientFor(server).postJson(
      '/vault/entries/move',
      body: {
        'source': source,
        'destination': destination,
      },
      parseData: (raw) => VaultEntry.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Copies [source] to [destination] inside the Vault.
  Future<VaultEntry> copyEntry({
    required Server server,
    required String source,
    required String destination,
  }) async {
    return _clientFor(server).postJson(
      '/vault/entries/copy',
      body: {
        'source': source,
        'destination': destination,
      },
      parseData: (raw) => VaultEntry.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Batch-copies or moves [sources] into [destination] directory.
  Future<BatchOperationResult> batchTransfer({
    required Server server,
    required VaultClipboardOperation operation,
    required List<String> sources,
    required String destination,
  }) async {
    return _clientFor(server).postJson(
      '/vault/entries/batch',
      body: {
        'operation': operation == VaultClipboardOperation.move ? 'move' : 'copy',
        'sources': sources,
        'destination': destination,
      },
      parseData: (raw) =>
          BatchOperationResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Deletes a single file or directory ([recursive] required for non-empty dirs).
  Future<void> deleteEntry({
    required Server server,
    required String path,
    bool recursive = false,
  }) async {
    await _clientFor(server).deleteJson<void>(
      '/vault/entries',
      queryParameters: {
        'path': path,
        if (recursive) 'recursive': true,
      },
      parseData: (_) {},
    );
  }

  /// Batch-deletes multiple Vault paths.
  Future<BatchOperationResult> batchDelete({
    required Server server,
    required List<String> sources,
    bool recursive = true,
  }) async {
    return _clientFor(server).postJson(
      '/vault/entries/batch-delete',
      body: {
        'sources': sources,
        'recursive': recursive,
      },
      parseData: (raw) =>
          BatchOperationResult.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Reads UTF-8 plain text preview (≤ 100 KiB) directly in memory without
  /// writing any decrypted text to disk.
  Future<String> readTextPreview({
    required Server server,
    required String path,
  }) async {
    final client = _clientFor(server);
    try {
      final response = await client.dio.get<String>(
        '/vault/text',
        queryParameters: {'path': path},
        options: Options(responseType: ResponseType.plain),
      );
      return response.data ?? '';
    } on DioException catch (err) {
      throw _mapRawDioError(err, serverId: server.id);
    }
  }

  /// Streams decrypted bytes from `GET /vault/content` into an isolated
  /// [VaultCacheService] file (never buffered whole in memory).
  ///
  /// When [maxBytes] is supplied, oversized entries are rejected before any
  /// request or file allocation, and in-flight downloads are cancelled once
  /// the received byte count or `Content-Length` exceeds the cap, throwing
  /// [PreviewDownloadTooLargeException].
  Future<File> downloadToVaultCache({
    required Server server,
    required VaultEntry entry,
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
    int? maxBytes,
  }) async {
    final byteCap = (maxBytes != null && maxBytes > 0) ? maxBytes : null;
    if (byteCap != null && entry.size > byteCap) {
      throw PreviewDownloadTooLargeException(byteCap);
    }

    final target = await _vaultCache.allocateTempFile(
      serverId: server.id,
      vaultPath: entry.path,
      fileName: entry.name,
    );
    final effectiveCancelToken = cancelToken ?? CancelToken();
    var exceededMaxBytes = false;
    final client = _clientFor(server);
    try {
      await client.dio.download(
        '/vault/content',
        target.path,
        queryParameters: {
          'path': entry.path,
          'disposition': 'inline',
        },
        cancelToken: effectiveCancelToken,
        onReceiveProgress: (received, total) {
          if (byteCap != null &&
              (received > byteCap || (total > 0 && total > byteCap))) {
            if (!exceededMaxBytes) {
              exceededMaxBytes = true;
              if (!effectiveCancelToken.isCancelled) {
                effectiveCancelToken.cancel('preview_download_too_large');
              }
            }
            return;
          }
          onProgress?.call(received, total);
        },
        options: Options(receiveTimeout: const Duration(minutes: 10)),
      );
      return target;
    } on DioException catch (err) {
      if (await target.exists()) {
        try {
          await target.delete();
        } catch (_) {}
      }
      if (exceededMaxBytes && byteCap != null) {
        throw PreviewDownloadTooLargeException(byteCap);
      }
      throw _mapRawDioError(err, serverId: server.id);
    }
  }

  /// Uploads a local [file] into [directory] using streaming single-part upload
  /// (≤ 5 MiB) or 5 MiB streaming chunked upload (`/vault/uploads`, > 5 MiB).
  ///
  /// Never buffers whole large files into RAM.
  Future<VaultEntry> uploadFile({
    required Server server,
    required String directory,
    required File file,
    required String fileName,
    bool overwrite = false,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    final totalSize = await file.length();
    if (totalSize <= AppConstants.singleUploadLimitBytes) {
      return _uploadSingle(
        server: server,
        directory: directory,
        file: file,
        fileName: fileName,
        totalSize: totalSize,
        overwrite: overwrite,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
    }
    return _uploadChunked(
      server: server,
      directory: directory,
      file: file,
      fileName: fileName,
      totalSize: totalSize,
      overwrite: overwrite,
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
  }

  Future<VaultEntry> _uploadSingle({
    required Server server,
    required String directory,
    required File file,
    required String fileName,
    required int totalSize,
    required bool overwrite,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    final client = _clientFor(server);
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(file.path, filename: fileName),
    });
    try {
      final response = await client.dio.post<dynamic>(
        '/vault/upload',
        queryParameters: {
          if (directory.isNotEmpty) 'path': directory,
          if (overwrite) 'overwrite': true,
        },
        data: formData,
        cancelToken: cancelToken,
        onSendProgress: (sent, total) =>
            onProgress?.call(sent, total > 0 ? total : totalSize),
        options: Options(
          sendTimeout: const Duration(minutes: 5),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      return _parseEnvelopeData<VaultEntry>(
        response,
        (raw) => VaultEntry.fromJson(raw as Map<String, dynamic>),
      );
    } on DioException catch (err) {
      throw _mapRawDioError(err, serverId: server.id);
    }
  }

  Future<VaultEntry> _uploadChunked({
    required Server server,
    required String directory,
    required File file,
    required String fileName,
    required int totalSize,
    required bool overwrite,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    final client = _clientFor(server);
    final session = await client.postJson<VaultUploadSession>(
      '/vault/uploads',
      body: {
        'directory': directory,
        'name': fileName,
        'size': totalSize,
        'overwrite': overwrite,
      },
      parseData: (raw) =>
          VaultUploadSession.fromJson(raw as Map<String, dynamic>),
    );

    final chunkSize =
        session.chunkSize > 0 ? session.chunkSize : AppConstants.singleUploadLimitBytes;
    var uploadedBytes = 0;

    try {
      for (var index = 0; index < session.chunkCount; index++) {
        if (cancelToken?.isCancelled == true) {
          await _cancelUploadQuietly(client, session.uploadId);
          throw const ApiException(errorKey: 'upload.session_cancelled');
        }
        final start = index * chunkSize;
        final end = (start + chunkSize > totalSize) ? totalSize : start + chunkSize;
        final length = end - start;
        final stream = file.openRead(start, end);

        await client.dio.put<dynamic>(
          '/vault/uploads/${Uri.encodeComponent(session.uploadId)}/parts/$index',
          data: stream,
          cancelToken: cancelToken,
          onSendProgress: (sent, _) {
            onProgress?.call(uploadedBytes + sent, totalSize);
          },
          options: Options(
            headers: {
              HttpHeaders.contentTypeHeader: 'application/octet-stream',
              HttpHeaders.contentLengthHeader: length,
            },
            sendTimeout: const Duration(minutes: 5),
            receiveTimeout: const Duration(minutes: 5),
          ),
        );
        uploadedBytes += length;
        onProgress?.call(uploadedBytes, totalSize);
      }

      return await client.postJson<VaultEntry>(
        '/vault/uploads/${Uri.encodeComponent(session.uploadId)}/complete',
        queryParameters: {
          if (overwrite) 'overwrite': true,
        },
        parseData: (raw) => VaultEntry.fromJson(raw as Map<String, dynamic>),
      );
    } on DioException catch (err) {
      await _cancelUploadQuietly(client, session.uploadId);
      throw _mapRawDioError(err, serverId: server.id);
    } catch (_) {
      await _cancelUploadQuietly(client, session.uploadId);
      rethrow;
    }
  }

  Future<void> _cancelUploadQuietly(
    ZdirApiClient client,
    String uploadId,
  ) async {
    try {
      await client.deleteJson<void>(
        '/vault/uploads/${Uri.encodeComponent(uploadId)}',
        parseData: (_) {},
      );
    } catch (_) {}
  }

  T _parseEnvelopeData<T>(
    Response<dynamic> response,
    T Function(dynamic raw) parse,
  ) {
    final raw = response.data;
    if (raw is! Map<String, dynamic>) {
      throw ApiException(
        errorKey: 'ui.errors.invalid_response',
        statusCode: response.statusCode,
      );
    }
    final code = (raw['code'] as num?)?.toInt();
    final msg = raw['msg'] as String? ?? '';
    if (code != 200) {
      throw ApiException(
        errorKey: msg.isNotEmpty ? msg : 'ui.errors.unknown',
        statusCode: response.statusCode,
      );
    }
    return parse(raw['data']);
  }

  ApiException _mapRawDioError(
    DioException err, {
    required int serverId,
  }) {
    final response = err.response;
    if (response != null) {
      final status = response.statusCode;
      if (status == 401) {
        _onUnauthorized?.call(serverId);
      }
      final retryHeader = response.headers.value('retry-after');
      final retryAfter =
          retryHeader != null ? int.tryParse(retryHeader.trim()) : null;
      final data = response.data;
      String? msg;
      if (data is Map<String, dynamic> && data['msg'] is String) {
        msg = data['msg'] as String;
      }
      if (msg != null && msg.isNotEmpty) {
        return ApiException(
          errorKey: msg,
          statusCode: status,
          retryAfterSeconds: retryAfter,
        );
      }
      return ApiException(
        errorKey: switch (status) {
          401 => 'auth.unauthenticated',
          403 => 'vault.locked',
          404 => 'files.not_found',
          409 => 'files.conflict',
          413 => 'files.too_large',
          429 => 'vault.rate_limited',
          _ => 'ui.errors.unknown',
        },
        statusCode: status,
        retryAfterSeconds: retryAfter,
      );
    }
    return switch (err.type) {
      DioExceptionType.badCertificate =>
        const ApiException(errorKey: 'ui.errors.tls'),
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        const ApiException(errorKey: 'ui.errors.timeout'),
      _ => const ApiException(errorKey: 'ui.errors.network'),
    };
  }

  /// Clears all local decrypted Vault temporary files.
  Future<void> clearDecryptedCache() => _vaultCache.clearAll();
}
