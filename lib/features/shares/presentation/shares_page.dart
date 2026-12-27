import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_destinations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/share_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../auth/presentation/auth_controller.dart';
import 'share_form_sheet.dart';
import 'shares_controller.dart';

/// Administrator-only Cloud Air Shares management screen.
///
/// Supports status filtering (`all` / `unexpired` / `expired`), pagination,
/// copying/sharing links, editing share password & expiry, deleting shares,
/// and one-tap cleanup of expired shares.
class SharesPage extends ConsumerStatefulWidget {
  const SharesPage({super.key});

  @override
  ConsumerState<SharesPage> createState() => _SharesPageState();
}

class _SharesPageState extends ConsumerState<SharesPage> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 280) {
      ref.read(sharesControllerProvider.notifier).loadMore();
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? context.cloudAir.danger : null,
      ),
    );
  }

  void _showApiError(Object error) {
    if (!mounted) return;
    final locale = Localizations.localeOf(context);
    if (error is ApiException) {
      _showSnack(
        BackendErrorMapper.translate(error.errorKey, locale),
        isError: true,
      );
    } else {
      _showSnack(AppLocalizations.of(context).networkError, isError: true);
    }
  }

  Future<void> _copyShareLink(ShareItem item) async {
    final baseUrl = ref.read(authControllerProvider).server?.baseUrl ?? '';
    final link = item.fullUrl(baseUrl);
    final payload = item.hasPassword && item.password.isNotEmpty
        ? '$link\n${AppLocalizations.of(context).sharesPasswordLabel}: ${item.password}'
        : link;
    await Clipboard.setData(ClipboardData(text: payload));
    if (!mounted) return;
    _showSnack(AppLocalizations.of(context).sharesLinkCopied);
  }

  Future<void> _shareSystem(ShareItem item) async {
    final baseUrl = ref.read(authControllerProvider).server?.baseUrl ?? '';
    final link = item.fullUrl(baseUrl);
    final payload = item.hasPassword && item.password.isNotEmpty
        ? '$link\n${AppLocalizations.of(context).sharesPasswordLabel}: ${item.password}'
        : link;
    await SharePlus.instance.share(ShareParams(text: payload));
  }

  Future<void> _editShare(ShareItem item) async {
    final updated = await ShareFormSheet.show(
      context: context,
      storageId: item.storageId,
      targetPath: item.targetPath,
      targetName: item.targetName,
      existing: item,
    );
    if (updated != null && mounted) {
      _showSnack(AppLocalizations.of(context).sharesUpdatedSuccess);
    }
  }

  Future<void> _deleteShare(ShareItem item) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.sharesDeleteTitle),
        content: Text(l10n.sharesDeleteConfirm(item.displayTitle)),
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
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(sharesControllerProvider.notifier).deleteShare(item.id);
      _showSnack(l10n.sharesDeletedSuccess);
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _cleanupExpired(int expiredCount) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.sharesCleanupTitle),
        content: Text(l10n.sharesCleanupConfirm(expiredCount)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.confirmAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final deleted =
          await ref.read(sharesControllerProvider.notifier).cleanupExpired();
      _showSnack(l10n.sharesCleanupSuccess(deleted));
    } catch (err) {
      _showApiError(err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final state = ref.watch(sharesControllerProvider);
    final controller = ref.read(sharesControllerProvider.notifier);
    final size = MediaQuery.sizeOf(context);
    final showBack = !(size.shortestSide >= AppConstants.phoneMaxWidth &&
        size.width >= AppConstants.tabletPortraitMaxWidth);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                if (showBack) ...[
                  IconButton(
                    onPressed: () => context.go(AppDestination.manage.routePath),
                    icon: const Icon(LucideIcons.chevronLeft, size: 22),
                    tooltip: l10n.navManage,
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    l10n.sharesTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: tokens.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  l10n.sharesTotalSummary(state.allTotal),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: tokens.inkSecondary,
                  ),
                ),
              ],
            ),
          ),

          // Non-Pro informational notice (compliant: no external purchase links)
          if (!state.isPro)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: tokens.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.info, size: 16, color: tokens.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.sharesProNotice,
                        style: TextStyle(fontSize: 12, color: tokens.warning),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Filter pills and contextual expired cleanup action
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.zero,
                      children: [
                        for (final filter in ShareStatusFilter.values) ...[
                          _FilterChipPill(
                            label: switch (filter) {
                              ShareStatusFilter.all => l10n.sharesFilterAll,
                              ShareStatusFilter.unexpired =>
                                l10n.sharesFilterActive,
                              ShareStatusFilter.expired =>
                                l10n.sharesFilterExpired,
                            },
                            selected: state.filter == filter,
                            onTap: () => controller.setFilter(filter),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ),
                if (state.expiredTotal > 0) ...[
                  const SizedBox(width: 6),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: state.operating
                        ? null
                        : () => _cleanupExpired(state.expiredTotal),
                    icon: const Icon(LucideIcons.eraser, size: 15),
                    label: Text(l10n.sharesCleanupAction(state.expiredTotal)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Content
          Expanded(
            child: RefreshIndicator(
              color: tokens.brand,
              onRefresh: controller.refresh,
              child: _buildBody(context, state, locale),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, SharesState state, Locale locale) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    if (state.loading && state.items.isEmpty) {
      return Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          color: tokens.brand,
        ),
      );
    }

    if (state.errorKey != null && state.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(28),
        children: [
          const SizedBox(height: 60),
          Icon(LucideIcons.circleAlert, size: 38, color: tokens.danger),
          const SizedBox(height: 12),
          Text(
            BackendErrorMapper.translate(state.errorKey!, locale),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: tokens.inkSecondary),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton(
              onPressed: () =>
                  ref.read(sharesControllerProvider.notifier).refresh(),
              child: Text(l10n.retryAction),
            ),
          ),
        ],
      );
    }

    if (state.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(28),
        children: [
          const SizedBox(height: 70),
          Center(
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: tokens.brandSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(LucideIcons.share2, size: 26, color: tokens.brand),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.sharesEmptyTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: tokens.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.sharesEmptySubtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: tokens.inkSecondary,
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
      itemCount: state.items.length + (state.loadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index >= state.items.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: tokens.brand,
                ),
              ),
            ),
          );
        }
        final item = state.items[index];
        return _ShareCard(
          key: ValueKey('share_item_${item.id}'),
          item: item,
          onCopy: () => _copyShareLink(item),
          onShare: () => _shareSystem(item),
          onEdit: () => _editShare(item),
          onDelete: () => _deleteShare(item),
        );
      },
    );
  }
}

