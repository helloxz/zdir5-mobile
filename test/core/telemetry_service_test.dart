import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/core/storage/preferences_service.dart';
import 'package:zdir5_mobile/core/telemetry/telemetry_service.dart';

class _RecordingSender {
  _RecordingSender(this.results);

  final List<TelemetrySendResult> results;
  final List<Map<String, Object?>> payloads = [];
  int _index = 0;

  Future<TelemetrySendResult> call(Map<String, Object?> payload) async {
    payloads.add(Map<String, Object?>.from(payload));
    if (_index < results.length) {
      return results[_index++];
    }
    return const TelemetrySendResult.ok();
  }
}

const _iosDevice = TelemetryDeviceInfo(
  os: 'ios',
  osVersion: '18.5',
  arch: 'arm64',
);

TelemetryService _buildService({
  required PreferencesService preferences,
  required _RecordingSender sender,
  required DateTime Function() now,
  bool enabledInBuild = true,
  Future<String> Function()? loadAppVersion,
  Future<TelemetryDeviceInfo> Function()? loadDeviceInfo,
  Future<void> Function(Duration)? wait,
}) {
  return TelemetryService(
    preferences,
    sender: sender.call,
    enabledInBuild: enabledInBuild,
    now: now,
    loadAppVersion: loadAppVersion ?? () async => '0.0.4',
    loadDeviceInfo: loadDeviceInfo ?? () async => _iosDevice,
    wait: wait ?? (_) async {},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('telemetry helpers', () {
    test('day key follows Asia/Shanghai natural day boundaries', () {
      expect(
        telemetryDayKey(DateTime.utc(2026, 12, 28, 15, 59, 59)),
        '2026-12-28',
      );
      expect(
        telemetryDayKey(DateTime.utc(2026, 12, 28, 16, 0, 0)),
        '2026-12-29',
      );
    });

    test('install ID is a valid lowercase UUID v4', () {
      final id = generateTelemetryInstallId(random: Random(7));
      expect(isValidTelemetryUuid(id), isTrue);
      expect(id, hasLength(36));
      expect(id[14], '4');
      expect('89ab'.contains(id[19]), isTrue);
      expect(isValidTelemetryUuid(id.toUpperCase()), isFalse);
    });

    test('parses clean OS versions from platform descriptions', () {
      expect(
        parseTelemetryOsVersion('Version 18.5 (Build 22F76)', os: 'ios'),
        '18.5',
      );
      expect(
        parseTelemetryOsVersion('Version 26.0 (Build 23A1)', os: 'IOS'),
        '26.0',
      );
      expect(
        parseTelemetryOsVersion('Android 14 (SDK 34)', os: 'android'),
        '14',
      );
      expect(parseTelemetryOsVersion('  ', os: 'ios'), isNull);
      expect(parseTelemetryOsVersion('unknown', os: 'android'), isNull);
    });

    test('normalizes mobile ABIs to zstats architecture names', () {
      expect(normalizeTelemetryArch(Abi.iosArm64), 'arm64');
      expect(normalizeTelemetryArch(Abi.androidArm64), 'arm64');
      expect(normalizeTelemetryArch(Abi.androidX64), 'amd64');
      expect(normalizeTelemetryArch(Abi.iosX64), 'amd64');
      expect(normalizeTelemetryArch(Abi.androidArm), 'arm');
      expect(normalizeTelemetryArch(Abi.androidIA32), '386');
      expect(normalizeTelemetryArch(Abi.linuxRiscv64), isNull);
    });
  });

  group('TelemetryService', () {
    test(
      'reports once per Asia/Shanghai natural day with stable install ID',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = PreferencesService(await SharedPreferences.getInstance());
        var now = DateTime.utc(2026, 12, 28, 1);
        final sender = _RecordingSender([
          const TelemetrySendResult.ok(),
          const TelemetrySendResult.ok(),
        ]);
        final service = _buildService(
          preferences: prefs,
          sender: sender,
          now: () => now,
        );
        addTearDown(service.dispose);

        await service.checkAndReport();
        expect(sender.payloads, hasLength(1));
        final payload = sender.payloads.single;
        expect(payload['product_id'], 'zdir5-mobile');
        expect(payload['app_version'], '0.0.4');
        expect(payload['os'], 'ios');
        expect(payload['os_version'], '18.5');
        expect(payload['arch'], 'arm64');
        final installId = payload['install_id'] as String;
        expect(isValidTelemetryUuid(installId), isTrue);
        expect(payload['client_ts'], '2026-12-28T01:00:00.000Z');
        expect(prefs.getTelemetryInstallId(), installId);
        expect(prefs.getTelemetryLastAttemptDay(), '2026-12-28');
        expect(prefs.getTelemetryLastStatus(), TelemetryStatus.ok);

        // Repeated opens and foreground resumes on the same day are no-ops.
        now = DateTime.utc(2026, 12, 28, 15, 59, 59);
        await service.checkAndReport();
        expect(sender.payloads, hasLength(1));

        // A relaunched service on the same day also skips the request.
        final relaunched = _buildService(
          preferences: prefs,
          sender: sender,
          now: () => now,
        );
        addTearDown(relaunched.dispose);
        await relaunched.checkAndReport();
        expect(sender.payloads, hasLength(1));

        // 16:00 UTC is midnight in Asia/Shanghai, so the next day is due.
        now = DateTime.utc(2026, 12, 28, 16);
        await relaunched.checkAndReport();
        expect(sender.payloads, hasLength(2));
        expect(sender.payloads.last['install_id'], installId);
        expect(prefs.getTelemetryLastAttemptDay(), '2026-12-29');
      },
    );

    test('omits absent optional OS fields', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final sender = _RecordingSender([const TelemetrySendResult.ok()]);
      final service = _buildService(
        preferences: prefs,
        sender: sender,
        now: () => DateTime.utc(2026, 12, 28, 1),
        loadDeviceInfo: () async => const TelemetryDeviceInfo(os: 'android'),
      );
      addTearDown(service.dispose);

      await service.checkAndReport();
      final payload = sender.payloads.single;
      expect(payload['os'], 'android');
      expect(payload.containsKey('os_version'), isFalse);
      expect(payload.containsKey('arch'), isFalse);
    });

    test('retries once after a retryable failure and succeeds', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final sender = _RecordingSender([
        const TelemetrySendResult.retryable(TelemetryStatus.timeout),
        const TelemetrySendResult.ok(),
      ]);
      final waits = <Duration>[];
      final service = _buildService(
        preferences: prefs,
        sender: sender,
        now: () => DateTime.utc(2026, 12, 28, 1),
        wait: (duration) async => waits.add(duration),
      );
      addTearDown(service.dispose);

      await service.checkAndReport();
      expect(sender.payloads, hasLength(2));
      expect(waits, [kTelemetryRetryDelay]);
      expect(prefs.getTelemetryLastStatus(), TelemetryStatus.ok);
      expect(prefs.getTelemetryLastAttemptDay(), '2026-12-28');
    });

    test('never retries more than once and waits until the next day', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final sender = _RecordingSender([
        const TelemetrySendResult.retryable(TelemetryStatus.timeout),
        const TelemetrySendResult.retryable(TelemetryStatus.networkError),
        const TelemetrySendResult.ok(),
      ]);
      final waits = <Duration>[];
      final service = _buildService(
        preferences: prefs,
        sender: sender,
        now: () => DateTime.utc(2026, 12, 28, 1),
        wait: (duration) async => waits.add(duration),
      );
      addTearDown(service.dispose);

      await service.checkAndReport();
      expect(sender.payloads, hasLength(2));
      expect(waits, hasLength(1));
      expect(prefs.getTelemetryLastStatus(), TelemetryStatus.networkError);

      await service.checkAndReport();
      expect(sender.payloads, hasLength(2));
    });

    test('does not retry deterministic 4xx/redirect failures', () async {
      for (final status in ['http_429', 'http_400', 'http_404', 'http_302']) {
        SharedPreferences.setMockInitialValues({});
        final prefs = PreferencesService(await SharedPreferences.getInstance());
        final sender = _RecordingSender([
          TelemetrySendResult.permanent(status),
        ]);
        final waits = <Duration>[];
        final service = _buildService(
          preferences: prefs,
          sender: sender,
          now: () => DateTime.utc(2026, 12, 28, 1),
          wait: (duration) async => waits.add(duration),
        );

        await service.checkAndReport();
        expect(sender.payloads, hasLength(1), reason: status);
        expect(waits, isEmpty, reason: status);
        expect(prefs.getTelemetryLastStatus(), status);
        expect(prefs.getTelemetryLastAttemptDay(), '2026-12-28');
        service.dispose();
      }
    });

    test('stops retrying when the user disables telemetry during the wait', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final sender = _RecordingSender([
        const TelemetrySendResult.retryable(TelemetryStatus.networkError),
        const TelemetrySendResult.ok(),
      ]);
      var waits = 0;
      final service = _buildService(
        preferences: prefs,
        sender: sender,
        now: () => DateTime.utc(2026, 12, 28, 1),
        wait: (duration) async {
          waits++;
          await prefs.setTelemetryEnabled(false);
        },
      );
      addTearDown(service.dispose);

      await service.checkAndReport();
      expect(sender.payloads, hasLength(1));
      expect(waits, 1);
      expect(prefs.getTelemetryLastStatus(), TelemetryStatus.networkError);

      // Re-enabling later the same day does not consume a second report cycle.
      await prefs.setTelemetryEnabled(true);
      await service.checkAndReport();
      expect(sender.payloads, hasLength(1));
    });

    test('skips reporting and generates no ID when disabled', () async {
      SharedPreferences.setMockInitialValues({'pref_telemetry_enabled': false});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final sender = _RecordingSender([const TelemetrySendResult.ok()]);
      final service = _buildService(
        preferences: prefs,
        sender: sender,
        now: () => DateTime.utc(2026, 12, 28, 1),
      );
      addTearDown(service.dispose);

      await service.checkAndReport();
      expect(sender.payloads, isEmpty);
      expect(prefs.getTelemetryInstallId(), isNull);
      expect(prefs.getTelemetryLastAttemptDay(), isNull);
      expect(prefs.getTelemetryLastStatus(), isNull);
    });

    test('skips reporting outside release builds', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final sender = _RecordingSender([const TelemetrySendResult.ok()]);
      final service = _buildService(
        preferences: prefs,
        sender: sender,
        now: () => DateTime.utc(2026, 12, 28, 1),
        enabledInBuild: false,
      );
      addTearDown(service.dispose);

      await service.checkAndReport();
      expect(sender.payloads, isEmpty);
      expect(prefs.getTelemetryInstallId(), isNull);
      expect(prefs.getTelemetryLastAttemptDay(), isNull);
    });

    test('replaces a corrupted stored install ID before sending', () async {
      SharedPreferences.setMockInitialValues({
        'pref_telemetry_install_id': 'not-a-uuid',
      });
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final sender = _RecordingSender([const TelemetrySendResult.ok()]);
      final service = _buildService(
        preferences: prefs,
        sender: sender,
        now: () => DateTime.utc(2026, 12, 28, 1),
      );
      addTearDown(service.dispose);

      await service.checkAndReport();
      final installId = sender.payloads.single['install_id'] as String;
      expect(isValidTelemetryUuid(installId), isTrue);
      expect(prefs.getTelemetryInstallId(), installId);
    });

    test('metadata failure skips without consuming the natural day', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final sender = _RecordingSender([const TelemetrySendResult.ok()]);
      final service = _buildService(
        preferences: prefs,
        sender: sender,
        now: () => DateTime.utc(2026, 12, 28, 1),
        loadAppVersion: () async => throw StateError('unavailable'),
      );
      addTearDown(service.dispose);

      await service.checkAndReport();
      expect(sender.payloads, isEmpty);
      expect(prefs.getTelemetryInstallId(), isNull);
      expect(prefs.getTelemetryLastAttemptDay(), isNull);
    });

    test('concurrent checks share a single in-flight report', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final gate = Completer<void>();
      var calls = 0;
      Future<TelemetrySendResult> sender(Map<String, Object?> payload) async {
        calls++;
        await gate.future;
        return const TelemetrySendResult.ok();
      }

      final service = TelemetryService(
        prefs,
        sender: sender,
        enabledInBuild: true,
        now: () => DateTime.utc(2026, 12, 28, 1),
        loadAppVersion: () async => '0.0.4',
        loadDeviceInfo: () async => _iosDevice,
        wait: (_) async {},
      );
      addTearDown(service.dispose);

      final first = service.checkAndReport();
      final second = service.checkAndReport();
      expect(identical(first, second), isTrue);
      gate.complete();
      await Future.wait([first, second]);
      expect(calls, 1);
      expect(prefs.getTelemetryLastAttemptDay(), '2026-12-28');
    });
  });

  group('TelemetryHttpClient', () {
    setUp(() {
      // flutter_test installs a mock HttpClient that forces HTTP 400; clear it
      // so these tests can exercise the real loopback HttpServer.
      HttpOverrides.global = null;
    });

    test(
      'posts JSON with no cookies or CSRF header and accepts envelope',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        String? method;
        String? contentType;
        String? accept;
        String? cookie;
        String? csrf;
        String? body;
        server.listen((request) async {
          method = request.method;
          contentType = request.headers.value('content-type');
          accept = request.headers.value('accept');
          cookie = request.headers.value('cookie');
          csrf = request.headers.value('x-csrf-token');
          body = await utf8.decoder.bind(request).join();
          request.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write('{"code":200,"msg":"success","data":{}}');
          await request.response.close();
        });

        final client = TelemetryHttpClient(
          endpoint: 'http://127.0.0.1:${server.port}/v1/collect',
        );
        addTearDown(client.close);

        final result = await client.send({
          'product_id': 'zdir5-mobile',
          'app_version': '0.0.4',
        });
        expect(result.success, isTrue);
        expect(result.status, TelemetryStatus.ok);
        expect(method, 'POST');
        expect(contentType, contains('application/json'));
        expect(accept, contains('application/json'));
        expect(cookie, isNull);
        expect(csrf, isNull);
        final decoded = jsonDecode(body!) as Map<String, dynamic>;
        expect(decoded['product_id'], 'zdir5-mobile');
      },
    );

    test('classifies status codes and malformed envelopes', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var status = 200;
      var body = '{"code":200}';
      server.listen((request) async {
        await request.drain<void>();
        request.response
          ..statusCode = status
          ..headers.contentType = ContentType.json
          ..write(body);
        await request.response.close();
      });

      final client = TelemetryHttpClient(
        endpoint: 'http://127.0.0.1:${server.port}/v1/collect',
      );
      addTearDown(client.close);

      Future<TelemetrySendResult> sendWith(int code, String payload) {
        status = code;
        body = payload;
        return client.send({'product_id': 'zdir5-mobile'});
      }

      final ok = await sendWith(200, '{"code":200,"msg":"success","data":{}}');
      expect(ok.success, isTrue);

      final invalid = await sendWith(200, '{"code":500}');
      expect(invalid.success, isFalse);
      expect(invalid.retryable, isTrue);
      expect(invalid.status, TelemetryStatus.invalidResponse);

      final malformed = await sendWith(200, 'not-json');
      expect(malformed.retryable, isTrue);
      expect(malformed.status, TelemetryStatus.invalidResponse);

      final serverError = await sendWith(503, '{"code":503}');
      expect(serverError.retryable, isTrue);
      expect(serverError.status, 'http_503');

      final rateLimited = await sendWith(429, '{"code":429}');
      expect(rateLimited.retryable, isFalse);
      expect(rateLimited.status, 'http_429');

      final badRequest = await sendWith(400, '{"code":400}');
      expect(badRequest.retryable, isFalse);
      expect(badRequest.status, 'http_400');

      final redirect = await sendWith(302, '');
      expect(redirect.retryable, isFalse);
      expect(redirect.status, 'http_302');
    });
  });
}
