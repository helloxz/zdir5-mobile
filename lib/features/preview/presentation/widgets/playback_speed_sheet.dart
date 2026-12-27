import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/cloud_air_tokens.dart';

/// Shows a Cloud Air bottom sheet listing playback speed options and returns
/// the chosen multiplier, or `null` when dismissed without selecting a new one.
Future<double?> showPlaybackSpeedSheet({
  required BuildContext context,
  required List<double> speeds,
  required double current,
}) {
  return showModalBottomSheet<double>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (ctx) => _PlaybackSpeedSheet(speeds: speeds, current: current),
  );
}

/// Bottom-sheet selector that lets the user explicitly choose a playback speed.
class _PlaybackSpeedSheet extends StatelessWidget {
  const _PlaybackSpeedSheet({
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
