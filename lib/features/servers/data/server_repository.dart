import '../../../core/database/app_database.dart';
import '../../../core/storage/preferences_service.dart';
import '../../../core/storage/secure_storage_service.dart';

/// Repository managing saved Zdir5 server profiles and the active server selection.
class ServerRepository {
  ServerRepository({
    required this._database,
    required this._preferences,
    required this._secureStorage,
  });

  final AppDatabase _database;
  final PreferencesService _preferences;
  final SecureStorageService _secureStorage;

  /// Streams all saved servers ordered by most recently connected.
  Stream<List<Server>> watchServers() => _database.watchAllServers();

  /// Loads all saved servers once.
  Future<List<Server>> getServers() => _database.getAllServers();

  /// Resolves the currently active server profile, falling back to the most
  /// recently used profile if the saved active ID no longer exists.
  Future<Server?> getActiveServer() async {
    final activeId = _preferences.getActiveServerId();
    if (activeId != null) {
      final server = await _database.getServerById(activeId);
      if (server != null) return server;
    }
    final all = await _database.getAllServers();
    if (all.isEmpty) return null;
    await _preferences.setActiveServerId(all.first.id);
    return all.first;
  }

  /// Persists [serverId] as the active server profile.
  Future<void> setActiveServerId(int? serverId) =>
      _preferences.setActiveServerId(serverId);

  /// Creates a new server profile and returns the inserted [Server] row.
  Future<Server> addServer({
    required String name,
    required String baseUrl,
    String? username,
    bool makeActive = true,
  }) async {
    final id = await _database.insertServer(
      name: name.trim(),
      baseUrl: baseUrl,
      username: username?.trim().isEmpty == true ? null : username?.trim(),
    );
    if (makeActive) {
      await _preferences.setActiveServerId(id);
    }
    final created = await _database.getServerById(id);
    return created!;
  }

  /// Updates an existing server profile. Clears saved credentials if its URL changed.
  Future<Server?> updateServer({
    required Server existing,
    required String name,
    required String baseUrl,
    String? username,
  }) async {
    final urlChanged = existing.baseUrl != baseUrl;
    await _database.updateServerProfile(
      id: existing.id,
      name: name.trim(),
      baseUrl: baseUrl,
      username: username?.trim().isEmpty == true ? null : username?.trim(),
    );
    if (urlChanged) {
      await _secureStorage.clearServerCredentials(existing.id);
    }
    return _database.getServerById(existing.id);
  }

  /// Deletes [serverId] from Drift and removes all encrypted credentials for it.
  Future<void> deleteServer(int serverId) async {
    await _secureStorage.clearServerCredentials(serverId);
    await _database.deleteServerById(serverId);
    if (_preferences.getActiveServerId() == serverId) {
      final remaining = await _database.getAllServers();
      await _preferences.setActiveServerId(
        remaining.isNotEmpty ? remaining.first.id : null,
      );
    }
  }
}
