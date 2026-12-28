import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io' show Platform;
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:package_info_plus/package_info_plus.dart';

import '../storage/preferences_service.dart';

/// Fixed production endpoint for anonymous usage statistics.
const String kTelemetryEndpoint = 'https://stats.node.mba/v1/collect';

/// Product identifier registered with the zstats collection service.
const String kTelemetryProductId = 'zdir5-mobile';

/// Connect/send/receive timeout for each telemetry HTTP request phase.
const Duration kTelemetryRequestTimeout = Duration(seconds: 10);

/// Delay before the single allowed retry of a failed telemetry report.
const Duration kTelemetryRetryDelay = Duration(seconds: 10);

/// Status labels persisted in `pref_telemetry_last_status`.
abstract final class TelemetryStatus {
  static const String ok = 'ok';
  static const String networkError = 'network_error';
  static const String timeout = 'timeout';
  static const String invalidResponse = 'invalid_response';
}

/// Platform details included in an anonymous telemetry payload.
class TelemetryDeviceInfo {
  const TelemetryDeviceInfo({required this.os, this.osVersion, this.arch});

  /// Lowercase platform name, for example `ios` or `android`.
  final String os;

  /// Clean OS version without build suffix, for example `18.5` or `14`.
  final String? osVersion;

  /// Normalized architecture name (`arm64`, `amd64`, `386`, `arm`).
  final String? arch;
}

/// Result of one telemetry HTTP attempt.
class TelemetrySendResult {
  const TelemetrySendResult({
    required this.success,
    required this.retryable,
    required this.status,
  });

  /// Successful delivery confirmed by a `code == 200` envelope.
  const TelemetrySendResult.ok()
    : success = true,
      retryable = false,
      status = TelemetryStatus.ok;

  /// Transient failure that may be retried once.
  const TelemetrySendResult.retryable(this.status)
    : success = false,
      retryable = true;

  /// Deterministic failure (for example HTTP 429/400) that must not retry.
  const TelemetrySendResult.permanent(this.status)
    : success = false,
      retryable = false;

  final bool success;

  /// Whether the caller may retry this attempt (at most once per day).
  final bool retryable;

  /// Stable status label persisted for diagnostics and tests.
  final String status;
}

/// Transport abstraction that sends one telemetry payload.
typedef TelemetrySender = Future<TelemetrySendResult> Function(
  Map<String, Object?> payload,
);

/// Dedicated HTTP client for the fixed zstats endpoint.
///
/// It intentionally has no cookie jar, CSRF header, auth interceptor, or
/// redirect following, so no Zdir server credentials can leak into telemetry.
class TelemetryHttpClient {
  TelemetryHttpClient({this.endpoint = kTelemetryEndpoint, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: kTelemetryRequestTimeout,
              sendTimeout: kTelemetryRequestTimeout,
              receiveTimeout: kTelemetryRequestTimeout,
              followRedirects: false,
              responseType: ResponseType.plain,
              validateStatus: (_) => true,
            ),
          );

  final String endpoint;
  final Dio _dio;

  /// Sends [payload] and classifies the outcome for retry decisions.
  Future<TelemetrySendResult> send(Map<String, Object?> payload) async {
    try {
      final response = await _dio.post<String>(
        endpoint,
        data: jsonEncode(payload),
        options: Options(
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ),
      );
      final statusCode = response.statusCode ?? 0;
      if (statusCode == 200) {
        if (_hasSuccessEnvelope(response.data)) {
          return const TelemetrySendResult.ok();
        }
        return const TelemetrySendResult.retryable(
          TelemetryStatus.invalidResponse,
        );
      }
      final status = 'http_$statusCode';
      // Only server-side 5xx failures are treated as transient; 4xx such as
      // 400/413/429 are deterministic and must not consume a retry.
      if (statusCode >= 500) {
        return TelemetrySendResult.retryable(status);
      }
      return TelemetrySendResult.permanent(status);
    } on DioException catch (error) {
      if (_isTimeout(error)) {
        return const TelemetrySendResult.retryable(TelemetryStatus.timeout);
      }
      return const TelemetrySendResult.retryable(TelemetryStatus.networkError);
    } catch (_) {
      return const TelemetrySendResult.retryable(TelemetryStatus.networkError);
    }
  }

  /// Releases the underlying HTTP client.
  void close() {
    _dio.close(force: true);
  }

