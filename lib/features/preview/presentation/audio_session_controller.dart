import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../shared/models/file_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/audio_player_service.dart';

/// Immutable global state for the active background-capable audio session.
@immutable
class AudioSessionState {
  const AudioSessionState({
    this.server,
    this.storageId,
    this.tracks = const [],
    this.currentIndex = 0,
    this.handler,
    this.loading = false,
    this.loopOne = false,
    this.speed = 1.0,
    this.volume = 100.0,
    this.errorKey,
  });

  final Server? server;
  final int? storageId;
  final List<FileEntry> tracks;
  final int currentIndex;
  final ZdirAudioHandler? handler;
  final bool loading;
  final bool loopOne;
  final double speed;

  /// App-level playback volume (`0`–`100`) remembered across sessions.
  final double volume;

  /// Backend or synthetic error key (`'ui.preview.load_failed'`) when track
  /// resolution or playback setup fails.
  final String? errorKey;

  /// Whether an active audio session is loaded and should be represented by
  /// the global floating mini player.
  bool get hasActiveSession =>
      server != null && storageId != null && tracks.isNotEmpty;

  /// Currently selected audio track in [tracks], if any.
  FileEntry? get currentTrack =>
      (currentIndex >= 0 && currentIndex < tracks.length)
          ? tracks[currentIndex]
          : null;

  bool get hasPrevious => currentIndex > 0;
  bool get hasNext => currentIndex < tracks.length - 1;

  AudioSessionState copyWith({
    Server? server,
    bool clearServer = false,
    int? storageId,
    bool clearStorageId = false,
    List<FileEntry>? tracks,
    int? currentIndex,
    ZdirAudioHandler? handler,
    bool clearHandler = false,
    bool? loading,
    bool? loopOne,
    double? speed,
    double? volume,
    String? errorKey,
    bool clearError = false,
  }) {
    return AudioSessionState(
      server: clearServer ? null : (server ?? this.server),
      storageId: clearStorageId ? null : (storageId ?? this.storageId),
      tracks: tracks ?? this.tracks,
      currentIndex: currentIndex ?? this.currentIndex,
      handler: clearHandler ? null : (handler ?? this.handler),
      loading: loading ?? this.loading,
      loopOne: loopOne ?? this.loopOne,
      speed: speed ?? this.speed,
      volume: volume ?? this.volume,
      errorKey: clearError ? null : (errorKey ?? this.errorKey),
    );
  }
}

/// Manages the application-wide audio playback session so background playback,
/// auto-advance, lock-screen skip controls, the full-screen player, and the
/// floating mini player stay strictly synchronized.
class AudioSessionController extends Notifier<AudioSessionState> {
  static const List<double> supportedSpeeds = [
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
  ];

  int _loadRequestId = 0;
  bool _closing = false;

