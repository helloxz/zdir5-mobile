import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/utils/formatters.dart';
import '../domain/video_playback_error.dart';
import '../domain/video_playback_guard.dart';
import 'audio_session_controller.dart';
import 'widgets/playback_speed_sheet.dart';

/// Native streaming video player powered by `media_kit` (libmpv).
///
/// Obtains a 24-hour cookie-free temporary link via `/file-links` first to avoid
/// cookie compatibility pitfalls across iOS/Android hardware decoders. Pauses
/// any active background audio session before playback and treats non-fatal
/// audio-output warnings gracefully so video frames continue rendering.
class VideoPreviewPage extends ConsumerStatefulWidget {
  const VideoPreviewPage({
    super.key,
    required this.server,
    required this.storageId,
    required this.entry,
  });

  final Server server;
  final int storageId;
  final FileEntry entry;

  @override
  ConsumerState<VideoPreviewPage> createState() => _VideoPreviewPageState();
}

class _VideoPreviewPageState extends ConsumerState<VideoPreviewPage> {
  static const List<double> _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  /// Grace period before surfacing a libmpv error so a transient error that
  /// media_kit recovers from (or undecodable audio beside a valid video track)
  /// does not replace a video that is still about to render its first frame.
  static const Duration _fatalErrorGrace = Duration(milliseconds: 1200);

  late final Player _player;
  late final VideoController _videoController;
  late final VideoLoadWatchdog _loadWatchdog;
  StreamSubscription<PlayerLog>? _logSub;
  StreamSubscription<String>? _errorSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<int?>? _widthSub;
  StreamSubscription<double>? _volumeSub;
  StreamSubscription<bool>? _bufferingSub;
  StreamSubscription<Duration>? _bufferSub;
  StreamSubscription<double>? _bufferingPercentageSub;
  StreamSubscription<Duration>? _positionSub;

  bool _resolving = true;
  bool _isReady = false;
  bool _firstFrameSignal = false;
  bool _showSlowHint = false;
  bool _timedOut = false;
  bool _audioDeviceUnavailable = false;
  bool _audioDecodeFailed = false;
  double _speed = 1.0;
  double _volume = 100.0;
  double _lastNonZeroVolume = 100.0;
  String? _errorMessage;
  String? _pendingFatalMessage;
  Timer? _fatalErrorTimer;
  Duration? _lastBuffer;
  Duration? _lastPosition;
  double? _lastBufferingPercentage;

  /// Error texts already classified as non-fatal audio/subtitle log messages,
  /// so the duplicate `stream.error` notification is ignored as well.
  final Set<String> _ignoredErrorTexts = <String>{};

  @override
  void initState() {
    super.initState();
    _player = Player();
    _videoController = VideoController(_player);
    _loadWatchdog = VideoLoadWatchdog(
      onSlowLoading: _handleSlowLoading,
      onInactivityTimeout: _handleInactivityTimeout,
    );

    // Restore the user's last chosen playback speed and volume.
    final prefs = ref.read(preferencesServiceProvider);
    _speed = prefs.getVideoPlaybackSpeed();
    _volume = prefs.getVideoVolume();
    _lastNonZeroVolume = _volume > 0 ? _volume : 100.0;

    // Register log before error because media_kit emits both streams for the
    // same libmpv error; the log carries the channel prefix (audio vs video).
    _logSub = _player.stream.log.listen(_onLog);
    _errorSub = _player.stream.error.listen(_onErrorMessage);

    _playingSub = _player.stream.playing.listen((_) => _noteProgress());
    _durationSub = _player.stream.duration.listen((_) => _noteProgress());
    _widthSub = _player.stream.width.listen((_) {
      _noteProgress();
      _maybeMarkReady();
    });
    _bufferingSub = _player.stream.buffering.listen((_) {
      _noteProgress();
      _maybeMarkReady();
    });
    _bufferSub = _player.stream.buffer.listen((buffer) {
      if (buffer == _lastBuffer) return;
      _lastBuffer = buffer;
      _noteProgress();
    });
    _bufferingPercentageSub = _player.stream.bufferingPercentage.listen((
      percentage,
    ) {
      final previous = _lastBufferingPercentage;
      if (previous != null && (percentage - previous).abs() < 0.5) return;
      _lastBufferingPercentage = percentage;
      _noteProgress();
    });
    _positionSub = _player.stream.position.listen((position) {
      if (position == _lastPosition) return;
      _lastPosition = position;
      _noteProgress();
      _maybeMarkReady();
    });
    _volumeSub = _player.stream.volume.listen((volume) {
      if (!mounted) return;
      final clamped = volume.clamp(0.0, 100.0).toDouble();
      if (clamped > 0) _lastNonZeroVolume = clamped;
      if ((clamped - _volume).abs() < 0.5) return;
      setState(() => _volume = clamped);
    });

    // `waitUntilFirstFrameRendered` completes when the platform video output
    // has decoded/configured its first frame; unlike `playing` or `duration`
    // (emitted before decoding starts) it is a meaningful readiness signal.
    unawaited(
      _videoController.waitUntilFirstFrameRendered.then((_) {
        if (!mounted) return;
        _firstFrameSignal = true;
        _noteProgress();
        _maybeMarkReady();
      }),
    );

    unawaited(_openStream());
  }

