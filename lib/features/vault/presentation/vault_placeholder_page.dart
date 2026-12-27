import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/entitlements/entitlements_controller.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../../shared/widgets/pro_feature_notice.dart';

/// Phase 2 Stage 2 placeholder for the Encrypted Vault screen.
///
/// Enforces Pro entitlement gating with store-compliant neutral messaging while
/// keeping the dedicated bottom navigation slot ready for Stage 2.
class VaultPlaceholderPage extends ConsumerWidget {
  const VaultPlaceholderPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final entitlements = ref.watch(entitlementsControllerProvider);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              l10n.navVault,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: tokens.ink,
              ),
            ),
          ),
          Expanded(
            child: entitlements.loaded && !entitlements.isPro
                ? ProFeatureNoticeCard(
                    featureTitle: l10n.vaultProNoticeTitle,
                    description: l10n.proFeatureUnavailableMessage,
                    icon: LucideIcons.shield,
                    refreshing: entitlements.loading,
                    onRefresh: () => ref
                        .read(entitlementsControllerProvider.notifier)
                        .refresh(),
                  )
                : Center(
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
                                child: Icon(
                                  LucideIcons.shield,
                                  size: 26,
                                  color: tokens.brand,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                l10n.vaultComingSoonTitle,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: tokens.ink,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                l10n.vaultComingSoonSubtitle,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.5,
                                  color: tokens.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
