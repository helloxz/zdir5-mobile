import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_constants.dart';
import '../storage/preferences_service.dart';

/// Base URL of the public Zdir5 update mirror hosting mobile release directories.
const String kAppUpdateBaseUrl = 'https://soft.xiaoz.org';

/// Public directory slug exposed by `soft.xiaoz.org`.
const String kAppUpdatePublicDir = 'source';

/// Relative directory under [kAppUpdatePublicDir] containing `<x.y.z>/` folders.
const String kAppUpdateRootPath = 'zdir5/mobile';

/// Fixed external download page opened in the user's browser on update.
const String kAppUpdateDownloadUrl = 'https://dwz.ovh/zdir5-app';

/// Minimum interval between automatic silent startup update checks.
const Duration kAppUpdateSilentCheckInterval = Duration(hours: 24);

/// Connect/receive timeout applied to remote update metadata requests.
const Duration kAppUpdateRequestTimeout = Duration(seconds: 15);

/// Safety cap for remote directory listing JSON responses (4 MiB).
const int kAppUpdateMaxJsonBytes = 4 * 1024 * 1024;

/// Safety cap for remote README JSON responses (2 MiB).
const int kAppUpdateMaxNotesBytes = 2 * 1024 * 1024;

/// Maximum cursor pages walked when listing remote version directories.
const int kAppUpdateMaxCursorPages = 100;

/// Semantic version parsed into `major.minor.patch` plus pre-release flag.
class AppSemVer implements Comparable<AppSemVer> {
  const AppSemVer({
    required this.major,
    required this.minor,
    required this.patch,
    this.isPrerelease = false,
  });

  final int major;
  final int minor;
  final int patch;
  final bool isPrerelease;

  /// Strictly parses a remote release directory name of the form `x.y.z`.
  ///
  /// Non-version folders (such as helper folders or pre-release tags) return
  /// `null` and are ignored, matching the Zdir5 server updater contract.
  static AppSemVer? tryParseStrict(String raw) {
    final parts = raw.split('.');
    if (parts.length != 3) return null;
    final values = <int>[];
    for (final part in parts) {
      if (part.isEmpty || !_digitsOnly.hasMatch(part)) return null;
      final parsed = int.tryParse(part);
      if (parsed == null || parsed < 0) return null;
      values.add(parsed);
    }
    return AppSemVer(
      major: values[0],
      minor: values[1],
      patch: values[2],
    );
  }

  /// Parses the installed application version string (e.g. `0.0.6`, `v0.0.6`,
  /// `0.0.6+6`, or `0.0.6-dev.12`).
  static AppSemVer? tryParseCurrent(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return null;
    if (value.startsWith('v') || value.startsWith('V')) {
      value = value.substring(1);
    }
    final plusIndex = value.indexOf('+');
    if (plusIndex >= 0) {
      value = value.substring(0, plusIndex);
    }
    var isPrerelease = false;
    final dashIndex = value.indexOf('-');
    if (dashIndex >= 0) {
      isPrerelease = value.substring(dashIndex + 1).isNotEmpty;
      value = value.substring(0, dashIndex);
    }
    final strict = tryParseStrict(value);
    if (strict == null) return null;
    return AppSemVer(
      major: strict.major,
      minor: strict.minor,
      patch: strict.patch,
      isPrerelease: isPrerelease,
    );
  }

  @override
  int compareTo(AppSemVer other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    // In SemVer 2.0, a pre-release (e.g. 0.0.6-dev.1) has lower precedence
    // than the normal version (0.0.6).
    if (isPrerelease != other.isPrerelease) {
      return isPrerelease ? -1 : 1;
    }
    return 0;
  }

  static final RegExp _digitsOnly = RegExp(r'^[0-9]+$');
}

/// Entry returned by `GET /api/v1/public/dirs/{dir}/entries`.
class RemotePublicEntry {
  const RemotePublicEntry({
    required this.name,
    required this.isDir,
  });

  final String name;
  final bool isDir;
}

/// Result of checking `soft.xiaoz.org` for a newer Android release.
class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    this.notes = '',
    this.downloadUrl = kAppUpdateDownloadUrl,
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;

  /// Optional Markdown changelog read from `<version>/README.md`.
  final String notes;

  /// External browser URL opened when the user chooses to download.
  final String downloadUrl;
}

/// Raised when remote update metadata cannot be fetched or parsed.
class AppUpdateCheckException implements Exception {
  const AppUpdateCheckException(this.message);

  final String message;

  @override
  String toString() => 'AppUpdateCheckException: $message';
}

/// Abstract client for querying Zdir5 public directory listings and READMEs.
abstract interface class AppUpdateRemoteClient {
  /// Lists all entries in [remotePath], walking `next_cursor` pages.
  Future<List<RemotePublicEntry>> listEntries(String remotePath);

  /// Reads the Markdown `README.md` in [remotePath], returning `''` on miss
  /// or non-fatal failure.
  Future<String> fetchReadme(String remotePath);

  /// Releases underlying HTTP resources.
  void close();
}

