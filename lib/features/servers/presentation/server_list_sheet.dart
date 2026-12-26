import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/database/app_database.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../auth/presentation/auth_controller.dart';
import 'server_form_sheet.dart';
import 'servers_provider.dart';

/// Modal sheet displaying all configured Zdir5 servers for switching, editing,
/// adding, or removing instances.
class ServerListSheet extends ConsumerWidget {
  const ServerListSheet({super.key});

  /// Opens the server switcher sheet.
  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const ServerListSheet(),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Server server,
  ) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.serverDeleteTitle),
        content: Text(l10n.serverDeleteConfirm(server.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.deleteAction),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await ref.read(serverRepositoryProvider).deleteServer(server.id);
    await ref.read(authControllerProvider.notifier).syncAfterServerMutation();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final serversAsync = ref.watch(serversStreamProvider);
    final activeServerId = ref.watch(authControllerProvider).server?.id;

    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.72;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: SafeArea(
        top: false,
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
            Row(
              children: [
                Text(
                  l10n.serverSwitchTitle,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: tokens.ink,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () async {
                    final created = await ServerFormSheet.show(context);
                    if (created != null && context.mounted) {
                      await ref
                          .read(authControllerProvider.notifier)
                          .syncAfterServerMutation(preferredServer: created);
                      if (context.mounted) Navigator.of(context).pop();
                    }
                  },
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: Text(l10n.serverAddTitle),
                ),
              ],
            ),
            const SizedBox(height: 10),
            serversAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  l10n.unknownError,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tokens.danger),
                ),
              ),
              data: (servers) {
                if (servers.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        Icon(
                          LucideIcons.server,
                          size: 36,
                          color: tokens.inkTertiary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n.serverEmptyTitle,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: tokens.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.serverEmptySubtitle,
                          style: TextStyle(
                            fontSize: 13,
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: servers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final server = servers[index];
                      final isSelected = server.id == activeServerId;
                      return Material(
                        color: isSelected
                            ? tokens.brandSoft
                            : tokens.surfaceVariant.withValues(alpha: 0.55),
                        borderRadius:
                            BorderRadius.circular(CloudAirTokens.radiusItem),
                        child: InkWell(
                          borderRadius:
                              BorderRadius.circular(CloudAirTokens.radiusItem),
                          onTap: () async {
                            await ref
                                .read(authControllerProvider.notifier)
                                .selectServer(server);
                            if (context.mounted) Navigator.of(context).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? LucideIcons.circleCheck
                                      : LucideIcons.server,
                                  size: 18,
                                  color: isSelected
                                      ? tokens.brand
                                      : tokens.inkSecondary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        server.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: tokens.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        server.baseUrl,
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
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    LucideIcons.pencil,
                                    size: 16,
                                    color: tokens.inkSecondary,
                                  ),
                                  onPressed: () async {
                                    final updated = await ServerFormSheet.show(
                                      context,
                                      existing: server,
                                    );
                                    if (updated != null && context.mounted) {
                                      await ref
                                          .read(authControllerProvider.notifier)
                                          .syncAfterServerMutation(
                                            preferredServer: updated,
                                          );
                                    }
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    LucideIcons.trash2,
                                    size: 16,
                                    color: tokens.danger,
                                  ),
                                  onPressed: () =>
                                      _confirmDelete(context, ref, server),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
      ),
    );
  }
}
