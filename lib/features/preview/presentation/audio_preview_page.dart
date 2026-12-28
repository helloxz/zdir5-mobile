import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/utils/formatters.dart';
import 'audio_session_controller.dart';
import 'widgets/audio_playlist_list.dart';
import 'widgets/playback_speed_sheet.dart';

/// Full-screen Cloud Air audio player backed by [audioSessionControllerProvider].
///
/// Supports seamless handoff to and from the floating mini player without
/// interrupting playback, buffered progress scrubbing, speed & repeat toggles,
/// and adaptive playlist presentation (bottom sheet on phones, docked side
/// queue on wide tablets).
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
  double? _scrubMs;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(audioSessionControllerProvider.notifier)
          .openSession(
            server: widget.server,
            storageId: widget.storageId,
            tracks: widget.tracks,
            initialIndex: widget.initialIndex,
          );
    });
  }

  /// Shows the app-level volume sheet (`0`–`100`) with a live slider and
  /// mute/unmute toggle. Changes are applied and persisted immediately.
  Future<void> _showVolumeSheet() async {
    final controller = ref.read(audioSessionControllerProvider.notifier);
    var volume = ref.read(audioSessionControllerProvider).volume;
    var lastNonZero = volume > 0 ? volume : 100.0;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final tokens = ctx.cloudAir;
            final l10n = AppLocalizations.of(ctx);

            Future<void> apply(double next) async {
              if (next > 0) lastNonZero = next;
              setSheetState(() => volume = next);
              await controller.setVolume(next);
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
                          onChanged: (value) => apply(value),
                        ),
                      ),
                      const SizedBox(height: 4),
                      FilledButton.tonalIcon(
                        onPressed: () => apply(
                          volume > 0
                              ? 0
                              : (lastNonZero > 0 ? lastNonZero : 100),
                        ),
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

  /// Opens the shared playback speed selector and applies the chosen rate.
  Future<void> _pickSpeed(double current) async {
    final chosen = await showPlaybackSpeedSheet(
      context: context,
      speeds: AudioSessionController.supportedSpeeds,
      current: current,
    );
    if (chosen == null || chosen == current) return;
    await ref.read(audioSessionControllerProvider.notifier).setSpeed(chosen);
  }

  /// Shows a short floating toast describing the new loop mode.
  void _showLoopFeedback(bool loopOne) {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          loopOne
              ? l10n.previewAudioLoopEnabled
              : l10n.previewAudioLoopDisabled,
          textAlign: TextAlign.center,
        ),
        duration: const Duration(milliseconds: 1400),
        behavior: SnackBarBehavior.floating,
        width: 220,
      ),
    );
  }

  static String _formatClock(Duration d) {
    final totalSec = d.inSeconds < 0 ? 0 : d.inSeconds;
    final hours = totalSec ~/ 3600;
    final mins = (totalSec % 3600) ~/ 60;
    final secs = totalSec % 60;
    String two(int n) => n < 10 ? '0$n' : '$n';
    return hours > 0
        ? '$hours:${two(mins)}:${two(secs)}'
        : '${two(mins)}:${two(secs)}';
  }

  static String _trackFormatMeta(FileEntry track) {
    final dot = track.name.lastIndexOf('.');
    final ext = (dot > 0 && dot < track.name.length - 1)
        ? track.name.substring(dot + 1).toUpperCase()
        : '';
    final sizeText = Formatters.fileSize(track.size);
    return ext.isNotEmpty ? '$ext · $sizeText' : sizeText;
  }

  String? _resolveErrorText(BuildContext context, String? errorKey) {
    if (errorKey == null) return null;
    if (errorKey == 'ui.preview.load_failed') {
      return AppLocalizations.of(context).previewLoadFailed;
    }
    return BackendErrorMapper.translate(
      errorKey,
      Localizations.localeOf(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(audioSessionControllerProvider);

    final tracks = session.hasActiveSession ? session.tracks : widget.tracks;
    final currentIndex =
        (session.hasActiveSession ? session.currentIndex : widget.initialIndex)
            .clamp(0, tracks.length - 1);
    final track = tracks[currentIndex];
    final player = session.handler?.player;
    final loading = session.loading || !session.hasActiveSession;
    final errorMessage = _resolveErrorText(context, session.errorKey);

    final viewportSize = MediaQuery.sizeOf(context);
    final showSideQueue =
        viewportSize.shortestSide >= AppConstants.phoneMaxWidth &&
        viewportSize.width >= AppConstants.tabletPortraitMaxWidth &&
        tracks.length > 1;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        centerTitle: true,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.previewAudioTitle,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
            if (tracks.length > 1)
              Text(
                '${currentIndex + 1} / ${tracks.length}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: tokens.inkSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.previewVolume,
            onPressed: _showVolumeSheet,
            icon: Icon(
              session.volume <= 0
                  ? LucideIcons.volumeX
                  : (session.volume < 50
                        ? LucideIcons.volume1
                        : LucideIcons.volume2),
              size: 20,
            ),
          ),
          if (tracks.length > 1 && !showSideQueue)
            IconButton(
              tooltip: l10n.previewAudioPlaylist,
              onPressed: () => _showPlaylistSheet(
                context: context,
                tracks: tracks,
                currentIndex: currentIndex,
              ),
              icon: const Icon(LucideIcons.listMusic, size: 20),
            ),
        ],
      ),
      body: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: _buildPlayerBody(
                context: context,
                session: session,
                track: track,
                player: player,
                loading: loading,
                errorMessage: errorMessage,
                hasPrev: currentIndex > 0,
                hasNext: currentIndex < tracks.length - 1,
              ),
            ),
            if (showSideQueue)
              Container(
                width: 320,
                decoration: BoxDecoration(
                  color: tokens.surface,
                  border: Border(left: BorderSide(color: tokens.hairline)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                      child: Text(
                        '${l10n.previewAudioPlaylist} (${tracks.length})',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: tokens.ink,
                        ),
                      ),
                    ),
                    Divider(height: 1, color: tokens.hairline),
                    Expanded(
                      child: AudioPlaylistList(
                        tracks: tracks,
                        currentIndex: currentIndex,
                        onTrackTap: (idx) {
                          if (idx != currentIndex) {
                            setState(() => _scrubMs = null);
                            ref
                                .read(audioSessionControllerProvider.notifier)
                                .selectTrack(idx);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerBody({
    required BuildContext context,
    required AudioSessionState session,
    required FileEntry track,
    required AudioPlayer? player,
    required bool loading,
    required String? errorMessage,
    required bool hasPrev,
    required bool hasNext,
  }) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark
        ? const Color(0xFFF670C7)
        : const Color(0xFFC11574);
    final controller = ref.read(audioSessionControllerProvider.notifier);

    return LayoutBuilder(
      builder: (context, constraints) {
        final artworkSize = (constraints.maxHeight * 0.34).clamp(148.0, 236.0);
        final artworkRadius = (artworkSize * 0.16).clamp(24.0, 38.0);

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 32).clamp(
                0.0,
                double.infinity,
              ),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: SizedBox(
                  width: double.infinity,
                  child: StreamBuilder<PlayerState>(
                    stream: player?.playerStateStream,
                    initialData: player?.playerState,
                    builder: (context, stateSnap) {
                      final playerState = stateSnap.data;
                      final playing =
                          !loading && (playerState?.playing ?? false);
                      final buffering =
                          loading ||
                          player == null ||
                          playerState?.processingState ==
                              ProcessingState.loading ||
                          playerState?.processingState ==
                              ProcessingState.buffering;

                      return Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Upper Hero Artwork with subtle play/pause breathing scale
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: AnimatedScale(
                                scale: playing ? 1.0 : 0.92,
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeOutCubic,
                                child: Container(
                                  width: artworkSize,
                                  height: artworkSize,
                                  decoration: BoxDecoration(
                                    color: tokens.surface,
                                    borderRadius: BorderRadius.circular(
                                      artworkRadius,
                                    ),
                                    border: Border.all(
                                      color: accentColor.withValues(
                                        alpha: isDark ? 0.22 : 0.14,
                                      ),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: accentColor.withValues(
                                          alpha: isDark ? 0.16 : 0.12,
                                        ),
                                        blurRadius: 36,
                                        offset: const Offset(0, 14),
                                      ),
                                      ...tokens.cardShadow,
                                    ],
                                  ),
                                  child: Container(
                                    margin: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: accentColor.withValues(
                                        alpha: isDark ? 0.16 : 0.10,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        (artworkRadius - 8).clamp(16.0, 30.0),
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      LucideIcons.music,
                                      size: artworkSize * 0.38,
                                      color: accentColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Track Metadata + Inline Error + Stable Full-Width Controls
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                track.name,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                  letterSpacing: -0.3,
                                  color: tokens.ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _trackFormatMeta(track),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: tokens.inkSecondary,
                                ),
                              ),

                              if (errorMessage != null) ...[
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.danger.withValues(
                                      alpha: 0.10,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      CloudAirTokens.radiusItem,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        LucideIcons.circleAlert,
                                        size: 18,
                                        color: tokens.danger,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          errorMessage,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: tokens.danger,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      TextButton(
                                        onPressed: controller.retryCurrent,
                                        child: Text(l10n.retryAction),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              const SizedBox(height: 24),
                              _buildProgressSlider(
                                context: context,
                                player: player,
                                disabled:
                                    loading ||
                                    errorMessage != null ||
                                    player == null,
                              ),
                              const SizedBox(height: 20),
                              _buildTransportControls(
                                context: context,
                                session: session,
                                playing: playing,
                                buffering: buffering,
                                errorMessage: errorMessage,
                                hasPrev: hasPrev,
                                hasNext: hasNext,
                                canControl:
                                    errorMessage == null &&
                                    !loading &&
                                    player != null,
                              ),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProgressSlider({
    required BuildContext context,
    required AudioPlayer? player,
    required bool disabled,
  }) {
    final tokens = context.cloudAir;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inactiveTrackColor = tokens.ink.withValues(
      alpha: isDark ? 0.16 : 0.12,
    );
    final bufferedTrackColor = tokens.brand.withValues(
      alpha: isDark ? 0.34 : 0.26,
    );

    return StreamBuilder<Duration?>(
      stream: player?.durationStream,
      initialData: player?.duration,
      builder: (context, durSnap) {
        final total = disabled
            ? Duration.zero
            : (durSnap.data ?? player?.duration ?? Duration.zero);
        final totalMs = total.inMilliseconds;
        final maxMs = totalMs.clamp(1, 1 << 30).toDouble();

        return StreamBuilder<Duration>(
          stream: player?.bufferedPositionStream,
          initialData: player?.bufferedPosition,
          builder: (context, bufSnap) {
            final buffered = disabled
                ? Duration.zero
                : (bufSnap.data ?? Duration.zero);
            final bufferedMs = totalMs > 0
                ? buffered.inMilliseconds.clamp(0, totalMs).toDouble()
                : 0.0;

            return StreamBuilder<Duration>(
              stream: player?.positionStream,
              initialData: player?.position,
              builder: (context, posSnap) {
                final livePos = disabled
                    ? Duration.zero
                    : (posSnap.data ?? Duration.zero);
                final liveMs = totalMs > 0
                    ? livePos.inMilliseconds.clamp(0, totalMs).toDouble()
                    : 0.0;
                final displayMs = _scrubMs != null
                    ? _scrubMs!.clamp(0.0, maxMs)
                    : liveMs;
                final displayPos = Duration(milliseconds: displayMs.round());
                final canSeek = !disabled && totalMs > 0;

                return Column(
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: tokens.brand,
                        inactiveTrackColor: inactiveTrackColor,
                        secondaryActiveTrackColor: bufferedTrackColor,
                        thumbColor: tokens.brand,
                        disabledThumbColor: tokens.inkTertiary,
                        disabledActiveTrackColor: tokens.inkTertiary,
                        disabledInactiveTrackColor: inactiveTrackColor,
                        overlayColor: tokens.brand.withValues(alpha: 0.16),
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6.5,
                          disabledThumbRadius: 5,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 16,
                        ),
                      ),
                      child: Slider(
                        value: canSeek ? displayMs : 0,
                        secondaryTrackValue: canSeek ? bufferedMs : null,
                        max: maxMs,
                        onChangeStart: canSeek
                            ? (val) => setState(() => _scrubMs = val)
                            : null,
                        onChanged: canSeek
                            ? (val) => setState(() => _scrubMs = val)
                            : null,
                        onChangeEnd: canSeek
                            ? (val) async {
                                await player?.seek(
                                  Duration(milliseconds: val.round()),
                                );
                                if (mounted) {
                                  setState(() => _scrubMs = null);
                                }
                              }
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Text(
                            _formatClock(displayPos),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: tokens.inkSecondary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _formatClock(total),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: tokens.inkSecondary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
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
        );
      },
    );
  }

  Widget _buildTransportControls({
    required BuildContext context,
    required AudioSessionState session,
    required bool playing,
    required bool buffering,
    required String? errorMessage,
    required bool hasPrev,
    required bool hasNext,
    required bool canControl,
  }) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(audioSessionControllerProvider.notifier);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Repeat-one toggle
        SizedBox(
          width: 48,
          height: 48,
          child: IconButton(
            tooltip: session.loopOne
                ? l10n.previewAudioLoopOn
                : l10n.previewAudioLoopOff,
            onPressed: () {
              final next = !session.loopOne;
              controller.toggleLoop();
              _showLoopFeedback(next);
            },
            icon: Icon(
              session.loopOne ? LucideIcons.repeat1 : LucideIcons.repeat,
              size: 20,
              color: session.loopOne ? tokens.brand : tokens.inkSecondary,
            ),
          ),
        ),

        // Previous track
        IconButton(
          onPressed: hasPrev
              ? () {
                  setState(() => _scrubMs = null);
                  controller.skipPrevious();
                }
              : null,
          icon: Icon(
            LucideIcons.skipBack,
            size: 26,
            color: hasPrev ? tokens.ink : tokens.inkTertiary,
          ),
        ),

        // Primary Play / Pause / Buffering circular button
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: tokens.brand.withValues(alpha: 0.34),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Material(
            color: tokens.brand,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: canControl
                  ? controller.togglePlayPause
                  : (errorMessage != null ? controller.retryCurrent : null),
              child: SizedBox(
                width: 68,
                height: 68,
                child: buffering && errorMessage == null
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
                        playing ? LucideIcons.pause : LucideIcons.play,
                        size: 28,
                        color: Colors.white,
                      ),
              ),
            ),
          ),
        ),

        // Next track
        IconButton(
          onPressed: hasNext
              ? () {
                  setState(() => _scrubMs = null);
                  controller.skipNext();
                }
              : null,
          icon: Icon(
            LucideIcons.skipForward,
            size: 26,
            color: hasNext ? tokens.ink : tokens.inkTertiary,
          ),
        ),

        // Playback speed pill
        Tooltip(
          message: l10n.previewPlaybackSpeed,
          child: SizedBox(
            width: 48,
            child: Material(
              color: session.speed != 1.0
                  ? tokens.brandSoft
                  : tokens.surfaceVariant.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
              child: InkWell(
                borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
                onTap: () => _pickSpeed(session.speed),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    '${session.speed}x',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: session.speed != 1.0
                          ? tokens.brandText
                          : tokens.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showPlaylistSheet({
    required BuildContext context,
    required List<FileEntry> tracks,
    required int currentIndex,
  }) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final maxSheetHeight = MediaQuery.sizeOf(sheetContext).height * 0.65;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Consumer(
                builder: (ctx, ref, _) {
                  final tokens = ctx.cloudAir;
                  final l10n = AppLocalizations.of(ctx);
                  final session = ref.watch(audioSessionControllerProvider);
                  final liveTracks = session.hasActiveSession
                      ? session.tracks
                      : tracks;
                  final liveIndex = liveTracks.isEmpty
                      ? 0
                      : (session.hasActiveSession
                                ? session.currentIndex
                                : currentIndex)
                            .clamp(0, liveTracks.length - 1);

                  return Column(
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
                        '${l10n.previewAudioPlaylist} (${liveTracks.length})',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: tokens.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (liveTracks.isNotEmpty)
                        Flexible(
                          child: LayoutBuilder(
                            builder: (ctx, constraints) {
                              final rowExtent = AudioPlaylistList.rowExtentOf(
                                ctx,
                              );
                              final maxHeight = constraints.hasBoundedHeight
                                  ? constraints.maxHeight
                                  : liveTracks.length * rowExtent;
                              final listHeight = (liveTracks.length * rowExtent)
                                  .clamp(0.0, maxHeight);
                              return SizedBox(
                                height: listHeight,
                                child: AudioPlaylistList(
                                  tracks: liveTracks,
                                  currentIndex: liveIndex,
                                  onTrackTap: (idx) {
                                    final controller = ref.read(
                                      audioSessionControllerProvider.notifier,
                                    );
                                    Navigator.of(ctx).pop();
                                    if (idx != liveIndex) {
                                      setState(() => _scrubMs = null);
                                      controller.selectTrack(idx);
                                    }
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
