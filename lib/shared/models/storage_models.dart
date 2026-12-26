/// Declares operations supported by a specific Zdir5 storage backend.
///
/// Mirrors `storage.Capabilities` in `zdir5/internal/storage/storage.go`.
/// UI controls must dynamically enable or hide actions based on these flags.
class StorageCapabilities {
  const StorageCapabilities({
    this.list = true,
    this.read = true,
    this.download = true,
    this.preview = true,
    this.upload = false,
    this.chunkedUpload = false,
    this.directUpload = false,
    this.directUploadMaxBytes = 0,
    this.mkdir = false,
    this.rename = false,
    this.move = false,
    this.copy = false,
    this.delete = false,
    this.directoryRename = false,
    this.directoryMove = false,
    this.directoryCopy = false,
    this.archiveExtract = false,
    this.archiveCompress = false,
    this.deleteAsync = false,
    this.public = false,
    this.share = false,
    this.search = false,
    this.trash = false,
    this.transfer = false,
    this.maxUploadBytes = 0,
    this.maxDownloadBytes = 0,
  });

  final bool list;
  final bool read;
  final bool download;
  final bool preview;
  final bool upload;
  final bool chunkedUpload;
  final bool directUpload;
  final int directUploadMaxBytes;
  final bool mkdir;
  final bool rename;
  final bool move;
  final bool copy;
  final bool delete;
  final bool directoryRename;
  final bool directoryMove;
  final bool directoryCopy;
  final bool archiveExtract;
  final bool archiveCompress;
  final bool deleteAsync;
  final bool public;
  final bool share;
  final bool search;
  final bool trash;
  final bool transfer;
  final int maxUploadBytes;
  final int maxDownloadBytes;

  factory StorageCapabilities.fromJson(Map<String, dynamic> json) {
    return StorageCapabilities(
      list: json['list'] == true,
      read: json['read'] == true,
      download: json['download'] == true,
      preview: json['preview'] == true,
      upload: json['upload'] == true,
      chunkedUpload: json['chunked_upload'] == true,
      directUpload: json['direct_upload'] == true,
      directUploadMaxBytes:
          (json['direct_upload_max_bytes'] as num?)?.toInt() ?? 0,
      mkdir: json['mkdir'] == true,
      rename: json['rename'] == true,
      move: json['move'] == true,
      copy: json['copy'] == true,
      delete: json['delete'] == true,
      directoryRename: json['directory_rename'] == true,
      directoryMove: json['directory_move'] == true,
      directoryCopy: json['directory_copy'] == true,
      archiveExtract: json['archive_extract'] == true,
      archiveCompress: json['archive_compress'] == true,
      deleteAsync: json['delete_async'] == true,
      public: json['public'] == true,
      share: json['share'] == true,
      search: json['search'] == true,
      trash: json['trash'] == true,
      transfer: json['transfer'] == true,
      maxUploadBytes: (json['max_upload_bytes'] as num?)?.toInt() ?? 0,
      maxDownloadBytes: (json['max_download_bytes'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Storage backend summary returned by `GET /api/v1/storages`.
class StorageInfo {
  const StorageInfo({
    required this.id,
    required this.name,
    required this.type,
    required this.enabled,
    required this.isDefault,
    required this.sortOrder,
    required this.baseUrl,
    required this.capabilities,
  });

  final int id;
  final String name;

  /// Storage driver type: `local`, `s3`, `webdav`, `sftp`, or `115`.
  final String type;
  final bool enabled;
  final bool isDefault;
  final int sortOrder;
  final String baseUrl;
  final StorageCapabilities capabilities;

  factory StorageInfo.fromJson(Map<String, dynamic> json) {
    final capsRaw = json['capabilities'];
    return StorageInfo(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String? ?? '').trim(),
      type: (json['type'] as String? ?? 'local').trim(),
      enabled: json['enabled'] != false,
      isDefault: json['is_default'] == true,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      baseUrl: (json['base_url'] as String? ?? '').trim(),
      capabilities: capsRaw is Map<String, dynamic>
          ? StorageCapabilities.fromJson(capsRaw)
          : const StorageCapabilities(),
    );
  }
}

/// Server Pro entitlement summary returned by `GET /api/v1/entitlements`
/// for administrator sessions only.
class EntitlementsView {
  const EntitlementsView({
    required this.pro,
    required this.state,
  });

  final bool pro;
  final String state;

  factory EntitlementsView.fromJson(Map<String, dynamic> json) {
    return EntitlementsView(
      pro: json['pro'] == true,
      state: json['state'] as String? ?? 'free',
    );
  }
}
