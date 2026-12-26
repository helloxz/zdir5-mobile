import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';

void main() {
  group('AppDatabase Servers CRUD', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('inserts, updates session metadata, and deletes server profiles',
        () async {
      final id = await db.insertServer(
        name: 'Home NAS',
        baseUrl: 'http://192.168.1.10:8060',
      );

      var server = await db.getServerById(id);
      expect(server, isNotNull);
      expect(server!.name, 'Home NAS');
      expect(server.role, isNull);

      await db.updateServerSessionMetadata(
        id: id,
        username: 'alice',
        role: 'user',
        boundStorageId: 2,
      );

      server = await db.getServerById(id);
      expect(server!.username, 'alice');
      expect(server.role, 'user');
      expect(server.boundStorageId, 2);
      expect(server.lastConnectedAt, isNotNull);

      final deleted = await db.deleteServerById(id);
      expect(deleted, 1);
      expect(await db.getServerById(id), isNull);
    });
  });
}
