import 'storage_models.dart';

/// Supported upload destinations for incoming OS-shared files.
enum ShareUploadTarget {
  /// Standard Zdir5 Local or S3 storage via the persistent transfer queue.
  storage,

  /// Administrator-only Encrypted Vault (`/api/v1/vault/*`).
  vault;

  static ShareUploadTarget fromStorage(String? raw) {
    return raw == 'vault' ? ShareUploadTarget.vault : ShareUploadTarget.storage;
  }
}

/// Single local staged file received from the operating system share sheet.
class SharedIncomingFile {
  const SharedIncomingFile({
    required this.path,
    required this.name,
    required this.size,
    this.mimeType,
  });

  final String path;
  final String name;
  final int size;
  final String? mimeType;

  factory SharedIncomingFile.fromMap(Map<Object?, Object?> map) {
    return SharedIncomingFile(
      path: map['path'] as String? ?? '',
      name: map['name'] as String? ?? 'shared_file',
      size: (map['size'] as num?)?.toInt() ?? 0,
      mimeType: map['mimeType'] as String?,
    );
  }
}

/// Immutable batch of files delivered together by one OS share action.
class SharedIncomingBatch {
  const SharedIncomingBatch({
    required this.batchId,
    required this.files,
  });

  final String batchId;
  final List<SharedIncomingFile> files;

  int get totalBytes => files.fold<int>(0, (sum, f) => sum + f.size);

  static SharedIncomingBatch? fromPlatformMap(Object? raw) {
    if (raw is! Map) return null;
    final batchId = raw['batchId'] as String? ?? '';
    final rawFiles = raw['files'];
    if (rawFiles is! List) return null;
    final files = rawFiles
        .whereType<Map<Object?, Object?>>()
        .map(SharedIncomingFile.fromMap)
        .where((f) => f.path.isNotEmpty)
        .toList(growable: false);
    if (files.isEmpty) return null;
    return SharedIncomingBatch(
      batchId: batchId.isEmpty ? 'batch_${files.first.path.hashCode}' : batchId,
      files: files,
    );
  }
}

/// Pure business rules determining which standard storages can receive OS-shared
/// uploads (strictly enabled, upload-capable `local` and `s3` storages).
abstract final class ShareInboxEligibility {
  static const Set<String> supportedStorageTypes = {'local', 's3'};

  /// Returns whether [storage] is allowed as a Share-To-Zdir5 target.
  static bool isEligibleStorage(StorageInfo storage) {
    return storage.enabled &&
        storage.capabilities.upload &&
        supportedStorageTypes.contains(storage.type.toLowerCase());
  }

  /// Filters [storages] to eligible Local and S3 upload targets.
  static List<StorageInfo> filterEligibleStorages(List<StorageInfo> storages) {
    return storages.where(isEligibleStorage).toList(growable: false);
  }
}
