import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// Local SQLite database powered by Drift.
///
/// Persists structured client state including multi-server profiles, resumable
/// upload/download queues, recent items, and search history.
@DriftDatabase(tables: [Servers, TransferTasks, RecentItems, SearchHistories])
class AppDatabase extends _$AppDatabase {
  /// Creates the default on-device SQLite database.
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openDefaultConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  static QueryExecutor _openDefaultConnection() {
    return driftDatabase(name: 'zdir5_mobile');
  }

  /// Streams all saved server profiles ordered by most recently used first.
  Stream<List<Server>> watchAllServers() {
    return (select(servers)
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.lastConnectedAt,
                  mode: OrderingMode.desc,
                  nulls: NullsOrder.last,
                ),
            (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
          ]))
        .watch();
  }

  /// Fetches all saved server profiles once.
  Future<List<Server>> getAllServers() {
    return (select(servers)
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.lastConnectedAt,
                  mode: OrderingMode.desc,
                  nulls: NullsOrder.last,
                ),
            (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
          ]))
        .get();
  }

  /// Finds a single server profile by [id].
  Future<Server?> getServerById(int id) {
    return (select(servers)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// Inserts a new server profile and returns its generated primary key.
  Future<int> insertServer({
    required String name,
    required String baseUrl,
    String? username,
  }) {
    return into(servers).insert(
      ServersCompanion.insert(
        name: name,
        baseUrl: baseUrl,
        username: Value(username),
      ),
    );
  }

  /// Updates editable profile fields (display name, base URL, optional default username).
  Future<bool> updateServerProfile({
    required int id,
    required String name,
    required String baseUrl,
    String? username,
  }) async {
    final rows = await (update(servers)..where((t) => t.id.equals(id))).write(
      ServersCompanion(
        name: Value(name),
        baseUrl: Value(baseUrl),
        username: Value(username),
      ),
    );
    return rows > 0;
  }

  /// Updates non-sensitive session metadata after a successful sign-in or refresh.
  Future<void> updateServerSessionMetadata({
    required int id,
    required String username,
    required String role,
    int? boundStorageId,
    DateTime? connectedAt,
  }) async {
    await (update(servers)..where((t) => t.id.equals(id))).write(
      ServersCompanion(
        username: Value(username),
        role: Value(role),
        boundStorageId: Value(boundStorageId),
        lastConnectedAt: Value(connectedAt ?? DateTime.now()),
      ),
    );
  }

  /// Deletes a server profile and cascades removal of dependent local rows.
  Future<int> deleteServerById(int id) {
    return transaction(() async {
      await (delete(transferTasks)..where((t) => t.serverId.equals(id))).go();
      await (delete(recentItems)..where((t) => t.serverId.equals(id))).go();
      await (delete(searchHistories)..where((t) => t.serverId.equals(id))).go();
      return (delete(servers)..where((t) => t.id.equals(id))).go();
    });
  }

  /// Streams recent search queries for [serverId], most recent first.
  Stream<List<SearchHistory>> watchSearchHistory(
    int serverId, {
    int limit = 15,
  }) {
    return (select(searchHistories)
          ..where((t) => t.serverId.equals(serverId))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.searchedAt,
                  mode: OrderingMode.desc,
                ),
          ])
          ..limit(limit))
        .watch();
  }

  /// Records a search query for [serverId], deduplicating prior identical terms
  /// and trimming old entries beyond [maxEntries].
  Future<void> recordSearchQuery(
    int serverId,
    String query, {
    int maxEntries = 20,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    await transaction(() async {
      await (delete(searchHistories)
            ..where(
              (t) => t.serverId.equals(serverId) & t.query.equals(trimmed),
            ))
          .go();
      await into(searchHistories).insert(
        SearchHistoriesCompanion.insert(
          serverId: serverId,
          query: trimmed,
        ),
      );

      final all = await (select(searchHistories)
            ..where((t) => t.serverId.equals(serverId))
            ..orderBy([
              (t) => OrderingTerm(
                    expression: t.searchedAt,
                    mode: OrderingMode.desc,
                  ),
            ]))
          .get();
      if (all.length > maxEntries) {
        final overflowIds = all.skip(maxEntries).map((e) => e.id).toList();
        await (delete(searchHistories)
              ..where((t) => t.id.isIn(overflowIds)))
            .go();
      }
    });
  }

  /// Deletes a single search history record by [id].
  Future<int> deleteSearchHistoryItem(int id) {
    return (delete(searchHistories)..where((t) => t.id.equals(id))).go();
  }

  /// Clears all saved search history entries for [serverId].
  Future<int> clearSearchHistory(int serverId) {
    return (delete(searchHistories)..where((t) => t.serverId.equals(serverId)))
        .go();
  }

  // ---------- TransferTasks Queue DAO ----------

  /// Streams all persisted transfer tasks for [serverId], newest first.
  Stream<List<TransferTask>> watchTransferTasks(int serverId) {
    return (select(transferTasks)
          ..where((t) => t.serverId.equals(serverId))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
          ]))
        .watch();
  }

  /// Reads all persisted transfer tasks for [serverId] once.
  Future<List<TransferTask>> getTransferTasks(int serverId) {
    return (select(transferTasks)
          ..where((t) => t.serverId.equals(serverId))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.asc,
                ),
          ]))
        .get();
  }

  /// Reads a single persisted transfer task by [id].
  Future<TransferTask?> getTransferTaskById(String id) {
    return (select(transferTasks)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Inserts a new transfer task row.
  Future<void> insertTransferTask(TransferTasksCompanion task) {
    return into(transferTasks).insert(task);
  }

  /// Updates mutable progress/status fields on transfer task [id].
  Future<void> updateTransferTask(
    String id,
    TransferTasksCompanion patch,
  ) async {
    await (update(transferTasks)..where((t) => t.id.equals(id))).write(
      patch.copyWith(updatedAt: Value(DateTime.now())),
    );
  }

  /// Resets any tasks left in `running` state from an interrupted app session
  /// back to `paused` so the user can cleanly resume them on next launch.
  Future<void> pauseInterruptedRunningTasks(int serverId) async {
    await (update(transferTasks)
          ..where(
            (t) => t.serverId.equals(serverId) & t.status.equals('running'),
          ))
        .write(
      TransferTasksCompanion(
        status: const Value('paused'),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Deletes a single transfer task record by [id].
  Future<int> deleteTransferTaskById(String id) {
    return (delete(transferTasks)..where((t) => t.id.equals(id))).go();
  }

  /// Removes all completed and cancelled tasks for [serverId].
  Future<int> clearFinishedTransferTasks(int serverId) {
    return (delete(transferTasks)
          ..where(
            (t) =>
                t.serverId.equals(serverId) &
                (t.status.equals('completed') | t.status.equals('cancelled')),
          ))
        .go();
  }
}
