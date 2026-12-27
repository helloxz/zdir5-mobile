import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_destinations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../auth/presentation/auth_controller.dart';

/// Clean Cloud Air milestone landing page displayed in M1 for destinations
/// whose full feature implementations arrive in M2–M6.
class MilestonePlaceholderPage extends ConsumerWidget {
  const MilestonePlaceholderPage({
    super.key,
    required this.destination,
  });

  final AppDestination destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;
    final role = user?.role;
    final roleLabel =
        role != null && role.isRegularUser ? l10n.roleUser : l10n.roleAdmin;
    final featureTitle = role != null
        ? destination.labelForRole(l10n, role)
        : l10n.navFiles;

    final description = switch (destination) {
      AppDestination.files => l10n.milestoneFilesDesc(
          user?.username ?? '—',
          roleLabel,
        ),
      AppDestination.transfers || AppDestination.offlineDownloads =>
        l10n.milestoneTransfersDesc,
      AppDestination.shares => l10n.milestoneSharesDesc,
      AppDestination.trash => l10n.milestoneTrashDesc,
      AppDestination.vault => l10n.vaultComingSoonSubtitle,
      AppDestination.manage => l10n.manageHubSubtitle,
      AppDestination.systemStatus => l10n.manageSystemStatusSubtitle,
      AppDestination.settings => '',
    };

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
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
                    child: Icon(
                      destination.iconForRole(role ?? authState.user!.role),
                      size: 26,
                      color: tokens.brand,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.milestonePlaceholderTitle(featureTitle),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    description,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: tokens.inkSecondary,
                    ),
                  ),
                  if (authState.server != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surfaceVariant.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${authState.server!.name} · ${authState.server!.baseUrl}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