/// Isolated HTTP client targeting `soft.xiaoz.org` public directory APIs.
///
/// Uses its own [Dio] instance without any cookie jar, CSRF header, or Zdir
/// server auth interceptor so no user server credentials can leak.
class ZdirPublicUpdateClient implements AppUpdateRemoteClient {
  ZdirPublicUpdateClient({
    this.baseUrl = kAppUpdateBaseUrl,
    this.publicDir = kAppUpdatePublicDir,
    String userAgent = AppConstants.fallbackUserAgent,
    Dio? dio,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: kAppUpdateRequestTimeout,
                sendTimeout: kAppUpdateRequestTimeout,
                receiveTimeout: kAppUpdateRequestTimeout,
                responseType: ResponseType.plain,
                validateStatus: (_) => true,
                headers: <String, Object?>{
                  'Accept': 'application/json',
                  'User-Agent': userAgent,
                },
              ),
            );

  final String baseUrl;
  final String publicDir;
  final Dio _dio;

  String get _normalizedBaseUrl => baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;

  @override
  Future<List<RemotePublicEntry>> listEntries(String remotePath) async {
    final entries = <RemotePublicEntry>[];
    String? cursor;

    for (var page = 0; page < kAppUpdateMaxCursorPages; page++) {
      final query = <String, Object?>{
        'path': remotePath,
        'sort': 'name',
        'order': 'asc',
        'limit': '100',
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      };
      final data = await _fetchEnvelopeData(
        '$_normalizedBaseUrl/api/v1/public/dirs/$publicDir/entries',
        queryParameters: query,
        maxBytes: kAppUpdateMaxJsonBytes,
      );
      if (data is! Map) {
        throw const AppUpdateCheckException('Invalid remote entries payload');
      }
      final rawEntries = data['entries'];
      if (rawEntries is List) {
        for (final item in rawEntries) {
          if (item is! Map) continue;
          final name = item['name']?.toString() ?? '';
          final isDir = item['is_dir'] == true;
          if (name.isNotEmpty) {
            entries.add(RemotePublicEntry(name: name, isDir: isDir));
          }
        }
      }
      final nextCursor = data['next_cursor']?.toString().trim();
      if (nextCursor == null || nextCursor.isEmpty) {
        return entries;
      }
      cursor = nextCursor;
    }

    throw const AppUpdateCheckException('Remote directory pagination exceeded');
  }

  @override
  Future<String> fetchReadme(String remotePath) async {
    try {
      final data = await _fetchEnvelopeData(
        '$_normalizedBaseUrl/api/v1/public/dirs/$publicDir/readme',
        queryParameters: <String, Object?>{'path': remotePath},
        maxBytes: kAppUpdateMaxNotesBytes,
      );
      if (data is! Map) return '';
      if (data['exists'] != true) return '';
      return data['content']?.toString().trim() ?? '';
    } catch (_) {
      // Missing or unreadable release notes must not block update discovery.
      return '';
    }
  }

  Future<Object?> _fetchEnvelopeData(
    String endpoint, {
    required Map<String, Object?> queryParameters,
    required int maxBytes,
  }) async {
    final Response<String> response;
    try {
      response = await _dio.get<String>(
        endpoint,
        queryParameters: queryParameters,
      );
    } on DioException catch (error) {
      throw AppUpdateCheckException(
        error.message ?? 'Network request failed',
      );
    } catch (error) {
      throw AppUpdateCheckException('Unexpected update check error: $error');
    }

    if (response.statusCode != 200) {
      throw AppUpdateCheckException(
        'Unexpected HTTP status ${response.statusCode}',
      );
    }

    final raw = response.data;
    if (raw == null || raw.isEmpty || utf8.encode(raw).length > maxBytes) {
      throw const AppUpdateCheckException('Invalid or oversized JSON response');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const AppUpdateCheckException('Malformed JSON response');
    }

    if (decoded is! Map || decoded['code'] != 200 || decoded['data'] == null) {
      throw const AppUpdateCheckException('Remote API returned error envelope');
    }
    return decoded['data'];
  }

  @override
  void close() {
    _dio.close(force: true);
  }
}

/// Coordinates Android in-app update discovery against `soft.xiaoz.org`.
///
/// Supports both:
/// - **Manual checks** from Settings, which always hit the network and ignore
///   the 24-hour silent cooldown and any skipped version.
/// - **Silent startup checks**, throttled to at most once every 24 hours per
///   successful check and respecting the user's skipped version choice.
class AppUpdateService {
  AppUpdateService(
    this._preferences, {
    AppUpdateRemoteClient? client,
    String rootPath = kAppUpdateRootPath,
    this.downloadUrl = kAppUpdateDownloadUrl,
    String userAgent = AppConstants.fallbackUserAgent,
    bool? isSupportedPlatform,
    DateTime Function()? now,
    Future<String> Function()? loadCurrentVersion,
    Future<bool> Function(Uri uri)? openUrl,
  })  : _client = client ?? ZdirPublicUpdateClient(userAgent: userAgent),
        _rootPath = rootPath.replaceAll(RegExp(r'^/+|/+$'), ''),
        _isSupportedPlatform =
            isSupportedPlatform ?? (!kIsWeb && Platform.isAndroid),
        _now = now ?? DateTime.now,
        _loadCurrentVersion = loadCurrentVersion ?? _defaultCurrentVersion,
        _openUrl = openUrl ?? _defaultOpenUrl;

