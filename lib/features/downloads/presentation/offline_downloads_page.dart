import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import 'offline_downloads_controller.dart';
import 'offline_downloads_view.dart';

/// Standalone Cloud Air Offline Downloads page used directly from the Tablet
/// Landscape sidebar (`/downloads`) and deep links.
class OfflineDownloadsPage extends ConsumerWidget {
  const OfflineDownloadsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final activeCount = ref.watch(
      offlineDownloadsControllerProvider.select((s) => s.activeCount),
    );
    final loading = ref.watch(
      offlineDownloadsControllerProvider.select((s) => s.loading),
    );

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.navOfflineDownloads,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          color: tokens.ink,
                        ),
                      ),
                      if (activeCount > 0) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.brandSoft,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            l10n.offlineActiveCount(activeCount),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: tokens.brandText,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: loading
                      ? null
                      : () => ref
                          .read(offlineDownloadsControllerProvider.notifier)
                          .refresh(),
                  icon: const Icon(LucideIcons.refreshCw, size: 19),
                  tooltip: l10n.retryAction,
                ),
              ],
            ),
          ),
          const Expanded(child: OfflineDownloadsView()),
        ],
      ),
    );
  }
}
