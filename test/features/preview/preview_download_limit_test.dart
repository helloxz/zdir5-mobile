import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/errors/preview_download_too_large_exception.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/preview/data/preview_repository.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';

class _EmptySecureStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _StreamingAdapter implements HttpClientAdapter {
  _StreamingAdapter({required this.chunks, required this.totalBytes});

  final List<int> chunks;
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
      for (var i = 0; i < totalBytes; i += chunks.length) {
        if (cancelled || controller.isClosed) break;
        final length = (i + chunks.length > totalBytes)
            ? totalBytes - i
            : chunks.length;
        controller.add(Uint8List.fromList(chunks.sublist(0, length)));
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

  FileEntry entry({required int size}) => FileEntry(
        name: 'photo.jpg',
        path: 'photos/photo.jpg',
        isDir: false,
        size: size,
        modifiedAt: DateTime(2026, 12, 27),
        modifiedAtRaw: '2026-12-27T00:00:00Z',
      );

  PreviewRepository repoFor(
    HttpClientAdapter adapter,
    Directory tempDir,
  ) {
    final secureStorage = SecureStorageService(_EmptySecureStore());
    return PreviewRepository(
      clientFactory: ZdirApiClientFactory(secureStorage, httpClientAdapter: adapter),
      secureStorage: secureStorage,
      tempDirProvider: () async => tempDir,
    );
  }

  late Directory tempDir;
  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zdir5_preview_cap_');
  });
  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('rejects known oversized entries before any network request', () async {
    final adapter = _StreamingAdapter(chunks: const [1, 2, 3, 4], totalBytes: 128);
    final repo = repoFor(adapter, tempDir);

    await expectLater(
      repo.downloadToTempFile(
        server: server,
        storageId: 1,
        entry: entry(size: 129),
        maxBytes: 128,
      ),
      throwsA(isA<PreviewDownloadTooLargeException>()),
    );
    expect(adapter.fetchCount, 0);
  });

  test('aborts streamed downloads that exceed maxBytes and cleans up', () async {
    final adapter = _StreamingAdapter(
      chunks: const [1, 2, 3, 4, 5, 6, 7, 8],
      totalBytes: 512,
    );
    final repo = repoFor(adapter, tempDir);

    await expectLater(
      repo.downloadToTempFile(
        server: server,
        storageId: 1,
        entry: entry(size: 0),
        maxBytes: 100,
      ),
      throwsA(isA<PreviewDownloadTooLargeException>()),
    );

    final cacheRoot = Directory('${tempDir.path}/zdir5_preview_cache');
    if (await cacheRoot.exists()) {
      final files = await cacheRoot
          .list(recursive: true)
          .where((entity) => entity is File)
          .toList();
      expect(files, isEmpty);
    }
  });

  test('downloads normally when payload stays within maxBytes', () async {
    final adapter = _StreamingAdapter(
      chunks: const [1, 2, 3, 4, 5, 6, 7, 8],
      totalBytes: 64,
    );
    final repo = repoFor(adapter, tempDir);

    final file = await repo.downloadToTempFile(
      server: server,
      storageId: 1,
      entry: entry(size: 64),
      maxBytes: 128,
    );

    expect(await file.length(), 64);
    expect(adapter.fetchCount, 1);
  });
}
