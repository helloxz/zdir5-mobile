import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/errors/preview_download_too_large_exception.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/file_operations_models.dart';
import '../../../shared/models/preview_models.dart';

/// Repository powering M4 native previews, text editing, temporary direct-link
/// media resolution, bounded 500 MiB LRU disk caching for images/PDFs/audio,
/// and streaming downloads to local temporary cache files.
class PreviewRepository {
  /// Maximum individual audio file size eligible for automatic background
  /// disk caching (50 MiB). Larger audio files stream online without caching.
  static const int maxAudioCacheBytes = 50 * 1024 * 1024;

  /// Default global disk quota for `zdir5_preview_cache/` (500 MiB).
  static const int defaultMaxPreviewCacheBytes = 500 * 1024 * 1024;

  PreviewRepository({
    required this._clientFactory,
    required this._secureStorage,
    this._onUnauthorized,
    Future<Directory> Function()? tempDirProvider,
    this.maxPreviewCacheBytes = defaultMaxPreviewCacheBytes,
  }) : _tempDirProvider = tempDirProvider ?? getTemporaryDirectory;

  final ZdirApiClientFactory _clientFactory;
  final SecureStorageService _secureStorage;
  final void Function(int serverId)? _onUnauthorized;
  final Future<Directory> Function() _tempDirProvider;
  final int maxPreviewCacheBytes;

  final Map<String, Future<File?>> _inFlightAudioCaches = {};
  Future<void>? _trimFuture;

