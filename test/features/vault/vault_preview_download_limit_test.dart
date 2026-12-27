import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/errors/preview_download_too_large_exception.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/vault/data/vault_cache_service.dart';
import 'package:zdir5_mobile/features/vault/data/vault_repository.dart';
import 'package:zdir5_mobile/shared/models/vault_models.dart';

class _EmptySecureStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _StreamingAdapter implements HttpClientAdapter {
  _StreamingAdapter({required this.chunkSize, required this.totalBytes});

  final int chunkSize;
  final int totalBytes;
  int fetchCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    fetchCount++;
    final controller = StreamController<Uint8List>();
    var cancelled = false;
    cancelFuture?.then((_) => cancelled = true);
    Future<void>(() async {
      var sent = 0;
      while (sent < totalBytes) {
        if (cancelled || controller.isClosed) break;
        final count =
            (sent + chunkSize > totalBytes) ? totalBytes - sent : chunkSize;
        controller.add(Uint8List(count));
        sent += count;
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      if (!controller.isClosed) {
        await controller.close();
      }
    });
    return ResponseBody(
      controller.stream,
      200,
      headers: {
        Headers.contentLengthHeader: ['$totalBytes'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final server = Server(
    id: 1,
    name: 'NAS',
    baseUrl: 'http://192.168.1.10:8060',
    createdAt: DateTime(2026, 12, 27),
  );

  VaultEntry entry({required int size}) => VaultEntry(
        name: 'secret.jpg',
        path: 'secret.jpg',
        isDir: false,
        size: size,
        modifiedAt: DateTime(2026, 12, 27),
        modifiedAtRaw: '2026-12-27T00:00:00Z',
        encrypted: true,
      );

  late Directory tempDir;
  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zdir5_vault_cap_');
  });
  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  VaultRepository repoFor(HttpClientAdapter adapter) {
    final secureStorage = SecureStorageService(_EmptySecureStore());
    return VaultRepository(
      clientFactory:
          ZdirApiClientFactory(secureStorage, httpClientAdapter: adapter),
      secureStorage: secureStorage,
      vaultCache: VaultCacheService(tempDirProvider: () async => tempDir),
    );
  }

  test('vault download rejects known oversized entries before decrypting',
      () async {
    final adapter = _StreamingAdapter(chunkSize: 8, totalBytes: 256);
    final repo = repoFor(adapter);

    await expectLater(
      repo.downloadToVaultCache(
        server: server,
        entry: entry(size: 129),
        maxBytes: 128,
      ),
      throwsA(isA<PreviewDownloadTooLargeException>()),
    );
    expect(adapter.fetchCount, 0);
  });

  test('vault download aborts oversized streams and deletes decrypted output',
      () async {
    final adapter = _StreamingAdapter(chunkSize: 16, totalBytes: 512);
    final repo = repoFor(adapter);

    await expectLater(
      repo.downloadToVaultCache(
        server: server,
        entry: entry(size: 0),
        maxBytes: 100,
      ),
      throwsA(isA<PreviewDownloadTooLargeException>()),
    );
    expect(
      await VaultCacheService(tempDirProvider: () async => tempDir)
          .calculateBytes(),
      0,
    );
  });
}
