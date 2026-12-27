import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_theme.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/files/data/files_repository.dart';
import 'package:zdir5_mobile/features/shares/data/shares_repository.dart';
import 'package:zdir5_mobile/features/shares/presentation/share_form_sheet.dart';
import 'package:zdir5_mobile/features/shares/presentation/shares_page.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/share_models.dart';
import 'package:zdir5_mobile/shared/models/storage_models.dart';
import 'package:zdir5_mobile/shared/utils/formatters.dart';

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

  @override
  Future<EntitlementsView> fetchEntitlements(Server server) async {
    return const EntitlementsView(pro: true, state: 'active');
  }
}

class _FakeSharesRepo extends SharesRepository {
  _FakeSharesRepo({
    this.items = const [],
    this.allTotal = 0,
    this.expiredTotal = 0,
  }) : super(
         clientFactory: ZdirApiClientFactory(
           SecureStorageService(_EmptySecureStore()),
         ),
       );

  final List<ShareItem> items;
  final int allTotal;
  final int expiredTotal;

  DateTime? createdExpiresAt;
  bool? updatedIncludeExpiresAt;
  DateTime? updatedExpiresAt;

  @override
  Future<ShareListResult> listShares({
    required Server server,
    int? storageId,
    ShareStatusFilter status = ShareStatusFilter.all,
    int page = 1,
    int pageSize = 30,
  }) async {
    return ShareListResult(
      items: items,
      total: items.length,
      page: page,
      pageSize: pageSize,
      allTotal: allTotal,
      expiredTotal: expiredTotal,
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
    createdExpiresAt = expiresAt;
    return _sampleShare(expiresAt: expiresAt);
  }

  @override
  Future<ShareItem> updateShare({
    required Server server,
    required int id,
    String? name,
    String? description,
    String? password,
    DateTime? expiresAt,
    bool includeExpiresAt = false,
  }) async {
    updatedIncludeExpiresAt = includeExpiresAt;
    updatedExpiresAt = expiresAt;
    return items.isNotEmpty ? items.first : _sampleShare();
  }

  @override
  Future<void> deleteShare({required Server server, required int id}) async {}
}

ShareItem _sampleShare({
  ShareStatus status = ShareStatus.active,
  DateTime? expiresAt,
}) {
  return ShareItem(
    id: 1,
    token: 'tok_1',
    url: '/s/tok_1',
    storageId: 1,
    storageName: '本地文件',
    targetPath: 'docs/report.pdf',
    targetName: 'report.pdf',
    isDir: false,
    name: '季度报告',
    description: '',
    hasPassword: true,
    password: 'secret',
    expiresAt: expiresAt,
    status: status,
    valid: status == ShareStatus.active,
    creatorRole: 'admin',
    createdAt: DateTime(2026, 12, 26),
    updatedAt: DateTime(2026, 12, 26),
  );
}

final _testServer = Server(
  id: 1,
  name: 'Home NAS',
  baseUrl: 'https://files.example.com/',
  createdAt: DateTime(2026, 12, 26),
);

List<Override> _overrides(_FakeSharesRepo sharesRepo) {
  return [
    sharesRepositoryProvider.overrideWithValue(sharesRepo),
    filesRepositoryProvider.overrideWithValue(_FakeFilesRepo()),
    authControllerProvider.overrideWith(
      () => _FixedAuthController(
        AuthState(
          status: AuthStatus.authenticated,
          server: _testServer,
          user: const AuthUser(username: 'admin', role: UserRole.admin),
        ),
      ),
    ),
  ];
}

Widget _app(Widget home, {Locale locale = const Locale('zh')}) {
  return MaterialApp(
    theme: CloudAirTheme.light(),
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );
}

void main() {
  testWidgets(
    'share header shows total on the right and expiry to the minute',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final expiry = DateTime.now().add(const Duration(days: 3, seconds: 37));
      final sharesRepo = _FakeSharesRepo(
        items: [_sampleShare(expiresAt: expiry)],
        allTotal: 2,
        expiredTotal: 1,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(sharesRepo),
          child: _app(const Scaffold(body: SharesPage())),
        ),
      );
      await tester.pumpAndSettle();

      final titleRect = tester.getRect(find.text('分享管理'));
      final countRect = tester.getRect(find.text('共 2 条分享'));
      expect(countRect.left, greaterThan(390 / 2));
      expect((countRect.center.dy - titleRect.center.dy).abs(), lessThan(8));

      expect(find.text('清理过期 (1)'), findsOneWidget);
      expect(
        find.text('有效期至 ${Formatters.minuteDateTime(expiry)}'),
        findsOneWidget,
      );
      expect(
        find.textContaining(RegExp(r'有效期至 .*:\d{2}:\d{2}$')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('share card uses one action menu for ... and long press', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sharesRepo = _FakeSharesRepo(
      items: [
        _sampleShare(expiresAt: DateTime.now().add(const Duration(days: 3))),
      ],
      allTotal: 1,
      expiredTotal: 0,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(sharesRepo),
        child: _app(const Scaffold(body: SharesPage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('复制链接'), findsNothing);
    expect(find.text('编辑'), findsNothing);
    expect(find.text('删除'), findsNothing);
    expect(find.byTooltip('更多操作'), findsOneWidget);

    final cardRect = tester.getRect(find.byKey(const ValueKey('share_card_1')));
    final statusBadgeRect = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('share_card_1')),
        matching: find.text('生效中'),
      ),
    );
    final titleRect = tester.getRect(find.text('季度报告'));
    expect(statusBadgeRect.left, lessThan(titleRect.left));
    expect(statusBadgeRect.left - cardRect.left, lessThan(30));

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(find.text('复制链接'), findsOneWidget);
    expect(find.text('分享'), findsOneWidget);
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);

    await tester.tapAt(const Offset(4, 600));
    await tester.pumpAndSettle();
    expect(find.text('复制链接'), findsNothing);

    await tester.longPress(find.byKey(const ValueKey('share_card_1')));
    await tester.pumpAndSettle();
    expect(find.text('复制链接'), findsOneWidget);
    expect(find.text('分享'), findsOneWidget);
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除分享'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('删除分享'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header and filter row fit narrow English layout with cleanup', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sharesRepo = _FakeSharesRepo(
      items: [
        _sampleShare(expiresAt: DateTime.now().add(const Duration(days: 2))),
      ],
      allTotal: 12,
      expiredTotal: 3,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(sharesRepo),
        child: _app(
          const Scaffold(body: SharesPage()),
          locale: const Locale('en'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('12 share link(s)'), findsOneWidget);
    expect(find.text('Clean Expired (3)'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('create share aligns relative preset expiry to the minute', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sharesRepo = _FakeSharesRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(sharesRepo),
        child: _app(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => ShareFormSheet.show(
                    context: context,
                    storageId: 1,
                    targetPath: 'docs',
                    targetName: 'docs',
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 天'));
    await tester.pump();
    await tester.tap(find.text('立即创建'));
    await tester.pumpAndSettle();

    final expiresAt = sharesRepo.createdExpiresAt;
    expect(expiresAt, isNotNull);
    expect(expiresAt!.second, 0);
    expect(expiresAt.millisecond, 0);
    expect(expiresAt.microsecond, 0);
    final remaining = expiresAt.difference(DateTime.now());
    expect(remaining.inMinutes, inInclusiveRange(1438, 1440));
  });

  testWidgets('editing unrelated fields preserves untouched legacy expiry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final legacyExpiry = DateTime.now().add(
      const Duration(days: 3, seconds: 59),
    );
    final existing = _sampleShare(expiresAt: legacyExpiry);
    final sharesRepo = _FakeSharesRepo(
      items: [existing],
      allTotal: 1,
      expiredTotal: 0,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(sharesRepo),
        child: _app(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => ShareFormSheet.show(
                    context: context,
                    storageId: 1,
                    targetPath: existing.targetPath,
                    targetName: existing.targetName,
                    existing: existing,
                  ),
                  child: const Text('edit'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(sharesRepo.updatedIncludeExpiresAt, isFalse);

    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 天'));
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(sharesRepo.updatedIncludeExpiresAt, isTrue);
    final updatedExpiry = sharesRepo.updatedExpiresAt;
    expect(updatedExpiry, isNotNull);
    expect(updatedExpiry!.second, 0);
    expect(updatedExpiry.millisecond, 0);
    expect(
      updatedExpiry.difference(DateTime.now()).inMinutes,
      inInclusiveRange(1438, 1440),
    );
  });
}
