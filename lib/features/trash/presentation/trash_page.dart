import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_destinations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/trash_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import 'trash_controller.dart';

/// Administrator-only Cloud Air Trash management screen supporting single and
/// batch restore (with conflict rename recovery), permanent delete, and empty.
class TrashPage extends ConsumerStatefulWidget {
  const TrashPage({super.key});

  @override
  ConsumerState<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends ConsumerState<TrashPage> {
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
      ref.read(trashControllerProvider.notifier).loadMore();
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

  Future<void> _restoreSingle(TrashItem item) async {
    final l10n = AppLocalizations.of(context);
    try {
      final result = await ref
          .read(trashControllerProvider.notifier)
          .restoreItem(item.id, conflict: TrashConflictPolicy.fail);
      _showSnack(l10n.trashRestoredSuccess(result.restoredPath));
    } on ApiException catch (err) {
      if (err.errorKey == 'trash.restore_conflict' && mounted) {
        final renameConfirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.trashConflictTitle),
            content: Text(l10n.trashConflictMessage(item.name)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l10n.trashConflictRenameAction),
              ),
            ],
          ),
        );
        if (renameConfirm == true && mounted) {
          try {
            final renamed = await ref
                .read(trashControllerProvider.notifier)
                .restoreItem(item.id, conflict: TrashConflictPolicy.rename);
            _showSnack(l10n.trashRestoredSuccess(renamed.restoredPath));
          } catch (retryErr) {
            _showApiError(retryErr);
          }
        }
        return;
      }
      _showApiError(err);
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _purgeSingle(TrashItem item) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.trashPurgeTitle),
        content: Text(l10n.trashPurgeSingleConfirm(item.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.trashPurgeAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(trashControllerProvider.notifier).purgeItem(item.id);
      _showSnack(l10n.trashPurgedSuccess);
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _batchRestore() async {
    final l10n = AppLocalizations.of(context);
    try {
      final result = await ref
          .read(trashControllerProvider.notifier)
          .batchRestoreSelected(conflict: TrashConflictPolicy.rename);
      if (!mounted) return;
      _showSnack(l10n.filesBatchResultSummary(result.succeeded, result.failed));
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _batchPurge(int count) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.trashPurgeTitle),
        content: Text(l10n.trashPurgeBatchConfirm(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.trashPurgeAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final result =
          await ref.read(trashControllerProvider.notifier).batchPurgeSelected();
      if (!mounted) return;
      _showSnack(l10n.filesBatchResultSummary(result.succeeded, result.failed));
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _confirmEmpty(int total) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.trashEmptyDialogTitle),
        content: Text(l10n.trashEmptyDialogMessage(total)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.trashEmptyAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final result =
          await ref.read(trashControllerProvider.notifier).emptyTrash();
      if (!mounted) return;
      _showSnack(l10n.trashEmptiedSuccess(result.deleted));
    } catch (err) {
      _showApiError(err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final state = ref.watch(trashControllerProvider);
    final controller = ref.read(trashControllerProvider.notifier);
    final size = MediaQuery.sizeOf(context);
    final showBack = !(size.shortestSide >= AppConstants.phoneMaxWidth &&
        size.width >= AppConstants.tabletPortraitMaxWidth);

    final showBatchBar = state.selectionMode && state.selectedIds.isNotEmpty;

    return PopScope(
      canPop: !state.selectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && state.selectionMode) {
          controller.exitSelectionMode();
        }
      },
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header or selection bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: state.selectionMode
                      ? CloudAirCard(
                          radius: CloudAirTokens.radiusItem,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: controller.exitSelectionMode,
                                icon: Icon(
                                  LucideIcons.x,
                                  size: 18,
                                  color: tokens.ink,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  l10n.filesSelectionCount(
                                    state.selectedIds.length,
                                  ),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.ink,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: controller.toggleSelectAll,
                                child: Text(
                                  state.allLoadedSelected
                                      ? l10n.filesDeselectAll
                                      : l10n.filesSelectAll,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Row(
                          children: [
                            if (showBack) ...[
                              IconButton(
                                onPressed: () => context
                                    .go(AppDestination.manage.routePath),
                                icon: const Icon(
                                  LucideIcons.chevronLeft,
                                  size: 22,
                                ),
                                tooltip: l10n.navManage,
                                visualDensity: VisualDensity.compact,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Expanded(
                              child: Text(
                                l10n.trashTitle,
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
                            if (state.items.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                l10n.trashTotalCount(state.total),
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: tokens.inkSecondary,
                                ),
                              ),
                              const SizedBox(width: 2),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: tokens.inkSecondary,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  minimumSize: const Size(0, 36),
                                  visualDensity: VisualDensity.compact,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: state.operating
                                    ? null
                                    : () => controller.enterSelectionMode(),
                                child: Text(
                                  l10n.trashSelectAction,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ),
                              PopupMenuButton<VoidCallback>(
                                key: const ValueKey('trash_header_more'),
                                tooltip: l10n.filesMoreActionsTooltip,
                                position: PopupMenuPosition.under,
                                padding: EdgeInsets.zero,
                                color: tokens.surface,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                onSelected: (action) => action(),
                                itemBuilder: (menuContext) => [
                                  PopupMenuItem<VoidCallback>(
                                    value: () =>
                                        _confirmEmpty(state.total),
                                    enabled: !state.operating,
                                    height: 44,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          LucideIcons.trash2,
                                          size: 16,
                                          color: tokens.danger,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          l10n.trashEmptyAction,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: tokens.danger,
                                          ),
                                        ),
                                      ],
                                    ),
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
                          ],
                        ),
                ),

                // Content
                Expanded(
                  child: RefreshIndicator(
                    color: tokens.brand,
                    onRefresh: controller.refresh,
                    child: _buildBody(context, state, locale, showBatchBar),
                  ),
                ),
              ],
            ),

            // Floating multi-select action bar
            if (showBatchBar)
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius:
                        BorderRadius.circular(CloudAirTokens.radiusCard),
                    border: Border.all(color: tokens.hairline),
                    boxShadow: tokens.navShadow,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: state.operating ? null : _batchRestore,
                          icon: const Icon(LucideIcons.rotateCcw, size: 16),
                          label: Text(l10n.trashRestoreAction),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: tokens.danger,
                          ),
                          onPressed: state.operating
                              ? null
                              : () => _batchPurge(state.selectedIds.length),
                          icon: const Icon(LucideIcons.trash2, size: 16),
                          label: Text(l10n.trashPurgeAction),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    TrashState state,
    Locale locale,
    bool showBatchBar,
  ) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(trashControllerProvider.notifier);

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
              onPressed: controller.refresh,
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
              child: Icon(LucideIcons.trash2, size: 26, color: tokens.brand),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.trashEmptyTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: tokens.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.trashEmptySubtitle(state.retentionDays),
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
      padding: EdgeInsets.fromLTRB(16, 2, 16, showBatchBar ? 92 : 28),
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
        final checked = state.selectedIds.contains(item.id);
        return _TrashItemCard(
          item: item,
          selectionMode: state.selectionMode,
          checked: checked,
          onTap: () {
            if (state.selectionMode) {
              controller.toggleSelect(item.id);
            }
          },
          onLongPress: () => controller.enterSelectionMode(item.id),
          onRestore: () => _restoreSingle(item),
          onPurge: () => _purgeSingle(item),
        );
      },
    );
  }
}

class _TrashItemCard extends StatelessWidget {
  const _TrashItemCard({
    required this.item,
    required this.selectionMode,
    required this.checked,
    required this.onTap,
    required this.onLongPress,
    required this.onRestore,
    required this.onPurge,
  });

  final TrashItem item;
  final bool selectionMode;
  final bool checked;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onRestore;
  final VoidCallback onPurge;

  String _autoPurgeLabel(AppLocalizations l10n) {
    final remaining = item.expiresAt.difference(DateTime.now());
    if (remaining < const Duration(days: 1)) {
      return l10n.trashAutoPurgeSoon;
    }
    final days = (remaining.inMinutes / Duration.minutesPerDay).ceil();
    return l10n.trashAutoPurgeInDays(days);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    return CloudAirCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        onTap: selectionMode ? onTap : null,
        onLongPress: onLongPress,
        child: Container(
          decoration: BoxDecoration(
            color: checked ? tokens.brandSoft.withValues(alpha: 0.45) : null,
            borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
          ),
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
                      color: tokens.danger.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      item.isDir ? LucideIcons.folder : LucideIcons.file,
                      size: 18,
                      color: tokens.danger,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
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
                          '${item.storageName} · /${item.originalPath}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${item.isDir ? l10n.filesDetailTypeFolder : Formatters.fileSize(item.size)} · ${l10n.trashDeletedBy(item.deletedByName.isNotEmpty ? item.deletedByName : item.deletedByRole, Formatters.minuteDateTime(item.deletedAt))}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selectionMode) ...[
                    const SizedBox(width: 8),
                    Checkbox(
                      value: checked,
                      onChanged: (_) => onTap(),
                    ),
                  ],
                ],
              ),
              if (!selectionMode) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.clock,
                            size: 13,
                            color: tokens.inkTertiary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _autoPurgeLabel(l10n),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: tokens.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      key: ValueKey('trash_card_restore_${item.id}'),
                      tooltip: l10n.trashRestoreAction,
                      onPressed: onRestore,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 40,
                      ),
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: Icon(LucideIcons.rotateCcw, color: tokens.brand),
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      key: ValueKey('trash_card_delete_${item.id}'),
                      tooltip: l10n.trashPurgeAction,
                      onPressed: onPurge,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 40,
                      ),
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: Icon(LucideIcons.trash2, color: tokens.danger),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
