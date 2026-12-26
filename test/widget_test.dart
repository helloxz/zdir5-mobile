import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/app.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/auth/data/auth_repository.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';

class _FakeSecureStore implements SecureKeyValueStore {
  final Map<String, String> _map = {};

  @override
  Future<void> delete(String key) async => _map.remove(key);

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async => _map[key] = value;
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository({
    required super.clientFactory,
    required super.database,
    required super.secureStorage,
  });

  @override
  Future<CaptchaChallenge> fetchCaptcha(Server server) async {
    return const CaptchaChallenge(id: 'captcha-1', imageDataUri: '');
  }
}

void main() {
  testWidgets('boots to login screen and switches language cleanly',
      (tester) async {
    SharedPreferences.setMockInitialValues({'pref_locale_mode': 'en'});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          secureStorageServiceProvider.overrideWithValue(
            SecureStorageService(_FakeSecureStore()),
          ),
        ],
        child: const Zdir5App(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Sign in to Zdir5'), findsOneWidget);
    expect(find.text('Zdir5 Server'), findsOneWidget);
    expect(find.text('Add Server'), findsOneWidget);
    // The credential form stays hidden until a server is configured and selected.
    expect(find.text('Username'), findsNothing);
    expect(find.text('Password'), findsNothing);
    expect(find.text('Verification Code'), findsNothing);
    expect(find.text('Sign In'), findsNothing);
    expect(
      find.text('Add your Zdir5 server URL to get started'),
      findsOneWidget,
    );

    // Tap header language switch pill to switch from English to Chinese.
    await tester.tap(find.text('中文'));
    await tester.pumpAndSettle();

    expect(find.text('登录 Zdir5'), findsOneWidget);
    expect(find.text('Zdir5 服务器'), findsOneWidget);
    expect(find.text('添加服务器'), findsOneWidget);
    expect(find.text('先添加你的 Zdir5 服务器地址即可开始使用'), findsOneWidget);
    expect(find.text('用户名'), findsNothing);
    expect(find.text('密码'), findsNothing);
    expect(find.text('图形验证码'), findsNothing);
    expect(find.text('登录'), findsNothing);

    await tester.tap(find.text('添加服务器'));
    await tester.pumpAndSettle();
    expect(find.text('显示名称'), findsOneWidget);
    expect(find.text('站点名称'), findsNothing);
  });

  testWidgets('shows credential form once a server is selected', (tester) async {
    SharedPreferences.setMockInitialValues({'pref_locale_mode': 'en'});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.insertServer(
      name: 'Home NAS',
      baseUrl: 'http://192.168.1.10:8060',
    );
    final secureStorage = SecureStorageService(_FakeSecureStore());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          secureStorageServiceProvider.overrideWithValue(secureStorage),
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(
              clientFactory: ZdirApiClientFactory(secureStorage),
              database: db,
              secureStorage: secureStorage,
            ),
          ),
        ],
        child: const Zdir5App(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Home NAS'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Verification Code'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });
}
