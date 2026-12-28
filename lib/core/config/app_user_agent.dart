import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

import 'app_constants.dart';

/// Formats the custom `User-Agent` value sent with Zdir API requests.
///
/// The value follows `ZdirMobile/<version> (<platform>)`. Only the stable
/// [AppConstants.userAgentPrefix] is matched by the backend; [version] is
/// informational and may carry pre-release suffixes such as `-dev.12`.
String formatAppUserAgent({required String version, required String platform}) {
  final cleanVersion = version.trim();
  final safeVersion = cleanVersion.isEmpty ? '0' : cleanVersion;
  final cleanPlatform = platform.trim();
  final safePlatform = cleanPlatform.isEmpty ? 'unknown' : cleanPlatform;
  return '${AppConstants.userAgentPrefix}$safeVersion ($safePlatform)';
}

/// Resolves the installed package version and platform into the custom
/// `User-Agent` value used for every Zdir API request.
///
/// The version comes from the installed platform package metadata (populated
/// from `pubspec.yaml` or CI `--build-name`), so it changes automatically with
/// each build. Startup never fails if metadata is unavailable: the version
/// falls back to `0` while retaining the `ZdirMobile/` product prefix.
Future<String> resolveAppUserAgent() async {
  var version = '';
  try {
    final info = await PackageInfo.fromPlatform();
    version = info.version;
  } catch (_) {
    // Keep the fallback version so metadata errors never block startup.
  }
  return formatAppUserAgent(
    version: version,
    platform: detectUserAgentPlatform(),
  );
}

/// Returns the short platform label embedded in the `User-Agent` comment.
String detectUserAgentPlatform() {
  if (Platform.isIOS) return 'iOS';
  if (Platform.isAndroid) return 'Android';
  return Platform.operatingSystem;
}
