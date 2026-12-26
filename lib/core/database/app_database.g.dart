// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $ServersTable extends Servers with TableInfo<$ServersTable, Server> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ServersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 80,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baseUrlMeta = const VerificationMeta(
    'baseUrl',
  );
  @override
  late final GeneratedColumn<String> baseUrl = GeneratedColumn<String>(
    'base_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _usernameMeta = const VerificationMeta(
    'username',
  );
  @override
  late final GeneratedColumn<String> username = GeneratedColumn<String>(
    'username',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _boundStorageIdMeta = const VerificationMeta(
    'boundStorageId',
  );
  @override
  late final GeneratedColumn<int> boundStorageId = GeneratedColumn<int>(
    'bound_storage_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastConnectedAtMeta = const VerificationMeta(
    'lastConnectedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastConnectedAt =
      GeneratedColumn<DateTime>(
        'last_connected_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    baseUrl,
    username,
    role,
    boundStorageId,
    lastConnectedAt,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'servers';
  @override
  VerificationContext validateIntegrity(
    Insertable<Server> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('base_url')) {
      context.handle(
        _baseUrlMeta,
        baseUrl.isAcceptableOrUnknown(data['base_url']!, _baseUrlMeta),
      );
    } else if (isInserting) {
      context.missing(_baseUrlMeta);
    }
    if (data.containsKey('username')) {
      context.handle(
        _usernameMeta,
        username.isAcceptableOrUnknown(data['username']!, _usernameMeta),
      );
    }
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    }
    if (data.containsKey('bound_storage_id')) {
      context.handle(
        _boundStorageIdMeta,
        boundStorageId.isAcceptableOrUnknown(
          data['bound_storage_id']!,
          _boundStorageIdMeta,
        ),
      );
    }
    if (data.containsKey('last_connected_at')) {
      context.handle(
        _lastConnectedAtMeta,
        lastConnectedAt.isAcceptableOrUnknown(
          data['last_connected_at']!,
          _lastConnectedAtMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Server map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Server(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      baseUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_url'],
      )!,
      username: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}username'],
      ),
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      ),
      boundStorageId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}bound_storage_id'],
      ),
      lastConnectedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_connected_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $ServersTable createAlias(String alias) {
    return $ServersTable(attachedDatabase, alias);
  }
}

