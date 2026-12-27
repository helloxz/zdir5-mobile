import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// Background-capable audio handler wrapping `just_audio` and bridging system
/// lock-screen and notification media controls via `audio_service`.
class ZdirAudioHandler extends BaseAudioHandler with SeekHandler {
  ZdirAudioHandler() {
    _player.playbackEventStream.listen(_broadcastState);
    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        onTrackCompleted?.call();
      }
    });
  }

  final AudioPlayer _player = AudioPlayer();

  /// Optional callbacks invoked for track completion and system media controls.
  void Function()? onTrackCompleted;
  void Function()? onSkipToNext;
  void Function()? onSkipToPrevious;
  void Function()? onStopped;

  AudioPlayer get player => _player;

  /// Loads a remote audio stream (or local cached file when [localFilePath] is
  /// provided) with metadata for system lock-screen display and starts playback
  /// immediately without awaiting track completion.
  ///
  /// Note: `just_audio`'s `AudioPlayer.play()` Future resolves only when the
  /// track completes, pauses, or stops, so playback is triggered via
  /// [unawaited] once the audio source is ready.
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
    assert(
      (localFilePath != null && localFilePath.isNotEmpty) ||
          (url != null && url.isNotEmpty),
      'Either localFilePath or url must be provided to loadTrack.',
    );
    mediaItem.add(
      MediaItem(
        id: id,
        title: title,
        album: album,
      ),
    );
    final AudioSource source = (localFilePath != null && localFilePath.isNotEmpty)
        ? AudioSource.file(localFilePath)
        : AudioSource.uri(
            Uri.parse(url!),
            headers: headers.isEmpty ? null : headers,
          );
    final duration = await _player.setAudioSource(source);
    if (duration != null) {
      mediaItem.add(
        MediaItem(
          id: id,
          title: title,
          album: album,
          duration: duration,
        ),
      );
    }
    await _player.setSpeed(speed);
    await _player.setLoopMode(loopOne ? LoopMode.one : LoopMode.off);
    unawaited(_player.play());
  }

  @override
  Future<void> play() async {
    unawaited(_player.play());
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    onSkipToNext?.call();
  }

  @override
  Future<void> skipToPrevious() async {
    onSkipToPrevious?.call();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    mediaItem.add(null);
    await super.stop();
    onStopped?.call();
  }

  /// Sets playback speed multiplier (`0.75` – `2.0`).
  Future<void> setPlaybackSpeed(double speed) => _player.setSpeed(speed);

  /// Sets the app-level playback volume (`0`–`100`) without changing the
  /// device's system volume.
  Future<void> setVolume(double volume) =>
      _player.setVolume((volume / 100).clamp(0.0, 1.0).toDouble());

  /// Configures single-track looping.
  Future<void> setLoopOne(bool loopOne) =>
      _player.setLoopMode(loopOne ? LoopMode.one : LoopMode.off);

  void _broadcastState(PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[_player.processingState]!,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
      ),
    );
  }
}

/// Lazily initializes the global [ZdirAudioHandler] via `audio_service` with a
/// graceful direct fallback if platform media service binding is unavailable.
class AudioPlayerService {
  ZdirAudioHandler? _handler;
  Future<ZdirAudioHandler>? _initializing;

  /// Returns the shared [ZdirAudioHandler], initializing it once on demand.
  Future<ZdirAudioHandler> ensureHandler() {
    if (_handler != null) return Future.value(_handler!);
    _initializing ??= _init();
    return _initializing!;
  }

  Future<ZdirAudioHandler> _init() async {
    try {
      final handler = await AudioService.init(
        builder: ZdirAudioHandler.new,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'pro.zdir.mobile.audio',
          androidNotificationChannelName: 'Zdir5 Audio Playback',
          androidNotificationOngoing: true,
        ),
      );
      _handler = handler;
      return handler;
    } catch (_) {
      final fallback = ZdirAudioHandler();
      _handler = fallback;
      return fallback;
    }
  }
}
