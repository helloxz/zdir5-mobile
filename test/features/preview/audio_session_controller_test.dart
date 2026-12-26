import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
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
  double lastSpeed = 1.0;
  bool lastLoopOne = false;
  int stopCalls = 0;

  @override
  Future<void> loadTrack({
    required String id,
    required String title,
    required String album,
    required String url,
    Map<String, String> headers = const {},
    double speed = 1.0,
    bool loopOne = false,
  }) async {
    loadedTrackIds.add(id);
    lastSpeed = speed;
    lastLoopOne = loopOne;
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    lastSpeed = speed;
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
  _FakePreviewRepository()
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
          secureStorage: SecureStorageService(_EmptySecureStore()),
        );

  @override
  Future<ResolvedMediaSource> resolveMediaSource({
    required Server server,
    required int storageId,
    required FileEntry entry,
  }) async {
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
  ];

  test('AudioSessionController preserves live track on re-entry and supports skip/close', () async {
    final fakeHandler = _FakeAudioHandler();
    final container = ProviderContainer(
      overrides: [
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
        previewRepositoryProvider.overrideWithValue(_FakePreviewRepository()),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(audioSessionControllerProvider.notifier);

    await notifier.openSession(
      server: server,
      storageId: 1,
      tracks: tracks,
      initialIndex: 0,
    );
    expect(container.read(audioSessionControllerProvider).hasActiveSession, isTrue);
    expect(fakeHandler.loadedTrackIds, ['1:1:music/track-1.mp3']);

    // Re-opening the same track should seamlessly attach without reloading.
    await notifier.openSession(
      server: server,
      storageId: 1,
      tracks: tracks,
      initialIndex: 0,
    );
    expect(fakeHandler.loadedTrackIds, ['1:1:music/track-1.mp3']);

    // Natural track completion advances to next track in background.
    fakeHandler.onTrackCompleted?.call();
    await Future<void>.delayed(Duration.zero);
    expect(container.read(audioSessionControllerProvider).currentIndex, 1);
    expect(fakeHandler.loadedTrackIds, [
      '1:1:music/track-1.mp3',
      '1:1:music/track-2.mp3',
    ]);

    // Speed & loop toggles forward cleanly to the handler.
    await notifier.cycleSpeed();
    await notifier.toggleLoop();
    expect(fakeHandler.lastSpeed, 1.25);
    expect(fakeHandler.lastLoopOne, isTrue);

    // Closing the session stops playback and hides the mini player.
    await notifier.closeSession();
    expect(fakeHandler.stopCalls, 1);
    expect(
      container.read(audioSessionControllerProvider).hasActiveSession,
      isFalse,
    );
  });
}
