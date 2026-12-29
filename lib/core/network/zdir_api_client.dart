import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../../shared/models/api_envelope.dart';
import '../auth/auth_strategy.dart';
import '../config/app_constants.dart';
import '../errors/api_exception.dart';
import '../storage/secure_storage_service.dart';

/// HTTP client wrapper for Zdir5 `/api/v1/*` endpoints.
///
/// Responsibilities:
/// - Applies [AuthStrategy] (session cookies + CSRF or reserved Bearer token)
/// - Sends the Zdir Mobile `User-Agent` on every request
/// - Enforces strict system TLS certificate validation for HTTPS
/// - Parses unified `{code, msg, data}` envelopes into typed models or [ApiException]
/// - Never logs credentials, cookies, passwords, or CSRF tokens
class ZdirApiClient {
  ZdirApiClient({
    required String baseUrl,
    required this.authStrategy,
    Dio? dio,
    HttpClientAdapter? httpClientAdapter,
    String userAgent = AppConstants.fallbackUserAgent,
    this._onUnauthorized,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: _apiBaseUrl(baseUrl),
               connectTimeout: AppConstants.connectTimeout,
               sendTimeout: AppConstants.sendTimeout,
               receiveTimeout: AppConstants.receiveTimeout,
               headers: {
                 HttpHeaders.acceptHeader: 'application/json',
                 HttpHeaders.userAgentHeader: userAgent,
               },
               responseType: ResponseType.json,
             ),
           ) {
    if (dio == null) {
      _dio.httpClientAdapter =
          httpClientAdapter ?? createDefaultHttpClientAdapter(userAgent);
    }
    _dio.options.headers.putIfAbsent(
      HttpHeaders.userAgentHeader,
      () => userAgent,
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          await authStrategy.applyAuth(options);
          handler.next(options);
        },
        onResponse: (response, handler) async {
          await authStrategy.handleResponse(response);
          handler.next(response);
        },
        onError: (error, handler) async {
          if (error.response != null) {
            await authStrategy.handleResponse(error.response!);
          }
          handler.next(error);
        },
      ),
    );
  }

  final Dio _dio;
  final AuthStrategy authStrategy;
  final void Function()? _onUnauthorized;

  /// Builds the default [IOHttpClientAdapter] with [HttpClient.userAgent]
  /// pinned to [userAgent].
  ///
  /// Dart's `dart:io` `HttpClient` pre-populates `User-Agent` from
  /// `HttpClient.userAgent` when constructing a redirected request and only
  /// copies headers that are still absent. Leaving `HttpClient.userAgent` at
  /// its default (`Dart/3.x (dart:io)`) causes 302 redirects (such as 115
  /// storage temporary CDN links) to drop the custom `ZdirMobile/...` header
  /// and fail upstream UA validation with HTTP 403.
  static IOHttpClientAdapter createDefaultHttpClientAdapter(String userAgent) {
    return IOHttpClientAdapter(
      createHttpClient: () => HttpClient()
        ..idleTimeout = const Duration(seconds: 3)
        ..userAgent = userAgent,
    );
  }

  /// Returns whether [response] followed redirects onto an origin different
  /// from the original Zdir5 request URI (for example, S3 or 115 CDN).
  static bool isCrossOriginRedirect(Response<dynamic> response) {
    if (response.redirects.isEmpty) return false;
    final origin = response.requestOptions.uri;
    var current = origin;
    for (final redirect in response.redirects) {
      current = current.resolveUri(redirect.location);
    }
    return current.scheme.toLowerCase() != origin.scheme.toLowerCase() ||
        current.host.toLowerCase() != origin.host.toLowerCase() ||
        current.port != origin.port;
  }

  /// Exposed for specialized upload/download streaming in later milestones.
  Dio get dio => _dio;

  static String _apiBaseUrl(String baseUrl) {
    var clean = baseUrl.trim();
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    return '$clean${AppConstants.apiV1Prefix}';
  }

  /// Sends a `GET` request and decodes the Zdir5 `{code, msg, data}` envelope.
  ///
  /// Pass [options] to override per-request timeouts or headers without
  /// affecting the client-wide defaults.
  Future<T> getJson<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
    Options? options,
    required T Function(dynamic raw) parseData,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
        options: options,
      );
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
    return _decodeEnvelope(response, parseData);
  }

  /// Sends a `POST` request with optional JSON [body] and decodes the envelope.
  Future<T> postJson<T>(
    String path, {
    Object? body,
    Map<String, dynamic>? queryParameters,
    required T Function(dynamic raw) parseData,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        path,
        data: body,
        queryParameters: queryParameters,
      );
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
    return _decodeEnvelope(response, parseData);
  }

  /// Sends a `PATCH` request with optional JSON [body] and decodes the envelope.
  Future<T> patchJson<T>(
    String path, {
    Object? body,
    required T Function(dynamic raw) parseData,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.patch<dynamic>(path, data: body);
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
    return _decodeEnvelope(response, parseData);
  }

  /// Sends a `PUT` request with optional JSON [body] and decodes the envelope.
  Future<T> putJson<T>(
    String path, {
    Object? body,
    Map<String, dynamic>? queryParameters,
    required T Function(dynamic raw) parseData,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.put<dynamic>(
        path,
        data: body,
        queryParameters: queryParameters,
      );
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
    return _decodeEnvelope(response, parseData);
  }

  /// Sends a `DELETE` request and decodes the envelope.
  Future<T> deleteJson<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    required T Function(dynamic raw) parseData,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.delete<dynamic>(
        path,
        queryParameters: queryParameters,
      );
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
    return _decodeEnvelope(response, parseData);
  }

  T _decodeEnvelope<T>(
    Response<dynamic> response,
    T Function(dynamic raw) parseData,
  ) {
    final raw = response.data;
    if (raw is! Map<String, dynamic>) {
      throw ApiException(
        errorKey: 'ui.errors.invalid_response',
        statusCode: response.statusCode,
      );
    }
    try {
      final envelope = ApiEnvelope<T>.fromJson(raw, parseData);
      if (envelope.code != 200) {
        throw ApiException(
          errorKey: envelope.msg.isNotEmpty ? envelope.msg : 'ui.errors.unknown',
          statusCode: response.statusCode,
        );
      }
      return envelope.data;
    } on FormatException {
      throw ApiException(
        errorKey: 'ui.errors.invalid_response',
        statusCode: response.statusCode,
      );
    }
  }

  ApiException _mapDioError(DioException error) {
    if (CancelToken.isCancel(error)) {
      return const ApiException(errorKey: 'ui.errors.aborted');
    }
    final response = error.response;
    if (response != null) {
      final status = response.statusCode;
      final retryAfter = _parseRetryAfter(response.headers);
      final raw = response.data;
      String? msgKey;
      if (raw is Map<String, dynamic> && raw['msg'] is String) {
        msgKey = raw['msg'] as String;
      }

      final isUpstreamRedirect = isCrossOriginRedirect(response);
      if (status == 401 && !isUpstreamRedirect) {
        _onUnauthorized?.call();
      }

      return ApiException(
        errorKey: (msgKey != null && msgKey.isNotEmpty)
            ? msgKey
            : isUpstreamRedirect
                ? upstreamFallbackKeyForStatus(status)
                : _fallbackKeyForStatus(status),
        statusCode: status,
        retryAfterSeconds: retryAfter,
      );
    }

    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        const ApiException(errorKey: 'ui.errors.timeout'),
      DioExceptionType.badCertificate =>
        const ApiException(errorKey: 'ui.errors.tls'),
      DioExceptionType.connectionError =>
        const ApiException(errorKey: 'ui.errors.network'),
      _ => const ApiException(errorKey: 'ui.errors.network'),
    };
  }

  static int? _parseRetryAfter(Headers headers) {
    final raw = headers.value('retry-after');
    if (raw == null) return null;
    return int.tryParse(raw.trim());
  }

  /// Maps an HTTP status code from a cross-origin redirected upstream/CDN
  /// response (without a Zdir5 JSON envelope) to a localized error key so
  /// upstream 401/403 errors are not misreported as Zdir5 account permission
  /// failures.
  static String upstreamFallbackKeyForStatus(int? status) {
    return switch (status) {
      404 => 'files.not_found',
      429 => 'storage.remote_rate_limited',
      401 || 403 => 'storage.remote_upstream_error',
      _ => (status != null && status >= 500)
          ? 'storage.remote_upstream_error'
          : 'ui.errors.unknown',
    };
  }

  static String _fallbackKeyForStatus(int? status) {
    return switch (status) {
      401 => 'auth.unauthenticated',
      403 => 'auth.scope_forbidden',
      404 => 'http.not_found',
      413 => 'files.too_large',
      428 => 'system.not_initialized',
      429 => 'auth.rate_limited',
      _ => 'ui.errors.unknown',
    };
  }
}

