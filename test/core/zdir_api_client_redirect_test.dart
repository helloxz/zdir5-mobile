import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/auth/auth_strategy.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/errors/api_exception.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/preview/data/preview_repository.dart';
import 'package:zdir5_mobile/features/transfers/data/transfer_repository.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';

class _MemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> _values = {};

  @override
  Future<void> delete(String key) async => _values.remove(key);

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;
}

void main() {
  const customUserAgent = 'ZdirMobile/1.2.3 (ios)';
  const sampleImageBytes = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

  late Directory tempDir;
  late SecureStorageService secureStorage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zdir5_redirect_ua_');
    secureStorage = SecureStorageService(_MemorySecureStore());
    await secureStorage.writeSessionCookie(1, 'session-secret');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  FileEntry sampleEntry() => FileEntry(
        name: 'photo.png',
        path: 'photos/photo.png',
        isDir: false,
        size: sampleImageBytes.length,
        modifiedAt: DateTime(2026, 12, 29),
        modifiedAtRaw: '2026-12-29T00:00:00Z',
      );

  test(
    'PreviewRepository preserves User-Agent and strips cookies across 302 CDN redirect',
    () async {
      String? originUserAgent;
      String? originCookie;
      String? cdnUserAgent;
      String? cdnCookie;
      String? cdnAccept;

      final cdnServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => cdnServer.close(force: true));
      cdnServer.listen((request) async {
        cdnUserAgent = request.headers.value(HttpHeaders.userAgentHeader);
        cdnCookie = request.headers.value(HttpHeaders.cookieHeader);
        cdnAccept = request.headers.value(HttpHeaders.acceptHeader);

        // Simulate 115 CDN strict User-Agent binding check.
        if (cdnUserAgent != originUserAgent) {
          request.response.statusCode = HttpStatus.forbidden;
          request.response.write('Forbidden: UA mismatch');
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType('image', 'png');
        request.response.contentLength = sampleImageBytes.length;
        request.response.add(sampleImageBytes);
        await request.response.close();
      });

      final originServer =
          await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => originServer.close(force: true));
      originServer.listen((request) async {
        originUserAgent = request.headers.value(HttpHeaders.userAgentHeader);
        originCookie = request.headers.value(HttpHeaders.cookieHeader);
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set(
          HttpHeaders.locationHeader,
          'http://${cdnServer.address.address}:${cdnServer.port}/cdn/photo.png',
        );
        await request.response.close();
      });

      final factory = ZdirApiClientFactory(
        secureStorage,
        userAgent: customUserAgent,
      );
      addTearDown(() => factory.close(force: true));

      final repo = PreviewRepository(
        clientFactory: factory,
        secureStorage: secureStorage,
        tempDirProvider: () async => tempDir,
      );

      final server = Server(
        id: 1,
        name: '115 Host',
        baseUrl: 'http://${originServer.address.address}:${originServer.port}',
        createdAt: DateTime(2026, 12, 29),
      );

      final file = await repo.downloadToTempFile(
        server: server,
        storageId: 7,
        entry: sampleEntry(),
      );

      expect(await file.readAsBytes(), sampleImageBytes);
      expect(originUserAgent, customUserAgent);
      expect(cdnUserAgent, customUserAgent);
      expect(originCookie, contains('zdir_session=session-secret'));
      expect(cdnCookie, isNull);
      expect(cdnAccept, '*/*');
    },
  );

  test(
    'TransferRepository preserves User-Agent and sends Accept */* across 302 redirect',
    () async {
      String? originUserAgent;
      String? cdnUserAgent;
      String? cdnCookie;
      String? cdnAccept;

      final cdnServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => cdnServer.close(force: true));
      cdnServer.listen((request) async {
        cdnUserAgent = request.headers.value(HttpHeaders.userAgentHeader);
        cdnCookie = request.headers.value(HttpHeaders.cookieHeader);
        cdnAccept = request.headers.value(HttpHeaders.acceptHeader);

        if (cdnUserAgent != originUserAgent) {
          request.response.statusCode = HttpStatus.forbidden;
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.ok;
        request.response.contentLength = sampleImageBytes.length;
        request.response.add(sampleImageBytes);
        await request.response.close();
      });

      final originServer =
          await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => originServer.close(force: true));
      originServer.listen((request) async {
        originUserAgent = request.headers.value(HttpHeaders.userAgentHeader);
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set(
          HttpHeaders.locationHeader,
          'http://${cdnServer.address.address}:${cdnServer.port}/cdn/photo.png',
        );
        await request.response.close();
      });

      final factory = ZdirApiClientFactory(
        secureStorage,
        userAgent: customUserAgent,
      );
      addTearDown(() => factory.close(force: true));

      final repo = TransferRepository(clientFactory: factory);
      final server = Server(
        id: 1,
        name: '115 Host',
        baseUrl: 'http://${originServer.address.address}:${originServer.port}',
        createdAt: DateTime(2026, 12, 29),
      );

      final localPath = '${tempDir.path}/downloaded.png';
      final file = await repo.downloadFileResumable(
        server: server,
        storageId: 7,
        remotePath: 'photos/photo.png',
        localPath: localPath,
        expectedTotalBytes: sampleImageBytes.length,
      );

      expect(await file.readAsBytes(), sampleImageBytes);
      expect(originUserAgent, customUserAgent);
      expect(cdnUserAgent, customUserAgent);
      expect(cdnCookie, isNull);
      expect(cdnAccept, '*/*');
    },
  );

  test(
    'standalone ZdirApiClient preserves User-Agent across 302 redirects',
    () async {
      String? cdnUserAgent;

      final cdnServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => cdnServer.close(force: true));
      cdnServer.listen((request) async {
        cdnUserAgent = request.headers.value(HttpHeaders.userAgentHeader);
        request.response.statusCode = HttpStatus.ok;
        request.response.write('ok');
        await request.response.close();
      });

      final originServer =
          await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => originServer.close(force: true));
      originServer.listen((request) async {
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set(
          HttpHeaders.locationHeader,
          'http://${cdnServer.address.address}:${cdnServer.port}/final',
        );
        await request.response.close();
      });

      final client = ZdirApiClient(
        baseUrl: 'http://${originServer.address.address}:${originServer.port}',
        authStrategy: const NoOpAuthStrategy(),
        userAgent: customUserAgent,
      );
      addTearDown(() => client.dio.close(force: true));

      final response = await client.dio.get<String>('/redirect');
      expect(response.data, 'ok');
      expect(cdnUserAgent, customUserAgent);
    },
  );

  test(
    'cross-origin redirected 403/401 maps to remote_upstream_error without signing out',
    () async {
      var cdnStatus = HttpStatus.forbidden;

      final cdnServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => cdnServer.close(force: true));
      cdnServer.listen((request) async {
        request.response.statusCode = cdnStatus;
        request.response.write('Upstream CDN denied');
        await request.response.close();
      });

      final originServer =
          await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => originServer.close(force: true));
      originServer.listen((request) async {
        if (request.uri.queryParameters['path'] == 'direct-403.png') {
          request.response.statusCode = HttpStatus.forbidden;
          await request.response.close();
          return;
        }
        if (request.uri.queryParameters['path'] == 'direct-401.png') {
          request.response.statusCode = HttpStatus.unauthorized;
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set(
          HttpHeaders.locationHeader,
          'http://${cdnServer.address.address}:${cdnServer.port}/cdn/file.png',
        );
        await request.response.close();
      });

      var unauthorizedCalls = 0;
      int? unauthorizedServerId;
      final factory = ZdirApiClientFactory(
        secureStorage,
        userAgent: customUserAgent,
      );
      addTearDown(() => factory.close(force: true));

      final repo = PreviewRepository(
        clientFactory: factory,
        secureStorage: secureStorage,
        tempDirProvider: () async => tempDir,
        onUnauthorized: (serverId) {
          unauthorizedCalls++;
          unauthorizedServerId = serverId;
        },
      );
      final server = Server(
        id: 1,
        name: '115 Host',
        baseUrl: 'http://${originServer.address.address}:${originServer.port}',
        createdAt: DateTime(2026, 12, 29),
      );

      // Cross-origin 403 -> storage.remote_upstream_error (not auth.scope_forbidden).
      await expectLater(
        repo.downloadToTempFile(
          server: server,
          storageId: 7,
          entry: sampleEntry(),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.errorKey, 'errorKey', 'storage.remote_upstream_error')
              .having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      // Cross-origin 401 -> storage.remote_upstream_error and no session logout.
      cdnStatus = HttpStatus.unauthorized;
      await expectLater(
        repo.downloadToTempFile(
          server: server,
          storageId: 7,
          entry: sampleEntry(),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.errorKey, 'errorKey', 'storage.remote_upstream_error')
              .having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      expect(unauthorizedCalls, 0);

      // Direct Zdir5 403 still maps to auth.scope_forbidden.
      final direct403 = FileEntry(
        name: 'direct-403.png',
        path: 'direct-403.png',
        isDir: false,
        size: 16,
        modifiedAt: DateTime(2026, 12, 29),
        modifiedAtRaw: '2026-12-29T00:00:00Z',
      );
      await expectLater(
        repo.downloadToTempFile(
          server: server,
          storageId: 7,
          entry: direct403,
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.errorKey, 'errorKey', 'auth.scope_forbidden')
              .having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      // Direct Zdir5 401 still invokes onUnauthorized and maps to auth.unauthenticated.
      final direct401 = FileEntry(
        name: 'direct-401.png',
        path: 'direct-401.png',
        isDir: false,
        size: 16,
        modifiedAt: DateTime(2026, 12, 29),
        modifiedAtRaw: '2026-12-29T00:00:00Z',
      );
      await expectLater(
        repo.downloadToTempFile(
          server: server,
          storageId: 7,
          entry: direct401,
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.errorKey, 'errorKey', 'auth.unauthenticated')
              .having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      expect(unauthorizedCalls, 1);
      expect(unauthorizedServerId, server.id);
    },
  );
}
