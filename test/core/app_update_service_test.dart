import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/core/storage/preferences_service.dart';
import 'package:zdir5_mobile/core/update/app_update_service.dart';

class _FakeRemoteClient implements AppUpdateRemoteClient {
  _FakeRemoteClient({
    this.entries = const [],
    this.notesByPath = const {},
    this.listError,
  });

  List<RemotePublicEntry> entries;
  Map<String, String> notesByPath;
  Object? listError;

  int listCalls = 0;
  int readmeCalls = 0;
  bool closed = false;

  @override
  Future<List<RemotePublicEntry>> listEntries(String remotePath) async {
    listCalls += 1;
    if (listError != null) {
      throw listError!;
    }
    return entries;
  }

  @override
  Future<String> fetchReadme(String remotePath) async {
    readmeCalls += 1;
    return notesByPath[remotePath] ?? '';
  }

  @override
  void close() {
    closed = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppSemVer', () {
    test('strictly parses remote x.y.z version directories only', () {
      expect(AppSemVer.tryParseStrict('0.0.6'), isNotNull);
      expect(AppSemVer.tryParseStrict('1.12.3'), isNotNull);
      expect(AppSemVer.tryParseStrict('v0.0.6'), isNull);
      expect(AppSemVer.tryParseStrict('0.0.6-beta.1'), isNull);
      expect(AppSemVer.tryParseStrict('0.0'), isNull);
      expect(AppSemVer.tryParseStrict('mobile'), isNull);
      expect(AppSemVer.tryParseStrict('README.md'), isNull);
    });

    test('parses installed versions including optional v, build, and prerelease',
        () {
      final stable = AppSemVer.tryParseCurrent('0.0.6');
      final withPrefixAndBuild = AppSemVer.tryParseCurrent('v0.0.6+12');
      final dev = AppSemVer.tryParseCurrent('0.0.6-dev.3');
      final next = AppSemVer.tryParseCurrent('0.0.7');

      expect(stable, isNotNull);
      expect(withPrefixAndBuild, isNotNull);
      expect(dev, isNotNull);
      expect(next, isNotNull);
      expect(stable!.compareTo(withPrefixAndBuild!), 0);
      expect(stable.compareTo(dev!), greaterThan(0));
      expect(next!.compareTo(stable), greaterThan(0));
      expect(AppSemVer.tryParseCurrent('invalid'), isNull);
    });
  });

  group('AppUpdateService', () {
    test('selects highest semver directory and fetches changelog notes',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final client = _FakeRemoteClient(
        entries: const [
          RemotePublicEntry(name: '0.0.5', isDir: true),
          RemotePublicEntry(name: '0.0.10', isDir: true),
          RemotePublicEntry(name: '0.0.7', isDir: true),
          RemotePublicEntry(name: '0.0.11.apk', isDir: false),
          RemotePublicEntry(name: '0.0.12-beta.1', isDir: true),
          RemotePublicEntry(name: 'README.md', isDir: false),
        ],
        notesByPath: const {
          'zdir5/mobile/0.0.10': '## 0.0.10\n* Fix bug',
        },
      );
      final service = AppUpdateService(
        prefs,
        client: client,
        isSupportedPlatform: true,
        loadCurrentVersion: () async => '0.0.6',
      );

      final result = await service.checkForUpdate();
      expect(result.hasUpdate, isTrue);
      expect(result.currentVersion, '0.0.6');
      expect(result.latestVersion, '0.0.10');
      expect(result.notes, '## 0.0.10\n* Fix bug');
      expect(result.downloadUrl, kAppUpdateDownloadUrl);
      expect(client.readmeCalls, 1);
    });

    test('returns up-to-date when remote directory has no version folders yet',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final client = _FakeRemoteClient(entries: const []);
      final service = AppUpdateService(
        prefs,
        client: client,
        isSupportedPlatform: true,
        loadCurrentVersion: () async => '0.0.6',
      );

      final result = await service.checkForUpdate();
      expect(result.hasUpdate, isFalse);
      expect(result.latestVersion, '0.0.6');
      expect(client.readmeCalls, 0);
    });

    test('silent check is disabled on unsupported platforms (iOS)', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final client = _FakeRemoteClient(
        entries: const [RemotePublicEntry(name: '0.0.9', isDir: true)],
      );
      final service = AppUpdateService(
        prefs,
        client: client,
        isSupportedPlatform: false,
        loadCurrentVersion: () async => '0.0.6',
      );

      final result = await service.checkSilentlyIfDue();
      expect(result, isNull);
      expect(client.listCalls, 0);
    });

    test('silent check throttles for 24 hours across sessions and respects skip',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      var now = DateTime.utc(2026, 12, 29, 10, 0);
      final client = _FakeRemoteClient(
        entries: const [RemotePublicEntry(name: '0.0.7', isDir: true)],
        notesByPath: const {'zdir5/mobile/0.0.7': '## 0.0.7\n* New feature'},
      );

      final firstSession = AppUpdateService(
        prefs,
        client: client,
        isSupportedPlatform: true,
        now: () => now,
        loadCurrentVersion: () async => '0.0.6',
      );
      final firstResult = await firstSession.checkSilentlyIfDue();
      expect(firstResult, isNotNull);
      expect(firstResult!.latestVersion, '0.0.7');
      expect(client.listCalls, 1);

      // New app session 2 hours later is still within the 24-hour window.
      now = now.add(const Duration(hours: 2));
      final secondSession = AppUpdateService(
        prefs,
        client: client,
        isSupportedPlatform: true,
        now: () => now,
        loadCurrentVersion: () async => '0.0.6',
      );
      expect(await secondSession.checkSilentlyIfDue(), isNull);
      expect(client.listCalls, 1);

      // User skips 0.0.7; after 24 hours silent check runs but suppresses 0.0.7.
      await secondSession.skipVersion('0.0.7');
      now = now.add(const Duration(hours: 23));
      final thirdSession = AppUpdateService(
        prefs,
        client: client,
        isSupportedPlatform: true,
        now: () => now,
        loadCurrentVersion: () async => '0.0.6',
      );
      expect(await thirdSession.checkSilentlyIfDue(), isNull);
      expect(client.listCalls, 2);

      // Manual check ignores both 24-hour cooldown and skipped version.
      final manual = await thirdSession.checkForUpdate();
      expect(manual.hasUpdate, isTrue);
      expect(manual.latestVersion, '0.0.7');

      // When 0.0.8 is published and 24 hours pass, silent check prompts again.
      client.entries = const [
        RemotePublicEntry(name: '0.0.7', isDir: true),
        RemotePublicEntry(name: '0.0.8', isDir: true),
      ];
      now = now.add(const Duration(hours: 25));
      final fourthSession = AppUpdateService(
        prefs,
        client: client,
        isSupportedPlatform: true,
        now: () => now,
        loadCurrentVersion: () async => '0.0.6',
      );
      final fourthResult = await fourthSession.checkSilentlyIfDue();
      expect(fourthResult, isNotNull);
      expect(fourthResult!.latestVersion, '0.0.8');
    });

    test('silent check failure returns null without consuming 24h cooldown',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final client = _FakeRemoteClient(
        listError: const AppUpdateCheckException('offline'),
      );
      final service = AppUpdateService(
        prefs,
        client: client,
        isSupportedPlatform: true,
        loadCurrentVersion: () async => '0.0.6',
      );

      expect(await service.checkSilentlyIfDue(), isNull);
      expect(prefs.getUpdateLastSilentCheckMs(), isNull);
    });

    test('openDownloadPage launches configured external short URL', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      Uri? opened;
      final service = AppUpdateService(
        prefs,
        client: _FakeRemoteClient(),
        isSupportedPlatform: true,
        openUrl: (uri) async {
          opened = uri;
          return true;
        },
      );

      expect(await service.openDownloadPage(), isTrue);
      expect(opened, Uri.parse(kAppUpdateDownloadUrl));
    });
  });

  group('ZdirPublicUpdateClient HTTP integration', () {
    setUp(() {
      // flutter_test installs a mock HttpClient that forces HTTP 400; clear it
      // so this test can exercise the real loopback HttpServer.
      HttpOverrides.global = null;
    });

    test('walks next_cursor pages, reads README, and sends clean headers',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      final requests = <HttpRequest>[];
      server.listen((req) async {
        requests.add(req);
        final path = req.uri.path;
        final query = req.uri.queryParameters;

        if (path == '/api/v1/public/dirs/source/entries' &&
            query['path'] == 'zdir5/mobile') {
          if (query['cursor'] == null) {
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(jsonEncode({
                'code': 200,
                'data': {
                  'entries': [
                    {'name': '0.0.6', 'is_dir': true},
                    {'name': 'notes.txt', 'is_dir': false},
                  ],
                  'next_cursor': 'page-2',
                },
              }));
          } else {
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(jsonEncode({
                'code': 200,
                'data': {
                  'entries': [
                    {'name': '0.0.8', 'is_dir': true},
                  ],
                  'next_cursor': null,
                },
              }));
          }
          await req.response.close();
          return;
        }

        if (path == '/api/v1/public/dirs/source/readme' &&
            query['path'] == 'zdir5/mobile/0.0.8') {
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'code': 200,
              'data': {
                'exists': true,
                'content': '## 0.0.8\n* Better update check',
              },
            }));
          await req.response.close();
          return;
        }

        req.response.statusCode = 404;
        await req.response.close();
      });

      final client = ZdirPublicUpdateClient(
        baseUrl: 'http://${server.address.address}:${server.port}',
        userAgent: 'ZdirMobile/0.0.6 (Android)',
      );
      addTearDown(client.close);

      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final service = AppUpdateService(
        prefs,
        client: client,
        isSupportedPlatform: true,
        loadCurrentVersion: () async => '0.0.6',
      );

      final result = await service.checkForUpdate();
      expect(result.hasUpdate, isTrue);
      expect(result.latestVersion, '0.0.8');
      expect(result.notes, '## 0.0.8\n* Better update check');
      expect(requests, hasLength(3));
      for (final req in requests) {
        expect(req.headers.value(HttpHeaders.cookieHeader), isNull);
        expect(req.headers.value('x-csrf-token'), isNull);
        expect(
          req.headers.value(HttpHeaders.userAgentHeader),
          'ZdirMobile/0.0.6 (Android)',
        );
      }
    });
  });
}