/// Factory that creates isolated [ZdirApiClient] instances per server ID while
/// sharing a single underlying [IOHttpClientAdapter] for TCP/TLS keep-alive
/// connection pooling.
///
/// The shared adapter holds no cookies or auth headers (credentials are
/// attached per request by [AuthStrategy]) and strictly enforces system TLS
/// certificate validation.
class ZdirApiClientFactory {
  ZdirApiClientFactory(
    this._secureStorage, {
    HttpClientAdapter? httpClientAdapter,
    this.userAgent = AppConstants.fallbackUserAgent,
  }) : _sharedAdapter =
           httpClientAdapter ??
           ZdirApiClient.createDefaultHttpClientAdapter(userAgent);

  final SecureStorageService _secureStorage;
  final HttpClientAdapter _sharedAdapter;

  /// Custom `User-Agent` applied to every client created by this factory.
  final String userAgent;

  /// Creates an unauthenticated client for testing connectivity to [baseUrl].
  ZdirApiClient createProbeClient(String baseUrl) {
    return ZdirApiClient(
      baseUrl: baseUrl,
      authStrategy: const NoOpAuthStrategy(),
      httpClientAdapter: _sharedAdapter,
      userAgent: userAgent,
    );
  }

  /// Creates a session-authenticated client bound to [serverId] and [baseUrl].
  ZdirApiClient createSessionClient({
    required int serverId,
    required String baseUrl,
    void Function()? onUnauthorized,
  }) {
    return ZdirApiClient(
      baseUrl: baseUrl,
      authStrategy: SessionCookieAuthStrategy(
        serverId: serverId,
        secureStorage: _secureStorage,
      ),
      httpClientAdapter: _sharedAdapter,
      userAgent: userAgent,
      onUnauthorized: onUnauthorized,
    );
  }

  /// Closes the shared underlying HTTP connection pool.
  void close({bool force = false}) {
    _sharedAdapter.close(force: force);
  }
}
