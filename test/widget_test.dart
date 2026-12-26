import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/app.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';

class _FakeSecureStore implements SecureKeyValueStore {
  final Map<String, String> _map = {};

  @override
  Future<void> delete(String key) async => _map.remove(key);

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async => _map[key] = value;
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
    // Captcha field stays hidden until a server is configured and selected.
    expect(find.text('Verification Code'), findsNothing);

    // Tap header language switch pill to switch from English to Chinese.
    await tester.tap(find.text('中文'));
    await tester.pumpAndSettle();

    expect(find.text('登录 Zdir5'), findsOneWidget);
    expect(find.text('Zdir5 服务器'), findsOneWidget);
    expect(find.text('添加服务器'), findsOneWidget);
    expect(find.text('图形验证码'), findsNothing);
  });
}
