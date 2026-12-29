import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/app_database.dart';
import '../../../shared/models/file_models.dart';
import 'files_repository.dart';

/// Two-tier (bounded in-memory LRU + bounded 100 MiB local disk LRU) thumbnail cache.
///
/// Keys include server ID, storage ID, relative path, file size, and modified
/// timestamp so overwritten files automatically invalidate stale thumbnails.
class ThumbnailCacheService {
  /// Default maximum disk budget for `zdir5_thumbnails/` (100 MiB).
  static const int defaultMaxDiskBytes = 100 * 1024 * 1024;

  /// Default maximum number of concurrent remote thumbnail fetches.
  static const int defaultMaxConcurrentFetches = 4;

  ThumbnailCacheService({
    required this._filesRepository,
    Future<Directory> Function()? cacheDirectoryProvider,
    this.maxMemoryEntries = 150,
    this.maxDiskBytes = defaultMaxDiskBytes,
    this.maxConcurrentFetches = defaultMaxConcurrentFetches,
  })  : assert(maxConcurrentFetches > 0),
        _cacheDirProvider = cacheDirectoryProvider ?? getTemporaryDirectory;

  final FilesRepository _filesRepository;
  final Future<Directory> Function() _cacheDirProvider;
  final int maxMemoryEntries;
  final int maxDiskBytes;

  /// Maximum number of remote thumbnail downloads allowed in flight at once.
  final int maxConcurrentFetches;

  final LinkedHashMap<String, Uint8List> _memoryCache =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List?>> _inFlight = {};
  late final _ThumbnailFetchLimiter _fetchLimiter =
      _ThumbnailFetchLimiter(maxConcurrentFetches);
  Future<Directory>? _rootDirFuture;
  Future<void>? _trimFuture;

  /// Returns cached thumbnail bytes immediately if present in memory.
  Uint8List? peekMemory({
    required int serverId,
    required int storageId,
    required FileEntry entry,
    ThumbnailSize thumbnailSize = ThumbnailSize.large,
  }) {
    final key = buildCacheKey(
      serverId: serverId,
      storageId: storageId,
      entry: entry,
      thumbnailSize: thumbnailSize,
    );
    final bytes = _memoryCache.remove(key);
    if (bytes != null) {
      _memoryCache[key] = bytes;
    }
    return bytes;
  }

  /// Loads thumbnail bytes from memory cache, disk cache, or remote server,
  /// deduplicating concurrent requests for the same entry and [thumbnailSize].
  Future<Uint8List?> getOrFetch({
    required Server server,
    required int storageId,
    required FileEntry entry,
    ThumbnailSize thumbnailSize = ThumbnailSize.large,
  }) {
    if (!entry.supportsThumbnail) return Future.value(null);

    final key = buildCacheKey(
      serverId: server.id,
      storageId: storageId,
      entry: entry,
      thumbnailSize: thumbnailSize,
    );

    final memHit = _memoryCache.remove(key);
    if (memHit != null) {
      _memoryCache[key] = memHit;
      return Future.value(memHit);
    }

    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _loadDiskOrNetwork(
      key: key,
      server: server,
      storageId: storageId,
      entry: entry,
      thumbnailSize: thumbnailSize,
    ).whenComplete(() {
      _inFlight.remove(key);
    });

    _inFlight[key] = future;
    return future;
  }

  Future<Uint8List?> _loadDiskOrNetwork({
    required String key,
    required Server server,
    required int storageId,
    required FileEntry entry,
    required ThumbnailSize thumbnailSize,
  }) async {
    final file = await _diskFileFor(server.id, key);
    if (await file.exists()) {
      try {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          _putMemory(key, bytes);
          await _touchFile(file);
          return bytes;
        }
      } catch (_) {
        // Fall through to remote fetch if local cache file is corrupted.
      }
    }

    final remoteBytes = await _fetchRemoteThumbnail(
      server: server,
      storageId: storageId,
      entry: entry,
      thumbnailSize: thumbnailSize,
    );
    if (remoteBytes == null || remoteBytes.isEmpty) return null;

