import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../data/audio_player_service.dart';

/// Native Cloud Air audio player with background playback, lock-screen media
/// controls, sibling-track playlist switching, speed control, and loop toggle.
class AudioPreviewPage extends ConsumerStatefulWidget {
  const AudioPreviewPage({
    super.key,
    required this.server,
    required this.storageId,
    required this.tracks,
    required this.initialIndex,
  });

  final Server server;
  final int storageId;
  final List<FileEntry> tracks;
  final int initialIndex;

  @override
  ConsumerState<AudioPreviewPage> createState() => _AudioPreviewPageState();
}

class _AudioPreviewPageState extends ConsumerState<AudioPreviewPage> {
  static const List<double> _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  ZdirAudioHandler? _handler;
  late int _currentIndex;
  int _loadRequestId = 0;
  bool _loading = true;
  bool _loopOne = false;
  double _speed = 1.0;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.tracks.length - 1);
    _initAndPlay(_currentIndex);
  }

  @override
  void dispose() {
    _loadRequestId++;
    _handler?.onTrackCompleted = null;
    super.dispose();
  }

  Future<void> _initAndPlay(int index) async {
    final requestId = ++_loadRequestId;
    setState(() {
      _currentIndex = index;
      _loading = true;
      _errorMessage = null;
    });

    try {
      final handler =
          await ref.read(audioPlayerServiceProvider).ensureHandler();
      if (!mounted || requestId != _loadRequestId) return;

      handler.onTrackCompleted = () {
        if (!mounted || _loopOne) return;
        if (_currentIndex < widget.tracks.length - 1) {
          _initAndPlay(_currentIndex + 1);
        }
      };

      final track = widget.tracks[index];
      final source = await ref.read(previewRepositoryProvider).resolveMediaSource(
            server: widget.server,
            storageId: widget.storageId,
            entry: track,
          );
      if (!mounted || requestId != _loadRequestId) return;
      setState(() => _handler = handler);

      await handler.loadTrack(
        id: '${widget.server.id}:${widget.storageId}:${track.path}',
        title: track.name,
        album: widget.server.name,
        url: source.url,
        headers: source.headers,
        speed: _speed,
        loopOne: _loopOne,
      );
      if (!mounted || requestId != _loadRequestId) return;
      setState(() => _loading = false);
    } on ApiException catch (err) {
      if (!mounted || requestId != _loadRequestId) return;
      final locale = Localizations.localeOf(context);
      setState(() {
        _loading = false;
        _errorMessage = BackendErrorMapper.translate(err.errorKey, locale);
      });
    } catch (_) {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _loading = false;
        _errorMessage = AppLocalizations.of(context).previewLoadFailed;
      });
    }
  }

  Future<void> _cycleSpeed() async {
    final idx = _speeds.indexOf(_speed);
    final next = _speeds[(idx + 1) % _speeds.length];
    setState(() => _speed = next);
    await _handler?.setPlaybackSpeed(next);
  }

  Future<void> _toggleLoop() async {
    final next = !_loopOne;
    setState(() => _loopOne = next);
    await _handler?.setLoopOne(next);
  }

  static String _formatClock(Duration d) {
    final totalSec = d.inSeconds;
    final hours = totalSec ~/ 3600;
    final mins = (totalSec % 3600) ~/ 60;
    final secs = totalSec % 60;
    String two(int n) => n < 10 ? '0$n' : '$n';
    return hours > 0
        ? '$hours:${two(mins)}:${two(secs)}'
        : '${two(mins)}:${two(secs)}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final track = widget.tracks[_currentIndex];
    final player = _handler?.player;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Text(l10n.previewAudioTitle),
        actions: [
          if (widget.tracks.length > 1)
            IconButton(
              tooltip: l10n.previewAudioPlaylist,
              onPressed: () => _showPlaylistSheet(context),
              icon: const Icon(LucideIcons.listMusic, size: 20),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: CloudAirCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Tinted music artwork emblem
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: const Color(0xFFC11574).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(32),
                      ),
                      child: const Icon(
                        LucideIcons.music,
                        size: 52,
                        color: Color(0xFFC11574),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      track.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${_currentIndex + 1} / ${widget.tracks.length} · ${Formatters.fileSize(track.size)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),

                    if (_errorMessage != null) ...[
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: tokens.danger),
                      ),
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: () => _initAndPlay(_currentIndex),
                        child: Text(l10n.retryAction),
                      ),
                    ] else if (_loading || player == null) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: CircularProgressIndicator(),
                      ),
                    ] else ...[
                      // Position & duration slider
                      StreamBuilder<Duration?>(
                        stream: player.durationStream,
                        initialData: player.duration,
                        builder: (context, durSnap) {
                          final total =
                              durSnap.data ?? player.duration ?? Duration.zero;
                          return StreamBuilder<Duration>(
                            stream: player.positionStream,
                            initialData: player.position,
                            builder: (context, posSnap) {
                              final pos = posSnap.data ?? Duration.zero;
                              final maxMs = total.inMilliseconds
                                  .clamp(1, 1 << 30)
                                  .toDouble();
                              final curMs = pos.inMilliseconds
                                  .clamp(0, total.inMilliseconds)
                                  .toDouble();

                              return Column(
                                children: [
                                  Slider(
                                    value: total.inMilliseconds > 0 ? curMs : 0,
                                    max: maxMs,
                                    activeColor: tokens.brand,
                                    onChanged: total.inMilliseconds > 0
                                        ? (val) => player.seek(
                                              Duration(
                                                milliseconds: val.round(),
                                              ),
                                            )
                                        : null,
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Text(
                                          _formatClock(pos),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: tokens.inkSecondary,
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          _formatClock(total),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: tokens.inkSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 16),

                      // Primary playback controls
                      StreamBuilder<PlayerState>(
                        stream: player.playerStateStream,
                        builder: (context, stateSnap) {
                          final playing = stateSnap.data?.playing ?? false;
                          final buffering = stateSnap.data?.processingState ==
                                  ProcessingState.buffering ||
                              stateSnap.data?.processingState ==
                                  ProcessingState.loading;

                          return Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                tooltip: l10n.previewAudioLoop,
                                onPressed: _toggleLoop,
                                icon: Icon(
                                  LucideIcons.repeat1,
                                  size: 20,
                                  color: _loopOne
                                      ? tokens.brand
                                      : tokens.inkSecondary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                onPressed: _currentIndex > 0
                                    ? () => _initAndPlay(_currentIndex - 1)
                                    : null,
                                icon: Icon(
                                  LucideIcons.skipBack,
                                  size: 24,
                                  color: _currentIndex > 0
                                      ? tokens.ink
                                      : tokens.inkTertiary,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Material(
                                color: tokens.brand,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () {
                                    if (playing) {
                                      _handler?.pause();
                                    } else {
                                      _handler?.play();
                                    }
                                  },
                                  child: SizedBox(
                                    width: 60,
                                    height: 60,
                                    child: buffering
                                        ? const Center(
                                            child: SizedBox(
                                              width: 24,
                                              height: 24,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                color: Colors.white,
                                              ),
                                            ),
                                          )
                                        : Icon(
                                            playing
                                                ? LucideIcons.pause
                                                : LucideIcons.play,
                                            size: 26,
                                            color: Colors.white,
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              IconButton(
                                onPressed:
                                    _currentIndex < widget.tracks.length - 1
                                        ? () => _initAndPlay(_currentIndex + 1)
                                        : null,
                                icon: Icon(
                                  LucideIcons.skipForward,
                                  size: 24,
                                  color: _currentIndex < widget.tracks.length - 1
                                      ? tokens.ink
                                      : tokens.inkTertiary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: _cycleSpeed,
                                child: Text(
                                  '${_speed}x',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.ink,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showPlaylistSheet(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) {
        final maxSheetHeight = MediaQuery.sizeOf(ctx).height * 0.65;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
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
                    '${l10n.previewAudioPlaylist} (${widget.tracks.length})',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: widget.tracks.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: tokens.hairline),
                      itemBuilder: (_, idx) {
                        final item = widget.tracks[idx];
                        final active = idx == _currentIndex;
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            active ? LucideIcons.volume2 : LucideIcons.music,
                            size: 18,
                            color: active ? tokens.brand : tokens.inkSecondary,
                          ),
                          title: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w500,
                              color: active ? tokens.brandText : tokens.ink,
                            ),
                          ),
                          subtitle: Text(
                            Formatters.fileSize(item.size),
                            style: TextStyle(
                              fontSize: 11,
                              color: tokens.inkSecondary,
                            ),
                          ),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            if (idx != _currentIndex) {
                              _initAndPlay(idx);
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
