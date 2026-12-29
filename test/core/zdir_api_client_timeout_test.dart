import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/config/app_constants.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/errors/api_exception.dart';
import 'package:zdir5_mobile/core/l10n/backend_error_mapper.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/auth/data/auth_repository.dart';
import 'package:zdir5_mobile/features/files/data/files_repository.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';

class _EmptySecureStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter({this.respond});

  final Future<ResponseBody> Function(RequestOptions options)? respond;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final handler = respond;
    if (handler != null) return handler(options);
    return _jsonBody('{"code":200,"msg":"","data":{}}');
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(String body) {
  return ResponseBody.fromString(
    body,
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  final server = Server(
    id: 1,
    name: 'NAS',
    baseUrl: 'http://192.168.1.10:8060',
    createdAt: DateTime(2026, 12, 27),
  );

  FilesRepository filesRepo(_CapturingAdapter adapter) {
    final secureStorage = SecureStorageService(_EmptySecureStore());
    return FilesRepository(
      clientFactory: ZdirApiClientFactory(
        secureStorage,
        httpClientAdapter: adapter,
      ),
    );
  }

  test('default JSON API requests use 10s connect, 30s send, 30s receive',
      () async {
    final adapter = _CapturingAdapter(
      respond: (_) async => _jsonBody(
        '{"code":200,"msg":"","data":{"entries":[],"total":0}}',
      ),
    );
    final repo = filesRepo(adapter);

    final result = await repo.listEntries(server: server, storageId: 1);
    expect(result.entries, isEmpty);
    expect(adapter.requests, hasLength(1));
    final options = adapter.requests.single;
    expect(options.connectTimeout, const Duration(seconds: 10));
    expect(options.sendTimeout, const Duration(seconds: 30));
    expect(options.receiveTimeout, const Duration(seconds: 30));
    expect(AppConstants.connectTimeout, const Duration(seconds: 10));
    expect(AppConstants.sendTimeout, const Duration(seconds: 30));
    expect(AppConstants.receiveTimeout, const Duration(seconds: 30));
  });

  test('probe requests use 5s connect and 10s receive timeouts', () async {
    final adapter = _CapturingAdapter(
      respond: (_) async => _jsonBody(
        '{"code":200,"msg":"","data":'
        '{"initialized":true,"authenticated":false}}',
      ),
    );
    final secureStorage = SecureStorageService(_EmptySecureStore());
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = AuthRepository(
      clientFactory: ZdirApiClientFactory(
        secureStorage,
        httpClientAdapter: adapter,
      ),
      database: db,
      secureStorage: secureStorage,
    );

    final session = await repo.probeServer(server.baseUrl);
    expect(session.initialized, isTrue);
    expect(adapter.requests, hasLength(1));
    final options = adapter.requests.single;
    expect(options.path, '/auth/session');
    expect(options.connectTimeout, const Duration(seconds: 5));
    expect(options.receiveTimeout, const Duration(seconds: 10));
  });

  test('recursive search uses a 60s receive timeout and can be cancelled',
      () async {
    final started = Completer<void>();
    final adapter = _CapturingAdapter(
      respond: (_) {
        if (!started.isCompleted) started.complete();
        return Completer<ResponseBody>().future;
      },
    );
    final repo = filesRepo(adapter);
    final cancelToken = CancelToken();

    final future = repo.searchEntries(
      server: server,
      storageId: 1,
      query: 'report',
      cancelToken: cancelToken,
    );
    await started.future;
    expect(adapter.requests, hasLength(1));
    expect(
      adapter.requests.single.receiveTimeout,
      const Duration(seconds: 60),
    );
    expect(
      adapter.requests.single.connectTimeout,
      const Duration(seconds: 10),
    );

    cancelToken.cancel('superseded');
    await expectLater(
      future,
      throwsA(
        isA<ApiException>().having(
          (err) => err.errorKey,
          'errorKey',
          'ui.errors.aborted',
        ),
      ),
    );
  });

  test('thumbnail requests use 10s connect and 15s receive timeouts',
      () async {
    final adapter = _CapturingAdapter(
      respond: (_) async => ResponseBody.fromBytes(
        const [0xFF, 0xD8, 0xFF],
        200,
        headers: {
          Headers.contentTypeHeader: ['image/jpeg'],
        },
      ),
    );
    final repo = filesRepo(adapter);
    final entry = FileEntry(
      name: 'photo.jpg',
      path: 'photos/photo.jpg',
      isDir: false,
      size: 1024,
      modifiedAt: DateTime(2026, 12, 27),
      modifiedAtRaw: '2026-12-27T00:00:00Z',
    );

    final bytes = await repo.fetchThumbnailBytes(
      server: server,
      storageId: 1,
      entry: entry,
    );
    expect(bytes, isNotNull);
    expect(adapter.requests, hasLength(1));
    final options = adapter.requests.single;
    expect(options.connectTimeout, const Duration(seconds: 10));
    expect(options.receiveTimeout, const Duration(seconds: 15));
    expect(options.queryParameters['size'], ThumbnailSize.large.pixels);

    final mediumBytes = await repo.fetchThumbnailBytes(
      server: server,
      storageId: 1,
      entry: entry,
      thumbnailSize: ThumbnailSize.medium,
    );
    expect(mediumBytes, isNotNull);
    expect(adapter.requests, hasLength(2));
    expect(adapter.requests.last.queryParameters['size'], 256);
  });

  test('aborted error key has localized translations', () {
    expect(
      BackendErrorMapper.translate('ui.errors.aborted', const Locale('zh')),
      '操作已取消。',
    );
    expect(
      BackendErrorMapper.translate('ui.errors.aborted', const Locale('en')),
      'Operation cancelled.',
    );
  });
}