    _putMemory(key, remoteBytes);
    try {
      await file.parent.create(recursive: true);
      await file.writeAsBytes(remoteBytes, flush: false);
      await _touchFile(file);
      await trimDiskCache(protectedPath: file.path);
    } catch (_) {
      // Disk write errors are non-fatal; thumbnail remains in memory.
    }
    return remoteBytes;
  }

  /// Fetches a thumbnail from the server while respecting [maxConcurrentFetches].
  ///
  /// The concurrency slot is always released in `finally`, even when the
  /// underlying request throws, so queued thumbnails never stall.
  Future<Uint8List?> _fetchRemoteThumbnail({
    required Server server,
    required int storageId,
    required FileEntry entry,
    required ThumbnailSize thumbnailSize,
  }) async {
    await _fetchLimiter.acquire();
    try {
      return await _filesRepository.fetchThumbnailBytes(
        server: server,
        storageId: storageId,
        entry: entry,
        thumbnailSize: thumbnailSize,
      );
    } finally {
      _fetchLimiter.release();
    }
  }

  /// Evicts least-recently-used cached thumbnails on disk when total size
  /// exceeds [maxDiskBytes], skipping [protectedPath].
  Future<void> trimDiskCache({String? protectedPath}) async {
    if (_trimFuture != null) {
      await _trimFuture;
      return;
    }
    final job = _runTrimDiskCache(protectedPath: protectedPath);
    _trimFuture = job;
    try {
      await job;
    } finally {
      _trimFuture = null;
    }
  }

  Future<void> _runTrimDiskCache({String? protectedPath}) async {
    if (maxDiskBytes <= 0) return;
    final root = await _thumbnailRootDir();
    if (!await root.exists()) return;

    final files = <({File file, int size, DateTime modified})>[];
    var totalBytes = 0;

    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      try {
        final stat = await entity.stat();
        totalBytes += stat.size;
        files.add((file: entity, size: stat.size, modified: stat.modified));
      } catch (_) {}
    }

    if (totalBytes <= maxDiskBytes) return;

    files.sort((a, b) => a.modified.compareTo(b.modified));
    for (final item in files) {
      if (totalBytes <= maxDiskBytes) break;
      if (protectedPath != null && item.file.path == protectedPath) continue;
      try {
        await item.file.delete();
        totalBytes -= item.size;
      } catch (_) {}
    }
  }

  Future<void> _touchFile(File file) async {
    try {
      await file.setLastModified(DateTime.now());
    } catch (_) {}
  }

  /// Calculates total bytes currently occupied by on-disk cached thumbnails.
  Future<int> calculateDiskBytes() async {
    final root = await _thumbnailRootDir();
    if (!await root.exists()) return 0;
    var total = 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  /// Clears both in-memory and on-disk thumbnail caches.
  Future<void> clearAll() async {
    _memoryCache.clear();
    final root = await _thumbnailRootDir();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  }

  void _putMemory(String key, Uint8List bytes) {
    _memoryCache.remove(key);
    _memoryCache[key] = bytes;
    while (_memoryCache.length > maxMemoryEntries) {
      _memoryCache.remove(_memoryCache.keys.first);
    }
  }

  Future<Directory> _thumbnailRootDir() {
    final existing = _rootDirFuture;
    if (existing != null) return existing;
    final future = _cacheDirProvider().then(
      (base) => Directory(p.join(base.path, 'zdir5_thumbnails')),
    );
    _rootDirFuture = future;
    future.then(
      (_) {},
      onError: (Object _) {
        if (identical(_rootDirFuture, future)) {
          _rootDirFuture = null;
        }
      },
    );
    return future;
  }

  Future<File> _diskFileFor(int serverId, String key) async {
    final root = await _thumbnailRootDir();
    return File(p.join(root.path, 's_$serverId', '$key.jpg'));
  }

  /// Deterministic FNV-1a 64-bit hex cache key incorporating version metadata
  /// and the requested [thumbnailSize] tier.
  static String buildCacheKey({
    required int serverId,
    required int storageId,
    required FileEntry entry,
    ThumbnailSize thumbnailSize = ThumbnailSize.large,
  }) {
    final raw =
        '$serverId|$storageId|${entry.path}|${entry.size}|${entry.modifiedAtRaw}|${thumbnailSize.pixels}';
    var hash = 0xcbf29ce484222325;
    for (final unit in raw.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }
}

/// FIFO concurrency limiter for remote thumbnail downloads.
///
/// Grants slots immediately while below [maxConcurrent] and queues waiters in
/// submission order. Releasing a slot hands it directly to the next waiter so
/// the active count stays accurate.
class _ThumbnailFetchLimiter {
  _ThumbnailFetchLimiter(this.maxConcurrent);

  final int maxConcurrent;
  int _active = 0;
  final Queue<Completer<void>> _waiters = Queue<Completer<void>>();

  Future<void> acquire() {
    if (_active < maxConcurrent) {
      _active++;
      return Future<void>.value();
    }
    final waiter = Completer<void>();
    _waiters.add(waiter);
    return waiter.future;
  }

  void release() {
    if (_waiters.isNotEmpty) {
      _waiters.removeFirst().complete();
      return;
    }
    if (_active > 0) _active--;
  }
}
