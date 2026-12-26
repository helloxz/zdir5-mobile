import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/auth/auth_strategy.dart';
import 'package:zdir5_mobile/core/config/app_constants.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};
  int readCount = 0;

  @override
  Future<void> delete(String key) async => _data.remove(key);

  @override
  Future<String?> read(String key) async {
    readCount++;
    return _data[key];
  }

  @override
  Future<void> write(String key, String value) async => _data[key] = value;
}

void main() {
  group('SessionCookieAuthStrategy', () {
    late _InMemorySecureStore store;
    late SecureStorageService secureStorage;
    late SessionCookieAuthStrategy strategy;

    setUp(() {
      store = _InMemorySecureStore();
      secureStorage = SecureStorageService(store);
      strategy = SessionCookieAuthStrategy(
        serverId: 7,
        secureStorage: secureStorage,
      );
    });

    test('persists zdir_session from Set-Cookie and attaches CSRF only on writes',
        () async {
      final response = Response<dynamic>(
        requestOptions: RequestOptions(path: '/auth/login'),
        headers: Headers.fromMap({
          HttpHeaders.setCookieHeader: [
            'zdir_session=tok_abc123; Path=/; HttpOnly; SameSite=Lax',
          ],
        }),
      );

      await strategy.handleResponse(response);
      await strategy.updateCsrfToken('csrf_xyz');

      expect(await secureStorage.readSessionCookie(7), 'tok_abc123');
      expect(await secureStorage.readCsrfToken(7), 'csrf_xyz');

      final getOpts = RequestOptions(path: '/storages', method: 'GET');
      await strategy.applyAuth(getOpts);
      expect(getOpts.headers[HttpHeaders.cookieHeader], 'zdir_session=tok_abc123');
      expect(getOpts.headers[AppConstants.csrfHeaderName], isNull);

      final postOpts = RequestOptions(path: '/auth/logout', method: 'POST');
      await strategy.applyAuth(postOpts);
      expect(postOpts.headers[HttpHeaders.cookieHeader], 'zdir_session=tok_abc123');
      expect(postOpts.headers[AppConstants.csrfHeaderName], 'csrf_xyz');
    });

    test('clears stored credentials when server expires zdir_session cookie',
        () async {
      await secureStorage.writeSessionCookie(7, 'old_session');
      await secureStorage.writeCsrfToken(7, 'old_csrf');

      final clearResp = Response<dynamic>(
        requestOptions: RequestOptions(path: '/auth/logout'),
        headers: Headers.fromMap({
          HttpHeaders.setCookieHeader: [
            'zdir_session=; Path=/; Max-Age=0; HttpOnly',
          ],
        }),
      );
      await strategy.handleResponse(clearResp);

      expect(await secureStorage.readSessionCookie(7), isNull);
      expect(await secureStorage.readCsrfToken(7), isNull);
    });
  });

  group('BearerTokenAuthStrategy', () {
    test('sends Authorization Bearer without Cookie or CSRF headers', () async {
      final secureStorage = SecureStorageService(_InMemorySecureStore());
      await secureStorage.writeApiToken(3, 'zdir_pat_demo');

      final strategy = BearerTokenAuthStrategy(
        serverId: 3,
        secureStorage: secureStorage,
      );
      final opts = RequestOptions(path: '/storages', method: 'POST');
      await strategy.applyAuth(opts);

      expect(opts.headers[HttpHeaders.authorizationHeader], 'Bearer zdir_pat_demo');
      expect(opts.headers[HttpHeaders.cookieHeader], isNull);
      expect(opts.headers[AppConstants.csrfHeaderName], isNull);
    });
  });

  group('SecureStorageService & ZdirApiClientFactory optimizations', () {
    test('caches credential reads in memory and invalidates on write/clear',
        () async {
      final backing = _InMemorySecureStore();
      await backing.write('zdir5_session_5', 'initial_cookie');
      final storage = SecureStorageService(backing);

      expect(await storage.readSessionCookie(5), 'initial_cookie');
      expect(await storage.readSessionCookie(5), 'initial_cookie');
      expect(backing.readCount, 1);

      await storage.writeSessionCookie(5, 'rotated_cookie');
      expect(await storage.readSessionCookie(5), 'rotated_cookie');
      expect(backing.readCount, 1);

      await storage.clearServerCredentials(5);
      expect(await storage.readSessionCookie(5), isNull);
      expect(backing.readCount, 2);
    });

    test('ZdirApiClientFactory shares a single HttpClientAdapter across clients',
        () {
      final factory = ZdirApiClientFactory(
        SecureStorageService(_InMemorySecureStore()),
      );
      addTearDown(factory.close);

      final c1 = factory.createSessionClient(
        serverId: 1,
        baseUrl: 'https://a.example.com',
      );
      final c2 = factory.createSessionClient(
        serverId: 2,
        baseUrl: 'https://b.example.com',
      );
      final probe = factory.createProbeClient('https://c.example.com');

      expect(identical(c1.dio.httpClientAdapter, c2.dio.httpClientAdapter), isTrue);
      expect(identical(c1.dio.httpClientAdapter, probe.dio.httpClientAdapter), isTrue);
    });
  });
}
