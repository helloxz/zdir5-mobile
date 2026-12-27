import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/generated/app_localizations.dart';
import '../../core/theme/cloud_air_tokens.dart';
import 'cloud_air_card.dart';

/// Neutral, store-compliant notice shown when a server does not currently have
/// Pro capabilities enabled for a gated administrator feature.
///
/// Strictly avoids external purchase links or payment calls-to-action to comply
/// with App Store Guideline 3.1.1.
class ProFeatureNoticeCard extends StatelessWidget {
  const ProFeatureNoticeCard({
    super.key,
    required this.featureTitle,
    this.description,
    this.icon = LucideIcons.shieldCheck,
    this.onRefresh,
    this.refreshing = false,
  });

  final String featureTitle;
  final String? description;
  final IconData icon;
  final VoidCallback? onRefresh;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: CloudAirCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: tokens.brandSoft,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(icon, size: 26, color: tokens.brand),
                ),
                const SizedBox(height: 16),
                Text(
                  featureTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: tokens.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  description ?? l10n.proFeatureUnavailableMessage,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: tokens.inkSecondary,
                  ),
                ),
                if (onRefresh != null) ...[
                  const SizedBox(height: 18),
                  FilledButton.tonalIcon(
                    onPressed: refreshing ? null : onRefresh,
                    icon: refreshing
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: tokens.brand,
                            ),
                          )
                        : const Icon(LucideIcons.refreshCw, size: 15),
                    label: Text(l10n.proFeatureRefreshStatus),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