  bool _hasSuccessEnvelope(String? raw) {
    if (raw == null || raw.length > 64 * 1024) return false;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map && decoded['code'] == 200;
    } catch (_) {
      return false;
    }
  }

  bool _isTimeout(DioException error) {
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => true,
      _ => error.error is TimeoutException,
    };
  }
}

/// Anonymous, opt-out usage telemetry reporter.
///
/// Runs at most one report cycle per Asia/Shanghai natural day. The attempt day
/// and install ID are persisted before the HTTP request so repeated app opens,
/// process restarts, or crashes cannot trigger duplicate reports on the same
/// day. Only [kTelemetryProductId], app/OS metadata, a random install UUID, and
/// the client timestamp are sent; no server, account, or file data is included.
class TelemetryService {
  TelemetryService(
    this._preferences, {
    TelemetrySender? sender,
    bool? enabledInBuild,
    DateTime Function()? now,
    Future<String> Function()? loadAppVersion,
    Future<TelemetryDeviceInfo> Function()? loadDeviceInfo,
    Future<void> Function(Duration)? wait,
  }) : _enabledInBuild = enabledInBuild ?? kReleaseMode,
       _now = now ?? DateTime.now,
       _loadAppVersion = loadAppVersion ?? _defaultAppVersion,
       _loadDeviceInfo = loadDeviceInfo ?? _defaultDeviceInfo,
       _wait = wait ?? ((duration) => Future<void>.delayed(duration)) {
    if (sender != null) {
      _httpClient = null;
      _sender = sender;
    } else {
      final client = TelemetryHttpClient();
      _httpClient = client;
      _sender = client.send;
    }
  }

  final PreferencesService _preferences;
  final bool _enabledInBuild;
  final DateTime Function() _now;
  final Future<String> Function() _loadAppVersion;
  final Future<TelemetryDeviceInfo> Function() _loadDeviceInfo;
  final Future<void> Function(Duration) _wait;
  late final TelemetryHttpClient? _httpClient;
  late final TelemetrySender _sender;

  Future<void>? _inFlight;

  /// Whether telemetry is allowed in this build (release builds only).
  bool get isEnabledInBuild => _enabledInBuild;

  /// Checks whether today's report is due and runs at most one report cycle.
  ///
  /// Concurrent calls share the same in-flight future, and calls on the same
  /// natural day after the first attempt are no-ops.
  Future<void> checkAndReport() {
    if (!_enabledInBuild || !_preferences.getTelemetryEnabled()) {
      return Future<void>.value();
    }
    final existing = _inFlight;
    if (existing != null) return existing;
    final future = _runCheck().whenComplete(() {
      _inFlight = null;
    });
    _inFlight = future;
    return future;
  }

  /// Releases the underlying HTTP client.
  void dispose() {
    _httpClient?.close();
  }

  Future<void> _runCheck() async {
    if (!_preferences.getTelemetryEnabled()) return;

    final today = telemetryDayKey(_now());
    if (_preferences.getTelemetryLastAttemptDay() == today) return;

    final storedId = _preferences.getTelemetryInstallId();
    final installId = storedId != null && isValidTelemetryUuid(storedId)
        ? storedId
        : generateTelemetryInstallId();

    Map<String, Object?> payload;
    try {
      payload = await _buildPayload(installId: installId, now: _now());
    } catch (_) {
      // Metadata lookup failed before any request; leave the day unmarked so a
      // later app launch can try again without sending malformed data.
      return;
    }
    if (!_preferences.getTelemetryEnabled()) return;

    // Persist install ID and day before sending so process restarts or a crash
    // mid-request cannot produce a second report on the same natural day.
    if (storedId != installId) {
      final savedId = await _preferences.setTelemetryInstallId(installId);
      if (!savedId) return;
    }
    final savedDay = await _preferences.setTelemetryLastAttemptDay(today);
    if (!savedDay) return;
    if (!_preferences.getTelemetryEnabled()) return;

    var result = await _attempt(payload);
    if (result.retryable && _preferences.getTelemetryEnabled()) {
      await _wait(kTelemetryRetryDelay);
      if (_preferences.getTelemetryEnabled()) {
        result = await _attempt(payload);
      }
    }
    await _preferences.setTelemetryLastStatus(result.status);
  }

  Future<TelemetrySendResult> _attempt(Map<String, Object?> payload) async {
    try {
      return await _sender(payload);
    } catch (_) {
      return const TelemetrySendResult.retryable(TelemetryStatus.networkError);
    }
  }

