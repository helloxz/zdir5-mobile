import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/cloud_air_tokens.dart';
import '../audio_preview_page.dart';
import '../audio_session_controller.dart';

/// Compact Cloud Air floating mini player docked above the navigation bar when
/// an audio session is active in the background.
///
/// Supports one-tap play/pause, immediate stop & dismiss (`×`), live progress
/// tracking, and tapping the bar to reopen the full-screen [AudioPreviewPage]
/// at the exact current position without reloading.
class AudioMiniPlayerBar extends ConsumerWidget {
  const AudioMiniPlayerBar({super.key});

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(audioSessionControllerProvider);
    final track = session.currentTrack;
    final server = session.server;
    final storageId = session.storageId;
    if (!session.hasActiveSession ||
        track == null ||
        server == null ||
        storageId == null) {
      return const SizedBox.shrink();
    }

    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor =
        isDark ? const Color(0xFFF670C7) : const Color(0xFFC11574);
    final player = session.handler?.player;
    final controller = ref.read(audioSessionControllerProvider.notifier);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        boxShadow: tokens.navShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: tokens.navGlass,
              borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
              border: Border.all(color: tokens.hairline),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  Navigator.of(context, rootNavigator: true).push<void>(
                    MaterialPageRoute(
                      builder: (_) => AudioPreviewPage(
                        server: server,
                        storageId: storageId,
                        tracks: session.tracks,
                        initialIndex: session.currentIndex,
                      ),
                    ),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: accentColor.withValues(
                                alpha: isDark ? 0.18 : 0.11,
                              ),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              LucideIcons.music,
                              size: 18,
                              color: accentColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  track.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.ink,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                if (session.errorKey != null)
                                  Text(
                                    l10n.previewLoadFailed,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: tokens.danger,
                                    ),
                                  )
                                else
                                  StreamBuilder<Duration?>(
                                    stream: player?.durationStream,
                                    initialData: player?.duration,
                                    builder: (_, durSnap) {
                                      final total = durSnap.data ??
                                          player?.duration ??
                                          Duration.zero;
                                      return StreamBuilder<Duration>(
                                        stream: player?.positionStream,
                                        initialData: player?.position,
                                        builder: (_, posSnap) {
                                          final pos =
                                              posSnap.data ?? Duration.zero;
                                          final subtitle = total.inMilliseconds >
                                                  0
                                              ? '${_formatClock(pos)} / ${_formatClock(total)}'
                                              : '${session.currentIndex + 1} / ${session.tracks.length}';
                                          return Text(
                                            subtitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: tokens.inkSecondary,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                          StreamBuilder<PlayerState>(
                            stream: player?.playerStateStream,
                            initialData: player?.playerState,
                            builder: (_, stateSnap) {
                              final playerState = stateSnap.data;
                              final playing = !session.loading &&
                                  (playerState?.playing ?? false);
                              final buffering = session.loading ||
                                  playerState?.processingState ==
                                      ProcessingState.loading ||
                                  playerState?.processingState ==
                                      ProcessingState.buffering;

                              if (session.errorKey != null) {
                                return IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: l10n.retryAction,
                                  onPressed: controller.retryCurrent,
                                  icon: Icon(
                                    LucideIcons.rotateCw,
                                    size: 18,
                                    color: tokens.brand,
                                  ),
                                );
                              }

                              return IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: buffering
                                    ? null
                                    : controller.togglePlayPause,
                                icon: buffering
                                    ? SizedBox(
                                        width: 17,
                                        height: 17,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: tokens.brand,
                                        ),
                                      )
                                    : Icon(
                                        playing
                                            ? LucideIcons.pause
                                            : LucideIcons.play,
                                        size: 19,
                                        color: tokens.ink,
                                      ),
                              );
                            },
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: controller.closeSession,
                            icon: Icon(
                              LucideIcons.x,
                              size: 18,
                              color: tokens.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Subtle bottom progress hairline
                    StreamBuilder<Duration?>(
                      stream: player?.durationStream,
                      initialData: player?.duration,
                      builder: (_, durSnap) {
                        final totalMs =
                            (durSnap.data ?? player?.duration ?? Duration.zero)
                                .inMilliseconds;
                        return StreamBuilder<Duration>(
                          stream: player?.positionStream,
                          initialData: player?.position,
                          builder: (_, posSnap) {
                            final posMs =
                                (posSnap.data ?? Duration.zero).inMilliseconds;
                            final progress = totalMs > 0
                                ? (posMs / totalMs).clamp(0.0, 1.0)
                                : 0.0;
                            return SizedBox(
                              height: 2,
                              width: double.infinity,
                              child: LinearProgressIndicator(
                                value: session.loading ? null : progress,
                                backgroundColor: Colors.transparent,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(tokens.brand),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
