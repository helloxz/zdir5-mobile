import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/cloud_air_tokens.dart';

/// Shows a Cloud Air bottom sheet listing playback speed options and returns
/// the chosen multiplier, or `null` when dismissed without selecting a new one.
///
/// Uses `isScrollControlled` plus a responsive layout so every option remains
/// visible and tappable on short landscape viewports (including fullscreen).
Future<double?> showPlaybackSpeedSheet({
  required BuildContext context,
  required List<double> speeds,
  required double current,
}) {
  return showModalBottomSheet<double>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => _PlaybackSpeedSheet(speeds: speeds, current: current),
  );
}

/// Bottom-sheet selector that lets the user explicitly choose a playback speed.
class _PlaybackSpeedSheet extends StatelessWidget {
  const _PlaybackSpeedSheet({required this.speeds, required this.current});

  final List<double> speeds;
  final double current;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final media = MediaQuery.of(context);
    final compact =
        media.size.height < 480 || media.orientation == Orientation.landscape;
    final maxHeight = media.size.height * 0.85;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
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
              Text(
                l10n.previewPlaybackSpeed,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 12),
              if (compact)
                _buildCompactGrid(tokens)
              else
                for (final speed in speeds)
                  _buildOptionRow(context, speed, tokens),
            ],
          ),
        ),
      ),
    );
  }

  /// Three-column pill grid for landscape/short screens so all speed options
  /// fit without being clipped or requiring scrolling.
  Widget _buildCompactGrid(CloudAirTokens tokens) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - 20) / 3;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final speed in speeds)
              SizedBox(
                width: itemWidth,
                child: Material(
                  color: speed == current
                      ? tokens.brandSoft
                      : tokens.surfaceVariant.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(
                    CloudAirTokens.radiusItem,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(
                      CloudAirTokens.radiusItem,
                    ),
                    onTap: () => Navigator.of(context).pop(speed),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '${speed}x',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: speed == current
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: speed == current
                                  ? tokens.brandText
                                  : tokens.ink,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (speed == current) ...[
                            const SizedBox(width: 6),
                            Icon(
                              LucideIcons.check,
                              size: 15,
                              color: tokens.brand,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildOptionRow(
    BuildContext context,
    double speed,
    CloudAirTokens tokens,
  ) {
    final selected = speed == current;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? tokens.brandSoft
            : tokens.surfaceVariant.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
        child: InkWell(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
          onTap: () => Navigator.of(context).pop(speed),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(
                  LucideIcons.gauge,
                  size: 18,
                  color: selected ? tokens.brandText : tokens.inkSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${speed}x',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? tokens.brandText : tokens.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (selected)
                  Icon(LucideIcons.check, size: 18, color: tokens.brand),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
