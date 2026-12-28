import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/entitlements/entitlements_controller.dart';
import 'package:zdir5_mobile/core/entitlements/entitlements_repository.dart';
import 'package:zdir5_mobile/core/l10n/backend_error_mapper.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/downloads/data/offline_downloads_repository.dart';
import 'package:zdir5_mobile/features/downloads/presentation/offline_downloads_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/entitlements_models.dart';
import 'package:zdir5_mobile/shared/models/offline_download_models.dart';

class _MemorySecureStore implements SecureKeyValueStore {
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

class _FakeEntitlementsRepo extends EntitlementsRepository {
  _FakeEntitlementsRepo({this.pro = true})
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_MemorySecureStore()),
          ),
        );

  final bool pro;
  int calls = 0;

  @override
  Future<EntitlementsView> fetchEntitlements(Server server) async {
    calls++;
    return EntitlementsView(pro: pro, state: pro ? 'active' : 'unconfigured');
  }
}

class _FakeOfflineDownloadsRepo extends OfflineDownloadsRepository {
  _FakeOfflineDownloadsRepo()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_MemorySecureStore()),
          ),
        );

  final List<String> calls = [];
  DownloadEngineStatus engine = const DownloadEngineStatus(
    installed: true,
    running: true,
    version: '1.37.0',
    installSupported: true,
  );
  final List<OfflineDownloadTask> tasks = [
    OfflineDownloadTask(
      gid: 'gid_active',
      name: 'ubuntu.iso',
      source: 'https://example.com/ubuntu.iso',
      sourceUrl: 'https://example.com/ubuntu.iso',
      sourceKind: 'uri',
      status: OfflineDownloadStatus.active,
      storageId: 1,
      targetPath: 'downloads',
      savedPaths: const [],
      totalBytes: 1000,
      completedBytes: 500,
      downloadSpeed: 102400,
      uploadSpeed: 0,
      connections: 8,
      errorCode: '',
      errorKey: '',
      createdAt: DateTime(2026, 12, 27),
    ),
  ];

  @override
  Future<DownloadEngineStatus> getEngineStatus(Server server) async {
    calls.add('engine');
    return engine;
  }

  @override
  Future<DownloadEngineStatus> startEngine(Server server) async {
    calls.add('start');
    engine = const DownloadEngineStatus(
      installed: true,
      running: true,
      version: '1.37.0',
      installSupported: true,
    );
    return engine;
  }

  @override
  Future<DownloadEngineStatus> stopEngine(Server server) async {
    calls.add('stop');
    engine = const DownloadEngineStatus(
      installed: true,
      running: false,
      version: '1.37.0',
      installSupported: true,
    );
    return engine;
  }

  @override
  Future<List<OfflineDownloadTask>> listTasks(Server server) async {
    calls.add('list');
    return List.unmodifiable(tasks);
  }

  @override
  Future<OfflineDownloadTask> createTask({
    required Server server,
    String source = '',
    String torrentBase64 = '',
    required int storageId,
    required String targetPath,
  }) async {
    calls.add('create:$storageId:$targetPath');
    final task = OfflineDownloadTask(
      gid: 'gid_new',
      name: 'archive.tar.gz',
      source: source,
      sourceUrl: source,
      sourceKind: torrentBase64.isNotEmpty ? 'torrent' : 'uri',
      status: OfflineDownloadStatus.pending,
      storageId: storageId,
      targetPath: targetPath,
      savedPaths: const [],
      totalBytes: 0,
      completedBytes: 0,
      downloadSpeed: 0,
      uploadSpeed: 0,
      connections: 0,
      errorCode: '',
      errorKey: '',
      createdAt: DateTime(2026, 12, 27),
    );
    tasks.insert(0, task);
    return task;
  }

  @override
  Future<void> pauseTask({required Server server, required String gid}) async {
    calls.add('pause:$gid');
  }

  @override
  Future<void> resumeTask({required Server server, required String gid}) async {
    calls.add('resume:$gid');
  }

  @override
  Future<void> retryTask({required Server server, required String gid}) async {
    calls.add('retry:$gid');
  }

  @override
  Future<void> deleteTask({
    required Server server,
    required String gid,
    bool deleteFiles = false,
  }) async {
    calls.add('delete:$gid:$deleteFiles');
    tasks.removeWhere((t) => t.gid == gid);
  }
}

Server _testServer() {
  return Server(
    id: 1,
    name: 'Home NAS',
    baseUrl: 'https://nas.example.com/',
    username: 'admin',
    createdAt: DateTime(2026, 12, 27),
  );
}

