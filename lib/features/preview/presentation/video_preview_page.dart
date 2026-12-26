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

  bool _resolving = true;
  bool _hasMediaLoaded = false;
  bool _audioDeviceUnavailable = false;
  double _speed = 1.0;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _videoController = VideoController(_player);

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

    _openStream();
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    _playingSub?.cancel();
    _durationSub?.cancel();
    _widthSub?.cancel();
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

  Future<void> _cycleSpeed() async {
    final idx = _speeds.indexOf(_speed);
    final next = _speeds[(idx + 1) % _speeds.length];
    setState(() => _speed = next);
    await _player.setRate(next);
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
        actions: [
          TextButton(
            onPressed: _cycleSpeed,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
              ),
              child: Text(
                '${_speed}x',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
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
                        child: Video(
                          controller: _videoController,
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
