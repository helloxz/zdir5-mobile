import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/preferences_service.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/features/auth/presentation/auth_controller.dart';
import 'package:zdir5_mobile/features/preview/data/audio_player_service.dart';
import 'package:zdir5_mobile/features/preview/data/preview_repository.dart';
import 'package:zdir5_mobile/features/preview/presentation/audio_session_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';
import 'package:zdir5_mobile/shared/models/preview_models.dart';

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

class _FakeAudioHandler implements ZdirAudioHandler {
  @override
  void Function()? onTrackCompleted;

  @override
  void Function()? onSkipToNext;

  @override
  void Function()? onSkipToPrevious;

  @override
  void Function()? onStopped;

  final List<String> loadedTrackIds = [];
  final List<String?> loadedLocalPaths = [];
  final List<String?> loadedUrls = [];
  double lastSpeed = 1.0;
  double lastVolume = 100.0;
  bool lastLoopOne = false;
  int stopCalls = 0;

  @override
  Future<void> loadTrack({
    required String id,
    required String title,
    required String album,
    String? url,
    String? localFilePath,
    Map<String, String> headers = const {},
    double speed = 1.0,
    bool loopOne = false,
  }) async {
    loadedTrackIds.add(id);
    loadedLocalPaths.add(localFilePath);
    loadedUrls.add(url);
    lastSpeed = speed;
    lastLoopOne = loopOne;
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    lastSpeed = speed;
  }

  @override
  Future<void> setVolume(double volume) async {
    lastVolume = volume;
  }