  final PreferencesService _preferences;
  final AppUpdateRemoteClient _client;
  final String _rootPath;
  final String downloadUrl;
  final bool _isSupportedPlatform;
  final DateTime Function() _now;
  final Future<String> Function() _loadCurrentVersion;
  final Future<bool> Function(Uri uri) _openUrl;

  Future<AppUpdateCheckResult?>? _silentCheckInFlight;
  bool _silentAttemptedThisSession = false;

  /// Whether in-app update checking is enabled on the current platform
  /// (Android only; disabled on iOS).
  bool get isSupportedPlatform => _isSupportedPlatform;

  /// Checks `soft.xiaoz.org` immediately for a newer release, bypassing the
  /// 24-hour silent throttle and any previously skipped version.
  Future<AppUpdateCheckResult> checkForUpdate() async {
    final currentRaw = (await _loadCurrentVersion()).trim();
    final current = AppSemVer.tryParseCurrent(currentRaw);
    if (current == null) {
      throw const AppUpdateCheckException('Invalid local app version');
    }

    final entries = await _client.listEntries(_rootPath);
    AppSemVer? latest;
    String? latestName;
    for (final entry in entries) {
      if (!entry.isDir) continue;
      final parsed = AppSemVer.tryParseStrict(entry.name);
      if (parsed == null) continue;
      if (latest == null || parsed.compareTo(latest) > 0) {
        latest = parsed;
        latestName = entry.name;
      }
    }

    if (latest == null || latestName == null) {
      return AppUpdateCheckResult(
        currentVersion: currentRaw,
        latestVersion: currentRaw,
        hasUpdate: false,
        downloadUrl: downloadUrl,
      );
    }

    final hasUpdate = latest.compareTo(current) > 0;
    if (!hasUpdate) {
      return AppUpdateCheckResult(
        currentVersion: currentRaw,
        latestVersion: latestName,
        hasUpdate: false,
        downloadUrl: downloadUrl,
      );
    }

    final notes = await _client.fetchReadme('$_rootPath/$latestName');
    return AppUpdateCheckResult(
      currentVersion: currentRaw,
      latestVersion: latestName,
      hasUpdate: true,
      notes: notes,
      downloadUrl: downloadUrl,
    );
  }

  /// Runs a silent startup check at most once per 24 hours on Android.
  ///
  /// Returns the [AppUpdateCheckResult] only when an unskipped newer version
  /// is available; network errors and throttled/skipped states return `null`.
  Future<AppUpdateCheckResult?> checkSilentlyIfDue() {
    if (!_isSupportedPlatform || _silentAttemptedThisSession) {
      return Future<AppUpdateCheckResult?>.value(null);
    }
    final inFlight = _silentCheckInFlight;
    if (inFlight != null) return inFlight;

    final nowMs = _now().toUtc().millisecondsSinceEpoch;
    final lastCheckMs = _preferences.getUpdateLastSilentCheckMs();
    if (lastCheckMs != null &&
        nowMs >= lastCheckMs &&
        nowMs - lastCheckMs < kAppUpdateSilentCheckInterval.inMilliseconds) {
      _silentAttemptedThisSession = true;
      return Future<AppUpdateCheckResult?>.value(null);
    }

    final future = _runSilentCheck().whenComplete(() {
      _silentCheckInFlight = null;
    });
    _silentCheckInFlight = future;
    return future;
  }

  Future<AppUpdateCheckResult?> _runSilentCheck() async {
    _silentAttemptedThisSession = true;
    try {
      final result = await checkForUpdate();
      final checkedAtMs = _now().toUtc().millisecondsSinceEpoch;
      await _preferences.setUpdateLastSilentCheckMs(checkedAtMs);

      if (!result.hasUpdate) return null;
      final skipped = _preferences.getUpdateSkippedVersion();
      if (skipped != null && skipped == result.latestVersion) {
        return null;
      }
      return result;
    } catch (_) {
      // Silent startup check never surfaces errors and leaves the 24-hour
      // timestamp untouched so a future online launch can check again.
      return null;
    }
  }

  /// Marks [version] as ignored for future silent startup prompts.
  Future<void> skipVersion(String version) async {
    await _preferences.setUpdateSkippedVersion(version);
  }

  /// Launches the external download URL in the system browser.
  Future<bool> openDownloadPage([String? url]) async {
    final uri = Uri.tryParse((url ?? downloadUrl).trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return false;
    }
    try {
      return await _openUrl(uri);
    } catch (_) {
      return false;
    }
  }

  /// Releases underlying HTTP resources.
  void dispose() {
    _client.close();
  }

  static Future<String> _defaultCurrentVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  static Future<bool> _defaultOpenUrl(Uri uri) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
