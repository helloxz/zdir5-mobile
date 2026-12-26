import 'dart:async';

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
import 'audio_session_controller.dart';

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

  late final Player _player;
  late final VideoController _videoController;
  StreamSubscription<String>? _errorSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<int?>? _widthSub;
  StreamSubscription<double>? _volumeSub;

  bool _resolving = true;
  bool _hasMediaLoaded = false;
  bool _audioDeviceUnavailable = false;
  double _speed = 1.0;
  double _volume = 100.0;
  double _lastNonZeroVolume = 100.0;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _videoController = VideoController(_player);

    // Restore the user's last chosen playback speed and volume.
    final prefs = ref.read(preferencesServiceProvider);
    _speed = prefs.getVideoPlaybackSpeed();
    _volume = prefs.getVideoVolume();
    _lastNonZeroVolume = _volume > 0 ? _volume : 100.0;

    _errorSub = _player.stream.error.listen((msg) {
      if (!mounted || msg.isEmpty) return;
      if (_isNonFatalAudioWarning(msg)) {
        if (!_audioDeviceUnavailable) {
          setState(() => _audioDeviceUnavailable = true);
        }
        return;
      }
      // Do not tear down an actively rendering video on late transient warnings.
      if (_hasMediaLoaded) return;
      setState(() => _errorMessage = msg);
    });

    _playingSub = _player.stream.playing.listen((isPlaying) {
      if (!mounted || !isPlaying) return;
      _markMediaLoaded();
    });
    _durationSub = _player.stream.duration.listen((duration) {
      if (!mounted || duration <= Duration.zero) return;
      _markMediaLoaded();
    });
    _widthSub = _player.stream.width.listen((width) {
      if (!mounted || width == null || width <= 0) return;
      _markMediaLoaded();
    });
    _volumeSub = _player.stream.volume.listen((volume) {
      if (!mounted) return;
      final clamped = volume.clamp(0.0, 100.0).toDouble();
      if (clamped > 0) _lastNonZeroVolume = clamped;
      if ((clamped - _volume).abs() < 0.5) return;
      setState(() => _volume = clamped);
    });

    _openStream();
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    _playingSub?.cancel();
    _durationSub?.cancel();
    _widthSub?.cancel();
    _volumeSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  /// Identifies non-fatal libmpv audio-device initialization warnings that still
  /// allow video frames to decode and render normally.
  static bool _isNonFatalAudioWarning(String message) {
    final lower = message.toLowerCase();
    return lower.contains('could not open/initialize audio device') ||
        lower.contains('-> no sound') ||
        (lower.contains('audio device') && lower.contains('no sound'));
  }

  void _markMediaLoaded() {
    if (_hasMediaLoaded && _errorMessage == null) return;
    setState(() {
      _hasMediaLoaded = true;
      _errorMessage = null;
    });
  }

  Future<void> _openStream() async {
    setState(() {
      _resolving = true;
      _hasMediaLoaded = false;
      _audioDeviceUnavailable = false;
      _errorMessage = null;
    });

    try {
      // Pause background music so platform audio sessions do not collide.
      await ref.read(audioSessionControllerProvider.notifier).pauseIfPlaying();

      final source = await ref.read(previewRepositoryProvider).resolveMediaSource(
            server: widget.server,
            storageId: widget.storageId,
            entry: widget.entry,
          );
      if (!mounted) return;
      await _player.open(
        Media(source.url, httpHeaders: source.headers),
      );
      // Re-apply user-adjusted playback options after loading a new stream.
      await _player.setRate(_speed);
      await _player.setVolume(_volume);
      if (!mounted) return;
      setState(() => _resolving = false);
    } on ApiException catch (err) {
      if (!mounted) return;
      final locale = Localizations.localeOf(context);
      setState(() {
        _resolving = false;
        _errorMessage = BackendErrorMapper.translate(err.errorKey, locale);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _errorMessage = AppLocalizations.of(context).previewLoadFailed;
      });
    }
  }

  /// Opens a selector sheet so the user explicitly picks the playback speed.
  Future<void> _pickSpeed() async {
    final current = _speed;
    final chosen = await showModalBottomSheet<double>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (ctx) => _SpeedPickerSheet(
        speeds: _speeds,
        current: current,
      ),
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
              child: Padding(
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
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SliderTheme(
                      data: SliderTheme.of(ctx).copyWith(
                        trackHeight: 4,
                        activeTrackColor: tokens.brand,
                        inactiveTrackColor:
                            tokens.inkTertiary.withValues(alpha: 0.25),
                        thumbColor: tokens.brand,
                        overlayColor: tokens.brand.withValues(alpha: 0.12),
                        thumbShape:
                            const RoundSliderThumbShape(enabledThumbRadius: 8),
                        overlayShape:
                            const RoundSliderOverlayShape(overlayRadius: 18),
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
                        volume > 0 ? LucideIcons.volumeX : LucideIcons.volume2,
                        size: 18,
                      ),
                      label: Text(
                        volume > 0 ? l10n.previewMute : l10n.previewUnmute,
                      ),
                    ),
                  ],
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
  MaterialVideoControlsThemeData _buildControlsTheme({
    required MaterialVideoControlsThemeData base,
    required Color accent,
    required bool fullscreen,
  }) {
    return base.copyWith(
      bottomButtonBar: [
        const MaterialPositionIndicator(),
        const Spacer(),
        _VideoSpeedButton(
          player: _player,
          onPressed: _pickSpeed,
        ),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final isZh = Localizations.localeOf(context).languageCode.startsWith('zh');

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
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
            : _errorMessage != null && !_hasMediaLoaded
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
                          child: Video(
                            controller: _videoController,
                          ),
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
                                  Text(
                                    isZh
                                        ? '当前设备音频输出不可用，已静音播放'
                                        : 'Audio output unavailable, playing muted',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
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

/// Compact playback speed pill rendered inside the video control bar.
///
/// Listens to [Player.stream.rate] so its label stays correct in both the
/// inline player and the fullscreen route (which snapshots the controls theme).
class _VideoSpeedButton extends StatefulWidget {
  const _VideoSpeedButton({
    required this.player,
    required this.onPressed,
  });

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

/// Bottom-sheet selector that lets the user explicitly choose a playback speed.
class _SpeedPickerSheet extends StatelessWidget {
  const _SpeedPickerSheet({
    required this.speeds,
    required this.current,
  });

  final List<double> speeds;
  final double current;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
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
            Text(
              l10n.previewPlaybackSpeed,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
            const SizedBox(height: 12),
            for (final speed in speeds)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: speed == current
                      ? tokens.brandSoft
                      : tokens.surfaceVariant.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
                  child: InkWell(
                    borderRadius:
                        BorderRadius.circular(CloudAirTokens.radiusItem),
                    onTap: () => Navigator.of(context).pop(speed),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.gauge,
                            size: 18,
                            color: speed == current
                                ? tokens.brandText
                                : tokens.inkSecondary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${speed}x',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: speed == current
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: speed == current
                                    ? tokens.brandText
                                    : tokens.ink,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          if (speed == current)
                            Icon(
                              LucideIcons.check,
                              size: 18,
                              color: tokens.brand,
                            ),
                        ],
                      ),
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
