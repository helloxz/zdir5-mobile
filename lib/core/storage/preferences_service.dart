import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User-selected application language preference.
enum AppLocalePreference {
  system,
  zh,
  en;

  /// Converts preference into a Flutter [Locale] (`null` follows the system).
  Locale? toLocale() {
    return switch (this) {
      AppLocalePreference.system => null,
      AppLocalePreference.zh => const Locale('zh'),
      AppLocalePreference.en => const Locale('en'),
    };
  }

  /// Parses a stored string value with safe fallback to [system].
  static AppLocalePreference fromStorage(String? raw) {
    return switch (raw) {
      'zh' => AppLocalePreference.zh,
      'en' => AppLocalePreference.en,
      _ => AppLocalePreference.system,
    };
  }
}

/// Preferred file browsing layout mode.
enum FileViewMode {
  list,
  grid;

  static FileViewMode fromStorage(String? raw) =>
      raw == 'grid' ? FileViewMode.grid : FileViewMode.list;
}

/// Scope of local biometric / device credential authentication lock.
enum BiometricLockMode {
  off,
  vaultOnly,
  appWide;

  static BiometricLockMode fromStorage(String? raw) {
    return switch (raw) {
      'vaultOnly' => BiometricLockMode.vaultOnly,
      'appWide' => BiometricLockMode.appWide,
      _ => BiometricLockMode.off,
    };
  }
}

/// Lightweight key-value preference store backed by [SharedPreferences].
///
/// Only stores non-sensitive UI/navigation preferences (theme, language,
/// active server ID, view mode, sort defaults) and anonymous telemetry state
/// (opt-out flag, random install ID, last attempt day/status).
class PreferencesService {
  PreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const String _themeModeKey = 'pref_theme_mode';
  static const String _localeKey = 'pref_locale_mode';
  static const String _activeServerIdKey = 'pref_active_server_id';
  static const String _fileViewModeKey = 'pref_file_view_mode';
  static const String _sortFieldKey = 'pref_sort_field';
  static const String _sortOrderKey = 'pref_sort_order';
  static const String _lastStorageIdPrefix = 'pref_last_storage_id_';
  static const String _videoSpeedKey = 'pref_video_speed';
  static const String _videoVolumeKey = 'pref_video_volume';
  static const String _audioSpeedKey = 'pref_audio_speed';
  static const String _audioVolumeKey = 'pref_audio_volume';
  static const String _biometricLockModeKey = 'pref_biometric_lock_mode';
  static const String _lastShareTargetKey = 'pref_last_share_target';
  static const String _lastShareStoragePrefix = 'pref_last_share_storage_';
  static const String _lastShareDirPrefix = 'pref_last_share_dir_';
  static const String _lastShareVaultDirPrefix = 'pref_last_share_vault_dir_';
  static const String _telemetryEnabledKey = 'pref_telemetry_enabled';
  static const String _telemetryInstallIdKey = 'pref_telemetry_install_id';
  static const String _telemetryLastAttemptDayKey =
      'pref_telemetry_last_attempt_day';
  static const String _telemetryLastStatusKey = 'pref_telemetry_last_status';
  static const String _updateLastSilentCheckMsKey =
      'pref_update_last_silent_check_ms';
  static const String _updateSkippedVersionKey = 'pref_update_skipped_version';
  static const List<double> _supportedPlaybackSpeeds = [
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
  ];