  @override
  Future<void> setLoopOne(bool loopOne) async {
    lastLoopOne = loopOne;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    onStopped?.call();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAudioPlayerService extends AudioPlayerService {
  _FakeAudioPlayerService(this._handler);

  final _FakeAudioHandler _handler;

  @override
  Future<ZdirAudioHandler> ensureHandler() async => _handler;
}

class _FakePreviewRepository extends PreviewRepository {
  _FakePreviewRepository({
    this.cachedByPath = const {},
  }) : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
          secureStorage: SecureStorageService(_EmptySecureStore()),
        );

  final Map<String, File> cachedByPath;
  final List<String> resolvedRemotePaths = [];
  final List<String> backgroundCachedPaths = [];

  @override
  Future<File?> findCachedTempFile({
    required int serverId,
    required int storageId,
    required FileEntry entry,
  }) async {
    return cachedByPath[entry.path];
  }

  @override
  Future<File?> cacheAudioInBackground({
    required Server server,
    required int storageId,
    required FileEntry entry,
  }) async {
    if (entry.size <= 0 || entry.size > PreviewRepository.maxAudioCacheBytes) {
      return null;
    }
    backgroundCachedPaths.add(entry.path);
    return null;
  }

  @override
  Future<ResolvedMediaSource> resolveMediaSource({
    required Server server,
    required int storageId,
    required FileEntry entry,
  }) async {
    resolvedRemotePaths.add(entry.path);
    return ResolvedMediaSource(
      url: 'https://demo.zdir.pro/direct/${entry.path}',
    );
  }
}

void main() {
  final server = Server(
    id: 1,
    name: 'Home NAS',
    baseUrl: 'https://demo.zdir.pro',
    createdAt: DateTime(2026),
  );

  final tracks = [
    FileEntry(
      name: 'track-1.mp3',
      path: 'music/track-1.mp3',
      isDir: false,
      size: 1024,
      modifiedAt: DateTime(2026),
      modifiedAtRaw: '2026-01-01T00:00:00Z',
    ),
    FileEntry(
      name: 'track-2.mp3',
      path: 'music/track-2.mp3',
      isDir: false,
      size: 2048,
      modifiedAt: DateTime(2026),
      modifiedAtRaw: '2026-01-01T00:00:00Z',
    ),
    FileEntry(
      name: 'concert.flac',
      path: 'music/concert.flac',
      isDir: false,
      size: PreviewRepository.maxAudioCacheBytes + 1,
      modifiedAt: DateTime(2026),
      modifiedAtRaw: '2026-01-01T00:00:00Z',
    ),
  ];

  test(
      'AudioSessionController prefers cached local file, preloads adjacent tracks up to 50 MiB, and supports skip/close',
      () async {
    SharedPreferences.setMockInitialValues({
      'pref_audio_speed': 1.25,
      'pref_audio_volume': 35.0,
    });
    final prefs = await SharedPreferences.getInstance();
    final fakeHandler = _FakeAudioHandler();
    final fakeRepo = _FakePreviewRepository(
      cachedByPath: {
        'music/track-2.mp3': File('/tmp/fake_cached_track_2.mp3'),
      },
    );
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authControllerProvider.overrideWith(
          () => _FixedAuthController(
            AuthState(
              status: AuthStatus.authenticated,
              server: server,
              user: const AuthUser(
                username: 'admin',
                role: UserRole.admin,
                storageId: 0,
              ),
            ),
          ),
        ),
        audioPlayerServiceProvider.overrideWithValue(
          _FakeAudioPlayerService(fakeHandler),
        ),
        previewRepositoryProvider.overrideWithValue(fakeRepo),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(audioSessionControllerProvider.notifier);

    // Track 1 (not cached, <= 50 MiB): streams remote URL, triggers background
    // cache for itself and preloads the adjacent track 2.
    await notifier.openSession(
      server: server,
      storageId: 1,
      tracks: tracks,
      initialIndex: 0,
    );
    expect(container.read(audioSessionControllerProvider).hasActiveSession, isTrue);
    // Remembered audio volume & speed are restored and applied before loading.
    expect(fakeHandler.lastVolume, 35.0);
    expect(fakeHandler.lastSpeed, 1.25);
    expect(fakeHandler.loadedTrackIds, ['1:1:music/track-1.mp3']);
    expect(fakeHandler.loadedLocalPaths.last, isNull);
    expect(fakeRepo.resolvedRemotePaths, ['music/track-1.mp3']);
    expect(
      fakeRepo.backgroundCachedPaths.toSet(),
      {'music/track-1.mp3', 'music/track-2.mp3'},
    );

    // Re-opening the same track seamlessly attaches without reloading.
    await notifier.openSession(
      server: server,
      storageId: 1,
      tracks: tracks,
      initialIndex: 0,
    );
    expect(fakeHandler.loadedTrackIds, ['1:1:music/track-1.mp3']);

    // Track 2 (already cached on disk): plays localFilePath directly without remote URL.
    fakeHandler.onTrackCompleted?.call();
    await Future<void>.delayed(Duration.zero);
    expect(container.read(audioSessionControllerProvider).currentIndex, 1);
    expect(fakeHandler.loadedLocalPaths.last, '/tmp/fake_cached_track_2.mp3');
    expect(fakeHandler.loadedUrls.last, isNull);
    expect(fakeRepo.resolvedRemotePaths, ['music/track-1.mp3']);

    // Track 3 (> 50 MiB): streams online without local disk caching, while
    // the adjacent shorter track 2 is preloaded for backward skipping.
    await notifier.skipNext();
    expect(
      fakeRepo.resolvedRemotePaths,
      ['music/track-1.mp3', 'music/concert.flac'],
    );
    expect(
      fakeRepo.backgroundCachedPaths,
      isNot(contains('music/concert.flac')),
    );
    expect(fakeRepo.backgroundCachedPaths, contains('music/track-2.mp3'));

    // Speed, volume & loop controls forward cleanly and persist preferences.
    await notifier.setSpeed(1.5);
    expect(fakeHandler.lastSpeed, 1.5);
    await notifier.setVolume(40);
    expect(fakeHandler.lastVolume, 40);
    await notifier.toggleLoop();
    expect(fakeHandler.lastLoopOne, isTrue);
    await Future<void>.delayed(Duration.zero);
    final prefsService = PreferencesService(prefs);
    expect(prefsService.getAudioPlaybackSpeed(), 1.5);
    expect(prefsService.getAudioVolume(), 40);

    // Closing the session stops playback and hides the mini player.
    await notifier.closeSession();
    expect(fakeHandler.stopCalls, 1);
    expect(
      container.read(audioSessionControllerProvider).hasActiveSession,
      isFalse,
    );
  });

  test('PreviewRepository trims oldest cached files when exceeding quota',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('zdir5_preview_lru_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final cacheDir = Directory(p.join(tempDir.path, 'zdir5_preview_cache', 's_1'));
    await cacheDir.create(recursive: true);

    final oldFile = File(p.join(cacheDir.path, 'old.mp3'));
    final midFile = File(p.join(cacheDir.path, 'mid.mp3'));
    final newFile = File(p.join(cacheDir.path, 'new.mp3'));
    await oldFile.writeAsBytes(List<int>.filled(60, 1));
    await oldFile.setLastModified(DateTime(2026, 1, 1));
    await midFile.writeAsBytes(List<int>.filled(60, 2));
    await midFile.setLastModified(DateTime(2026, 1, 2));
    await newFile.writeAsBytes(List<int>.filled(60, 3));
    await newFile.setLastModified(DateTime(2026, 1, 3));

    final repo = PreviewRepository(
      clientFactory: ZdirApiClientFactory(
        SecureStorageService(_EmptySecureStore()),
      ),
      secureStorage: SecureStorageService(_EmptySecureStore()),
      tempDirProvider: () async => tempDir,
      maxPreviewCacheBytes: 120,
    );

    await repo.trimPreviewCache(protectedPath: newFile.path);

    expect(await oldFile.exists(), isFalse);
    expect(await midFile.exists(), isTrue);
    expect(await newFile.exists(), isTrue);
    expect(await repo.calculateTempCacheBytes(), 120);
  });
}
