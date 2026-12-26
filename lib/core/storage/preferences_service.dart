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

/// Lightweight key-value preference store backed by [SharedPreferences].
///
/// Only stores non-sensitive UI/navigation preferences (theme, language,
/// active server ID, view mode, and sort defaults).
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
}