  /// Reads the saved [ThemeMode], defaulting to [ThemeMode.system].
  ThemeMode getThemeMode() {
    return switch (_prefs.getString(_themeModeKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  /// Saves the selected [ThemeMode].
  Future<void> setThemeMode(ThemeMode mode) {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    return _prefs.setString(_themeModeKey, value);
  }

  /// Reads the saved [AppLocalePreference], defaulting to system locale.
  AppLocalePreference getLocalePreference() =>
      AppLocalePreference.fromStorage(_prefs.getString(_localeKey));

  /// Saves the selected [AppLocalePreference].
  Future<void> setLocalePreference(AppLocalePreference preference) =>
      _prefs.setString(_localeKey, preference.name);

  /// Reads the currently active server profile ID, or `null` if none is chosen.
  int? getActiveServerId() => _prefs.getInt(_activeServerIdKey);

  /// Sets or clears the active server profile ID.
  Future<void> setActiveServerId(int? serverId) {
    if (serverId == null) {
      return _prefs.remove(_activeServerIdKey);
    }
    return _prefs.setInt(_activeServerIdKey, serverId);
  }

  /// Reads the preferred file browser view mode (`list` or `grid`).
  FileViewMode getFileViewMode() =>
      FileViewMode.fromStorage(_prefs.getString(_fileViewModeKey));

  /// Saves the preferred file browser view mode.
  Future<void> setFileViewMode(FileViewMode mode) =>
      _prefs.setString(_fileViewModeKey, mode.name);

  /// Reads the preferred sort field (`name`, `size`, `modified`).
  String getSortField() {
    final raw = _prefs.getString(_sortFieldKey);
    if (raw == null || raw == 'modified_at') return 'modified';
    return raw;
  }

  /// Saves the preferred sort field.
  Future<void> setSortField(String field) =>
      _prefs.setString(_sortFieldKey, field);

  /// Reads the preferred sort order (`asc` or `desc`).
  String getSortOrder() => _prefs.getString(_sortOrderKey) ?? 'desc';

  /// Saves the preferred sort order.
  Future<void> setSortOrder(String order) =>
      _prefs.setString(_sortOrderKey, order);

  /// Reads the last selected storage ID for [serverId] (admin sessions only).
  int? getLastStorageId(int serverId) =>
      _prefs.getInt('$_lastStorageIdPrefix$serverId');

  /// Saves or clears the last selected storage ID for [serverId].
  Future<void> setLastStorageId(int serverId, int? storageId) {
    final key = '$_lastStorageIdPrefix$serverId';
    if (storageId == null) {
      return _prefs.remove(key);
    }
    return _prefs.setInt(key, storageId);
  }

  /// Reads the remembered video playback speed, defaulting to `1.0` when
  /// unset or invalid.
  double getVideoPlaybackSpeed() {
    final value = _prefs.getDouble(_videoSpeedKey);
    if (value == null || !_supportedPlaybackSpeeds.contains(value)) return 1.0;
    return value;
  }

  /// Saves the user's preferred video playback speed.
  Future<void> setVideoPlaybackSpeed(double speed) =>
      _prefs.setDouble(_videoSpeedKey, speed);

  /// Reads the remembered in-app video volume (`0`–`100`), defaulting to
  /// `100` when unset or invalid.
  double getVideoVolume() {
    final value = _prefs.getDouble(_videoVolumeKey);
    if (value == null || value.isNaN) return 100.0;
    return value.clamp(0.0, 100.0).toDouble();
  }

  /// Saves the user's preferred in-app video volume (`0`–`100`).
  Future<void> setVideoVolume(double volume) => _prefs.setDouble(
        _videoVolumeKey,
        volume.clamp(0.0, 100.0).toDouble(),
      );

  /// Reads the remembered audio playback speed, defaulting to `1.0` when
  /// unset or invalid.
  double getAudioPlaybackSpeed() {
    final value = _prefs.getDouble(_audioSpeedKey);
    if (value == null || !_supportedPlaybackSpeeds.contains(value)) return 1.0;
    return value;
  }

  /// Saves the user's preferred audio playback speed.
  Future<void> setAudioPlaybackSpeed(double speed) =>
      _prefs.setDouble(_audioSpeedKey, speed);

  /// Reads the remembered in-app audio volume (`0`–`100`), defaulting to
  /// `100` when unset or invalid.
  double getAudioVolume() {
    final value = _prefs.getDouble(_audioVolumeKey);
    if (value == null || value.isNaN) return 100.0;
    return value.clamp(0.0, 100.0).toDouble();
  }

  /// Saves the user's preferred in-app audio volume (`0`–`100`).
  Future<void> setAudioVolume(double volume) => _prefs.setDouble(
        _audioVolumeKey,
        volume.clamp(0.0, 100.0).toDouble(),
      );

  /// Reads the configured local biometric lock scope, defaulting to [BiometricLockMode.off].
  BiometricLockMode getBiometricLockMode() =>
      BiometricLockMode.fromStorage(_prefs.getString(_biometricLockModeKey));

  /// Persists the configured local biometric lock scope.
  Future<void> setBiometricLockMode(BiometricLockMode mode) =>
      _prefs.setString(_biometricLockModeKey, mode.name);

  /// Reads the last chosen Share-To-Zdir5 target (`storage` or `vault`).
  String? getLastShareTarget() => _prefs.getString(_lastShareTargetKey);

  /// Saves the last chosen Share-To-Zdir5 target (`storage` or `vault`).
  Future<void> setLastShareTarget(String target) =>
      _prefs.setString(_lastShareTargetKey, target);

  /// Reads the last chosen Local/S3 storage ID for Share-To-Zdir5 on [serverId].
  int? getLastShareStorageId(int serverId) =>
      _prefs.getInt('$_lastShareStoragePrefix$serverId');

  /// Saves the last chosen Local/S3 storage ID for Share-To-Zdir5 on [serverId].
  Future<void> setLastShareStorageId(int serverId, int storageId) =>
      _prefs.setInt('$_lastShareStoragePrefix$serverId', storageId);

  /// Reads the last chosen target directory for Share-To-Zdir5 on [serverId]/[storageId].
  String getLastShareDirectory(int serverId, int storageId) =>
      _prefs.getString('$_lastShareDirPrefix${serverId}_$storageId') ?? '';

  /// Saves the last chosen target directory for Share-To-Zdir5 on [serverId]/[storageId].
  Future<void> setLastShareDirectory(
    int serverId,
    int storageId,
    String directory,
  ) =>
      _prefs.setString('$_lastShareDirPrefix${serverId}_$storageId', directory);

  /// Reads the last chosen Vault folder for Share-To-Zdir5 on [serverId].
  String getLastShareVaultDirectory(int serverId) =>
      _prefs.getString('$_lastShareVaultDirPrefix$serverId') ?? '';

  /// Saves the last chosen Vault folder for Share-To-Zdir5 on [serverId].
  Future<void> setLastShareVaultDirectory(int serverId, String directory) =>
      _prefs.setString('$_lastShareVaultDirPrefix$serverId', directory);

  /// Reads whether anonymous usage telemetry is enabled, defaulting to `true`.
  bool getTelemetryEnabled() => _prefs.getBool(_telemetryEnabledKey) ?? true;

  /// Persists the user's anonymous telemetry preference.
  Future<bool> setTelemetryEnabled(bool enabled) =>
      _prefs.setBool(_telemetryEnabledKey, enabled);

  /// Reads the persisted anonymous install ID, or `null` before first report.
  String? getTelemetryInstallId() => _prefs.getString(_telemetryInstallIdKey);

  /// Persists the anonymous install ID generated on the first report.
  Future<bool> setTelemetryInstallId(String value) =>
      _prefs.setString(_telemetryInstallIdKey, value);

  /// Reads the Asia/Shanghai natural day (`yyyy-MM-dd`) of the last attempt.
  String? getTelemetryLastAttemptDay() =>
      _prefs.getString(_telemetryLastAttemptDayKey);

  /// Persists the natural day of the last telemetry report attempt.
  Future<bool> setTelemetryLastAttemptDay(String day) =>
      _prefs.setString(_telemetryLastAttemptDayKey, day);

  /// Reads the outcome of the last telemetry attempt for diagnostics/tests.
  String? getTelemetryLastStatus() =>
      _prefs.getString(_telemetryLastStatusKey);

  /// Persists the outcome of the last telemetry attempt.
  Future<bool> setTelemetryLastStatus(String status) =>
      _prefs.setString(_telemetryLastStatusKey, status);

  /// Reads the UTC epoch milliseconds of the last silent app update check.
  int? getUpdateLastSilentCheckMs() =>
      _prefs.getInt(_updateLastSilentCheckMsKey);

  /// Persists the UTC epoch milliseconds of the last silent app update check.
  Future<bool> setUpdateLastSilentCheckMs(int epochMs) =>
      _prefs.setInt(_updateLastSilentCheckMsKey, epochMs);

  /// Reads the remote app version string explicitly skipped by the user.
  String? getUpdateSkippedVersion() =>
      _prefs.getString(_updateSkippedVersionKey);

  /// Saves or clears the remote app version string skipped by the user.
  Future<bool> setUpdateSkippedVersion(String? version) {
    final normalized = version?.trim();
    if (normalized == null || normalized.isEmpty) {
      return _prefs.remove(_updateSkippedVersionKey);
    }
    return _prefs.setString(_updateSkippedVersionKey, normalized);
  }
}