  @override
  AudioSessionState build() {
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      final serverChanged = previous?.server?.id != next.server?.id;
      if (!next.isAuthenticated || serverChanged) {
        unawaited(closeSession());
      }
    });
    return _idleState();
  }

  /// Returns an inactive session state pre-populated with the user's persisted
  /// playback speed and app-level volume preferences.
  AudioSessionState _idleState() {
    final prefs = ref.read(preferencesServiceProvider);
    return AudioSessionState(
      speed: prefs.getAudioPlaybackSpeed(),
      volume: prefs.getAudioVolume(),
    );
  }

  /// Opens or seamlessly attaches to an audio playback session.
  ///
  /// When the requested track matches the currently active track (and has no
  /// load error), playback continues uninterrupted at its live position.
  Future<void> openSession({
    required Server server,
    required int storageId,
    required List<FileEntry> tracks,
    required int initialIndex,
  }) async {
    if (tracks.isEmpty) return;
    final clampedIdx = initialIndex.clamp(0, tracks.length - 1);
    final requested = tracks[clampedIdx];

    final isSameTrack = state.hasActiveSession &&
        state.server?.id == server.id &&
        state.storageId == storageId &&
        state.currentTrack?.path == requested.path &&
        state.errorKey == null;

    if (isSameTrack) {
      // Refresh track list metadata without interrupting live playback.
      state = state.copyWith(
        tracks: tracks,
        currentIndex: clampedIdx,
      );
      _preloadAdjacentTracks(
        server: server,
        storageId: storageId,
        index: clampedIdx,
        tracks: tracks,
      );
      return;
    }

    state = state.copyWith(
      server: server,
      storageId: storageId,
      tracks: tracks,
      currentIndex: clampedIdx,
      loading: true,
      clearError: true,
    );
    await _loadAndPlay(clampedIdx);
  }

  /// Switches playback to [index] within the active playlist.
  Future<void> selectTrack(int index) async {
    if (!state.hasActiveSession) return;
    if (index < 0 || index >= state.tracks.length) return;
    await _loadAndPlay(index);
  }

  /// Retries loading the current track after an error.
  Future<void> retryCurrent() async {
    if (!state.hasActiveSession) return;
    await _loadAndPlay(state.currentIndex);
  }

  /// Advances to the next track in the active playlist if available.
  Future<void> skipNext() async {
    if (state.hasNext) {
      await _loadAndPlay(state.currentIndex + 1);
    }
  }

  /// Returns to the previous track in the active playlist if available.
  Future<void> skipPrevious() async {
    if (state.hasPrevious) {
      await _loadAndPlay(state.currentIndex - 1);
    }
  }

  /// Toggles play/pause on the active audio handler, restarting from zero if
  /// the current track has already completed.
  Future<void> togglePlayPause() async {
    final handler = state.handler;
    if (handler == null || state.loading) return;
    final player = handler.player;
    if (player.playing) {
      await handler.pause();
    } else {
      if (player.processingState == ProcessingState.completed) {
        await handler.seek(Duration.zero);
      }
      await handler.play();
    }
  }

  /// Pauses background audio if currently playing (e.g. before launching
  /// video playback so platform audio sessions do not collide).
  Future<void> pauseIfPlaying() async {
    final handler = state.handler;
    if (handler != null && handler.player.playing) {
      await handler.pause();
    }
  }

  /// Applies, remembers, and forwards the selected playback speed multiplier.
  Future<void> setSpeed(double speed) async {
    if (!supportedSpeeds.contains(speed)) return;
    state = state.copyWith(speed: speed);
    unawaited(ref.read(preferencesServiceProvider).setAudioPlaybackSpeed(speed));
    await state.handler?.setPlaybackSpeed(speed);
  }

  /// Applies, remembers, and forwards the app-level playback volume
  /// (`0`–`100`) without changing the device's system volume.
  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 100.0).toDouble();
    state = state.copyWith(volume: clamped);
    unawaited(ref.read(preferencesServiceProvider).setAudioVolume(clamped));
    await state.handler?.setVolume(clamped);
  }

  /// Toggles single-track repeat mode.
  Future<void> toggleLoop() async {
    final next = !state.loopOne;
    state = state.copyWith(loopOne: next);
    await state.handler?.setLoopOne(next);
  }

  /// Stops playback, clears lock-screen media controls, and dismisses the
  /// active audio session and floating mini player.
  Future<void> closeSession() async {
    _loadRequestId++;
    final handler = state.handler;
    if (handler != null) {
      handler.onTrackCompleted = null;
      handler.onSkipToNext = null;
      handler.onSkipToPrevious = null;
      handler.onStopped = null;
    }

    state = _idleState();

    if (handler != null && !_closing) {
      _closing = true;
      try {
        await handler.stop();
      } catch (_) {
        // Ignore platform player teardown errors during dismissal.
      } finally {
        _closing = false;
      }
    }
  }

  Future<void> _loadAndPlay(int index) async {
    final server = state.server;
    final storageId = state.storageId;
    if (server == null ||
        storageId == null ||
        index < 0 ||
        index >= state.tracks.length) {
      return;
    }

    final requestId = ++_loadRequestId;
    state = state.copyWith(
      currentIndex: index,
      loading: true,
      clearError: true,
    );

    try {
      final handler =
          await ref.read(audioPlayerServiceProvider).ensureHandler();
      if (requestId != _loadRequestId) return;

      _bindHandlerCallbacks(handler);
      await handler.setVolume(state.volume);
      if (requestId != _loadRequestId) return;

      final track = state.tracks[index];
      final previewRepo = ref.read(previewRepositoryProvider);
      final cachedFile = await previewRepo.findCachedTempFile(
        serverId: server.id,
        storageId: storageId,
        entry: track,
      );
      if (requestId != _loadRequestId) return;

      if (cachedFile != null) {
        state = state.copyWith(handler: handler);
        await handler.loadTrack(
          id: '${server.id}:$storageId:${track.path}',
          title: track.name,
          album: server.name,
          localFilePath: cachedFile.path,
          speed: state.speed,
          loopOne: state.loopOne,
        );
      } else {
        final source = await previewRepo.resolveMediaSource(
          server: server,
          storageId: storageId,
          entry: track,
        );
        if (requestId != _loadRequestId) return;
        state = state.copyWith(handler: handler);

        await handler.loadTrack(
          id: '${server.id}:$storageId:${track.path}',
          title: track.name,
          album: server.name,
          url: source.url,
          headers: source.headers,
          speed: state.speed,
          loopOne: state.loopOne,
        );

        // Cache eligible tracks (<= 50 MiB) silently in the background so
        // subsequent plays start instantaneously from local disk.
        unawaited(
          previewRepo.cacheAudioInBackground(
            server: server,
            storageId: storageId,
            entry: track,
          ),
        );
      }
      if (requestId != _loadRequestId) return;
      state = state.copyWith(loading: false);
      _preloadAdjacentTracks(
        server: server,
        storageId: storageId,
        index: index,
        tracks: state.tracks,
      );
    } on ApiException catch (err) {
      if (requestId != _loadRequestId) return;
      state = state.copyWith(
        loading: false,
        errorKey: err.errorKey,
      );
    } catch (_) {
      if (requestId != _loadRequestId) return;
      state = state.copyWith(
        loading: false,
        errorKey: 'ui.preview.load_failed',
      );
    }
  }

  /// Silently pre-downloads the previous and next tracks into the shared
  /// preview cache (eligible files up to 50 MiB) so manual skips and
  /// auto-advance can start immediately from local disk.
  void _preloadAdjacentTracks({
    required Server server,
    required int storageId,
    required int index,
    required List<FileEntry> tracks,
  }) {
    final previewRepo = ref.read(previewRepositoryProvider);
    for (final neighbor in [index - 1, index + 1]) {
      if (neighbor < 0 || neighbor >= tracks.length) continue;
      unawaited(
        previewRepo.cacheAudioInBackground(
          server: server,
          storageId: storageId,
          entry: tracks[neighbor],
        ),
      );
    }
  }

  void _bindHandlerCallbacks(ZdirAudioHandler handler) {
    handler.onTrackCompleted = () {
      if (!state.hasActiveSession || state.loopOne) return;
      if (state.hasNext) {
        unawaited(skipNext());
      }
    };
    handler.onSkipToNext = () {
      if (state.hasActiveSession && state.hasNext) {
        unawaited(skipNext());
      }
    };
    handler.onSkipToPrevious = () {
      if (state.hasActiveSession && state.hasPrevious) {
        unawaited(skipPrevious());
      }
    };
    handler.onStopped = () {
      if (_closing || !state.hasActiveSession) return;
      _loadRequestId++;
      state = _idleState();
    };
  }
}

/// Global Riverpod provider exposing [AudioSessionController].
final audioSessionControllerProvider =
    NotifierProvider<AudioSessionController, AudioSessionState>(
  AudioSessionController.new,
);