  ZdirApiClient _clientFor(Server server) {
    return _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
      onUnauthorized: _onUnauthorized == null
          ? null
          : () => _onUnauthorized(server.id),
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
      throw _mapPlainDioError(error, serverId: server.id);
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
      throw _mapPlainDioError(error, serverId: server.id);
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

  /// Returns a valid local cached file for [entry] if already present in
  /// `zdir5_preview_cache/`, updating its modification time for LRU tracking.
  Future<File?> findCachedTempFile({
    required int serverId,
    required int storageId,
    required FileEntry entry,
  }) async {
    final target = await _previewCacheFile(
      serverId: serverId,
      storageId: storageId,
      entry: entry,
    );
    if (!await target.exists()) return null;
    try {
      final stat = await target.stat();
      if (entry.size == 0 || stat.size == entry.size) {
        await _touchFile(target);
        return target;
      }
    } catch (_) {}
    return null;
  }

  /// Downloads an eligible audio track (`0 < size <= 50 MiB`) into the local
  /// preview cache in the background without blocking live playback.
  ///
  /// Concurrent requests for the same track are deduplicated. Failures are
  /// swallowed silently so background caching never disrupts playback.
  Future<File?> cacheAudioInBackground({
    required Server server,
    required int storageId,
    required FileEntry entry,
  }) {
    if (entry.isDir ||
        entry.size <= 0 ||
        entry.size > maxAudioCacheBytes) {
      return Future.value(null);
    }

    final key =
        '${server.id}|$storageId|${entry.path}|${entry.size}|${entry.modifiedAtRaw}';
    final existing = _inFlightAudioCaches[key];
    if (existing != null) return existing;

    final future = () async {
      try {
        return await downloadToTempFile(
          server: server,
          storageId: storageId,
          entry: entry,
        );
      } catch (_) {
        return null;
      }
    }()
        .whenComplete(() {
      _inFlightAudioCaches.remove(key);
    });

    _inFlightAudioCaches[key] = future;
    return future;
  }

  /// Streams [entry] directly onto local temporary disk cache without loading
  /// the entire file into memory.
  ///
  /// Reuses an existing cached file when size matches the versioned filename,
  /// and enforces [maxPreviewCacheBytes] LRU eviction after new writes.
  ///
  /// When [maxBytes] is supplied, files known to exceed it are rejected before
  /// any network request and in-flight downloads are cancelled as soon as the
  /// received byte count or `Content-Length` exceeds the cap, throwing
  /// [PreviewDownloadTooLargeException].
  Future<File> downloadToTempFile({
    required Server server,
    required int storageId,
    required FileEntry entry,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
    int? maxBytes,
  }) async {
    final byteCap = (maxBytes != null && maxBytes > 0) ? maxBytes : null;
    if (byteCap != null && entry.size > byteCap) {
      throw PreviewDownloadTooLargeException(byteCap);
    }

    final cached = await findCachedTempFile(
      serverId: server.id,
      storageId: storageId,
      entry: entry,
    );
    if (cached != null) {
      if (byteCap != null) {
        final cachedSize = await cached.length();
        if (cachedSize > byteCap) {
          try {
            await cached.delete();
          } catch (_) {}
          throw PreviewDownloadTooLargeException(byteCap);
        }
      }
      return cached;
    }

    final target = await _previewCacheFile(
      serverId: server.id,
      storageId: storageId,
      entry: entry,
    );

    await target.parent.create(recursive: true);
    final tempPart = File('${target.path}.part');
    if (await tempPart.exists()) {
      await tempPart.delete();
    }

    final effectiveCancelToken = cancelToken ?? CancelToken();
    var exceededMaxBytes = false;
    final client = _clientFor(server);
    try {
      await client.dio.download(
        '/storages/$storageId/content',
        tempPart.path,
        queryParameters: {
          'path': entry.path,
          'disposition': 'attachment',
        },
        options: Options(
          headers: const {
            HttpHeaders.acceptHeader: '*/*',
          },
        ),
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
      );
      if (await target.exists()) {
        await target.delete();
      }
      final saved = await tempPart.rename(target.path);
      await _touchFile(saved);
      await trimPreviewCache(protectedPath: saved.path);
      return saved;
    } on DioException catch (error) {
      if (await tempPart.exists()) {
        try {
          await tempPart.delete();
        } catch (_) {}
      }
      if (exceededMaxBytes && byteCap != null) {
        throw PreviewDownloadTooLargeException(byteCap);
      }
      throw _mapPlainDioError(error, serverId: server.id);
    }
  }

  /// Enforces [maxPreviewCacheBytes] by evicting least-recently-used cached
  /// preview files (oldest `modified` timestamp first), skipping [protectedPath]
  /// and in-progress `.part` files.
  Future<void> trimPreviewCache({String? protectedPath}) async {
    if (_trimFuture != null) {
      await _trimFuture;
      return;
    }
    final completer = _runTrimPreviewCache(protectedPath: protectedPath);
    _trimFuture = completer;
    try {
      await completer;
    } finally {
      _trimFuture = null;
    }
  }

  Future<void> _runTrimPreviewCache({String? protectedPath}) async {
    if (maxPreviewCacheBytes <= 0) return;
    final base = await _tempDirProvider();
    final root = Directory(p.join(base.path, 'zdir5_preview_cache'));
    if (!await root.exists()) return;

    final files = <({File file, int size, DateTime modified})>[];
    var totalBytes = 0;

    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File || entity.path.endsWith('.part')) continue;
      try {
        final stat = await entity.stat();
        totalBytes += stat.size;
        files.add((file: entity, size: stat.size, modified: stat.modified));
      } catch (_) {}
    }

    if (totalBytes <= maxPreviewCacheBytes) return;

    files.sort((a, b) => a.modified.compareTo(b.modified));
    for (final item in files) {
      if (totalBytes <= maxPreviewCacheBytes) break;
      if (protectedPath != null && item.file.path == protectedPath) continue;
      try {
        await item.file.delete();
        totalBytes -= item.size;
      } catch (_) {}
    }
  }

  Future<void> _touchFile(File file) async {
    try {
      await file.setLastModified(DateTime.now());
    } catch (_) {
      // Touch errors are non-fatal on restricted filesystems.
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

  ApiException _mapPlainDioError(
    DioException error, {
    required int serverId,
  }) {
    final response = error.response;
    if (response != null) {
      final status = response.statusCode;
      final isUpstreamRedirect = ZdirApiClient.isCrossOriginRedirect(response);
      if (status == 401 && !isUpstreamRedirect) {
        _onUnauthorized?.call(serverId);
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
            : isUpstreamRedirect
                ? ZdirApiClient.upstreamFallbackKeyForStatus(status)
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