class Server extends DataClass implements Insertable<Server> {
  final int id;
  final String name;
  final String baseUrl;
  final String? username;
  final String? role;
  final int? boundStorageId;
  final DateTime? lastConnectedAt;
  final DateTime createdAt;
  const Server({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.username,
    this.role,
    this.boundStorageId,
    this.lastConnectedAt,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['base_url'] = Variable<String>(baseUrl);
    if (!nullToAbsent || username != null) {
      map['username'] = Variable<String>(username);
    }
    if (!nullToAbsent || role != null) {
      map['role'] = Variable<String>(role);
    }
    if (!nullToAbsent || boundStorageId != null) {
      map['bound_storage_id'] = Variable<int>(boundStorageId);
    }
    if (!nullToAbsent || lastConnectedAt != null) {
      map['last_connected_at'] = Variable<DateTime>(lastConnectedAt);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  ServersCompanion toCompanion(bool nullToAbsent) {
    return ServersCompanion(
      id: Value(id),
      name: Value(name),
      baseUrl: Value(baseUrl),
      username: username == null && nullToAbsent
          ? const Value.absent()
          : Value(username),
      role: role == null && nullToAbsent ? const Value.absent() : Value(role),
      boundStorageId: boundStorageId == null && nullToAbsent
          ? const Value.absent()
          : Value(boundStorageId),
      lastConnectedAt: lastConnectedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastConnectedAt),
      createdAt: Value(createdAt),
    );
  }

  factory Server.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Server(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      baseUrl: serializer.fromJson<String>(json['baseUrl']),
      username: serializer.fromJson<String?>(json['username']),
      role: serializer.fromJson<String?>(json['role']),
      boundStorageId: serializer.fromJson<int?>(json['boundStorageId']),
      lastConnectedAt: serializer.fromJson<DateTime?>(json['lastConnectedAt']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'baseUrl': serializer.toJson<String>(baseUrl),
      'username': serializer.toJson<String?>(username),
      'role': serializer.toJson<String?>(role),
      'boundStorageId': serializer.toJson<int?>(boundStorageId),
      'lastConnectedAt': serializer.toJson<DateTime?>(lastConnectedAt),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  Server copyWith({
    int? id,
    String? name,
    String? baseUrl,
    Value<String?> username = const Value.absent(),
    Value<String?> role = const Value.absent(),
    Value<int?> boundStorageId = const Value.absent(),
    Value<DateTime?> lastConnectedAt = const Value.absent(),
    DateTime? createdAt,
  }) => Server(
    id: id ?? this.id,
    name: name ?? this.name,
    baseUrl: baseUrl ?? this.baseUrl,
    username: username.present ? username.value : this.username,
    role: role.present ? role.value : this.role,
    boundStorageId: boundStorageId.present
        ? boundStorageId.value
        : this.boundStorageId,
    lastConnectedAt: lastConnectedAt.present
        ? lastConnectedAt.value
        : this.lastConnectedAt,
    createdAt: createdAt ?? this.createdAt,
  );
  Server copyWithCompanion(ServersCompanion data) {
    return Server(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      baseUrl: data.baseUrl.present ? data.baseUrl.value : this.baseUrl,
      username: data.username.present ? data.username.value : this.username,
      role: data.role.present ? data.role.value : this.role,
      boundStorageId: data.boundStorageId.present
          ? data.boundStorageId.value
          : this.boundStorageId,
      lastConnectedAt: data.lastConnectedAt.present
          ? data.lastConnectedAt.value
          : this.lastConnectedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Server(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('baseUrl: $baseUrl, ')
          ..write('username: $username, ')
          ..write('role: $role, ')
          ..write('boundStorageId: $boundStorageId, ')
          ..write('lastConnectedAt: $lastConnectedAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    baseUrl,
    username,
    role,
    boundStorageId,
    lastConnectedAt,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Server &&
          other.id == this.id &&
          other.name == this.name &&
          other.baseUrl == this.baseUrl &&
          other.username == this.username &&
          other.role == this.role &&
          other.boundStorageId == this.boundStorageId &&
          other.lastConnectedAt == this.lastConnectedAt &&
          other.createdAt == this.createdAt);
}

class ServersCompanion extends UpdateCompanion<Server> {
  final Value<int> id;
  final Value<String> name;
  final Value<String> baseUrl;
  final Value<String?> username;
  final Value<String?> role;
  final Value<int?> boundStorageId;
  final Value<DateTime?> lastConnectedAt;
  final Value<DateTime> createdAt;
  const ServersCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.baseUrl = const Value.absent(),
    this.username = const Value.absent(),
    this.role = const Value.absent(),
    this.boundStorageId = const Value.absent(),
    this.lastConnectedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  ServersCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required String baseUrl,
    this.username = const Value.absent(),
    this.role = const Value.absent(),
    this.boundStorageId = const Value.absent(),
    this.lastConnectedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
  }) : name = Value(name),
       baseUrl = Value(baseUrl);
  static Insertable<Server> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? baseUrl,
    Expression<String>? username,
    Expression<String>? role,
    Expression<int>? boundStorageId,
    Expression<DateTime>? lastConnectedAt,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (baseUrl != null) 'base_url': baseUrl,
      if (username != null) 'username': username,
      if (role != null) 'role': role,
      if (boundStorageId != null) 'bound_storage_id': boundStorageId,
      if (lastConnectedAt != null) 'last_connected_at': lastConnectedAt,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  ServersCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String>? baseUrl,
    Value<String?>? username,
    Value<String?>? role,
    Value<int?>? boundStorageId,
    Value<DateTime?>? lastConnectedAt,
    Value<DateTime>? createdAt,
  }) {
    return ServersCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      username: username ?? this.username,
      role: role ?? this.role,
      boundStorageId: boundStorageId ?? this.boundStorageId,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (baseUrl.present) {
      map['base_url'] = Variable<String>(baseUrl.value);
    }
    if (username.present) {
      map['username'] = Variable<String>(username.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (boundStorageId.present) {
      map['bound_storage_id'] = Variable<int>(boundStorageId.value);
    }
    if (lastConnectedAt.present) {
      map['last_connected_at'] = Variable<DateTime>(lastConnectedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ServersCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('baseUrl: $baseUrl, ')
          ..write('username: $username, ')
          ..write('role: $role, ')
          ..write('boundStorageId: $boundStorageId, ')
          ..write('lastConnectedAt: $lastConnectedAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $TransferTasksTable extends TransferTasks
    with TableInfo<$TransferTasksTable, TransferTask> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TransferTasksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<int> serverId = GeneratedColumn<int>(
    'server_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _directionMeta = const VerificationMeta(
    'direction',
  );
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storageIdMeta = const VerificationMeta(
    'storageId',
  );
  @override
  late final GeneratedColumn<int> storageId = GeneratedColumn<int>(
    'storage_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _remotePathMeta = const VerificationMeta(
    'remotePath',
  );
  @override
  late final GeneratedColumn<String> remotePath = GeneratedColumn<String>(
    'remote_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _localPathMeta = const VerificationMeta(
    'localPath',
  );
  @override
  late final GeneratedColumn<String> localPath = GeneratedColumn<String>(
    'local_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fileNameMeta = const VerificationMeta(
    'fileName',
  );
  @override
  late final GeneratedColumn<String> fileName = GeneratedColumn<String>(
    'file_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _totalBytesMeta = const VerificationMeta(
    'totalBytes',
  );
  @override
  late final GeneratedColumn<int> totalBytes = GeneratedColumn<int>(
    'total_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _transferredBytesMeta = const VerificationMeta(
    'transferredBytes',
  );
  @override
  late final GeneratedColumn<int> transferredBytes = GeneratedColumn<int>(
    'transferred_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _uploadModeMeta = const VerificationMeta(
    'uploadMode',
  );
  @override
  late final GeneratedColumn<String> uploadMode = GeneratedColumn<String>(
    'upload_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('single'),
  );
  static const VerificationMeta _remoteUploadIdMeta = const VerificationMeta(
    'remoteUploadId',
  );
  @override
  late final GeneratedColumn<String> remoteUploadId = GeneratedColumn<String>(
    'remote_upload_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _chunkSizeMeta = const VerificationMeta(
    'chunkSize',
  );
  @override
  late final GeneratedColumn<int> chunkSize = GeneratedColumn<int>(
    'chunk_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(5242880),
  );
  static const VerificationMeta _uploadedPartsJsonMeta = const VerificationMeta(
    'uploadedPartsJson',
  );
  @override
  late final GeneratedColumn<String> uploadedPartsJson =
      GeneratedColumn<String>(
        'uploaded_parts_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('[]'),
      );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('queued'),
  );
  static const VerificationMeta _errorKeyMeta = const VerificationMeta(
    'errorKey',
  );
  @override
  late final GeneratedColumn<String> errorKey = GeneratedColumn<String>(
    'error_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _overwriteMeta = const VerificationMeta(
    'overwrite',
  );
  @override
  late final GeneratedColumn<bool> overwrite = GeneratedColumn<bool>(
    'overwrite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("overwrite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    serverId,
    direction,
    storageId,
    remotePath,
    localPath,
    fileName,
    totalBytes,
    transferredBytes,
    uploadMode,
    remoteUploadId,
    chunkSize,
    uploadedPartsJson,
    status,
    errorKey,
    overwrite,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transfer_tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransferTask> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    } else if (isInserting) {
      context.missing(_serverIdMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('storage_id')) {
      context.handle(
        _storageIdMeta,
        storageId.isAcceptableOrUnknown(data['storage_id']!, _storageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storageIdMeta);
    }
    if (data.containsKey('remote_path')) {
      context.handle(
        _remotePathMeta,
        remotePath.isAcceptableOrUnknown(data['remote_path']!, _remotePathMeta),
      );
    } else if (isInserting) {
      context.missing(_remotePathMeta);
    }
    if (data.containsKey('local_path')) {
      context.handle(
        _localPathMeta,
        localPath.isAcceptableOrUnknown(data['local_path']!, _localPathMeta),
      );
    } else if (isInserting) {
      context.missing(_localPathMeta);
    }
    if (data.containsKey('file_name')) {
      context.handle(
        _fileNameMeta,
        fileName.isAcceptableOrUnknown(data['file_name']!, _fileNameMeta),
      );
    } else if (isInserting) {
      context.missing(_fileNameMeta);
    }
    if (data.containsKey('total_bytes')) {
      context.handle(
        _totalBytesMeta,
        totalBytes.isAcceptableOrUnknown(data['total_bytes']!, _totalBytesMeta),
      );
    }
    if (data.containsKey('transferred_bytes')) {
      context.handle(
        _transferredBytesMeta,
        transferredBytes.isAcceptableOrUnknown(
          data['transferred_bytes']!,
          _transferredBytesMeta,
        ),
      );
    }
    if (data.containsKey('upload_mode')) {
      context.handle(
        _uploadModeMeta,
        uploadMode.isAcceptableOrUnknown(data['upload_mode']!, _uploadModeMeta),
      );
    }
    if (data.containsKey('remote_upload_id')) {
      context.handle(
        _remoteUploadIdMeta,
        remoteUploadId.isAcceptableOrUnknown(
          data['remote_upload_id']!,
          _remoteUploadIdMeta,
        ),
      );
    }
    if (data.containsKey('chunk_size')) {
      context.handle(
        _chunkSizeMeta,
        chunkSize.isAcceptableOrUnknown(data['chunk_size']!, _chunkSizeMeta),
      );
    }
    if (data.containsKey('uploaded_parts_json')) {
      context.handle(
        _uploadedPartsJsonMeta,
        uploadedPartsJson.isAcceptableOrUnknown(
          data['uploaded_parts_json']!,
          _uploadedPartsJsonMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('error_key')) {
      context.handle(
        _errorKeyMeta,
        errorKey.isAcceptableOrUnknown(data['error_key']!, _errorKeyMeta),
      );
    }
    if (data.containsKey('overwrite')) {
      context.handle(
        _overwriteMeta,
        overwrite.isAcceptableOrUnknown(data['overwrite']!, _overwriteMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TransferTask map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransferTask(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_id'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      storageId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}storage_id'],
      )!,
      remotePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_path'],
      )!,
      localPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_path'],
      )!,
      fileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_name'],
      )!,
      totalBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_bytes'],
      )!,
      transferredBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}transferred_bytes'],
      )!,
      uploadMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}upload_mode'],
      )!,
      remoteUploadId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_upload_id'],
      ),
      chunkSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}chunk_size'],
      )!,
      uploadedPartsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uploaded_parts_json'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      errorKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_key'],
      ),
      overwrite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}overwrite'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $TransferTasksTable createAlias(String alias) {
    return $TransferTasksTable(attachedDatabase, alias);
  }
}

