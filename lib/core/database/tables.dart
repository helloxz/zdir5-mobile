import 'package:drift/drift.dart';

/// Stores configured Zdir5 server instances for multi-server switching.
///
/// Only non-sensitive metadata is persisted here; session cookies and tokens
/// are isolated in encrypted platform secure storage keyed by [id].
class Servers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get baseUrl => text()();
  TextColumn get username => text().nullable()();
  TextColumn get role => text().nullable()();
  IntColumn get boundStorageId => integer().nullable()();
  DateTimeColumn get lastConnectedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Persistent upload and download queue supporting chunked resume and retries.
class TransferTasks extends Table {
  TextColumn get id => text()();
  IntColumn get serverId => integer().references(Servers, #id, onDelete: KeyAction.cascade)();
  TextColumn get direction => text()(); // 'upload' | 'download'
  IntColumn get storageId => integer()();
  TextColumn get remotePath => text()();
  TextColumn get localPath => text()();
  TextColumn get fileName => text()();
  IntColumn get totalBytes => integer().withDefault(const Constant(0))();
  IntColumn get transferredBytes => integer().withDefault(const Constant(0))();
  TextColumn get uploadMode => text().withDefault(const Constant('single'))(); // 'single' | 'chunked' | 'direct'
  TextColumn get remoteUploadId => text().nullable()();
  IntColumn get chunkSize => integer().withDefault(const Constant(5242880))();
  TextColumn get uploadedPartsJson => text().withDefault(const Constant('[]'))();
  TextColumn get status => text().withDefault(const Constant('queued'))();
  TextColumn get errorKey => text().nullable()();
  BoolColumn get overwrite => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Recently viewed files/directories scoped per server for quick access.
class RecentItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get serverId => integer().references(Servers, #id, onDelete: KeyAction.cascade)();
  IntColumn get storageId => integer()();
  TextColumn get remotePath => text()();
  TextColumn get name => text()();
  BoolColumn get isDir => boolean().withDefault(const Constant(false))();
  IntColumn get sizeBytes => integer().withDefault(const Constant(0))();
  DateTimeColumn get viewedAt => dateTime().withDefault(currentDateAndTime)();
}

/// Search history entries scoped per server.
class SearchHistories extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get serverId => integer().references(Servers, #id, onDelete: KeyAction.cascade)();
  TextColumn get query => text().withLength(min: 1, max: 200)();
  DateTimeColumn get searchedAt => dateTime().withDefault(currentDateAndTime)();
}
