import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/file_operations_models.dart';
import '../../../shared/models/preview_models.dart';

/// Repository powering M4 native previews, text editing, temporary direct-link
/// media resolution, and streaming downloads to local temporary cache files.
class PreviewRepository {
  PreviewRepository({
    required this._clientFactory,
    required this._secureStorage,
    this._onUnauthorized,
    Future<Directory> Function()? tempDirProvider,
  }) : _tempDirProvider = tempDirProvider ?? getTemporaryDirectory;

  final ZdirApiClientFactory _clientFactory;
  final SecureStorageService _secureStorage;
  final void Function()? _onUnauthorized;
  final Future<Directory> Function() _tempDirProvider;

  ZdirApiClient _clientFor(Server server) {
    return _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
      onUnauthorized: _onUnauthorized,
    );
  }

  /// Fetches UTF-8 text content (≤ 100 KiB) and its strong `ETag` header.
  Future<TextPreviewPayload> fetchText({
    required Server server,
    required int storageId,
    required String path,
  }) async {
    final client = _clientFor(server);
    try {
      final response = await client.dio.get<String>(
        '/storages/$storageId/text',
        queryParameters: {'path': path},
        options: Options(
          responseType: ResponseType.plain,
          headers: const {
            HttpHeaders.acceptHeader: 'text/plain, application/json',
          },
        ),
      );
      return TextPreviewPayload(
        content: response.data ?? '',
        etag: response.headers.value(HttpHeaders.etagHeader) ?? '',
      );
    } on DioException catch (error) {
      throw _mapPlainDioError(error);
    }
  }

  /// Saves edited UTF-8 text with `If-Match` optimistic concurrency.
  ///
  /// Pass `ifMatch: '*'` only after the user explicitly confirms force overwrite
  /// following a `409 (files.edit_conflict)` error.
  Future<TextSaveResult> saveText({
    required Server server,
    required int storageId,
    required String path,
    required String content,
    required String ifMatch,
  }) async {
    final client = _clientFor(server);
    try {
      final response = await client.dio.put<dynamic>(
        '/storages/$storageId/text',
        queryParameters: {'path': path},
        data: content,
        options: Options(
          headers: {
            HttpHeaders.acceptHeader: 'application/json',
            HttpHeaders.contentTypeHeader: 'text/plain; charset=utf-8',
            HttpHeaders.ifMatchHeader: ifMatch,
          },
          responseType: ResponseType.json,
        ),
      );

      final raw = response.data;
      if (raw is! Map<String, dynamic> || raw['data'] is! Map<String, dynamic>) {
        throw ApiException(
          errorKey: 'ui.errors.invalid_response',
          statusCode: response.statusCode,
        );
      }

      return TextSaveResult(
        entry: FileEntry.fromJson(raw['data'] as Map<String, dynamic>),
        etag: response.headers.value(HttpHeaders.etagHeader) ?? '',
      );
    } on DioException catch (error) {
      throw _mapPlainDioError(error);
    }
  }

  /// Resolves a playback URL for native audio/video players.
  ///
  /// Prefers Zdir5's 24-hour cookie-free `/file-links` endpoint to avoid
  /// platform player cookie incompatibilities; falls back to authenticated
  /// `/content` streaming if temporary link creation is unavailable.
  Future<ResolvedMediaSource> resolveMediaSource({
    required Server server,
    required int storageId,
    required FileEntry entry,
  }) async {
    final client = _clientFor(server);
    try {
      final link = await client.postJson<FileLinkResult>(
        '/storages/$storageId/file-links',
        body: {'path': entry.path},
        parseData: (raw) =>
            FileLinkResult.fromJson(raw as Map<String, dynamic>),
      );
      if (link.url.isNotEmpty) {
        return ResolvedMediaSource(url: link.url);
      }
    } catch (_) {
      // Fallback below if server has file-links disabled or unreachable.
    }

    final cookie = await _secureStorage.readSessionCookie(server.id);
    var base = server.baseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final uri = Uri.parse('$base${AppConstants.apiV1Prefix}/storages/$storageId/content')
        .replace(
      queryParameters: {
        'path': entry.path,
        'disposition': 'inline',
      },
    );
    return ResolvedMediaSource(
      url: uri.toString(),
      headers: {
        if (cookie != null && cookie.isNotEmpty)
          HttpHeaders.cookieHeader: '${AppConstants.sessionCookieName}=$cookie',
      },
    );
  }

  /// Streams [entry] directly onto local temporary disk cache without loading
  /// the entire file into memory.
  ///
  /// Reuses an existing cached file when size matches the versioned filename.
  Future<File> downloadToTempFile({
    required Server server,
    required int storageId,
    required FileEntry entry,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final target = await _previewCacheFile(
      serverId: server.id,
      storageId: storageId,
      entry: entry,
    );

    if (await target.exists()) {
      final stat = await target.stat();
      if (entry.size == 0 || stat.size == entry.size) {
        return target;
      }
    }

    await target.parent.create(recursive: true);
    final tempPart = File('${target.path}.part');
    if (await tempPart.exists()) {
      await tempPart.delete();
    }

    final client = _clientFor(server);
    try {
      await client.dio.download(
        '/storages/$storageId/content',
        tempPart.path,
        queryParameters: {
          'path': entry.path,
          'disposition': 'attachment',
        },
        cancelToken: cancelToken,
        onReceiveProgress: onProgress,
      );
      if (await target.exists()) {
        await target.delete();
      }
      return await tempPart.rename(target.path);
    } on DioException catch (error) {
      if (await tempPart.exists()) {
        try {
          await tempPart.delete();
        } catch (_) {}
      }
      throw _mapPlainDioError(error);
    }
  }

  /// Computes total bytes currently used by temporary preview files.
  Future<int> calculateTempCacheBytes() async {
    final base = await _tempDirProvider();
    final root = Directory(p.join(base.path, 'zdir5_preview_cache'));
    if (!await root.exists()) return 0;
    var total = 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  /// Clears all temporary preview files from disk.
  Future<void> clearTempCache() async {
    final base = await _tempDirProvider();
    final root = Directory(p.join(base.path, 'zdir5_preview_cache'));
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  }

  Future<File> _previewCacheFile({
    required int serverId,
    required int storageId,
    required FileEntry entry,
  }) async {
    final base = await _tempDirProvider();
    final hash = _versionHash(
      '$serverId|$storageId|${entry.path}|${entry.size}|${entry.modifiedAtRaw}',
    );
    final sanitizedName = entry.name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
    return File(
      p.join(
        base.path,
        'zdir5_preview_cache',
        's_$serverId',
        '${hash}_$sanitizedName',
      ),
    );
  }

  static String _versionHash(String raw) {
    var hash = 0xcbf29ce484222325;
    for (final unit in raw.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  ApiException _mapPlainDioError(DioException error) {
    final response = error.response;
    if (response != null) {
      final status = response.statusCode;
      if (status == 401) {
        _onUnauthorized?.call();
      }
      String? msgKey;
      final raw = response.data;
      if (raw is Map<String, dynamic> && raw['msg'] is String) {
        msgKey = raw['msg'] as String;
      } else if (raw is String && raw.trim().startsWith('{')) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic> && decoded['msg'] is String) {
            msgKey = decoded['msg'] as String;
          }
        } catch (_) {}
      }
      return ApiException(
        errorKey: (msgKey != null && msgKey.isNotEmpty)
            ? msgKey
            : switch (status) {
                401 => 'auth.unauthenticated',
                403 => 'auth.scope_forbidden',
                404 => 'files.not_found',
                409 => 'files.edit_conflict',
                413 => 'files.edit_too_large',
                415 => 'files.preview_unsupported',
                _ => 'ui.errors.unknown',
              },
        statusCode: status,
      );
    }

    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        const ApiException(errorKey: 'ui.errors.timeout'),
      DioExceptionType.badCertificate =>
        const ApiException(errorKey: 'ui.errors.tls'),
      _ => const ApiException(errorKey: 'ui.errors.network'),
    };
  }
}
