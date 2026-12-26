import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/l10n/backend_error_mapper.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/account/data/account_repository.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/files/data/files_repository.dart';
import 'package:zdir5_mobile/features/shares/data/shares_repository.dart';
import 'package:zdir5_mobile/features/shares/presentation/shares_controller.dart';
import 'package:zdir5_mobile/features/trash/data/trash_repository.dart';
import 'package:zdir5_mobile/features/trash/presentation/trash_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/share_models.dart';
import 'package:zdir5_mobile/shared/models/storage_models.dart';
import 'package:zdir5_mobile/shared/models/trash_models.dart';

class _EmptySecureStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _FixedAuthController extends AuthController {
  _FixedAuthController(this._fixedState);

  final AuthState _fixedState;

  @override
  AuthState build() => _fixedState;
}

class _FakeFilesRepo extends FilesRepository {
  _FakeFilesRepo()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
        );

  int entitlementsCalls = 0;

  @override
  Future<EntitlementsView> fetchEntitlements(Server server) async {
    entitlementsCalls++;
    return const EntitlementsView(pro: true, state: 'active');
  }
}

class _FakeSharesRepo extends SharesRepository {
  _FakeSharesRepo()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
        );

  final List<String> calls = [];

  static ShareItem sampleShare({
    int id = 1,
    ShareStatus status = ShareStatus.active,
  }) {
    return ShareItem(
      id: id,
      token: 'tok_$id',
      url: '/s/tok_$id',
      storageId: 1,
      storageName: 'Local',
      targetPath: 'docs/report.pdf',
      targetName: 'report.pdf',
      isDir: false,
      name: 'Q4 Report',
      description: '',
      hasPassword: true,
      password: 'secret',
      expiresAt: null,
      status: status,
      valid: status == ShareStatus.active,
      creatorRole: 'admin',
      createdAt: DateTime(2026, 12, 26),
      updatedAt: DateTime(2026, 12, 26),
    );
  }

  @override
  Future<ShareListResult> listShares({
    required Server server,
    int? storageId,
    ShareStatusFilter status = ShareStatusFilter.all,
    int page = 1,
    int pageSize = 30,
  }) async {
    calls.add('list:${status.wireValue}:$page');
    return ShareListResult(
      items: [sampleShare()],
      total: 1,
      page: page,
      pageSize: pageSize,
      allTotal: 2,
      expiredTotal: 1,
    );
  }

  @override
  Future<ShareItem> createShare({
    required Server server,
    required int storageId,
    required String targetPath,
    String? name,
    String? description,
    String? password,
    DateTime? expiresAt,
  }) async {
    calls.add('create:$storageId:$targetPath');
    return sampleShare(id: 2);
  }

  @override
  Future<void> deleteShare({
    required Server server,
    required int id,
  }) async {
    calls.add('delete:$id');
  }

  @override
  Future<int> cleanupExpiredShares(Server server) async {
    calls.add('cleanup');
    return 1;
  }
}

class _FakeTrashRepo extends TrashRepository {
  _FakeTrashRepo()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
        );

  final List<String> calls = [];

  static TrashItem sampleItem(String id) {
    return TrashItem(
      id: id,
      storageId: 1,
      storageName: 'Local',
      originalPath: 'docs/$id.txt',
      name: '$id.txt',
      isDir: false,
      size: 256,
      deletedByRole: 'admin',
      deletedByName: 'admin',
      deletedAt: DateTime(2026, 12, 26),
      expiresAt: DateTime(2027, 1, 25),
    );
  }

  @override
  Future<TrashListResult> listTrash({
    required Server server,
    int? storageId,
    int page = 1,
    int pageSize = 30,
  }) async {
    calls.add('list:$page');
    return TrashListResult(
      items: [sampleItem('tr_1'), sampleItem('tr_2')],
      total: 2,
      page: page,
      pageSize: pageSize,
      retentionDays: 30,
    );
  }

  @override
  Future<TrashRestoreResult> restoreItem({
    required Server server,
    required String id,
    TrashConflictPolicy conflict = TrashConflictPolicy.fail,
  }) async {
    calls.add('restore:$id:${conflict.wireValue}');
    return TrashRestoreResult(
      id: id,
      storageId: 1,
      restoredPath: 'docs/$id.txt',
      renamed: conflict == TrashConflictPolicy.rename,
    );
  }

  @override
  Future<TrashBatchResult> batchRestore({
    required Server server,
    required List<String> ids,
    TrashConflictPolicy conflict = TrashConflictPolicy.fail,
  }) async {
    calls.add('batch-restore:${ids.length}:${conflict.wireValue}');
    return TrashBatchResult(
      succeeded: ids.length,
      failed: 0,
      results: [
        for (final id in ids) TrashBatchItemResult(id: id, success: true),
      ],
    );
  }

  @override
  Future<TrashEmptyResult> emptyTrash({
    required Server server,
    int? storageId,
  }) async {
    calls.add('empty');
    return const TrashEmptyResult(deleted: 2, failed: 0);
  }
}