class TransferTask extends DataClass implements Insertable<TransferTask> {
  final String id;
  final int serverId;
  final String direction;
  final int storageId;
  final String remotePath;
  final String localPath;
  final String fileName;
  final int totalBytes;
  final int transferredBytes;
  final String uploadMode;
  final String? remoteUploadId;
  final int chunkSize;
  final String uploadedPartsJson;
  final String status;
  final String? errorKey;
  final bool overwrite;
  final DateTime createdAt;
  final DateTime updatedAt;
  const TransferTask({
    required this.id,
    required this.serverId,
    required this.direction,
    required this.storageId,
    required this.remotePath,
    required this.localPath,
    required this.fileName,
    required this.totalBytes,
    required this.transferredBytes,
    required this.uploadMode,
    this.remoteUploadId,
    required this.chunkSize,
    required this.uploadedPartsJson,
    required this.status,
    this.errorKey,
    required this.overwrite,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['server_id'] = Variable<int>(serverId);
    map['direction'] = Variable<String>(direction);
    map['storage_id'] = Variable<int>(storageId);
    map['remote_path'] = Variable<String>(remotePath);
    map['local_path'] = Variable<String>(localPath);
    map['file_name'] = Variable<String>(fileName);
    map['total_bytes'] = Variable<int>(totalBytes);
    map['transferred_bytes'] = Variable<int>(transferredBytes);
    map['upload_mode'] = Variable<String>(uploadMode);
    if (!nullToAbsent || remoteUploadId != null) {
      map['remote_upload_id'] = Variable<String>(remoteUploadId);
    }
    map['chunk_size'] = Variable<int>(chunkSize);
    map['uploaded_parts_json'] = Variable<String>(uploadedPartsJson);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || errorKey != null) {
      map['error_key'] = Variable<String>(errorKey);
    }
    map['overwrite'] = Variable<bool>(overwrite);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  TransferTasksCompanion toCompanion(bool nullToAbsent) {
    return TransferTasksCompanion(
      id: Value(id),
      serverId: Value(serverId),
      direction: Value(direction),
      storageId: Value(storageId),
      remotePath: Value(remotePath),
      localPath: Value(localPath),
      fileName: Value(fileName),
      totalBytes: Value(totalBytes),
      transferredBytes: Value(transferredBytes),
      uploadMode: Value(uploadMode),
      remoteUploadId: remoteUploadId == null && nullToAbsent
          ? const Value.absent()
          : Value(remoteUploadId),
      chunkSize: Value(chunkSize),
      uploadedPartsJson: Value(uploadedPartsJson),
      status: Value(status),
      errorKey: errorKey == null && nullToAbsent
          ? const Value.absent()
          : Value(errorKey),
      overwrite: Value(overwrite),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory TransferTask.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransferTask(
      id: serializer.fromJson<String>(json['id']),
      serverId: serializer.fromJson<int>(json['serverId']),
      direction: serializer.fromJson<String>(json['direction']),
      storageId: serializer.fromJson<int>(json['storageId']),
      remotePath: serializer.fromJson<String>(json['remotePath']),
      localPath: serializer.fromJson<String>(json['localPath']),
      fileName: serializer.fromJson<String>(json['fileName']),
      totalBytes: serializer.fromJson<int>(json['totalBytes']),
      transferredBytes: serializer.fromJson<int>(json['transferredBytes']),
      uploadMode: serializer.fromJson<String>(json['uploadMode']),
      remoteUploadId: serializer.fromJson<String?>(json['remoteUploadId']),
      chunkSize: serializer.fromJson<int>(json['chunkSize']),
      uploadedPartsJson: serializer.fromJson<String>(json['uploadedPartsJson']),
      status: serializer.fromJson<String>(json['status']),
      errorKey: serializer.fromJson<String?>(json['errorKey']),
      overwrite: serializer.fromJson<bool>(json['overwrite']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'serverId': serializer.toJson<int>(serverId),
      'direction': serializer.toJson<String>(direction),
      'storageId': serializer.toJson<int>(storageId),
      'remotePath': serializer.toJson<String>(remotePath),
      'localPath': serializer.toJson<String>(localPath),
      'fileName': serializer.toJson<String>(fileName),
      'totalBytes': serializer.toJson<int>(totalBytes),
      'transferredBytes': serializer.toJson<int>(transferredBytes),
      'uploadMode': serializer.toJson<String>(uploadMode),
      'remoteUploadId': serializer.toJson<String?>(remoteUploadId),
      'chunkSize': serializer.toJson<int>(chunkSize),
      'uploadedPartsJson': serializer.toJson<String>(uploadedPartsJson),
      'status': serializer.toJson<String>(status),
      'errorKey': serializer.toJson<String?>(errorKey),
      'overwrite': serializer.toJson<bool>(overwrite),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  TransferTask copyWith({
    String? id,
    int? serverId,
    String? direction,
    int? storageId,
    String? remotePath,
    String? localPath,
    String? fileName,
    int? totalBytes,
    int? transferredBytes,
    String? uploadMode,
    Value<String?> remoteUploadId = const Value.absent(),
    int? chunkSize,
    String? uploadedPartsJson,
    String? status,
    Value<String?> errorKey = const Value.absent(),
    bool? overwrite,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => TransferTask(
    id: id ?? this.id,
    serverId: serverId ?? this.serverId,
    direction: direction ?? this.direction,
    storageId: storageId ?? this.storageId,
    remotePath: remotePath ?? this.remotePath,
    localPath: localPath ?? this.localPath,
    fileName: fileName ?? this.fileName,
    totalBytes: totalBytes ?? this.totalBytes,
    transferredBytes: transferredBytes ?? this.transferredBytes,
    uploadMode: uploadMode ?? this.uploadMode,
    remoteUploadId: remoteUploadId.present
        ? remoteUploadId.value
        : this.remoteUploadId,
    chunkSize: chunkSize ?? this.chunkSize,
    uploadedPartsJson: uploadedPartsJson ?? this.uploadedPartsJson,
    status: status ?? this.status,
    errorKey: errorKey.present ? errorKey.value : this.errorKey,
    overwrite: overwrite ?? this.overwrite,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  TransferTask copyWithCompanion(TransferTasksCompanion data) {
    return TransferTask(
      id: data.id.present ? data.id.value : this.id,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      direction: data.direction.present ? data.direction.value : this.direction,
      storageId: data.storageId.present ? data.storageId.value : this.storageId,
      remotePath: data.remotePath.present
          ? data.remotePath.value
          : this.remotePath,
      localPath: data.localPath.present ? data.localPath.value : this.localPath,
      fileName: data.fileName.present ? data.fileName.value : this.fileName,
      totalBytes: data.totalBytes.present
          ? data.totalBytes.value
          : this.totalBytes,
      transferredBytes: data.transferredBytes.present
          ? data.transferredBytes.value
          : this.transferredBytes,
      uploadMode: data.uploadMode.present
          ? data.uploadMode.value
          : this.uploadMode,
      remoteUploadId: data.remoteUploadId.present
          ? data.remoteUploadId.value
          : this.remoteUploadId,
      chunkSize: data.chunkSize.present ? data.chunkSize.value : this.chunkSize,
      uploadedPartsJson: data.uploadedPartsJson.present
          ? data.uploadedPartsJson.value
          : this.uploadedPartsJson,
      status: data.status.present ? data.status.value : this.status,
      errorKey: data.errorKey.present ? data.errorKey.value : this.errorKey,
      overwrite: data.overwrite.present ? data.overwrite.value : this.overwrite,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransferTask(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('direction: $direction, ')
          ..write('storageId: $storageId, ')
          ..write('remotePath: $remotePath, ')
          ..write('localPath: $localPath, ')
          ..write('fileName: $fileName, ')
          ..write('totalBytes: $totalBytes, ')
          ..write('transferredBytes: $transferredBytes, ')
          ..write('uploadMode: $uploadMode, ')
          ..write('remoteUploadId: $remoteUploadId, ')
          ..write('chunkSize: $chunkSize, ')
          ..write('uploadedPartsJson: $uploadedPartsJson, ')
          ..write('status: $status, ')
          ..write('errorKey: $errorKey, ')
          ..write('overwrite: $overwrite, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    serverId,
    direction,
    storageId,
    remotePath,
    localPath,
    fileName,
    totalBytes,
    transferredBytes,
    uploadMode,
    remoteUploadId,
    chunkSize,
    uploadedPartsJson,
    status,
    errorKey,
    overwrite,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransferTask &&
          other.id == this.id &&
          other.serverId == this.serverId &&
          other.direction == this.direction &&
          other.storageId == this.storageId &&
          other.remotePath == this.remotePath &&
          other.localPath == this.localPath &&
          other.fileName == this.fileName &&
          other.totalBytes == this.totalBytes &&
          other.transferredBytes == this.transferredBytes &&
          other.uploadMode == this.uploadMode &&
          other.remoteUploadId == this.remoteUploadId &&
          other.chunkSize == this.chunkSize &&
          other.uploadedPartsJson == this.uploadedPartsJson &&
          other.status == this.status &&
          other.errorKey == this.errorKey &&
          other.overwrite == this.overwrite &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class TransferTasksCompanion extends UpdateCompanion<TransferTask> {
  final Value<String> id;
  final Value<int> serverId;
  final Value<String> direction;
  final Value<int> storageId;
  final Value<String> remotePath;
  final Value<String> localPath;
  final Value<String> fileName;
  final Value<int> totalBytes;
  final Value<int> transferredBytes;
  final Value<String> uploadMode;
  final Value<String?> remoteUploadId;
  final Value<int> chunkSize;
  final Value<String> uploadedPartsJson;
  final Value<String> status;
  final Value<String?> errorKey;
  final Value<bool> overwrite;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const TransferTasksCompanion({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    this.direction = const Value.absent(),
    this.storageId = const Value.absent(),
    this.remotePath = const Value.absent(),
    this.localPath = const Value.absent(),
    this.fileName = const Value.absent(),
    this.totalBytes = const Value.absent(),
    this.transferredBytes = const Value.absent(),
    this.uploadMode = const Value.absent(),
    this.remoteUploadId = const Value.absent(),
    this.chunkSize = const Value.absent(),
    this.uploadedPartsJson = const Value.absent(),
    this.status = const Value.absent(),
    this.errorKey = const Value.absent(),
    this.overwrite = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransferTasksCompanion.insert({
    required String id,
    required int serverId,
    required String direction,
    required int storageId,
    required String remotePath,
    required String localPath,
    required String fileName,
    this.totalBytes = const Value.absent(),
    this.transferredBytes = const Value.absent(),
    this.uploadMode = const Value.absent(),
    this.remoteUploadId = const Value.absent(),
    this.chunkSize = const Value.absent(),
    this.uploadedPartsJson = const Value.absent(),
    this.status = const Value.absent(),
    this.errorKey = const Value.absent(),
    this.overwrite = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       serverId = Value(serverId),
       direction = Value(direction),
       storageId = Value(storageId),
       remotePath = Value(remotePath),
       localPath = Value(localPath),
       fileName = Value(fileName);
  static Insertable<TransferTask> custom({
    Expression<String>? id,
    Expression<int>? serverId,
    Expression<String>? direction,
    Expression<int>? storageId,
    Expression<String>? remotePath,
    Expression<String>? localPath,
    Expression<String>? fileName,
    Expression<int>? totalBytes,
    Expression<int>? transferredBytes,
    Expression<String>? uploadMode,
    Expression<String>? remoteUploadId,
    Expression<int>? chunkSize,
    Expression<String>? uploadedPartsJson,
    Expression<String>? status,
    Expression<String>? errorKey,
    Expression<bool>? overwrite,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (serverId != null) 'server_id': serverId,
      if (direction != null) 'direction': direction,
      if (storageId != null) 'storage_id': storageId,
      if (remotePath != null) 'remote_path': remotePath,
      if (localPath != null) 'local_path': localPath,
      if (fileName != null) 'file_name': fileName,
      if (totalBytes != null) 'total_bytes': totalBytes,
      if (transferredBytes != null) 'transferred_bytes': transferredBytes,
      if (uploadMode != null) 'upload_mode': uploadMode,
      if (remoteUploadId != null) 'remote_upload_id': remoteUploadId,
      if (chunkSize != null) 'chunk_size': chunkSize,
      if (uploadedPartsJson != null) 'uploaded_parts_json': uploadedPartsJson,
      if (status != null) 'status': status,
      if (errorKey != null) 'error_key': errorKey,
      if (overwrite != null) 'overwrite': overwrite,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransferTasksCompanion copyWith({
    Value<String>? id,
    Value<int>? serverId,
    Value<String>? direction,
    Value<int>? storageId,
    Value<String>? remotePath,
    Value<String>? localPath,
    Value<String>? fileName,
    Value<int>? totalBytes,
    Value<int>? transferredBytes,
    Value<String>? uploadMode,
    Value<String?>? remoteUploadId,
    Value<int>? chunkSize,
    Value<String>? uploadedPartsJson,
    Value<String>? status,
    Value<String?>? errorKey,
    Value<bool>? overwrite,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return TransferTasksCompanion(
      id: id ?? this.id,
      serverId: serverId ?? this.serverId,
      direction: direction ?? this.direction,
      storageId: storageId ?? this.storageId,
      remotePath: remotePath ?? this.remotePath,
      localPath: localPath ?? this.localPath,
      fileName: fileName ?? this.fileName,
      totalBytes: totalBytes ?? this.totalBytes,
      transferredBytes: transferredBytes ?? this.transferredBytes,
      uploadMode: uploadMode ?? this.uploadMode,
      remoteUploadId: remoteUploadId ?? this.remoteUploadId,
      chunkSize: chunkSize ?? this.chunkSize,
      uploadedPartsJson: uploadedPartsJson ?? this.uploadedPartsJson,
      status: status ?? this.status,
      errorKey: errorKey ?? this.errorKey,
      overwrite: overwrite ?? this.overwrite,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<int>(serverId.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (storageId.present) {
      map['storage_id'] = Variable<int>(storageId.value);
    }
    if (remotePath.present) {
      map['remote_path'] = Variable<String>(remotePath.value);
    }
    if (localPath.present) {
      map['local_path'] = Variable<String>(localPath.value);
    }
    if (fileName.present) {
      map['file_name'] = Variable<String>(fileName.value);
    }
    if (totalBytes.present) {
      map['total_bytes'] = Variable<int>(totalBytes.value);
    }
    if (transferredBytes.present) {
      map['transferred_bytes'] = Variable<int>(transferredBytes.value);
    }
    if (uploadMode.present) {
      map['upload_mode'] = Variable<String>(uploadMode.value);
    }
    if (remoteUploadId.present) {
      map['remote_upload_id'] = Variable<String>(remoteUploadId.value);
    }
    if (chunkSize.present) {
      map['chunk_size'] = Variable<int>(chunkSize.value);
    }
    if (uploadedPartsJson.present) {
      map['uploaded_parts_json'] = Variable<String>(uploadedPartsJson.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (errorKey.present) {
      map['error_key'] = Variable<String>(errorKey.value);
    }
    if (overwrite.present) {
      map['overwrite'] = Variable<bool>(overwrite.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransferTasksCompanion(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('direction: $direction, ')
          ..write('storageId: $storageId, ')
          ..write('remotePath: $remotePath, ')
          ..write('localPath: $localPath, ')
          ..write('fileName: $fileName, ')
          ..write('totalBytes: $totalBytes, ')
          ..write('transferredBytes: $transferredBytes, ')
          ..write('uploadMode: $uploadMode, ')
          ..write('remoteUploadId: $remoteUploadId, ')
          ..write('chunkSize: $chunkSize, ')
          ..write('uploadedPartsJson: $uploadedPartsJson, ')
          ..write('status: $status, ')
          ..write('errorKey: $errorKey, ')
          ..write('overwrite: $overwrite, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RecentItemsTable extends RecentItems
    with TableInfo<$RecentItemsTable, RecentItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RecentItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<int> serverId = GeneratedColumn<int>(
    'server_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storageIdMeta = const VerificationMeta(
    'storageId',
  );
  @override
  late final GeneratedColumn<int> storageId = GeneratedColumn<int>(
    'storage_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _remotePathMeta = const VerificationMeta(
    'remotePath',
  );
  @override
  late final GeneratedColumn<String> remotePath = GeneratedColumn<String>(
    'remote_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDirMeta = const VerificationMeta('isDir');
  @override
  late final GeneratedColumn<bool> isDir = GeneratedColumn<bool>(
    'is_dir',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_dir" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sizeBytesMeta = const VerificationMeta(
    'sizeBytes',
  );
  @override
  late final GeneratedColumn<int> sizeBytes = GeneratedColumn<int>(
    'size_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _viewedAtMeta = const VerificationMeta(
    'viewedAt',
  );
  @override
  late final GeneratedColumn<DateTime> viewedAt = GeneratedColumn<DateTime>(
    'viewed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    serverId,
    storageId,
    remotePath,
    name,
    isDir,
    sizeBytes,
    viewedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'recent_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<RecentItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    } else if (isInserting) {
      context.missing(_serverIdMeta);
    }
    if (data.containsKey('storage_id')) {
      context.handle(
        _storageIdMeta,
        storageId.isAcceptableOrUnknown(data['storage_id']!, _storageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storageIdMeta);
    }
    if (data.containsKey('remote_path')) {
      context.handle(
        _remotePathMeta,
        remotePath.isAcceptableOrUnknown(data['remote_path']!, _remotePathMeta),
      );
    } else if (isInserting) {
      context.missing(_remotePathMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('is_dir')) {
      context.handle(
        _isDirMeta,
        isDir.isAcceptableOrUnknown(data['is_dir']!, _isDirMeta),
      );
    }
    if (data.containsKey('size_bytes')) {
      context.handle(
        _sizeBytesMeta,
        sizeBytes.isAcceptableOrUnknown(data['size_bytes']!, _sizeBytesMeta),
      );
    }
    if (data.containsKey('viewed_at')) {
      context.handle(
        _viewedAtMeta,
        viewedAt.isAcceptableOrUnknown(data['viewed_at']!, _viewedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RecentItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RecentItem(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_id'],
      )!,
      storageId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}storage_id'],
      )!,
      remotePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_path'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      isDir: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_dir'],
      )!,
      sizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size_bytes'],
      )!,
      viewedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}viewed_at'],
      )!,
    );
  }

  @override
  $RecentItemsTable createAlias(String alias) {
    return $RecentItemsTable(attachedDatabase, alias);
  }
}

class RecentItem extends DataClass implements Insertable<RecentItem> {
  final int id;
  final int serverId;
  final int storageId;
  final String remotePath;
  final String name;
  final bool isDir;
  final int sizeBytes;
  final DateTime viewedAt;
  const RecentItem({
    required this.id,
    required this.serverId,
    required this.storageId,
    required this.remotePath,
    required this.name,
    required this.isDir,
    required this.sizeBytes,
    required this.viewedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['server_id'] = Variable<int>(serverId);
    map['storage_id'] = Variable<int>(storageId);
    map['remote_path'] = Variable<String>(remotePath);
    map['name'] = Variable<String>(name);
    map['is_dir'] = Variable<bool>(isDir);
    map['size_bytes'] = Variable<int>(sizeBytes);
    map['viewed_at'] = Variable<DateTime>(viewedAt);
    return map;
  }

  RecentItemsCompanion toCompanion(bool nullToAbsent) {
    return RecentItemsCompanion(
      id: Value(id),
      serverId: Value(serverId),
      storageId: Value(storageId),
      remotePath: Value(remotePath),
      name: Value(name),
      isDir: Value(isDir),
      sizeBytes: Value(sizeBytes),
      viewedAt: Value(viewedAt),
    );
  }

  factory RecentItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RecentItem(
      id: serializer.fromJson<int>(json['id']),
      serverId: serializer.fromJson<int>(json['serverId']),
      storageId: serializer.fromJson<int>(json['storageId']),
      remotePath: serializer.fromJson<String>(json['remotePath']),
      name: serializer.fromJson<String>(json['name']),
      isDir: serializer.fromJson<bool>(json['isDir']),
      sizeBytes: serializer.fromJson<int>(json['sizeBytes']),
      viewedAt: serializer.fromJson<DateTime>(json['viewedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'serverId': serializer.toJson<int>(serverId),
      'storageId': serializer.toJson<int>(storageId),
      'remotePath': serializer.toJson<String>(remotePath),
      'name': serializer.toJson<String>(name),
      'isDir': serializer.toJson<bool>(isDir),
      'sizeBytes': serializer.toJson<int>(sizeBytes),
      'viewedAt': serializer.toJson<DateTime>(viewedAt),
    };
  }

  RecentItem copyWith({
    int? id,
    int? serverId,
    int? storageId,
    String? remotePath,
    String? name,
    bool? isDir,
    int? sizeBytes,
    DateTime? viewedAt,
  }) => RecentItem(
    id: id ?? this.id,
    serverId: serverId ?? this.serverId,
    storageId: storageId ?? this.storageId,
    remotePath: remotePath ?? this.remotePath,
    name: name ?? this.name,
    isDir: isDir ?? this.isDir,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    viewedAt: viewedAt ?? this.viewedAt,
  );
  RecentItem copyWithCompanion(RecentItemsCompanion data) {
    return RecentItem(
      id: data.id.present ? data.id.value : this.id,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      storageId: data.storageId.present ? data.storageId.value : this.storageId,
      remotePath: data.remotePath.present
          ? data.remotePath.value
          : this.remotePath,
      name: data.name.present ? data.name.value : this.name,
      isDir: data.isDir.present ? data.isDir.value : this.isDir,
      sizeBytes: data.sizeBytes.present ? data.sizeBytes.value : this.sizeBytes,
      viewedAt: data.viewedAt.present ? data.viewedAt.value : this.viewedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RecentItem(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('storageId: $storageId, ')
          ..write('remotePath: $remotePath, ')
          ..write('name: $name, ')
          ..write('isDir: $isDir, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('viewedAt: $viewedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    serverId,
    storageId,
    remotePath,
    name,
    isDir,
    sizeBytes,
    viewedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RecentItem &&
          other.id == this.id &&
          other.serverId == this.serverId &&
          other.storageId == this.storageId &&
          other.remotePath == this.remotePath &&
          other.name == this.name &&
          other.isDir == this.isDir &&
          other.sizeBytes == this.sizeBytes &&
          other.viewedAt == this.viewedAt);
}

class RecentItemsCompanion extends UpdateCompanion<RecentItem> {
  final Value<int> id;
  final Value<int> serverId;
  final Value<int> storageId;
  final Value<String> remotePath;
  final Value<String> name;
  final Value<bool> isDir;
  final Value<int> sizeBytes;
  final Value<DateTime> viewedAt;
  const RecentItemsCompanion({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    this.storageId = const Value.absent(),
    this.remotePath = const Value.absent(),
    this.name = const Value.absent(),
    this.isDir = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.viewedAt = const Value.absent(),
  });
  RecentItemsCompanion.insert({
    this.id = const Value.absent(),
    required int serverId,
    required int storageId,
    required String remotePath,
    required String name,
    this.isDir = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.viewedAt = const Value.absent(),
  }) : serverId = Value(serverId),
       storageId = Value(storageId),
       remotePath = Value(remotePath),
       name = Value(name);
  static Insertable<RecentItem> custom({
    Expression<int>? id,
    Expression<int>? serverId,
    Expression<int>? storageId,
    Expression<String>? remotePath,
    Expression<String>? name,
    Expression<bool>? isDir,
    Expression<int>? sizeBytes,
    Expression<DateTime>? viewedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (serverId != null) 'server_id': serverId,
      if (storageId != null) 'storage_id': storageId,
      if (remotePath != null) 'remote_path': remotePath,
      if (name != null) 'name': name,
      if (isDir != null) 'is_dir': isDir,
      if (sizeBytes != null) 'size_bytes': sizeBytes,
      if (viewedAt != null) 'viewed_at': viewedAt,
    });
  }

  RecentItemsCompanion copyWith({
    Value<int>? id,
    Value<int>? serverId,
    Value<int>? storageId,
    Value<String>? remotePath,
    Value<String>? name,
    Value<bool>? isDir,
    Value<int>? sizeBytes,
    Value<DateTime>? viewedAt,
  }) {
    return RecentItemsCompanion(
      id: id ?? this.id,
      serverId: serverId ?? this.serverId,
      storageId: storageId ?? this.storageId,
      remotePath: remotePath ?? this.remotePath,
      name: name ?? this.name,
      isDir: isDir ?? this.isDir,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      viewedAt: viewedAt ?? this.viewedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<int>(serverId.value);
    }
    if (storageId.present) {
      map['storage_id'] = Variable<int>(storageId.value);
    }
    if (remotePath.present) {
      map['remote_path'] = Variable<String>(remotePath.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (isDir.present) {
      map['is_dir'] = Variable<bool>(isDir.value);
    }
    if (sizeBytes.present) {
      map['size_bytes'] = Variable<int>(sizeBytes.value);
    }
    if (viewedAt.present) {
      map['viewed_at'] = Variable<DateTime>(viewedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RecentItemsCompanion(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('storageId: $storageId, ')
          ..write('remotePath: $remotePath, ')
          ..write('name: $name, ')
          ..write('isDir: $isDir, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('viewedAt: $viewedAt')
          ..write(')'))
        .toString();
  }
}

class $SearchHistoriesTable extends SearchHistories
    with TableInfo<$SearchHistoriesTable, SearchHistory> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SearchHistoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<int> serverId = GeneratedColumn<int>(
    'server_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _queryMeta = const VerificationMeta('query');
  @override
  late final GeneratedColumn<String> query = GeneratedColumn<String>(
    'query',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 200,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _searchedAtMeta = const VerificationMeta(
    'searchedAt',
  );
  @override
  late final GeneratedColumn<DateTime> searchedAt = GeneratedColumn<DateTime>(
    'searched_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [id, serverId, query, searchedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'search_histories';
  @override
  VerificationContext validateIntegrity(
    Insertable<SearchHistory> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    } else if (isInserting) {
      context.missing(_serverIdMeta);
    }
    if (data.containsKey('query')) {
      context.handle(
        _queryMeta,
        query.isAcceptableOrUnknown(data['query']!, _queryMeta),
      );
    } else if (isInserting) {
      context.missing(_queryMeta);
    }
    if (data.containsKey('searched_at')) {
      context.handle(
        _searchedAtMeta,
        searchedAt.isAcceptableOrUnknown(data['searched_at']!, _searchedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SearchHistory map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SearchHistory(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_id'],
      )!,
      query: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}query'],
      )!,
      searchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}searched_at'],
      )!,
    );
  }

  @override
  $SearchHistoriesTable createAlias(String alias) {
    return $SearchHistoriesTable(attachedDatabase, alias);
  }
}

class SearchHistory extends DataClass implements Insertable<SearchHistory> {
  final int id;
  final int serverId;
  final String query;
  final DateTime searchedAt;
  const SearchHistory({
    required this.id,
    required this.serverId,
    required this.query,
    required this.searchedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['server_id'] = Variable<int>(serverId);
    map['query'] = Variable<String>(query);
    map['searched_at'] = Variable<DateTime>(searchedAt);
    return map;
  }

  SearchHistoriesCompanion toCompanion(bool nullToAbsent) {
    return SearchHistoriesCompanion(
      id: Value(id),
      serverId: Value(serverId),
      query: Value(query),
      searchedAt: Value(searchedAt),
    );
  }

  factory SearchHistory.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SearchHistory(
      id: serializer.fromJson<int>(json['id']),
      serverId: serializer.fromJson<int>(json['serverId']),
      query: serializer.fromJson<String>(json['query']),
      searchedAt: serializer.fromJson<DateTime>(json['searchedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'serverId': serializer.toJson<int>(serverId),
      'query': serializer.toJson<String>(query),
      'searchedAt': serializer.toJson<DateTime>(searchedAt),
    };
  }

  SearchHistory copyWith({
    int? id,
    int? serverId,
    String? query,
    DateTime? searchedAt,
  }) => SearchHistory(
    id: id ?? this.id,
    serverId: serverId ?? this.serverId,
    query: query ?? this.query,
    searchedAt: searchedAt ?? this.searchedAt,
  );
  SearchHistory copyWithCompanion(SearchHistoriesCompanion data) {
    return SearchHistory(
      id: data.id.present ? data.id.value : this.id,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      query: data.query.present ? data.query.value : this.query,
      searchedAt: data.searchedAt.present
          ? data.searchedAt.value
          : this.searchedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SearchHistory(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('query: $query, ')
          ..write('searchedAt: $searchedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, serverId, query, searchedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SearchHistory &&
          other.id == this.id &&
          other.serverId == this.serverId &&
          other.query == this.query &&
          other.searchedAt == this.searchedAt);
}

class SearchHistoriesCompanion extends UpdateCompanion<SearchHistory> {
  final Value<int> id;
  final Value<int> serverId;
  final Value<String> query;
  final Value<DateTime> searchedAt;
  const SearchHistoriesCompanion({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    this.query = const Value.absent(),
    this.searchedAt = const Value.absent(),
  });
  SearchHistoriesCompanion.insert({
    this.id = const Value.absent(),
    required int serverId,
    required String query,
    this.searchedAt = const Value.absent(),
  }) : serverId = Value(serverId),
       query = Value(query);
  static Insertable<SearchHistory> custom({
    Expression<int>? id,
    Expression<int>? serverId,
    Expression<String>? query,
    Expression<DateTime>? searchedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (serverId != null) 'server_id': serverId,
      if (query != null) 'query': query,
      if (searchedAt != null) 'searched_at': searchedAt,
    });
  }

  SearchHistoriesCompanion copyWith({
    Value<int>? id,
    Value<int>? serverId,
    Value<String>? query,
    Value<DateTime>? searchedAt,
  }) {
    return SearchHistoriesCompanion(
      id: id ?? this.id,
      serverId: serverId ?? this.serverId,
      query: query ?? this.query,
      searchedAt: searchedAt ?? this.searchedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<int>(serverId.value);
    }
    if (query.present) {
      map['query'] = Variable<String>(query.value);
    }
    if (searchedAt.present) {
      map['searched_at'] = Variable<DateTime>(searchedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SearchHistoriesCompanion(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('query: $query, ')
          ..write('searchedAt: $searchedAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ServersTable servers = $ServersTable(this);
  late final $TransferTasksTable transferTasks = $TransferTasksTable(this);
  late final $RecentItemsTable recentItems = $RecentItemsTable(this);
  late final $SearchHistoriesTable searchHistories = $SearchHistoriesTable(
    this,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    servers,
    transferTasks,
    recentItems,
    searchHistories,
  ];
}

typedef $$ServersTableCreateCompanionBuilder =
    ServersCompanion Function({
      Value<int> id,
      required String name,
      required String baseUrl,
      Value<String?> username,
      Value<String?> role,
      Value<int?> boundStorageId,
      Value<DateTime?> lastConnectedAt,
      Value<DateTime> createdAt,
    });
typedef $$ServersTableUpdateCompanionBuilder =
    ServersCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<String> baseUrl,
      Value<String?> username,
      Value<String?> role,
      Value<int?> boundStorageId,
      Value<DateTime?> lastConnectedAt,
      Value<DateTime> createdAt,
    });

class $$ServersTableFilterComposer
    extends Composer<_$AppDatabase, $ServersTable> {
  $$ServersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseUrl => $composableBuilder(
    column: $table.baseUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get username => $composableBuilder(
    column: $table.username,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get boundStorageId => $composableBuilder(
    column: $table.boundStorageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastConnectedAt => $composableBuilder(
    column: $table.lastConnectedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ServersTableOrderingComposer
    extends Composer<_$AppDatabase, $ServersTable> {
  $$ServersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseUrl => $composableBuilder(
    column: $table.baseUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get username => $composableBuilder(
    column: $table.username,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get boundStorageId => $composableBuilder(
    column: $table.boundStorageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastConnectedAt => $composableBuilder(
    column: $table.lastConnectedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ServersTableAnnotationComposer
    extends Composer<_$AppDatabase, $ServersTable> {
  $$ServersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get baseUrl =>
      $composableBuilder(column: $table.baseUrl, builder: (column) => column);

  GeneratedColumn<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<int> get boundStorageId => $composableBuilder(
    column: $table.boundStorageId,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastConnectedAt => $composableBuilder(
    column: $table.lastConnectedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$ServersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ServersTable,
          Server,
          $$ServersTableFilterComposer,
          $$ServersTableOrderingComposer,
          $$ServersTableAnnotationComposer,
          $$ServersTableCreateCompanionBuilder,
          $$ServersTableUpdateCompanionBuilder,
          (Server, BaseReferences<_$AppDatabase, $ServersTable, Server>),
          Server,
          PrefetchHooks Function()
        > {
  $$ServersTableTableManager(_$AppDatabase db, $ServersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ServersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ServersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ServersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> baseUrl = const Value.absent(),
                Value<String?> username = const Value.absent(),
                Value<String?> role = const Value.absent(),
                Value<int?> boundStorageId = const Value.absent(),
                Value<DateTime?> lastConnectedAt = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => ServersCompanion(
                id: id,
                name: name,
                baseUrl: baseUrl,
                username: username,
                role: role,
                boundStorageId: boundStorageId,
                lastConnectedAt: lastConnectedAt,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required String baseUrl,
                Value<String?> username = const Value.absent(),
                Value<String?> role = const Value.absent(),
                Value<int?> boundStorageId = const Value.absent(),
                Value<DateTime?> lastConnectedAt = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => ServersCompanion.insert(
                id: id,
                name: name,
                baseUrl: baseUrl,
                username: username,
                role: role,
                boundStorageId: boundStorageId,
                lastConnectedAt: lastConnectedAt,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ServersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ServersTable,
      Server,
      $$ServersTableFilterComposer,
      $$ServersTableOrderingComposer,
      $$ServersTableAnnotationComposer,
      $$ServersTableCreateCompanionBuilder,
      $$ServersTableUpdateCompanionBuilder,
      (Server, BaseReferences<_$AppDatabase, $ServersTable, Server>),
      Server,
      PrefetchHooks Function()
    >;
typedef $$TransferTasksTableCreateCompanionBuilder =
    TransferTasksCompanion Function({
      required String id,
      required int serverId,
      required String direction,
      required int storageId,
      required String remotePath,
      required String localPath,
      required String fileName,
      Value<int> totalBytes,
      Value<int> transferredBytes,
      Value<String> uploadMode,
      Value<String?> remoteUploadId,
      Value<int> chunkSize,
      Value<String> uploadedPartsJson,
      Value<String> status,
      Value<String?> errorKey,
      Value<bool> overwrite,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });
typedef $$TransferTasksTableUpdateCompanionBuilder =
    TransferTasksCompanion Function({
      Value<String> id,
      Value<int> serverId,
      Value<String> direction,
      Value<int> storageId,
      Value<String> remotePath,
      Value<String> localPath,
      Value<String> fileName,
      Value<int> totalBytes,
      Value<int> transferredBytes,
      Value<String> uploadMode,
      Value<String?> remoteUploadId,
      Value<int> chunkSize,
      Value<String> uploadedPartsJson,
      Value<String> status,
      Value<String?> errorKey,
      Value<bool> overwrite,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$TransferTasksTableFilterComposer
    extends Composer<_$AppDatabase, $TransferTasksTable> {
  $$TransferTasksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get direction => $composableBuilder(
    column: $table.direction,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get storageId => $composableBuilder(
    column: $table.storageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remotePath => $composableBuilder(
    column: $table.remotePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localPath => $composableBuilder(
    column: $table.localPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get transferredBytes => $composableBuilder(
    column: $table.transferredBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uploadMode => $composableBuilder(
    column: $table.uploadMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remoteUploadId => $composableBuilder(
    column: $table.remoteUploadId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get chunkSize => $composableBuilder(
    column: $table.chunkSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uploadedPartsJson => $composableBuilder(
    column: $table.uploadedPartsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorKey => $composableBuilder(
    column: $table.errorKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get overwrite => $composableBuilder(
    column: $table.overwrite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TransferTasksTableOrderingComposer
    extends Composer<_$AppDatabase, $TransferTasksTable> {
  $$TransferTasksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get direction => $composableBuilder(
    column: $table.direction,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get storageId => $composableBuilder(
    column: $table.storageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remotePath => $composableBuilder(
    column: $table.remotePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localPath => $composableBuilder(
    column: $table.localPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get transferredBytes => $composableBuilder(
    column: $table.transferredBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uploadMode => $composableBuilder(
    column: $table.uploadMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remoteUploadId => $composableBuilder(
    column: $table.remoteUploadId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get chunkSize => $composableBuilder(
    column: $table.chunkSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uploadedPartsJson => $composableBuilder(
    column: $table.uploadedPartsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorKey => $composableBuilder(
    column: $table.errorKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get overwrite => $composableBuilder(
    column: $table.overwrite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TransferTasksTableAnnotationComposer
    extends Composer<_$AppDatabase, $TransferTasksTable> {
  $$TransferTasksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<int> get storageId =>
      $composableBuilder(column: $table.storageId, builder: (column) => column);

  GeneratedColumn<String> get remotePath => $composableBuilder(
    column: $table.remotePath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localPath =>
      $composableBuilder(column: $table.localPath, builder: (column) => column);

  GeneratedColumn<String> get fileName =>
      $composableBuilder(column: $table.fileName, builder: (column) => column);

  GeneratedColumn<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get transferredBytes => $composableBuilder(
    column: $table.transferredBytes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get uploadMode => $composableBuilder(
    column: $table.uploadMode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get remoteUploadId => $composableBuilder(
    column: $table.remoteUploadId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get chunkSize =>
      $composableBuilder(column: $table.chunkSize, builder: (column) => column);

  GeneratedColumn<String> get uploadedPartsJson => $composableBuilder(
    column: $table.uploadedPartsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get errorKey =>
      $composableBuilder(column: $table.errorKey, builder: (column) => column);

  GeneratedColumn<bool> get overwrite =>
      $composableBuilder(column: $table.overwrite, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$TransferTasksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TransferTasksTable,
          TransferTask,
          $$TransferTasksTableFilterComposer,
          $$TransferTasksTableOrderingComposer,
          $$TransferTasksTableAnnotationComposer,
          $$TransferTasksTableCreateCompanionBuilder,
          $$TransferTasksTableUpdateCompanionBuilder,
          (
            TransferTask,
            BaseReferences<_$AppDatabase, $TransferTasksTable, TransferTask>,
          ),
          TransferTask,
          PrefetchHooks Function()
        > {
  $$TransferTasksTableTableManager(_$AppDatabase db, $TransferTasksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TransferTasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TransferTasksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TransferTasksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> serverId = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<int> storageId = const Value.absent(),
                Value<String> remotePath = const Value.absent(),
                Value<String> localPath = const Value.absent(),
                Value<String> fileName = const Value.absent(),
                Value<int> totalBytes = const Value.absent(),
                Value<int> transferredBytes = const Value.absent(),
                Value<String> uploadMode = const Value.absent(),
                Value<String?> remoteUploadId = const Value.absent(),
                Value<int> chunkSize = const Value.absent(),
                Value<String> uploadedPartsJson = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> errorKey = const Value.absent(),
                Value<bool> overwrite = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransferTasksCompanion(
                id: id,
                serverId: serverId,
                direction: direction,
                storageId: storageId,
                remotePath: remotePath,
                localPath: localPath,
                fileName: fileName,
                totalBytes: totalBytes,
                transferredBytes: transferredBytes,
                uploadMode: uploadMode,
                remoteUploadId: remoteUploadId,
                chunkSize: chunkSize,
                uploadedPartsJson: uploadedPartsJson,
                status: status,
                errorKey: errorKey,
                overwrite: overwrite,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int serverId,
                required String direction,
                required int storageId,
                required String remotePath,
                required String localPath,
                required String fileName,
                Value<int> totalBytes = const Value.absent(),
                Value<int> transferredBytes = const Value.absent(),
                Value<String> uploadMode = const Value.absent(),
                Value<String?> remoteUploadId = const Value.absent(),
                Value<int> chunkSize = const Value.absent(),
                Value<String> uploadedPartsJson = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> errorKey = const Value.absent(),
                Value<bool> overwrite = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransferTasksCompanion.insert(
                id: id,
                serverId: serverId,
                direction: direction,
                storageId: storageId,
                remotePath: remotePath,
                localPath: localPath,
                fileName: fileName,
                totalBytes: totalBytes,
                transferredBytes: transferredBytes,
                uploadMode: uploadMode,
                remoteUploadId: remoteUploadId,
                chunkSize: chunkSize,
                uploadedPartsJson: uploadedPartsJson,
                status: status,
                errorKey: errorKey,
                overwrite: overwrite,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TransferTasksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TransferTasksTable,
      TransferTask,
      $$TransferTasksTableFilterComposer,
      $$TransferTasksTableOrderingComposer,
      $$TransferTasksTableAnnotationComposer,
      $$TransferTasksTableCreateCompanionBuilder,
      $$TransferTasksTableUpdateCompanionBuilder,
      (
        TransferTask,
        BaseReferences<_$AppDatabase, $TransferTasksTable, TransferTask>,
      ),
      TransferTask,
      PrefetchHooks Function()
    >;
typedef $$RecentItemsTableCreateCompanionBuilder =
    RecentItemsCompanion Function({
      Value<int> id,
      required int serverId,
      required int storageId,
      required String remotePath,
      required String name,
      Value<bool> isDir,
      Value<int> sizeBytes,
      Value<DateTime> viewedAt,
    });
typedef $$RecentItemsTableUpdateCompanionBuilder =
    RecentItemsCompanion Function({
      Value<int> id,
      Value<int> serverId,
      Value<int> storageId,
      Value<String> remotePath,
      Value<String> name,
      Value<bool> isDir,
      Value<int> sizeBytes,
      Value<DateTime> viewedAt,
    });

class $$RecentItemsTableFilterComposer
    extends Composer<_$AppDatabase, $RecentItemsTable> {
  $$RecentItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get storageId => $composableBuilder(
    column: $table.storageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remotePath => $composableBuilder(
    column: $table.remotePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDir => $composableBuilder(
    column: $table.isDir,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get viewedAt => $composableBuilder(
    column: $table.viewedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RecentItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $RecentItemsTable> {
  $$RecentItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get storageId => $composableBuilder(
    column: $table.storageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remotePath => $composableBuilder(
    column: $table.remotePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDir => $composableBuilder(
    column: $table.isDir,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get viewedAt => $composableBuilder(
    column: $table.viewedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RecentItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $RecentItemsTable> {
  $$RecentItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<int> get storageId =>
      $composableBuilder(column: $table.storageId, builder: (column) => column);

  GeneratedColumn<String> get remotePath => $composableBuilder(
    column: $table.remotePath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<bool> get isDir =>
      $composableBuilder(column: $table.isDir, builder: (column) => column);

  GeneratedColumn<int> get sizeBytes =>
      $composableBuilder(column: $table.sizeBytes, builder: (column) => column);

  GeneratedColumn<DateTime> get viewedAt =>
      $composableBuilder(column: $table.viewedAt, builder: (column) => column);
}

class $$RecentItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RecentItemsTable,
          RecentItem,
          $$RecentItemsTableFilterComposer,
          $$RecentItemsTableOrderingComposer,
          $$RecentItemsTableAnnotationComposer,
          $$RecentItemsTableCreateCompanionBuilder,
          $$RecentItemsTableUpdateCompanionBuilder,
          (
            RecentItem,
            BaseReferences<_$AppDatabase, $RecentItemsTable, RecentItem>,
          ),
          RecentItem,
          PrefetchHooks Function()
        > {
  $$RecentItemsTableTableManager(_$AppDatabase db, $RecentItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RecentItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RecentItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RecentItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> serverId = const Value.absent(),
                Value<int> storageId = const Value.absent(),
                Value<String> remotePath = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<bool> isDir = const Value.absent(),
                Value<int> sizeBytes = const Value.absent(),
                Value<DateTime> viewedAt = const Value.absent(),
              }) => RecentItemsCompanion(
                id: id,
                serverId: serverId,
                storageId: storageId,
                remotePath: remotePath,
                name: name,
                isDir: isDir,
                sizeBytes: sizeBytes,
                viewedAt: viewedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int serverId,
                required int storageId,
                required String remotePath,
                required String name,
                Value<bool> isDir = const Value.absent(),
                Value<int> sizeBytes = const Value.absent(),
                Value<DateTime> viewedAt = const Value.absent(),
              }) => RecentItemsCompanion.insert(
                id: id,
                serverId: serverId,
                storageId: storageId,
                remotePath: remotePath,
                name: name,
                isDir: isDir,
                sizeBytes: sizeBytes,
                viewedAt: viewedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RecentItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RecentItemsTable,
      RecentItem,
      $$RecentItemsTableFilterComposer,
      $$RecentItemsTableOrderingComposer,
      $$RecentItemsTableAnnotationComposer,
      $$RecentItemsTableCreateCompanionBuilder,
      $$RecentItemsTableUpdateCompanionBuilder,
      (
        RecentItem,
        BaseReferences<_$AppDatabase, $RecentItemsTable, RecentItem>,
      ),
      RecentItem,
      PrefetchHooks Function()
    >;
typedef $$SearchHistoriesTableCreateCompanionBuilder =
    SearchHistoriesCompanion Function({
      Value<int> id,
      required int serverId,
      required String query,
      Value<DateTime> searchedAt,
    });
typedef $$SearchHistoriesTableUpdateCompanionBuilder =
    SearchHistoriesCompanion Function({
      Value<int> id,
      Value<int> serverId,
      Value<String> query,
      Value<DateTime> searchedAt,
    });

class $$SearchHistoriesTableFilterComposer
    extends Composer<_$AppDatabase, $SearchHistoriesTable> {
  $$SearchHistoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get query => $composableBuilder(
    column: $table.query,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get searchedAt => $composableBuilder(
    column: $table.searchedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SearchHistoriesTableOrderingComposer
    extends Composer<_$AppDatabase, $SearchHistoriesTable> {
  $$SearchHistoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get query => $composableBuilder(
    column: $table.query,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get searchedAt => $composableBuilder(
    column: $table.searchedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SearchHistoriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SearchHistoriesTable> {
  $$SearchHistoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<String> get query =>
      $composableBuilder(column: $table.query, builder: (column) => column);

  GeneratedColumn<DateTime> get searchedAt => $composableBuilder(
    column: $table.searchedAt,
    builder: (column) => column,
  );
}

class $$SearchHistoriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SearchHistoriesTable,
          SearchHistory,
          $$SearchHistoriesTableFilterComposer,
          $$SearchHistoriesTableOrderingComposer,
          $$SearchHistoriesTableAnnotationComposer,
          $$SearchHistoriesTableCreateCompanionBuilder,
          $$SearchHistoriesTableUpdateCompanionBuilder,
          (
            SearchHistory,
            BaseReferences<_$AppDatabase, $SearchHistoriesTable, SearchHistory>,
          ),
          SearchHistory,
          PrefetchHooks Function()
        > {
  $$SearchHistoriesTableTableManager(
    _$AppDatabase db,
    $SearchHistoriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SearchHistoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SearchHistoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SearchHistoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> serverId = const Value.absent(),
                Value<String> query = const Value.absent(),
                Value<DateTime> searchedAt = const Value.absent(),
              }) => SearchHistoriesCompanion(
                id: id,
                serverId: serverId,
                query: query,
                searchedAt: searchedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int serverId,
                required String query,
                Value<DateTime> searchedAt = const Value.absent(),
              }) => SearchHistoriesCompanion.insert(
                id: id,
                serverId: serverId,
                query: query,
                searchedAt: searchedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SearchHistoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SearchHistoriesTable,
      SearchHistory,
      $$SearchHistoriesTableFilterComposer,
      $$SearchHistoriesTableOrderingComposer,
      $$SearchHistoriesTableAnnotationComposer,
      $$SearchHistoriesTableCreateCompanionBuilder,
      $$SearchHistoriesTableUpdateCompanionBuilder,
      (
        SearchHistory,
        BaseReferences<_$AppDatabase, $SearchHistoriesTable, SearchHistory>,
      ),
      SearchHistory,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ServersTableTableManager get servers =>
      $$ServersTableTableManager(_db, _db.servers);
  $$TransferTasksTableTableManager get transferTasks =>
      $$TransferTasksTableTableManager(_db, _db.transferTasks);
  $$RecentItemsTableTableManager get recentItems =>
      $$RecentItemsTableTableManager(_db, _db.recentItems);
  $$SearchHistoriesTableTableManager get searchHistories =>
      $$SearchHistoriesTableTableManager(_db, _db.searchHistories);
}
