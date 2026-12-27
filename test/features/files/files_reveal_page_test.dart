import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_theme.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/files/data/files_repository.dart';
import 'package:zdir5_mobile/features/files/presentation/files_controller.dart';
import 'package:zdir5_mobile/features/files/presentation/files_page.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';
import 'package:zdir5_mobile/shared/models/storage_models.dart';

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

class _FakeRevealPageRepository extends FilesRepository {
  _FakeRevealPageRepository()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
        );

  static const _storage = StorageInfo(
    id: 1,
    name: 'Local',
    type: 'local',
    enabled: true,
    isDefault: true,
    sortOrder: 0,
    baseUrl: '',
    capabilities: StorageCapabilities(search: true),
  );

  final Map<String, FileEntryList> pages = {};

  @override
  Future<List<StorageInfo>> listStorages(Server server) async => const [
        _storage,
      ];

  @override
  Future<EntitlementsView> fetchEntitlements(Server server) async =>
      const EntitlementsView(pro: true, state: 'active');

  @override
  Future<Map<String, EntryStatusBadge>> fetchAdminStatusMap({
    required Server server,
    required int storageId,
    required bool includePublic,
    required bool includeShares,
  }) async =>
      const {};

  @override
  Future<FileEntryList> listEntries({
    required Server server,
    required int storageId,
    String path = '',
    FileSortField sort = FileSortField.modified,
    SortOrder order = SortOrder.desc,
    int limit = 50,
    String? cursor,
    bool refresh = false,
  }) async {
    return pages['$storageId|$path|${cursor ?? ''}'] ??
        const FileEntryList(entries: [], total: 0);
  }
}

FileEntry _textEntry(String name, String path) {
  return FileEntry(
    name: name,
    path: path,
    isDir: false,
    size: 42,
    modifiedAt: DateTime(2026, 12, 27),
    modifiedAtRaw: '2026-12-27T10:00:00Z',
  );
}

Server _testServer() {
  return Server(
    id: 1,
    name: 'Home NAS',
    baseUrl: 'http://192.168.1.10:8060',
    createdAt: DateTime(2026, 12, 27),
  );
}

Future<ProviderContainer> _pumpFilesPage(
  WidgetTester tester,
  _FakeRevealPageRepository repo,
) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      filesRepositoryProvider.overrideWithValue(repo),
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

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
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
        home: const Scaffold(body: FilesPage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUp(() {
    FilesController.revealHighlightDuration = const Duration(seconds: 3);
  });

  tearDown(() {
    FilesController.revealHighlightDuration = const Duration(seconds: 3);
  });

  testWidgets('reveal scrolls a paginated entry into view on the files page',
      (tester) async {
    final repo = _FakeRevealPageRepository();
    repo.pages['1|docs|'] = FileEntryList(
      total: 51,
      nextCursor: 'p1',
      entries: [
        for (var i = 0; i < 50; i++) _textEntry('file$i.txt', 'docs/file$i.txt'),
      ],
    );
    repo.pages['1|docs|p1'] = FileEntryList(
      total: 51,
      entries: [_textEntry('target.txt', 'docs/target.txt')],
    );
    final container = await _pumpFilesPage(tester, repo);
    expect(find.text('target.txt'), findsNothing);

    final result = await container
        .read(filesControllerProvider.notifier)
        .revealEntry(
          storageId: 1,
          directoryPath: 'docs',
          entryName: 'target.txt',
        );
    expect(result, FileRevealResult.found);
    await tester.pumpAndSettle();

    expect(find.text('target.txt'), findsOneWidget);
    final rect = tester.getRect(find.text('target.txt'));
    expect(rect.top, greaterThan(0));
    expect(rect.bottom, lessThan(844));
    expect(
      container.read(filesControllerProvider).revealedEntryPath,
      'docs/target.txt',
    );
  });

  testWidgets('reveal shows a snackbar when the entry is missing',
      (tester) async {
    final repo = _FakeRevealPageRepository();
    repo.pages['1|docs|'] = FileEntryList(
      total: 1,
      entries: [_textEntry('a.txt', 'docs/a.txt')],
    );
    final container = await _pumpFilesPage(tester, repo);

    final result = await container
        .read(filesControllerProvider.notifier)
        .revealEntry(
          storageId: 1,
          directoryPath: 'docs',
          entryName: 'missing.txt',
        );
    expect(result, FileRevealResult.notFound);
    await tester.pumpAndSettle();

    expect(
      find.text('已打开所在目录，但未找到「missing.txt」，可能已被移动、删除或超出自动查找范围。'),
      findsOneWidget,
    );
    expect(container.read(filesControllerProvider).revealFeedback, isNull);
    expect(container.read(filesControllerProvider).currentPath, 'docs');
  });
}