class _ShareCard extends StatefulWidget {
  const _ShareCard({
    super.key,
    required this.item,
    required this.onCopy,
    required this.onShare,
    required this.onEdit,
    required this.onDelete,
  });

  final ShareItem item;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_ShareCard> createState() => _ShareCardState();
}

class _ShareCardState extends State<_ShareCard> {
  final _menuKey = GlobalKey<PopupMenuButtonState<VoidCallback>>();

  void _openActionsMenu() {
    _menuKey.currentState?.showButtonMenu();
  }

  PopupMenuItem<VoidCallback> _menuItem({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return PopupMenuItem<VoidCallback>(
      value: onTap,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final item = widget.item;

    final (statusColor, statusLabel) = switch (item.status) {
      ShareStatus.active => (tokens.success, l10n.sharesStatusActive),
      ShareStatus.expired => (tokens.warning, l10n.sharesStatusExpired),
      ShareStatus.targetMissing => (tokens.danger, l10n.sharesStatusMissing),
    };

    final expiryText = item.expiresAt == null
        ? l10n.sharesExpiryPermanent
        : l10n.filesDirectLinkExpires(
            Formatters.minuteDateTime(item.expiresAt!),
          );

    return CloudAirCard(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('share_card_${item.id}'),
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
          onLongPress: _openActionsMenu,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: tokens.brandSoft,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        item.isDir ? LucideIcons.folder : LucideIcons.fileText,
                        size: 18,
                        color: tokens.brand,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: tokens.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${item.storageName} · /${item.targetPath}',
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
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _MiniBadge(
                            label: statusLabel,
                            color: statusColor,
                            background: statusColor.withValues(alpha: 0.12),
                          ),
                          if (item.hasPassword)
                            _MiniBadge(
                              label: l10n.sharesPasswordBadge,
                              color: tokens.brandText,
                              background: tokens.brandSoft,
                            ),
                          _MiniBadge(
                            label: expiryText,
                            color: tokens.inkSecondary,
                            background: tokens.surfaceVariant,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    PopupMenuButton<VoidCallback>(
                      key: _menuKey,
                      tooltip: l10n.filesMoreActionsTooltip,
                      position: PopupMenuPosition.under,
                      padding: EdgeInsets.zero,
                      color: tokens.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onSelected: (action) => action(),
                      itemBuilder: (menuContext) => [
                        _menuItem(
                          icon: LucideIcons.copy,
                          label: l10n.sharesCopyLink,
                          color: tokens.brandText,
                          onTap: widget.onCopy,
                        ),
                        _menuItem(
                          icon: LucideIcons.share2,
                          label: l10n.transfersActionShare,
                          color: tokens.ink,
                          onTap: widget.onShare,
                        ),
                        _menuItem(
                          icon: LucideIcons.pencil,
                          label: l10n.previewEditAction,
                          color: tokens.ink,
                          onTap: widget.onEdit,
                        ),
                        PopupMenuDivider(
                          height: 8,
                          indent: 8,
                          endIndent: 8,
                          color: tokens.hairline,
                        ),
                        _menuItem(
                          icon: LucideIcons.trash2,
                          label: l10n.deleteAction,
                          color: tokens.danger,
                          onTap: widget.onDelete,
                        ),
                      ],
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: Icon(
                          LucideIcons.ellipsis,
                          size: 20,
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Material(
      color: selected ? tokens.brand : tokens.surface,
      borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
      child: InkWell(
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
            border: Border.all(
              color: selected ? Colors.transparent : tokens.hairline,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? Colors.white : tokens.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
