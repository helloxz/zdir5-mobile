import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/files/data/files_repository.dart';
import 'package:zdir5_mobile/features/files/data/thumbnail_cache_service.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';

class _NullSecureStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _CountingFilesRepo extends FilesRepository {
  _CountingFilesRepo()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_NullSecureStore()),
          ),
        );

  int fetchCount = 0;

  @override
  Future<Uint8List?> fetchThumbnailBytes({
    required Server server,
    required int storageId,
    required FileEntry entry,
  }) async {
    fetchCount++;
    return Uint8List.fromList([0xFF, 0xD8, 0xFF, fetchCount]);
  }
}

void main() {
  group('ThumbnailCacheService', () {
    late Directory tempDir;
    late _CountingFilesRepo repo;
    late Server server;
    late FileEntry photoV1;
    late FileEntry photoV2;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('zdir5_thumb_test_');
      repo = _CountingFilesRepo();
      server = Server(
        id: 1,
        name: 'NAS',
        baseUrl: 'http://192.168.1.10:8060',
        createdAt: DateTime(2026),
      );
      photoV1 = FileEntry(
        name: 'aurora.jpg',
        path: 'photos/aurora.jpg',
        isDir: false,
        size: 1024,
        modifiedAt: DateTime(2026, 12, 20),
        modifiedAtRaw: '2026-12-20T10:00:00Z',
      );
      photoV2 = FileEntry(
        name: 'aurora.jpg',
        path: 'photos/aurora.jpg',
        isDir: false,
        size: 2048,
        modifiedAt: DateTime(2026, 12, 26),
        modifiedAtRaw: '2026-12-26T10:00:00Z',
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('caches thumbnails in memory and disk and invalidates on version change',
        () async {
      final cache1 = ThumbnailCacheService(
        filesRepository: repo,
        cacheDirectoryProvider: () async => tempDir,
      );

      // 1st fetch: network miss -> stores in memory + disk
      final bytes1 = await cache1.getOrFetch(
        server: server,
        storageId: 1,
        entry: photoV1,
      );
      expect(bytes1, isNotNull);
      expect(repo.fetchCount, 1);
      expect(await cache1.calculateDiskBytes(), greaterThan(0));

      // 2nd fetch: hits memory cache (no network call)
      final bytesMem = await cache1.getOrFetch(
        server: server,
        storageId: 1,
        entry: photoV1,
      );
      expect(bytesMem, bytes1);
      expect(repo.fetchCount, 1);

      // New cache instance (cold memory): hits disk cache (no network call)
      final cache2 = ThumbnailCacheService(
        filesRepository: repo,
        cacheDirectoryProvider: () async => tempDir,
      );
      final bytesDisk = await cache2.getOrFetch(
        server: server,
        storageId: 1,
        entry: photoV1,
      );
      expect(bytesDisk, bytes1);
      expect(repo.fetchCount, 1);

      // Updated size/timestamp produces new key -> fetches fresh thumbnail
      final bytesV2 = await cache2.getOrFetch(
        server: server,
        storageId: 1,
        entry: photoV2,
      );
      expect(bytesV2, isNotNull);
      expect(repo.fetchCount, 2);

      // Clearing purges disk files
      await cache2.clearAll();
      expect(await cache2.calculateDiskBytes(), 0);
    });

    test('evicts oldest thumbnails on disk when exceeding maxDiskBytes cap',
        () async {
      // Each fake thumbnail is 4 bytes; cap at 8 bytes so 3rd write evicts 1st.
      final cache = ThumbnailCacheService(
        filesRepository: repo,
        cacheDirectoryProvider: () async => tempDir,
        maxDiskBytes: 8,
      );

      final photoA = FileEntry(
        name: 'a.jpg',
        path: 'a.jpg',
        isDir: false,
        size: 100,
        modifiedAt: DateTime(2026),
        modifiedAtRaw: '2026-01-01T00:00:00Z',
      );
      final photoB = FileEntry(
        name: 'b.jpg',
        path: 'b.jpg',
        isDir: false,
        size: 100,
        modifiedAt: DateTime(2026),
        modifiedAtRaw: '2026-01-02T00:00:00Z',
      );
      final photoC = FileEntry(
        name: 'c.jpg',
        path: 'c.jpg',
        isDir: false,
        size: 100,
        modifiedAt: DateTime(2026),
        modifiedAtRaw: '2026-01-03T00:00:00Z',
      );

      await cache.getOrFetch(server: server, storageId: 1, entry: photoA);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await cache.getOrFetch(server: server, storageId: 1, entry: photoB);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await cache.getOrFetch(server: server, storageId: 1, entry: photoC);

      expect(await cache.calculateDiskBytes(), lessThanOrEqualTo(8));
    });

    test('memoizes cacheDirectoryProvider across repeated disk operations',
        () async {
      var dirLookups = 0;
      final cache = ThumbnailCacheService(
        filesRepository: repo,
        cacheDirectoryProvider: () async {
          dirLookups++;
          return tempDir;
        },
      );

      await cache.getOrFetch(server: server, storageId: 1, entry: photoV1);
      await cache.getOrFetch(server: server, storageId: 1, entry: photoV2);
      await cache.calculateDiskBytes();

      expect(dirLookups, 1);
    });
  });
}
