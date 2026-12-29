import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/entitlements/entitlements_repository.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_theme.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/downloads/data/offline_downloads_repository.dart';
import 'package:zdir5_mobile/features/downloads/presentation/offline_downloads_view.dart';
import 'package:zdir5_mobile/features/transfers/presentation/transfer_queue_controller.dart';
import 'package:zdir5_mobile/features/transfers/presentation/transfers_page.dart';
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

class _IdleTransferQueueController extends TransferQueueController {
  @override
  TransferQueueState build() => const TransferQueueState();

  @override
  void setFilter(TransferFilterTab filter) {
    state = state.copyWith(filter: filter);
  }
}

class _FakeEntitlementsRepo extends EntitlementsRepository {
  _FakeEntitlementsRepo()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_MemorySecureStore()),
          ),
        );

  @override
  Future<EntitlementsView> fetchEntitlements(Server server) async {
    return const EntitlementsView(pro: true, state: 'active');
  }
}

class _FakeOfflineDownloadsRepo extends OfflineDownloadsRepository {
  _FakeOfflineDownloadsRepo()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_MemorySecureStore()),
          ),
        );

  int fetchCount = 0;

  @override
  Future<DownloadEngineStatus> getEngineStatus(Server server) async {
    return const DownloadEngineStatus(
      installed: true,
      running: true,
      version: '1.37.0',
      installSupported: true,
    );
  }

  @override
  Future<List<OfflineDownloadTask>> listTasks(Server server) async {
    fetchCount++;
    return [
      OfflineDownloadTask(
        gid: 'gid_1',
        name: 'debian-netinst.iso',
        source: 'https://example.com/debian-netinst.iso',
        sourceUrl: 'https://example.com/debian-netinst.iso',
        sourceKind: 'uri',
        status: OfflineDownloadStatus.active,
        storageId: 1,
        targetPath: 'downloads',
        savedPaths: const [],
        totalBytes: 1000,
        completedBytes: 500,
        downloadSpeed: 102400,
        uploadSpeed: 0,
        connections: 4,
        errorCode: '',
        errorKey: '',
        createdAt: DateTime(2026, 12, 29),
      ),
    ];
  }
}

final _testServer = Server(
  id: 1,
  name: 'Home NAS',
  baseUrl: 'https://files.example.com/',
  createdAt: DateTime(2026, 12, 29),
);

AuthState _authState(UserRole role) {
  return AuthState(
    status: AuthStatus.authenticated,
    server: _testServer,
    user: AuthUser(
      username: role.isAdmin ? 'admin' : 'alice',
      role: role,
    ),
  );
}

Widget _buildApp({
  required AuthState authState,
  required _FakeOfflineDownloadsRepo offlineRepo,
}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(() => _FixedAuthController(authState)),
      transferQueueControllerProvider
          .overrideWith(_IdleTransferQueueController.new),
      entitlementsRepositoryProvider.overrideWithValue(_FakeEntitlementsRepo()),
      offlineDownloadsRepositoryProvider.overrideWithValue(offlineRepo),
    ],
    child: MaterialApp(
      theme: CloudAirTheme.light(),
      locale: const Locale('zh'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: TransfersPage()),
    ),
  );
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'admin on phone can swipe between local transfers and offline downloads '
    'with polling active only while offline tab is selected',
    (tester) async {
      _setViewport(tester, const Size(390, 844));
      final offlineRepo = _FakeOfflineDownloadsRepo();

      await tester.pumpWidget(
        _buildApp(
          authState: _authState(UserRole.admin),
          offlineRepo: offlineRepo,
        ),
      );
      await tester.pumpAndSettle();

      // Starts on Local Transfers; offline downloads has not been polled yet.
      expect(find.byType(PageView), findsOneWidget);
      expect(find.text('本地传输'), findsOneWidget);
      expect(find.text('离线下载'), findsOneWidget);
      expect(find.text('暂无传输任务'), findsOneWidget);
      expect(offlineRepo.fetchCount, 0);

      // Swipe left on the PageView to switch to Offline Downloads.
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();

      expect(find.byType(OfflineDownloadsView), findsOneWidget);
      expect(find.text('debian-netinst.iso'), findsOneWidget);
      final fetchesOnOffline = offlineRepo.fetchCount;
      expect(fetchesOnOffline, greaterThan(0));

      // Swipe right to return to Local Transfers and release polling.
      await tester.drag(find.byType(PageView), const Offset(300, 0));
      await tester.pumpAndSettle();

      expect(find.text('暂无传输任务'), findsOneWidget);
      final fetchesAfterReturn = offlineRepo.fetchCount;

      // Advance past one 4-second poll interval and confirm polling stopped.
      await tester.pump(const Duration(seconds: 5));
      expect(offlineRepo.fetchCount, fetchesAfterReturn);

      // Tapping the segmented pill still animates to Offline Downloads.
      await tester.tap(find.text('离线下载 (1)'));
      await tester.pumpAndSettle();

      expect(find.text('debian-netinst.iso'), findsOneWidget);
      expect(offlineRepo.fetchCount, greaterThan(fetchesAfterReturn));

      // Tapping Local Transfers returns cleanly and stops polling before teardown.
      await tester.tap(find.text('本地传输'));
      await tester.pumpAndSettle();
      expect(find.text('暂无传输任务'), findsOneWidget);
    },
  );

  testWidgets(
    'regular user sees only local transfers without PageView or offline tab',
    (tester) async {
      _setViewport(tester, const Size(390, 844));
      final offlineRepo = _FakeOfflineDownloadsRepo();

      await tester.pumpWidget(
        _buildApp(
          authState: _authState(UserRole.user),
          offlineRepo: offlineRepo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(find.text('离线下载'), findsNothing);
      expect(find.text('暂无传输任务'), findsOneWidget);
      expect(offlineRepo.fetchCount, 0);
    },
  );

  testWidgets(
    'admin on tablet landscape renders local transfers without PageView',
    (tester) async {
      _setViewport(tester, const Size(1200, 800));
      final offlineRepo = _FakeOfflineDownloadsRepo();

      await tester.pumpWidget(
        _buildApp(
          authState: _authState(UserRole.admin),
          offlineRepo: offlineRepo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(find.text('离线下载'), findsNothing);
      expect(find.text('暂无传输任务'), findsOneWidget);
      expect(offlineRepo.fetchCount, 0);
    },
  );
}
