import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/features/share_inbox/data/share_inbox_service.dart';
import 'package:zdir5_mobile/features/share_inbox/presentation/share_inbox_controller.dart';
import 'package:zdir5_mobile/shared/models/share_inbox_models.dart';
import 'package:zdir5_mobile/shared/models/storage_models.dart';

class _NoOpShareInboxService extends ShareInboxService {
  _NoOpShareInboxService({this.initialBatch});

  final SharedIncomingBatch? initialBatch;

  @override
  Future<SharedIncomingBatch?> initialize() async => initialBatch;

  @override
  Future<void> purgeExpiredOrphans({
    Duration maxAge = const Duration(hours: 24),
  }) async {}
}

StorageInfo _makeStorage({
  required int id,
  required String name,
  required String type,
  bool enabled = true,
  bool canUpload = true,
}) {
  return StorageInfo(
    id: id,
    name: name,
    type: type,
    baseUrl: '',
    isDefault: id == 1,
    enabled: enabled,
    sortOrder: id,
    capabilities: StorageCapabilities(upload: canUpload),
  );
}

void main() {
  group('ShareInboxEligibility', () {
    test('permits only enabled uploadable local and s3 storages', () {
      final storages = [
        _makeStorage(id: 1, name: 'Local', type: 'local'),
        _makeStorage(id: 2, name: 'S3 Bucket', type: 's3'),
        _makeStorage(id: 3, name: 'WebDAV', type: 'webdav'),
        _makeStorage(id: 4, name: 'SFTP', type: 'sftp'),
        _makeStorage(id: 5, name: '115 Cloud', type: '115'),
        _makeStorage(id: 6, name: 'Disabled Local', type: 'local', enabled: false),
        _makeStorage(id: 7, name: 'ReadOnly S3', type: 's3', canUpload: false),
      ];

      final eligible = ShareInboxEligibility.filterEligibleStorages(storages);
      expect(eligible.map((s) => s.id).toList(), [1, 2]);
    });
  });

  group('SharedIncomingBatch & staging cleanup', () {
    test('parses valid platform payload and ignores empty ones', () {
      expect(SharedIncomingBatch.fromPlatformMap(null), isNull);
      expect(
        SharedIncomingBatch.fromPlatformMap({'batchId': 'b1', 'files': []}),
        isNull,
      );

      final batch = SharedIncomingBatch.fromPlatformMap({
        'batchId': 'b_123',
        'files': [
          {
            'path': '/tmp/zdir5_share_inbox/b_123/photo.jpg',
            'name': 'photo.jpg',
            'size': 2048,
            'mimeType': 'image/jpeg',
          },
          {
            'path': '/tmp/zdir5_share_inbox/b_123/clip.mp4',
            'name': 'clip.mp4',
            'size': 4096,
            'mimeType': 'video/mp4',
          },
        ],
      });

      expect(batch, isNotNull);
      expect(batch!.batchId, 'b_123');
      expect(batch.files.length, 2);
      expect(batch.totalBytes, 6144);
    });

    test('cleanupStagedFile deletes only owned staging files and prunes empty batch dir',
        () async {
      final sandbox = await Directory.systemTemp.createTemp('zdir5_share_test_');
      addTearDown(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
      });

      // External non-owned file must NEVER be deleted.
      final externalFile = File(p.join(sandbox.path, 'gallery_photo.jpg'));
      await externalFile.writeAsString('user-original');
      expect(ShareInboxService.isOwnedStagedPath(externalFile.path), isFalse);
      await ShareInboxService.cleanupStagedFile(externalFile.path);
      expect(await externalFile.exists(), isTrue);

      // Owned staged file inside zdir5_share_inbox/<batchId>/ is deleted + parent pruned.
      final batchDir = Directory(
        p.join(sandbox.path, ShareInboxService.stagingDirName, 'batch_42'),
      );
      await batchDir.create(recursive: true);
      final stagedFile = File(p.join(batchDir.path, 'secret.png'));
      await stagedFile.writeAsString('staged-bytes');
      expect(ShareInboxService.isOwnedStagedPath(stagedFile.path), isTrue);

      await ShareInboxService.cleanupStagedFile(stagedFile.path);
      expect(await stagedFile.exists(), isFalse);
      expect(await batchDir.exists(), isFalse);
    });
  });

  group('ShareInboxController FIFO queue', () {
    test('deduplicates batches and cleans staged files on cancel', () async {
      final sandbox = await Directory.systemTemp.createTemp('zdir5_inbox_ctrl_');
      addTearDown(() async {
        if (await sandbox.exists()) await sandbox.delete(recursive: true);
      });

      final batchDir = Directory(
        p.join(sandbox.path, ShareInboxService.stagingDirName, 'batch_99'),
      );
      await batchDir.create(recursive: true);
      final file = File(p.join(batchDir.path, 'video.mp4'));
      await file.writeAsString('video-bytes');

      final initial = SharedIncomingBatch(
        batchId: 'batch_99',
        files: [
          SharedIncomingFile(
            path: file.path,
            name: 'video.mp4',
            size: 11,
            mimeType: 'video/mp4',
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          shareInboxServiceProvider.overrideWithValue(
            _NoOpShareInboxService(initialBatch: initial),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(shareInboxControllerProvider);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(container.read(shareInboxControllerProvider).activeBatch?.batchId,
          'batch_99');

      // Duplicate batchId is ignored.
      container.read(shareInboxControllerProvider.notifier).enqueueBatch(initial);
      expect(container.read(shareInboxControllerProvider).queue.length, 1);

      // Dismiss with deleteStagedFiles wipes the staged copy immediately.
      await container
          .read(shareInboxControllerProvider.notifier)
          .dismissActiveBatch(deleteStagedFiles: true);
      expect(container.read(shareInboxControllerProvider).hasPending, isFalse);
      expect(await file.exists(), isFalse);
    });
  });
}
