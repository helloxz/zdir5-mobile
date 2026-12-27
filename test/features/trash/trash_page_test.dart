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
import 'package:zdir5_mobile/features/trash/data/trash_repository.dart';
import 'package:zdir5_mobile/features/trash/presentation/trash_page.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/trash_models.dart';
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

class _FakeTrashRepo extends TrashRepository {
  _FakeTrashRepo({
    this.items = const [],
    this.total = 0,
    this.retentionDays = 30,
  }) : super(
         clientFactory: ZdirApiClientFactory(
           SecureStorageService(_EmptySecureStore()),
         ),
       );

  final List<TrashItem> items;
  final int total;
  final int retentionDays;
  final List<String> calls = [];

  @override
  Future<TrashListResult> listTrash({
    required Server server,
    int? storageId,
    int page = 1,
    int pageSize = 30,
  }) async {
    calls.add('list:$page');
    return TrashListResult(
      items: items,
      total: total,
      page: page,
      pageSize: pageSize,
      retentionDays: retentionDays,
    );
  }

  @override
  Future<TrashEmptyResult> emptyTrash({
    required Server server,
    int? storageId,
  }) async {
    calls.add('empty');
    return const TrashEmptyResult(deleted: 0, failed: 0);
  }

  @override
  Future<TrashBatchResult> batchPurge({
    required Server server,
    required List<String> ids,
  }) async {
    calls.add('batch-purge:${ids.length}');
    return TrashBatchResult(
      succeeded: ids.length,
      failed: 0,
      results: [
        for (final id in ids) TrashBatchItemResult(id: id, success: true),
      ],
    );
  }
}

final _testServer = Server(
  id: 1,
  name: 'Home NAS',
  baseUrl: 'https://files.example.com/',
  createdAt: DateTime(2026, 12, 26),
);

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

Future<void> _pumpTrashPage(
  WidgetTester tester,
  _FakeTrashRepo repo, {
  Size size = const Size(390, 844),
  Locale locale = const Locale('zh'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        trashRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(
          () => _FixedAuthController(
            AuthState(
              status: AuthStatus.authenticated,
              server: _testServer,
              user: const AuthUser(username: 'admin', role: UserRole.admin),
            ),
          ),
        ),
      ],
      child: _app(const Scaffold(body: TrashPage()), locale: locale),
    ),
  );
  await tester.pumpAndSettle();
}

TrashItem _sampleItem({DateTime? expiresAt, DateTime? deletedAt}) {
  return TrashItem(
    id: 'tr_1',
    storageId: 1,
    storageName: '本地文件',
    originalPath: 'IP2LOCATION-LITE-DB11.BIN',
    name: 'IP2LOCATION-LITE-DB11.BIN',
    isDir: false,
    size: 95682560,
    deletedByRole: 'admin',
    deletedByName: 'xiaoz',
    deletedAt: deletedAt ?? DateTime(2026, 12, 23, 19, 59, 56),
    expiresAt:
        expiresAt ?? DateTime.now().add(const Duration(days: 10, hours: 2)),
  );
}

void main() {
  testWidgets('trash page aligns header, shows minute time, and uses icons', (
    tester,
  ) async {
    final item = _sampleItem();
    final repo = _FakeTrashRepo(items: [item], total: 1);

    await _pumpTrashPage(tester, repo);

    final titleRect = tester.getRect(find.text('回收站'));
    final countRect = tester.getRect(find.text('共 1 项'));
    final selectRect = tester.getRect(find.text('选择'));
    expect((countRect.center.dy - titleRect.center.dy).abs(), lessThan(8));
    expect((selectRect.center.dy - titleRect.center.dy).abs(), lessThan(8));
    expect(countRect.left, greaterThan(titleRect.right));
    expect(selectRect.left, greaterThan(countRect.right));
    expect(tester.widget<Text>(find.text('共 1 项')).style?.fontSize, 13);
    expect(tester.widget<Text>(find.text('选择')).style?.fontSize, 13);

    expect(find.textContaining('自动保留 30 天'), findsNothing);
    expect(find.text('11 天后自动清理'), findsOneWidget);
    expect(find.text('还原'), findsNothing);
    expect(find.text('彻底删除'), findsNothing);
    expect(find.text('清空回收站'), findsNothing);
    expect(find.byTooltip('还原'), findsOneWidget);
    expect(find.byTooltip('彻底删除'), findsOneWidget);
    expect(
      tester.getSize(
        find.byKey(const ValueKey('trash_card_restore_tr_1')),
      ),
      const Size(40, 40),
    );
    expect(
      tester.getSize(
        find.byKey(const ValueKey('trash_card_delete_tr_1')),
      ),
      const Size(40, 40),
    );

    final meta =
        '${Formatters.fileSize(item.size)} · 由 xiaoz 删除 · 2026-12-23 19:59';
    expect(find.text(meta), findsOneWidget);
    expect(find.textContaining('19:59:56'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('trash_header_more')));
    await tester.pumpAndSettle();
    expect(find.text('清空回收站'), findsOneWidget);
    await tester.tap(find.text('清空回收站'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(repo.calls, isNot(contains('empty')));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('trash_card_delete_tr_1')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('确定彻底删除'), findsOneWidget);
    expect(repo.calls, isNot(contains('batch-purge:1')));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('trash page fits narrow English layout with overflow actions', (
    tester,
  ) async {
    final repo = _FakeTrashRepo(items: [_sampleItem()], total: 12);

    await _pumpTrashPage(
      tester,
      repo,
      size: const Size(320, 640),
      locale: const Locale('en'),
    );

    expect(find.text('12 items'), findsOneWidget);
    expect(find.text('Select'), findsOneWidget);
    expect(find.text('Restore'), findsNothing);
    expect(find.byTooltip('Restore'), findsOneWidget);
    expect(find.byTooltip('Delete Permanently'), findsOneWidget);
    expect(find.textContaining('Auto-purge in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty trash explains retention window without header actions', (
    tester,
  ) async {
    final repo = _FakeTrashRepo(retentionDays: 30);

    await _pumpTrashPage(tester, repo);

    expect(find.textContaining('30 天后自动清理'), findsOneWidget);
    expect(find.text('选择'), findsNothing);
    expect(find.byKey(const ValueKey('trash_header_more')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
