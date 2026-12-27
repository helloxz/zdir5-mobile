import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/errors/api_exception.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/system/data/system_status_repository.dart';
import 'package:zdir5_mobile/features/system/presentation/system_status_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/system_status_models.dart';

class _MemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> _map = {};

  @override
  Future<void> delete(String key) async => _map.remove(key);

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async => _map[key] = value;
}

class _FixedAuthController extends AuthController {
  _FixedAuthController(this._fixed);

  final AuthState _fixed;

  @override
  AuthState build() => _fixed;
}

class _FakeSystemStatusRepository extends SystemStatusRepository {
  _FakeSystemStatusRepository({this.snapshot, this.error})
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_MemorySecureStore()),
          ),
        );

  final SystemStatusSnapshot? snapshot;
  final Object? error;
  int fetchCalls = 0;

  @override
  Future<SystemStatusSnapshot> fetchStatus(
    Server server, {
    CancelToken? cancelToken,
  }) async {
    fetchCalls++;
    if (error != null) throw error!;
    return snapshot!;
  }
}

Server _testServer() => Server(
      id: 1,
      name: 'NAS',
      baseUrl: 'http://192.168.50.20:8060',
      username: 'admin',
      role: 'admin',
      createdAt: DateTime.utc(2026, 12, 27),
    );

void main() {
  group('SystemStatusSnapshot parsing', () {
    test('parses container-scoped CPU/memory, disks, process, and services',
        () {
      final snapshot = SystemStatusSnapshot.fromJson({
        'version': '5.2.0',
        'go_version': 'go1.24.1',
        'started_at': '2026-12-26T00:00:00Z',
        'uptime_seconds': 90061,
        'host': {
          'os': 'linux',
          'os_name': 'Alpine Linux',
          'os_version': '3.21',
          'kernel_version': '6.8.0',
          'arch': 'amd64',
          'cpu_cores': 4,
          'cpu_model': 'Intel Xeon',
        },
        'cpu': {
          'scope': 'container',
          'usage_percent': 37.5,
          'cores': 4,
          'limit_cores': 2.0,
        },
        'load': {'load1': 0.42, 'load5': 0.38, 'load15': 0.31},
        'memory': {
          'scope': 'container',
          'total': 2147483648,
          'used': 1073741824,
          'available': 1073741824,
          'used_percent': 50.0,
        },
        'process': {
          'rss': 48234496,
          'rss_percent': 2.25,
          'heap_alloc': 18874368,
          'goroutines': 42,
        },
        'services': [
          {
            'id': 'downloads',
            'state': 'running',
            'process_count': 1,
            'rss': 12582912,
          },
          {
            'id': 'tunnel',
            'state': 'not_installed',
            'process_count': 0,
            'rss': 0,
          },
        ],
        'disks': [
          {
            'mount_point': '/data',
            'device': '/dev/sda1',
            'fs_type': 'ext4',
            'total': 100000000000,
            'used': 40000000000,
            'available': 60000000000,
            'used_percent': 40.0,
          },
        ],
      });

      expect(snapshot.version, '5.2.0');
      expect(snapshot.host.displayOs, 'Alpine Linux 3.21');
      expect(snapshot.cpu?.isContainerScope, isTrue);
      expect(snapshot.cpu?.limitCores, 2.0);
      expect(snapshot.load?.load1, 0.42);
      expect(snapshot.memory?.isContainerScope, isTrue);
      expect(snapshot.process?.goroutines, 42);
      expect(snapshot.services.length, 2);
      expect(snapshot.services.first.isRunning, isTrue);
      expect(snapshot.disks.single.mountPoint, '/data');
    });

    test('handles partial or null platform telemetry gracefully', () {
      final snapshot = SystemStatusSnapshot.fromJson({
        'version': '5.2.0',
        'go_version': 'go1.24.1',
        'started_at': '',
        'uptime_seconds': 15,
        'host': {'os': 'darwin', 'arch': 'arm64', 'cpu_cores': 8},
        'cpu': null,
        'load': null,
        'memory': null,
        'process': null,
        'services': null,
        'disks': [],
      });

      expect(snapshot.host.displayOs, 'darwin');
      expect(snapshot.cpu, isNull);
      expect(snapshot.load, isNull);
      expect(snapshot.memory, isNull);
      expect(snapshot.services, isEmpty);
      expect(snapshot.disks, isEmpty);
    });
  });

  group('SystemStatusController role isolation & polling', () {
    test('regular user never invokes /system/status', () async {
      final repo = _FakeSystemStatusRepository(
        snapshot: SystemStatusSnapshot.fromJson({'version': '5.2.0'}),
      );
      final container = ProviderContainer(
        overrides: [
          systemStatusRepositoryProvider.overrideWithValue(repo),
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
      addTearDown(container.dispose);

      await container.read(systemStatusControllerProvider.notifier).refresh();
      expect(repo.fetchCalls, 0);
      expect(container.read(systemStatusControllerProvider).snapshot, isNull);
    });

    test('admin loads snapshot, handles API error, and toggles auto-refresh',
        () async {
      final repo = _FakeSystemStatusRepository(
        snapshot: SystemStatusSnapshot.fromJson({
          'version': '5.2.0',
          'uptime_seconds': 120,
          'host': {'os': 'linux', 'arch': 'amd64', 'cpu_cores': 4},
        }),
      );
      final container = ProviderContainer(
        overrides: [
          systemStatusRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: _testServer(),
                user: const AuthUser(
                  username: 'admin',
                  role: UserRole.admin,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(systemStatusControllerProvider.notifier);
      await ctrl.refresh();
      final state = container.read(systemStatusControllerProvider);
      expect(repo.fetchCalls, 1);
      expect(state.snapshot?.version, '5.2.0');
      expect(state.errorKey, isNull);
      expect(state.lastUpdatedAt, isNotNull);

      expect(state.autoRefresh, isTrue);
      ctrl.toggleAutoRefresh();
      expect(container.read(systemStatusControllerProvider).autoRefresh, isFalse);
      ctrl.stopPolling();
    });

    test('records backend errorKey when /system/status fails', () async {
      final repo = _FakeSystemStatusRepository(
        error: const ApiException(errorKey: 'auth.scope_forbidden', statusCode: 403),
      );
      final container = ProviderContainer(
        overrides: [
          systemStatusRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              AuthState(
                status: AuthStatus.authenticated,
                server: _testServer(),
                user: const AuthUser(
                  username: 'admin',
                  role: UserRole.admin,
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(systemStatusControllerProvider.notifier).refresh();
      final state = container.read(systemStatusControllerProvider);
      expect(state.errorKey, 'auth.scope_forbidden');
      expect(state.hasData, isFalse);
    });
  });
}