void main() {
  final testServer = Server(
    id: 1,
    name: 'Home NAS',
    baseUrl: 'https://files.example.com/',
    createdAt: DateTime(2026, 12, 26),
  );

  group('M6 Models & Error Mapper', () {
    test('ShareItem.fullUrl resolves relative, absolute, and token-only URLs',
        () {
      final rel = _FakeSharesRepo.sampleShare();
      expect(
        rel.fullUrl('https://files.example.com/'),
        'https://files.example.com/s/tok_1',
      );

      final abs = ShareItem.fromJson({
        'id': 2,
        'token': 'abc',
        'url': 'https://cdn.example.com/s/abc',
        'storage_id': 1,
        'storage_name': 'S3',
        'target_path': 'a.png',
        'target_name': 'a.png',
        'is_dir': false,
        'name': '',
        'description': '',
        'has_password': false,
        'password': '',
        'expires_at': null,
        'status': 'active',
        'valid': true,
        'creator_role': 'admin',
        'created_at': '2026-12-26T10:00:00Z',
        'updated_at': '2026-12-26T10:00:00Z',
      });
      expect(abs.fullUrl('https://files.example.com'), 'https://cdn.example.com/s/abc');
      expect(abs.displayTitle, 'a.png');
    });

    test('AccountWebDavInfo resolves /dav URL cleanly', () {
      expect(
        AccountWebDavInfo.endpointUrl('http://192.168.1.10:8060/'),
        'http://192.168.1.10:8060/dav',
      );
      final info = AccountWebDavInfo.fromJson({
        'username': 'alice',
        'webdav_enabled': true,
        'webdav_password': 'dav-secret-password',
      });
      expect(info.username, 'alice');
      expect(info.webdavEnabled, isTrue);
      expect(info.webdavPassword, 'dav-secret-password');
    });

    test('BackendErrorMapper translates M6 share, trash, and webdav error keys',
        () {
      const zh = Locale('zh');
      const en = Locale('en');
      expect(
        BackendErrorMapper.translate('trash.restore_conflict', zh),
        contains('改名'),
      );
      expect(
        BackendErrorMapper.translate('share.storage_unsupported', en),
        contains('local and S3'),
      );
      expect(
        BackendErrorMapper.translate('user.webdav_password_required', zh),
        contains('WebDAV'),
      );
    });
  });

  group('SharesController role isolation & CRUD', () {
    test('admin loads shares, filters, creates, cleans up, and deletes',
        () async {
      final sharesRepo = _FakeSharesRepo();
      final filesRepo = _FakeFilesRepo();
      final container = ProviderContainer(
        overrides: [
          sharesRepositoryProvider.overrideWithValue(sharesRepo),
          filesRepositoryProvider.overrideWithValue(filesRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: testServer,
                user: const AuthUser(username: 'admin', role: UserRole.admin),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(sharesControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final state = container.read(sharesControllerProvider);
      expect(state.items.length, 1);
      expect(state.expiredTotal, 1);
      expect(state.isPro, isTrue);
      expect(filesRepo.entitlementsCalls, 1);

      final ctrl = container.read(sharesControllerProvider.notifier);
      await ctrl.setFilter(ShareStatusFilter.expired);
      await ctrl.createShare(storageId: 1, targetPath: 'docs/new.pdf');
      final cleaned = await ctrl.cleanupExpired();
      await ctrl.deleteShare(1);

      expect(cleaned, 1);
      expect(sharesRepo.calls, contains('list:expired:1'));
      expect(sharesRepo.calls, contains('create:1:docs/new.pdf'));
      expect(sharesRepo.calls, contains('cleanup'));
      expect(sharesRepo.calls, contains('delete:1'));
    });

    test('regular user never invokes shares or entitlements endpoints',
        () async {
      final sharesRepo = _FakeSharesRepo();
      final filesRepo = _FakeFilesRepo();
      final container = ProviderContainer(
        overrides: [
          sharesRepositoryProvider.overrideWithValue(sharesRepo),
          filesRepositoryProvider.overrideWithValue(filesRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: testServer,
                user: const AuthUser(
                  username: 'alice',
                  role: UserRole.user,
                  storageId: 2,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(sharesControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(sharesRepo.calls, isEmpty);
      expect(filesRepo.entitlementsCalls, 0);
    });
  });

  group('TrashController role isolation & recovery', () {
    test('admin lists, multi-selects, restores, and empties trash', () async {
      final trashRepo = _FakeTrashRepo();
      final container = ProviderContainer(
        overrides: [
          trashRepositoryProvider.overrideWithValue(trashRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: testServer,
                user: const AuthUser(username: 'admin', role: UserRole.admin),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(trashControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final ctrl = container.read(trashControllerProvider.notifier);
      expect(container.read(trashControllerProvider).items.length, 2);

      ctrl.enterSelectionMode('tr_1');
      ctrl.toggleSelect('tr_2');
      final batch = await ctrl.batchRestoreSelected();
      expect(batch.succeeded, 2);

      await ctrl.restoreItem('tr_1', conflict: TrashConflictPolicy.rename);
      final emptied = await ctrl.emptyTrash();
      expect(emptied.deleted, 2);

      expect(trashRepo.calls, contains('batch-restore:2:rename'));
      expect(trashRepo.calls, contains('restore:tr_1:rename'));
      expect(trashRepo.calls, contains('empty'));
    });

    test('regular user never invokes trash endpoints', () async {
      final trashRepo = _FakeTrashRepo();
      final container = ProviderContainer(
        overrides: [
          trashRepositoryProvider.overrideWithValue(trashRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: testServer,
                user: const AuthUser(
                  username: 'bob',
                  role: UserRole.user,
                  storageId: 3,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(trashControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(trashRepo.calls, isEmpty);
    });
  });
}