  @override
  void dispose() {
    _loadWatchdog.stop();
    _fatalErrorTimer?.cancel();
    _logSub?.cancel();
    _errorSub?.cancel();
    _playingSub?.cancel();
    _durationSub?.cancel();
    _widthSub?.cancel();
    _bufferingSub?.cancel();
    _bufferSub?.cancel();
    _bufferingPercentageSub?.cancel();
    _positionSub?.cancel();
    _volumeSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  /// Handles error/fatal libmpv logs. Audio/subtitle channel errors are
  /// non-fatal for video; everything else before readiness is a fatal
  /// candidate (with a short grace period for recovering decoders).
  void _onLog(PlayerLog log) {
    if (!mounted) return;
    final level = log.level.trim().toLowerCase();
    if (level != 'error' && level != 'fatal') return;
    final text = log.text.trim();
    if (text.isEmpty) return;
    final prefix = log.prefix.trim();

    if (VideoPlaybackErrorClassifier.isAudioLogPrefix(prefix)) {
      final decodeFailure =
          VideoPlaybackErrorClassifier.isAudioDecoderLogPrefix(prefix) &&
          !VideoPlaybackErrorClassifier.isNonFatalAudioWarning(text);
      _markAudioUnavailable(decodeFailure: decodeFailure);
    }

    if (VideoPlaybackErrorClassifier.isNonFatalLogPrefix(prefix) ||
        VideoPlaybackErrorClassifier.isNonFatalAudioWarning(text)) {
      _rememberIgnoredErrorText(text);
      if (_pendingFatalMessage == text) _cancelPendingFatalError();
      return;
    }

    if (!_loadWatchdog.isActive || _isReady || _errorMessage != null) return;
    _scheduleFatalError(text);
  }

  /// Handles errors emitted through media_kit's dedicated error stream,
  /// including errors that do not produce a log event with a prefix.
  void _onErrorMessage(String message) {
    if (!mounted) return;
    final text = message.trim();
    if (text.isEmpty) return;

    if (VideoPlaybackErrorClassifier.isNonFatalAudioWarning(text)) {
      _rememberIgnoredErrorText(text);
      _markAudioUnavailable(decodeFailure: false);
      return;
    }
    if (_ignoredErrorTexts.contains(text)) {
      if (_pendingFatalMessage == text) _cancelPendingFatalError();
      return;
    }
    if (!_loadWatchdog.isActive || _isReady || _errorMessage != null) return;
    _scheduleFatalError(text);
  }

  void _rememberIgnoredErrorText(String text) {
    _ignoredErrorTexts.add(text);
    while (_ignoredErrorTexts.length > 32) {
      _ignoredErrorTexts.remove(_ignoredErrorTexts.first);
    }
  }

  void _markAudioUnavailable({required bool decodeFailure}) {
    if (!mounted) return;
    if (_audioDeviceUnavailable && (!decodeFailure || _audioDecodeFailed)) {
      return;
    }
    setState(() {
      _audioDeviceUnavailable = true;
      if (decodeFailure) _audioDecodeFailed = true;
    });
  }

  void _scheduleFatalError(String message) {
    if (!mounted ||
        !_loadWatchdog.isActive ||
        _isReady ||
        _errorMessage != null) {
      return;
    }
    if (_pendingFatalMessage == message &&
        (_fatalErrorTimer?.isActive ?? false)) {
      return;
    }
    _pendingFatalMessage = message;
    _fatalErrorTimer?.cancel();
    _fatalErrorTimer = Timer(_fatalErrorGrace, () {
      _fatalErrorTimer = null;
      final pending = _pendingFatalMessage;
      _pendingFatalMessage = null;
      if (pending != null) _failLoad(pending);
    });
  }

  void _cancelPendingFatalError() {
    _fatalErrorTimer?.cancel();
    _fatalErrorTimer = null;
    _pendingFatalMessage = null;
  }

  void _failLoad(String rawMessage) {
    if (!mounted || _isReady) return;
    _loadWatchdog.stop();
    _cancelPendingFatalError();
    final l10n = AppLocalizations.of(context);
    final message =
        VideoPlaybackErrorClassifier.isUnsupportedMediaError(rawMessage)
        ? l10n.previewVideoUnsupportedCodec
        : l10n.previewLoadFailed;
    setState(() {
      _resolving = false;
      _showSlowHint = false;
      _timedOut = false;
      _errorMessage = message;
    });
    unawaited(_player.stop());
  }

  void _noteProgress() {
    if (!mounted || !_loadWatchdog.isActive) return;
    final resumed = _loadWatchdog.noteProgress();
    if (resumed) {
      setState(() {
        _timedOut = false;
        _showSlowHint = true;
      });
    }
  }

  void _handleSlowLoading() {
    if (!mounted || _isReady || _errorMessage != null || _timedOut) return;
    setState(() => _showSlowHint = true);
  }

  void _handleInactivityTimeout() {
    if (!mounted || _isReady || _errorMessage != null) return;
    setState(() {
      _timedOut = true;
      _showSlowHint = false;
    });
  }

  void _continueWaiting() {
    if (!mounted || !_timedOut) return;
    _loadWatchdog.continueWaiting();
    setState(() {
      _timedOut = false;
      _showSlowHint = true;
    });
  }

  /// Marks the media ready only after a video track has produced output AND
  /// playback is demonstrably advancing, never merely on `playing`/`duration`.
  void _maybeMarkReady() {
    if (!mounted || _isReady || _errorMessage != null) return;
    final state = _player.state;
    final hasVideo =
        _firstFrameSignal ||
        ((state.width ?? 0) > 0 && (state.height ?? 0) > 0);
    if (!hasVideo || state.buffering || state.position <= Duration.zero) {
      return;
    }
    _loadWatchdog.stop();
    _cancelPendingFatalError();
    setState(() {
      _isReady = true;
      _showSlowHint = false;
      _timedOut = false;
    });
  }

  Future<void> _openStream() async {
    _loadWatchdog.stop();
    _cancelPendingFatalError();
    _ignoredErrorTexts.clear();
    _lastBuffer = null;
    _lastPosition = null;
    _lastBufferingPercentage = null;
    setState(() {
      _resolving = true;
      _isReady = false;
      _firstFrameSignal = false;
      _showSlowHint = false;
      _timedOut = false;
      _audioDeviceUnavailable = false;
      _audioDecodeFailed = false;
      _errorMessage = null;
    });

    try {
      // Stop any previous attempt and pause background music so platform audio
      // sessions do not collide with the new stream.
      await _player.stop();
      await ref.read(audioSessionControllerProvider.notifier).pauseIfPlaying();

      final source = await ref
          .read(previewRepositoryProvider)
          .resolveMediaSource(
            server: widget.server,
            storageId: widget.storageId,
            entry: widget.entry,
          );
      if (!mounted) return;
      _loadWatchdog.start();
      await _player.open(Media(source.url, httpHeaders: source.headers));
      // Re-apply user-adjusted playback options after loading a new stream.
      await _player.setRate(_speed);
      await _player.setVolume(_volume);
      if (!mounted) return;
      setState(() => _resolving = false);
      _maybeMarkReady();
    } on ApiException catch (err) {
      if (!mounted) return;
      _loadWatchdog.stop();
      _cancelPendingFatalError();
      final locale = Localizations.localeOf(context);
      setState(() {
        _resolving = false;
        _showSlowHint = false;
        _timedOut = false;
        _errorMessage = BackendErrorMapper.translate(err.errorKey, locale);
      });
    } catch (_) {
      if (!mounted) return;
      _loadWatchdog.stop();
      _cancelPendingFatalError();
      setState(() {
        _resolving = false;
        _showSlowHint = false;
        _timedOut = false;
        _errorMessage = AppLocalizations.of(context).previewLoadFailed;
      });
    }
  }

  /// Opens a selector sheet so the user explicitly picks the playback speed.
  Future<void> _pickSpeed() async {
    final current = _speed;
    final chosen = await showPlaybackSpeedSheet(
      context: context,
      speeds: _speeds,
      current: current,
    );
    if (chosen == null || chosen == current || !mounted) return;
    setState(() => _speed = chosen);
    unawaited(
      ref.read(preferencesServiceProvider).setVideoPlaybackSpeed(chosen),
    );
    await _player.setRate(chosen);
  }

  /// Applies an app-level playback volume (`0`–`100`) without touching the
  /// device's system volume.
  Future<void> _setVolume(double value) async {
    final clamped = value.clamp(0.0, 100.0).toDouble();
    if (clamped > 0) _lastNonZeroVolume = clamped;
    if (mounted && (clamped - _volume).abs() >= 0.01) {
      setState(() => _volume = clamped);
    }
    unawaited(ref.read(preferencesServiceProvider).setVideoVolume(clamped));
    await _player.setVolume(clamped);
  }

  /// Opens the volume sheet with a live slider and mute/unmute toggle.
  Future<void> _showVolumeSheet() async {
    final enabled = !_audioDeviceUnavailable;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) {
        var volume = _volume;
        var lastNonZero = _lastNonZeroVolume;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final tokens = ctx.cloudAir;
            final l10n = AppLocalizations.of(ctx);

            Future<void> apply(double next) async {
              if (!enabled) return;
              if (next > 0) lastNonZero = next;
              setSheetState(() => volume = next);
              await _setVolume(next);
            }

            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: tokens.inkTertiary.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Icon(
                            volume <= 0
                                ? LucideIcons.volumeX
                                : LucideIcons.volume2,
                            size: 18,
                            color: tokens.inkSecondary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            l10n.previewVolume,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: tokens.ink,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${volume.round()}%',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: tokens.inkSecondary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SliderTheme(
                        data: SliderTheme.of(ctx).copyWith(
                          trackHeight: 4,
                          activeTrackColor: tokens.brand,
                          inactiveTrackColor: tokens.inkTertiary.withValues(
                            alpha: 0.25,
                          ),
                          thumbColor: tokens.brand,
                          overlayColor: tokens.brand.withValues(alpha: 0.12),
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 8,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 18,
                          ),
                        ),
                        child: Slider(
                          value: volume.clamp(0.0, 100.0).toDouble(),
                          min: 0,
                          max: 100,
                          onChanged: enabled ? (value) => apply(value) : null,
                        ),
                      ),
                      if (!enabled) ...[
                        Text(
                          l10n.previewVolumeUnavailable,
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 4),
                      FilledButton.tonalIcon(
                        onPressed: enabled
                            ? () => apply(
                                volume > 0
                                    ? 0
                                    : (lastNonZero > 0 ? lastNonZero : 100),
                              )
                            : null,
                        icon: Icon(
                          volume > 0
                              ? LucideIcons.volumeX
                              : LucideIcons.volume2,
                          size: 18,
                        ),
                        label: Text(
                          volume > 0 ? l10n.previewMute : l10n.previewUnmute,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Builds media_kit's Material controls theme so playback speed and volume
  /// live in the bottom control bar (available in portrait and fullscreen),
  /// with a thicker seek bar positioned above the action row.
  ///
  /// Seek gestures (horizontal swipe + double-tap ±10s) and long-press 2x
  /// speed-up are enabled explicitly for both themes, because media_kit only
  /// turns them on in its fullscreen preset by default. Raising
  /// `horizontalGestureSensitivity` to 4000 makes a full-width swipe cover
  /// roughly 10% of the video instead of the whole duration, which keeps long
  /// videos controllable.
  MaterialVideoControlsThemeData _buildControlsTheme({
    required MaterialVideoControlsThemeData base,
    required Color accent,
    required bool fullscreen,
  }) {
    return base.copyWith(
      seekGesture: true,
      seekOnDoubleTap: true,
      speedUpOnLongPress: true,
      horizontalGestureSensitivity: 4000,
      bottomButtonBar: [
        const MaterialPositionIndicator(),
        const Spacer(),
        _VideoSpeedButton(player: _player, onPressed: _pickSpeed),
        _VideoVolumeButton(
          player: _player,
          audioUnavailable: _audioDeviceUnavailable,
          onPressed: _showVolumeSheet,
        ),
        const MaterialFullscreenButton(),
      ],
      buttonBarHeight: 48,
      bottomButtonBarMargin: EdgeInsets.only(
        left: fullscreen ? 16 : 12,
        right: fullscreen ? 12 : 4,
        bottom: 8,
      ),
      seekBarMargin: EdgeInsets.only(
        left: fullscreen ? 20 : 16,
        right: fullscreen ? 20 : 16,
        bottom: 64,
      ),
      seekBarHeight: 5.0,
      seekBarThumbSize: 14.0,
      seekBarPositionColor: accent,
      seekBarThumbColor: accent,
      topButtonBar: fullscreen
          ? [
              Expanded(
                child: _FullscreenTopBar(
                  title: widget.entry.name,
                  subtitle: Formatters.fileSize(widget.entry.size),
                ),
              ),
            ]
          : base.topButtonBar,
      topButtonBarMargin: const EdgeInsets.symmetric(horizontal: 8),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              Formatters.fileSize(widget.entry.size),
              style: const TextStyle(color: Color(0xB8FFFFFF), fontSize: 12),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: _resolving
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            : _errorMessage != null && !_isReady
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.circleAlert,
                        size: 38,
                        color: tokens.danger,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: _openStream,
                        child: Text(l10n.retryAction),
                      ),
                    ],
                  ),
                ),
              )
            : Stack(
                children: [
                  Center(
                    child: MaterialVideoControlsTheme(
                      normal: _buildControlsTheme(
                        base: kDefaultMaterialVideoControlsThemeData,
                        accent: tokens.brand,
                        fullscreen: false,
                      ),
                      fullscreen: _buildControlsTheme(
                        base: kDefaultMaterialVideoControlsThemeDataFullscreen,
                        accent: tokens.brand,
                        fullscreen: true,
                      ),
                      child: Video(controller: _videoController),
                    ),
                  ),
                  if (!_isReady)
                    Positioned.fill(
                      child: _VideoLoadingOverlay(
                        timedOut: _timedOut,
                        showSlowHint: _showSlowHint,
                        onRetry: _openStream,
                        onContinueWaiting: _continueWaiting,
                      ),
                    ),
                  if (_audioDeviceUnavailable)
                    Positioned(
                      top: 12,
                      left: 16,
                      right: 16,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(
                              CloudAirTokens.radiusPill,
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.volumeOff,
                                size: 14,
                                color: Colors.white70,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  l10n.previewAudioUnavailable,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Full-bleed loading overlay shown until playback is confirmed ready.
///
/// After an inactivity timeout it presents retry and keep-waiting actions
/// without tearing down the player so slow remote streams can continue loading.
class _VideoLoadingOverlay extends StatelessWidget {
  const _VideoLoadingOverlay({
    required this.timedOut,
    required this.showSlowHint,
    required this.onRetry,
    required this.onContinueWaiting,
  });

  final bool timedOut;
  final bool showSlowHint;
  final VoidCallback onRetry;
  final VoidCallback onContinueWaiting;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: timedOut
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.circleAlert,
                      size: 36,
                      color: Colors.white70,
                    ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: Text(
                        l10n.previewVideoLoadTimeout,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton(
                          onPressed: onContinueWaiting,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(l10n.previewContinueWaiting),
                        ),
                        FilledButton(
                          onPressed: onRetry,
                          child: Text(l10n.retryAction),
                        ),
                      ],
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Colors.white),
                    if (showSlowHint) ...[
                      const SizedBox(height: 16),
                      Text(
                        l10n.previewVideoSlowLoading,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

/// Compact playback speed pill rendered inside the video control bar.
///
/// Listens to [Player.stream.rate] so its label stays correct in both the
/// inline player and the fullscreen route (which snapshots the controls theme).
class _VideoSpeedButton extends StatefulWidget {
  const _VideoSpeedButton({required this.player, required this.onPressed});

  final Player player;
  final VoidCallback onPressed;

  @override
  State<_VideoSpeedButton> createState() => _VideoSpeedButtonState();
}

class _VideoSpeedButtonState extends State<_VideoSpeedButton> {
  StreamSubscription<double>? _rateSub;
  double _rate = 1.0;

  @override
  void initState() {
    super.initState();
    _rate = widget.player.state.rate;
    _rateSub = widget.player.stream.rate.listen((rate) {
      if (!mounted || rate == _rate) return;
      setState(() => _rate = rate);
    });
  }

  @override
  void dispose() {
    _rateSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Tooltip(
      message: l10n.previewPlaybackSpeed,
      child: TextButton(
        onPressed: widget.onPressed,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(44, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
          ),
          child: Text(
            '${_rate}x',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

/// Volume icon rendered inside the video control bar.
///
/// Subscribes to [Player.stream.volume] directly so the icon updates while
/// fullscreen is active.
class _VideoVolumeButton extends StatefulWidget {
  const _VideoVolumeButton({
    required this.player,
    required this.audioUnavailable,
    required this.onPressed,
  });

  final Player player;
  final bool audioUnavailable;
  final VoidCallback onPressed;

  @override
  State<_VideoVolumeButton> createState() => _VideoVolumeButtonState();
}

class _VideoVolumeButtonState extends State<_VideoVolumeButton> {
  StreamSubscription<double>? _volumeSub;
  double _volume = 100.0;

  @override
  void initState() {
    super.initState();
    _volume = widget.player.state.volume.clamp(0.0, 100.0).toDouble();
    _volumeSub = widget.player.stream.volume.listen((volume) {
      if (!mounted) return;
      final clamped = volume.clamp(0.0, 100.0).toDouble();
      if ((clamped - _volume).abs() < 0.5) return;
      setState(() => _volume = clamped);
    });
  }

  @override
  void dispose() {
    _volumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final icon = _volume <= 0
        ? LucideIcons.volumeX
        : (_volume < 50 ? LucideIcons.volume1 : LucideIcons.volume2);
    return IconButton(
      onPressed: widget.onPressed,
      tooltip: l10n.previewVolume,
      padding: EdgeInsets.zero,
      iconSize: 24,
      color: widget.audioUnavailable ? Colors.white38 : Colors.white,
      icon: Icon(icon),
    );
  }
}

/// Top overlay bar shown in the fullscreen video route with a back button that
/// exits fullscreen back to the inline player plus the file title metadata.
class _FullscreenTopBar extends StatelessWidget {
  const _FullscreenTopBar({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => exitFullscreen(context),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          icon: const Icon(
            LucideIcons.arrowLeft,
            size: 22,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xB8FFFFFF), fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
