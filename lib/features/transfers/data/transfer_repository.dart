import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/transfer_models.dart';

/// Low-level streaming upload and download repository for Zdir5.
///
/// Strictly streams file data from/to disk without loading entire files into RAM.
/// S3 direct presigned PUT requests use a clean cross-origin [Dio] client that
/// never transmits Zdir5 session cookies or CSRF tokens.
class TransferRepository {
  TransferRepository({
    required this._clientFactory,
    this._onUnauthorized,
    Dio? directUploadDio,
    Future<Directory> Function()? downloadsDirProvider,
  })  : _directDio = directUploadDio ??
            Dio(
              BaseOptions(
                connectTimeout: AppConstants.connectTimeout,
                receiveTimeout: const Duration(minutes: 5),
                sendTimeout: const Duration(minutes: 15),
              ),
            ),
        _downloadsDirProvider =
            downloadsDirProvider ?? getApplicationDocumentsDirectory;

  final ZdirApiClientFactory _clientFactory;
  final void Function(int serverId)? _onUnauthorized;
  final Dio _directDio;
  final Future<Directory> Function() _downloadsDirProvider;

  ZdirApiClient _clientFor(Server server) {
    return _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
      onUnauthorized: _onUnauthorized == null
          ? null
          : () => _onUnauthorized(server.id),
    );
  }

  /// Resolves a unique persistent download file path under the app documents
  /// directory scoped by [server].
  ///
  /// Avoids colliding with existing completed files, active `.part` staging
  /// files, and paths already claimed in [reservedPaths] by other queued or
  /// in-flight download tasks.
  Future<String> allocateDownloadPath({
    required Server server,
    required String fileName,
    Set<String> reservedPaths = const {},
  }) async {
    final base = await _downloadsDirProvider();
    final safeServer = server.name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
    final safeFile = _sanitizeDownloadFileName(fileName);
    final dir = Directory(
      p.join(base.path, 'Zdir5Downloads', 's_${server.id}_$safeServer'),
    );
    await dir.create(recursive: true);

    Future<bool> isOccupied(File candidate) async {
      if (reservedPaths.contains(candidate.path)) return true;
      if (await candidate.exists()) return true;
      if (await File('${candidate.path}.part').exists()) return true;
      return false;
    }

    var candidate = File(p.join(dir.path, safeFile));
    if (!await isOccupied(candidate)) return candidate.path;

    final ext = p.extension(safeFile);
    final stem = p.basenameWithoutExtension(safeFile);
    var counter = 1;
    while (await isOccupied(candidate)) {
      candidate = File(p.join(dir.path, '$stem ($counter)$ext'));
      counter++;
    }
    return candidate.path;
  }

  static String _sanitizeDownloadFileName(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1F]'), '_');
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return 'download';
    }
    return cleaned;
  }

  /// Uploads a small file (≤ 5 MiB) via multipart `POST /storages/{id}/upload`.
  Future<FileEntry> uploadSingleFile({
    required Server server,
    required int storageId,
    required String directory,
    required String localPath,
    required String fileName,
    required bool overwrite,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    final client = _clientFor(server);
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(localPath, filename: fileName),
    });

    try {
      final response = await client.dio.post<dynamic>(
        '/storages/$storageId/upload',
        queryParameters: {
          if (directory.isNotEmpty) 'path': directory,
          if (overwrite) 'overwrite': true,
        },
        data: form,
        cancelToken: cancelToken,
        onSendProgress: onProgress,
        options: Options(
          sendTimeout: const Duration(minutes: 10),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      return _decodeEntryEnvelope(response);
    } on DioException catch (err) {
      throw _mapDioError(err, serverId: server.id);
    }
  }

  /// Creates a resumable 5 MiB chunked upload session (`POST /uploads`).
  Future<RemoteUploadSession> createChunkedUpload({
    required Server server,
    required int storageId,
    required String directory,
    required String fileName,
    required int size,
    required bool overwrite,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/uploads',
      body: {
        'directory': directory,
        'name': fileName,
        'size': size,
        'overwrite': overwrite,
      },
      parseData: (raw) =>
          RemoteUploadSession.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Queries an active chunked upload session (`GET /uploads/{uploadID}`).
  Future<RemoteUploadSession> getChunkedUpload({
    required Server server,
    required int storageId,
    required String uploadId,
  }) async {
    final client = _clientFor(server);
    return client.getJson(
      '/storages/$storageId/uploads/$uploadId',
      parseData: (raw) =>
          RemoteUploadSession.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Streams a single chunk slice `[startOffset, startOffset + length)` from
  /// [localPath] to `PUT /uploads/{uploadID}/parts/{index}`.
  Future<RemoteUploadSession> uploadChunkPart({
    required Server server,
    required int storageId,
    required String uploadId,
    required int partIndex,
    required String localPath,
    required int startOffset,
    required int length,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    final client = _clientFor(server);
    final file = File(localPath);
    final stream = file.openRead(startOffset, startOffset + length);

    try {
      final response = await client.dio.put<dynamic>(
        '/storages/$storageId/uploads/$uploadId/parts/$partIndex',
        data: stream,
        cancelToken: cancelToken,
        onSendProgress: onProgress,
        options: Options(
          headers: {
            HttpHeaders.contentTypeHeader: 'application/octet-stream',
            HttpHeaders.contentLengthHeader: length,
          },
          sendTimeout: const Duration(minutes: 10),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      final raw = response.data;
      if (raw is Map<String, dynamic> && raw['data'] is Map<String, dynamic>) {
        return RemoteUploadSession.fromJson(
          raw['data'] as Map<String, dynamic>,
        );
      }
      throw ApiException(
        errorKey: 'ui.errors.invalid_response',
        statusCode: response.statusCode,
      );
    } on DioException catch (err) {
      throw _mapDioError(err, serverId: server.id);
    }
  }

  /// Finalizes a chunked upload session (`POST /uploads/{uploadID}/complete`).
  Future<FileEntry> completeChunkedUpload({
    required Server server,
    required int storageId,
    required String uploadId,
    required bool overwrite,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/uploads/$uploadId/complete',
      queryParameters: overwrite ? const {'overwrite': true} : null,
      parseData: (raw) => FileEntry.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Cancels an unfinished chunked upload session on the server.
  Future<void> cancelChunkedUpload({
    required Server server,
    required int storageId,
    required String uploadId,
  }) async {
    final client = _clientFor(server);
    try {
      await client.deleteJson<void>(
        '/storages/$storageId/uploads/$uploadId',
        parseData: (_) {},
      );
    } catch (_) {
      // Best-effort remote cleanup.
    }
  }

  /// Creates an S3 presigned direct upload session (`POST /direct-uploads`).
  Future<RemoteDirectUploadSession> createDirectUpload({
    required Server server,
    required int storageId,
    required String directory,
    required String fileName,
    required int size,
    required bool overwrite,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/direct-uploads',
      body: {
        'directory': directory,
        'name': fileName,
        'size': size,
        'overwrite': overwrite,
      },
      parseData: (raw) =>
          RemoteDirectUploadSession.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Streams [localPath] directly to S3's presigned URL without Zdir cookies/CSRF.
  Future<void> uploadDirectPut({
    required RemoteDirectUploadSession session,
    required String localPath,
    required int fileSize,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    final stream = File(localPath).openRead();
    final headers = Map<String, dynamic>.from(session.headers)
      ..[HttpHeaders.contentLengthHeader] = fileSize;

    try {
      final response = await _directDio.request<void>(
        session.uploadUrl,
        data: stream,
        cancelToken: cancelToken,
        onSendProgress: onProgress,
        options: Options(
          method: session.uploadMethod,
          headers: headers,
          responseType: ResponseType.plain,
        ),
      );
      final code = response.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        throw ApiException(
          errorKey: 'files.direct_upload_failed',
          statusCode: code,
        );
      }
    } on DioException catch (err) {
      if (CancelToken.isCancel(err)) rethrow;
      throw ApiException(
        errorKey: 'files.direct_upload_failed',
        statusCode: err.response?.statusCode,
      );
    }
  }

  /// Finalizes an S3 direct upload (`POST /direct-uploads/{uploadID}/complete`).
  Future<FileEntry> completeDirectUpload({
    required Server server,
    required int storageId,
    required String uploadId,
    required bool overwrite,
  }) async {
    final client = _clientFor(server);
    return client.postJson(
      '/storages/$storageId/direct-uploads/$uploadId/complete',
      queryParameters: overwrite ? const {'overwrite': true} : null,
      parseData: (raw) => FileEntry.fromJson(raw as Map<String, dynamic>),
    );
  }

  /// Cancels an unfinished S3 direct upload session on the server.
  Future<void> cancelDirectUpload({
    required Server server,
    required int storageId,
    required String uploadId,
  }) async {
    final client = _clientFor(server);
    try {
      await client.deleteJson<void>(
        '/storages/$storageId/direct-uploads/$uploadId',
        parseData: (_) {},
      );
    } catch (_) {}
  }

  /// Streams a remote file to [localPath] using a `.part` staging file and
  /// HTTP `Range` resumption when partial bytes already exist on disk.
  Future<File> downloadFileResumable({
    required Server server,
    required int storageId,
    required String remotePath,
    required String localPath,
    required int expectedTotalBytes,
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  }) async {
    final target = File(localPath);
    await target.parent.create(recursive: true);
    final partFile = File('$localPath.part');

    var existingBytes = 0;
    if (await partFile.exists()) {
      existingBytes = await partFile.length();
      if (expectedTotalBytes > 0 && existingBytes > expectedTotalBytes) {
        await partFile.delete();
        existingBytes = 0;
      }
    }

    final client = _clientFor(server);
    try {
      final response = await client.dio.get<ResponseBody>(
        '/storages/$storageId/content',
        queryParameters: {
          'path': remotePath,
          'disposition': 'attachment',
        },
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(minutes: 15),
          headers: {
            HttpHeaders.acceptHeader: '*/*',
            if (existingBytes > 0)
              HttpHeaders.rangeHeader: 'bytes=$existingBytes-',
          },
          validateStatus: (status) => status == 200 || status == 206,
        ),
      );

      final isPartial = response.statusCode == 206 && existingBytes > 0;
      var written = isPartial ? existingBytes : 0;
      final contentLength = int.tryParse(
            response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
          ) ??
          0;
      final totalBytes = expectedTotalBytes > 0
          ? expectedTotalBytes
          : (isPartial ? existingBytes + contentLength : contentLength);

      final sink = partFile.openWrite(
        mode: isPartial ? FileMode.append : FileMode.writeOnly,
      );
      final body = response.data;
      if (body == null) {
        await sink.close();
        throw const ApiException(errorKey: 'ui.errors.invalid_response');
      }

      try {
        await for (final chunk in body.stream) {
          if (cancelToken?.isCancelled == true) {
            throw DioException.requestCancelled(
              requestOptions: response.requestOptions,
              reason: 'cancelled',
            );
          }
          sink.add(chunk);
          written += chunk.length;
          onProgress?.call(written, totalBytes);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (await target.exists()) {
        await target.delete();
      }
      return await partFile.rename(target.path);
    } on DioException catch (err) {
      if (CancelToken.isCancel(err)) rethrow;
      throw _mapDioError(err, serverId: server.id);
    }
  }

  FileEntry _decodeEntryEnvelope(Response<dynamic> response) {
    final raw = response.data;
    if (raw is Map<String, dynamic> && raw['data'] is Map<String, dynamic>) {
      return FileEntry.fromJson(raw['data'] as Map<String, dynamic>);
    }
    throw ApiException(
      errorKey: 'ui.errors.invalid_response',
      statusCode: response.statusCode,
    );
  }

  ApiException _mapDioError(
    DioException error, {
    required int serverId,
  }) {
    if (CancelToken.isCancel(error)) {
      return const ApiException(errorKey: 'ui.errors.aborted');
    }
    final response = error.response;
    if (response != null) {
      final status = response.statusCode;
      final isUpstreamRedirect = ZdirApiClient.isCrossOriginRedirect(response);
      if (status == 401 && !isUpstreamRedirect) {
        _onUnauthorized?.call(serverId);
      }
      final raw = response.data;
      String? msgKey;
      if (raw is Map<String, dynamic> && raw['msg'] is String) {
        msgKey = raw['msg'] as String;
      }
      return ApiException(
        errorKey: (msgKey != null && msgKey.isNotEmpty)
            ? msgKey
            : isUpstreamRedirect
                ? ZdirApiClient.upstreamFallbackKeyForStatus(status)
                : switch (status) {
                    401 => 'auth.unauthenticated',
                    403 => 'auth.scope_forbidden',
                    409 => 'files.already_exists',
                    413 => 'files.too_large',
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
