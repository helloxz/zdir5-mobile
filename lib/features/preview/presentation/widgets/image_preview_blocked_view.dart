import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../domain/image_preview_limits.dart';

/// Full-screen placeholder shown when an image exceeds in-app preview limits.
///
/// Displays the localized reason (source size or pixel dimensions) and a hint
/// pointing users back to the file list for external open/share actions.
class ImagePreviewBlockedView extends StatelessWidget {
  const ImagePreviewBlockedView({
    super.key,
    required this.reason,
    required this.onTapCanvas,
    this.isVault = false,
  });

  final ImagePreviewBlockReason reason;
  final VoidCallback onTapCanvas;

  /// Vault previews never offer external open/share, so the hint is adjusted.
  final bool isVault;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = switch (reason) {
      ImageSourceTooLarge() => l10n.previewImageTooLargeBySizeTitle,
      ImageDimensionsTooLarge(:final width, :final height) =>
        l10n.previewImageTooLargeByDimensionsTitle(width, height),
    };
    final subtitle = isVault
        ? l10n.vaultImageTooLargeSubtitle
        : l10n.previewImageTooLargeSubtitle;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTapCanvas,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.imageOff,
                  size: 40,
                  color: Color(0xB8FFFFFF),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xB8FFFFFF),
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
