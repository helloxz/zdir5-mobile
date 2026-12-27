import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_destinations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../shares/presentation/shares_controller.dart';
import '../../trash/presentation/trash_controller.dart';

/// Administrator-only Cloud Air "More" hub aggregating secondary screens on
/// compact viewports (Phone & Tablet Portrait): Shares, Trash, and System
/// Status.
class ManageHubPage extends ConsumerWidget {
  const ManageHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final sharesState = ref.watch(sharesControllerProvider);
    final trashState = ref.watch(trashControllerProvider);

    final shareCountText = sharesState.allTotal > 0
        ? l10n.manageCountItems(sharesState.allTotal)
        : null;
    final trashCountText = trashState.total > 0
        ? l10n.manageCountItems(trashState.total)
        : null;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Text(
            l10n.navManage,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: tokens.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.manageHubSubtitle,
            style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
          ),
          const SizedBox(height: 20),

          _SectionLabel(label: l10n.manageSectionResources),
          const SizedBox(height: 8),
          CloudAirCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _ManageEntryTile(
                  icon: LucideIcons.share2,
                  iconColor: tokens.brand,
                  title: l10n.navShares,
                  subtitle: l10n.manageSharesSubtitle,
                  trailingText: shareCountText,
                  onTap: () => context.go(AppDestination.shares.routePath),
                ),
                Divider(height: 1, indent: 66, color: tokens.hairline),
                _ManageEntryTile(
                  icon: LucideIcons.trash2,
                  iconColor: tokens.danger,
                  title: l10n.navTrash,
                  subtitle: l10n.manageTrashSubtitle,
                  trailingText: trashCountText,
                  onTap: () => context.go(AppDestination.trash.routePath),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          _SectionLabel(label: l10n.manageSectionServer),
          const SizedBox(height: 8),
          CloudAirCard(
            padding: EdgeInsets.zero,
            child: _ManageEntryTile(
              icon: LucideIcons.activity,
              iconColor: tokens.success,
              title: l10n.navSystemStatus,
              subtitle: l10n.manageSystemStatusSubtitle,
              onTap: () => context.go(AppDestination.systemStatus.routePath),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: tokens.inkSecondary,
        ),
      ),
    );
  }
}

class _ManageEntryTile extends StatelessWidget {
  const _ManageEntryTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailingText,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, size: 19, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailingText != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.inkSecondary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    trailingText!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: tokens.inkSecondary,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Icon(
                LucideIcons.chevronRight,
                size: 17,
                color: tokens.inkTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