void main() {
  group('Offline downloads models, link detection & controller', () {
    test('DownloadLinkDetector extracts magnet and HTTP URLs accurately', () {
      expect(
        DownloadLinkDetector.extractLink(
          'Check this magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=test',
        ),
        'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=test',
      );
      expect(
        DownloadLinkDetector.extractLink(
          '  https://releases.ubuntu.com/24.04/ubuntu.iso  ',
        ),
        'https://releases.ubuntu.com/24.04/ubuntu.iso',
      );
      expect(DownloadLinkDetector.extractLink('just plain text'), isNull);
      expect(DownloadLinkDetector.extractLink(''), isNull);

      expect(DownloadLinkDetector.isValidTarget('downloads'), isTrue);
      expect(DownloadLinkDetector.isValidTarget(''), isTrue);
      expect(DownloadLinkDetector.isValidTarget('a/b'), isFalse);
      expect(DownloadLinkDetector.isValidTarget('/'), isFalse);
      expect(DownloadLinkDetector.isValidTarget('..'), isFalse);
    });

    test('admin can poll, toggle engine, create, pause, and delete tasks',
        () async {
      final repo = _FakeOfflineDownloadsRepo();
      final container = ProviderContainer(
        overrides: [
          offlineDownloadsRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: _testServer(),
                user: const AuthUser(username: 'admin', role: UserRole.admin),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier =
          container.read(offlineDownloadsControllerProvider.notifier);
      await notifier.refresh();
      expect(
        container.read(offlineDownloadsControllerProvider).activeCount,
        1,
      );

      await notifier.createTask(
        source: 'https://example.com/archive.tar.gz',
        storageId: 1,
        targetPath: 'downloads',
      );
      expect(
        container.read(offlineDownloadsControllerProvider).tasks.length,
        2,
      );

      await notifier.pauseTask('gid_active');
      await notifier.stopEngine();
      expect(
        container.read(offlineDownloadsControllerProvider).engine.running,
        isFalse,
      );

      await notifier.deleteTask('gid_new', deleteFiles: true);
      expect(repo.calls, contains('delete:gid_new:true'));
    });

    test('EntitlementsController skips API for regular users and loads for admin',
        () async {
      final userRepo = _FakeEntitlementsRepo(pro: true);
      final userContainer = ProviderContainer(
        overrides: [
          entitlementsRepositoryProvider.overrideWithValue(userRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: _testServer(),
                user: const AuthUser(
                  username: 'alice',
                  role: UserRole.user,
                  storageId: 1,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(userContainer.dispose);

      userContainer.read(entitlementsControllerProvider);
      await Future<void>.delayed(Duration.zero);
      expect(userRepo.calls, 0);

      final adminRepo = _FakeEntitlementsRepo(pro: true);
      final adminContainer = ProviderContainer(
        overrides: [
          entitlementsRepositoryProvider.overrideWithValue(adminRepo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: _testServer(),
                user: const AuthUser(username: 'admin', role: UserRole.admin),
              ),
            ),
          ),
        ],
      );
      addTearDown(adminContainer.dispose);

      adminContainer.read(entitlementsControllerProvider);
      await Future<void>.delayed(Duration.zero);
      expect(adminRepo.calls, 1);
      expect(adminContainer.read(entitlementsControllerProvider).isPro, isTrue);
    });

    test('revealDirectory and revealEntryName derive saved path locations', () {
      OfflineDownloadTask task({
        required List<String> savedPaths,
        String targetPath = 'downloads',
      }) {
        return OfflineDownloadTask(
          gid: 'gid_reveal',
          name: 'file.iso',
          source: 'https://example.com/file.iso',
          sourceUrl: 'https://example.com/file.iso',
          sourceKind: 'uri',
          status: OfflineDownloadStatus.completed,
          storageId: 1,
          targetPath: targetPath,
          savedPaths: savedPaths,
          totalBytes: 100,
          completedBytes: 100,
          downloadSpeed: 0,
          uploadSpeed: 0,
          connections: 0,
          errorCode: '',
          errorKey: '',
          createdAt: DateTime(2026, 12, 27),
        );
      }

      final nested = task(savedPaths: ['downloads/sub/file.iso']);
      expect(nested.revealDirectory, 'downloads/sub');
      expect(nested.revealEntryName, 'file.iso');

      final topLevel = task(savedPaths: ['/downloads/archive.zip/']);
      expect(topLevel.revealDirectory, 'downloads');
      expect(topLevel.revealEntryName, 'archive.zip');

      final rootLevel = task(savedPaths: ['single.mp4']);
      expect(rootLevel.revealDirectory, '');
      expect(rootLevel.revealEntryName, 'single.mp4');

      final multiple = task(
        savedPaths: ['downloads/first.bin', 'downloads/second.bin'],
      );
      expect(multiple.revealDirectory, 'downloads');
      expect(multiple.revealEntryName, 'first.bin');

      final noSaved = task(savedPaths: const [], targetPath: '/downloads/');
      expect(noSaved.revealDirectory, 'downloads');
      expect(noSaved.revealEntryName, isNull);
    });

    test('BackendErrorMapper translates offline download error keys', () {
      const zh = Locale('zh');
      const en = Locale('en');

      for (final key in const [
        'download.engine_unavailable',
        'download.storage_not_local',
        'download.task_limit_reached',
      ]) {
        expect(
          BackendErrorMapper.translate(key, zh),
          isNot(BackendErrorMapper.translate('ui.errors.unknown', zh)),
        );
        expect(
          BackendErrorMapper.translate(key, en),
          isNot(BackendErrorMapper.translate('ui.errors.unknown', en)),
        );
      }
    });
  });
}
