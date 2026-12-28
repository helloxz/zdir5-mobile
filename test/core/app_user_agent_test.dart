import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:zdir5_mobile/core/config/app_constants.dart';
import 'package:zdir5_mobile/core/config/app_user_agent.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';

class _EmptySecureStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      '{"code":200,"msg":"","data":{}}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('formatAppUserAgent', () {
    test('formats stable product prefix with version and platform', () {
      expect(
        formatAppUserAgent(version: '0.0.4', platform: 'iOS'),
        'ZdirMobile/0.0.4 (iOS)',
      );
      expect(
        formatAppUserAgent(version: '1.2.3', platform: 'Android'),
        'ZdirMobile/1.2.3 (Android)',
      );
    });

    test('keeps pre-release version suffixes', () {
      expect(
        formatAppUserAgent(version: '0.0.4-dev.12', platform: 'Android'),
        'ZdirMobile/0.0.4-dev.12 (Android)',
      );
    });

    test('falls back to safe placeholders for blank inputs', () {
      expect(
        formatAppUserAgent(version: '  ', platform: ''),
        'ZdirMobile/0 (unknown)',
      );
      expect(AppConstants.fallbackUserAgent, 'ZdirMobile/0 (unknown)');
    });
  });

  group('resolveAppUserAgent', () {
    test('reads the installed package version dynamically', () async {
      PackageInfo.setMockInitialValues(
        appName: 'Zdir5',
        packageName: 'pro.zdir.mobile',
        version: '2.5.1',
        buildNumber: '25',
        buildSignature: '',
      );

      final userAgent = await resolveAppUserAgent();

      expect(userAgent, startsWith('ZdirMobile/2.5.1 ('));
      expect(userAgent, isNot(contains('+25')));
    });
  });

  group('Zdir API client User-Agent propagation', () {
    test(
      'factory sends configured User-Agent on probe and session requests',
      () async {
        final adapter = _CapturingAdapter();
        final factory = ZdirApiClientFactory(
          SecureStorageService(_EmptySecureStore()),
          httpClientAdapter: adapter,
          userAgent: 'ZdirMobile/2.5.1 (iOS)',
        );
        addTearDown(factory.close);

        final probe = factory.createProbeClient('https://example.com');
        await probe.getJson<dynamic>('/auth/session', parseData: (raw) => raw);
        final session = factory.createSessionClient(
          serverId: 1,
          baseUrl: 'https://example.com',
        );
        await session.getJson<dynamic>(
          '/auth/session',
          parseData: (raw) => raw,
        );

        expect(adapter.requests, hasLength(2));
        for (final request in adapter.requests) {
          expect(
            request.headers[HttpHeaders.userAgentHeader],
            'ZdirMobile/2.5.1 (iOS)',
          );
        }
      },
    );

    test('factory defaults to the stable fallback User-Agent', () async {
      final adapter = _CapturingAdapter();
      final factory = ZdirApiClientFactory(
        SecureStorageService(_EmptySecureStore()),
        httpClientAdapter: adapter,
      );
      addTearDown(factory.close);

      final probe = factory.createProbeClient('https://example.com');
      await probe.getJson<dynamic>('/auth/session', parseData: (raw) => raw);

      expect(
        adapter.requests.single.headers[HttpHeaders.userAgentHeader],
        AppConstants.fallbackUserAgent,
      );
    });

    test('apiClientFactoryProvider forwards the overridden app User-Agent', () {
      final container = ProviderContainer(
        overrides: [
          appUserAgentProvider.overrideWithValue('ZdirMobile/9.9.9 (Android)'),
        ],
      );
      addTearDown(container.dispose);

      final factory = container.read(apiClientFactoryProvider);
      final probe = factory.createProbeClient('https://example.com');
      final session = factory.createSessionClient(
        serverId: 1,
        baseUrl: 'https://example.com',
      );

      expect(
        probe.dio.options.headers[HttpHeaders.userAgentHeader],
        'ZdirMobile/9.9.9 (Android)',
      );
      expect(
        session.dio.options.headers[HttpHeaders.userAgentHeader],
        'ZdirMobile/9.9.9 (Android)',
      );
    });
  });
}