  Future<Map<String, Object?>> _buildPayload({
    required String installId,
    required DateTime now,
  }) async {
    final version = (await _loadAppVersion()).trim();
    if (version.isEmpty) {
      throw StateError('Missing app version');
    }
    final device = await _loadDeviceInfo();
    final os = device.os.trim().toLowerCase();
    if (os.isEmpty) {
      throw StateError('Missing OS name');
    }
    final osVersion = device.osVersion?.trim();
    final arch = device.arch?.trim();
    return <String, Object?>{
      'product_id': kTelemetryProductId,
      'app_version': version,
      'os': os,
      if (osVersion != null && osVersion.isNotEmpty) 'os_version': osVersion,
      if (arch != null && arch.isNotEmpty) 'arch': arch,
      'install_id': installId,
      'client_ts': now.toUtc().toIso8601String(),
    };
  }

  static Future<String> _defaultAppVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  static Future<TelemetryDeviceInfo> _defaultDeviceInfo() async {
    final os = Platform.operatingSystem.toLowerCase();
    return TelemetryDeviceInfo(
      os: os,
      osVersion: parseTelemetryOsVersion(
        Platform.operatingSystemVersion,
        os: os,
      ),
      arch: normalizeTelemetryArch(Abi.current()),
    );
  }
}

/// Returns the Asia/Shanghai natural-day key (`yyyy-MM-dd`) for [time].
///
/// Asia/Shanghai is a fixed UTC+8 zone with no daylight-saving transitions,
/// matching how zstats buckets daily reports and resets IP quotas.
String telemetryDayKey(DateTime time) {
  final shanghai = time.toUtc().add(const Duration(hours: 8));
  final year = shanghai.year.toString().padLeft(4, '0');
  final month = shanghai.month.toString().padLeft(2, '0');
  final day = shanghai.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

final RegExp _telemetryUuidV4Pattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

/// Validates a lowercase RFC 4122 UUID v4 string as required by zstats.
bool isValidTelemetryUuid(String value) =>
    _telemetryUuidV4Pattern.hasMatch(value);

/// Generates a random lowercase UUID v4 using a cryptographic [Random.secure]
/// source by default; no device or user fingerprint is involved.
String generateTelemetryInstallId({Random? random}) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;

  String hexRange(int start, int end) => bytes
      .sublist(start, end)
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();

  return '${hexRange(0, 4)}-${hexRange(4, 6)}-${hexRange(6, 8)}-'
      '${hexRange(8, 10)}-${hexRange(10, 16)}';
}

/// Extracts a clean OS version from `Platform.operatingSystemVersion`.
///
/// iOS reports `Version 18.5 (Build 22F76)` and Android reports
/// `Android 14 (SDK 34)`; both collapse to `18.5` / `14`. Returns `null` when
/// no version number is present so the caller can omit the optional field.
String? parseTelemetryOsVersion(String raw, {required String os}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (os.toLowerCase() == 'ios') {
    final match = RegExp(r'Version\s+([0-9]+(?:\.[0-9]+)*)')
        .firstMatch(trimmed);
    if (match != null) return match.group(1);
  }
  final match = RegExp(r'([0-9]+(?:\.[0-9]+)*)').firstMatch(trimmed);
  return match?.group(1);
}

/// Maps a Dart [Abi] to the architecture names accepted by zstats.
///
/// Unsupported architectures return `null` so the optional field is omitted
/// instead of reporting an unknown value.
String? normalizeTelemetryArch(Abi abi) {
  if (abi == Abi.androidArm || abi == Abi.iosArm || abi == Abi.linuxArm) {
    return 'arm';
  }
  if (abi == Abi.androidArm64 ||
      abi == Abi.iosArm64 ||
      abi == Abi.iosArm64e ||
      abi == Abi.fuchsiaArm64 ||
      abi == Abi.linuxArm64 ||
      abi == Abi.macosArm64 ||
      abi == Abi.macosArm64e ||
      abi == Abi.windowsArm64) {
    return 'arm64';
  }
  if (abi == Abi.androidX64 ||
      abi == Abi.fuchsiaX64 ||
      abi == Abi.iosX64 ||
      abi == Abi.linuxX64 ||
      abi == Abi.macosX64 ||
      abi == Abi.windowsX64) {
    return 'amd64';
  }
  if (abi == Abi.androidIA32 ||
      abi == Abi.linuxIA32 ||
      abi == Abi.windowsIA32) {
    return '386';
  }
  return null;
}
