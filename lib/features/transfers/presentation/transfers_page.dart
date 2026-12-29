import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_destinations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/transfer_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../downloads/presentation/offline_downloads_controller.dart';
import '../../downloads/presentation/offline_downloads_view.dart';
import '../../files/presentation/files_controller.dart';
import 'transfer_queue_controller.dart';

/// Top-level segment tabs displayed inside the Transfer Center on compact
/// viewports for administrator accounts.
enum _TransferCenterSegment { local, offline }

/// Cloud Air Transfer Center displaying persistent upload and download tasks
/// backed by Drift SQLite, plus a segmented Offline Downloads (`aria2-next`)
/// tab for administrators on Phone & Tablet Portrait viewports.
///
/// Regular users strictly see only local transfers without any segmented tab
/// bar or offline download controls.
class TransfersPage extends ConsumerStatefulWidget {
  const TransfersPage({super.key});

  @override
  ConsumerState<TransfersPage> createState() => _TransfersPageState();
}

class _TransfersPageState extends ConsumerState<TransfersPage> {
  static const Duration _segmentSwitchDuration = Duration(milliseconds: 260);

  _TransferCenterSegment _segment = _TransferCenterSegment.local;
  late final PageController _pageController;
  bool _wasShowingOfflineSegment = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _segment.index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Switches the active top-level Transfer Center tab and animates the
  /// underlying [PageView] when attached.
  void _selectSegment(_TransferCenterSegment target) {
    if (_segment != target) {
      setState(() => _segment = target);
    }
    if (_pageController.positions.length == 1) {
      unawaited(
        _pageController.animateToPage(
          target.index,
          duration: _segmentSwitchDuration,
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  /// Keeps [_segment] synchronized when the user swipes horizontally between
  /// the Local Transfers and Offline Downloads pages.
  void _handlePageChanged(int index) {
    final next = _TransferCenterSegment.values[index];
    if (next != _segment) {
      setState(() => _segment = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final isAdmin = ref.watch(
      authControllerProvider.select((s) => s.isAdmin),
    );
    final size = MediaQuery.sizeOf(context);
    final isTabletLandscape =
        size.shortestSide >= AppConstants.phoneMaxWidth &&
            size.width >= AppConstants.tabletPortraitMaxWidth;
    final showOfflineSegment = isAdmin && !isTabletLandscape;
    final activeSegment = showOfflineSegment
        ? _segment
        : _TransferCenterSegment.local;

    if (showOfflineSegment && !_wasShowingOfflineSegment) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pageController.positions.length != 1) return;
        final currentPage = _pageController.page?.round();
        if (currentPage != _segment.index) {
          _pageController.jumpToPage(_segment.index);
        }
      });
    }
    _wasShowingOfflineSegment = showOfflineSegment;

    final queueState = ref.watch(transferQueueControllerProvider);
    final controller = ref.read(transferQueueControllerProvider.notifier);
    final offlineActiveCount = showOfflineSegment
        ? ref.watch(
            offlineDownloadsControllerProvider.select((s) => s.activeCount),
          )
        : 0;
    final filtered = queueState.filteredTasks;

    final localTransfersBody = _buildLocalTransfersBody(
      context: context,
      l10n: l10n,
      queueState: queueState,
      controller: controller,
      filtered: filtered,
    );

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
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTabletLandscape && isAdmin
                            ? l10n.transfersLocalSegment
                            : l10n.transfersTitle,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          color: tokens.ink,
                        ),
                      ),
                      if (activeSegment == _TransferCenterSegment.local &&
                          queueState.activeCount > 0) ...[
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
                            l10n.transfersActiveCount(queueState.activeCount),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: tokens.brandText,
                            ),
                          ),
                        ),
                      ] else if (activeSegment ==
                              _TransferCenterSegment.offline &&
                          offlineActiveCount > 0) ...[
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
                            l10n.offlineActiveCount(offlineActiveCount),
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
                if (activeSegment == _TransferCenterSegment.local &&
                    queueState.finishedCount > 0)
                  TextButton.icon(
                    onPressed: controller.clearFinished,
                    icon: const Icon(LucideIcons.eraser, size: 15),
                    label: Text(l10n.transfersClearFinished),
                  )
                else if (activeSegment == _TransferCenterSegment.offline)
                  IconButton(
                    onPressed: () => ref
                        .read(offlineDownloadsControllerProvider.notifier)
                        .refresh(),
                    icon: const Icon(LucideIcons.refreshCw, size: 19),
                    tooltip: l10n.retryAction,
                  ),
              ],
            ),
          ),

          // Admin-only segmented switcher on Phone & Tablet Portrait
          if (showOfflineSegment)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _SegmentedTabBar(
                controller: _pageController,
                activeIndex: activeSegment.index,
                localLabel: queueState.activeCount > 0
                    ? '${l10n.transfersLocalSegment} (${queueState.activeCount})'
                    : l10n.transfersLocalSegment,
                offlineLabel: offlineActiveCount > 0
                    ? '${l10n.navOfflineDownloads} ($offlineActiveCount)'
                    : l10n.navOfflineDownloads,
                onSelectLocal: () =>
                    _selectSegment(_TransferCenterSegment.local),
                onSelectOffline: () =>
                    _selectSegment(_TransferCenterSegment.offline),
              ),
            ),

          if (showOfflineSegment)
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: _handlePageChanged,
                children: [
                  localTransfersBody,
                  OfflineDownloadsView(
                    pollingEnabled:
                        activeSegment == _TransferCenterSegment.offline,
                  ),
                ],
              ),
            )
          else
            Expanded(child: localTransfersBody),
        ],
      ),
    );
  }

  /// Builds the Local Transfers filter bar and task list body.
  Widget _buildLocalTransfersBody({
    required BuildContext context,
    required AppLocalizations l10n,
    required TransferQueueState queueState,
    required TransferQueueController controller,
    required List<TransferTask> filtered,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter pills
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final tab in TransferFilterTab.values) ...[
                _FilterPill(
                  label: _filterLabel(l10n, tab),
                  selected: queueState.filter == tab,
                  onTap: () => controller.setFilter(tab),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Task list or empty state
        Expanded(
          child: filtered.isEmpty
              ? _EmptyTransferView(
                  isFiltered: queueState.tasks.isNotEmpty &&
                      queueState.filter != TransferFilterTab.all,
                )
              : ListView.separated(
                  key: const PageStorageKey<String>('transfers_local_list'),
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final task = filtered[index];
                    return _TransferTaskCard(
                      task: task,
                      transferredBytes: queueState.transferredBytesFor(task),
                      progress: queueState.progressFor(task),
                      onPrimaryAction: _primaryActionFor(
                        context: context,
                        controller: controller,
                        task: task,
                      ),
                      onOpenMenu: () => _showTaskActionSheet(
                        context: context,
                        controller: controller,
                        task: task,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  VoidCallback? _primaryActionFor({
    required BuildContext context,
    required TransferQueueController controller,
    required TransferTask task,
  }) {
    final status = task.parsedStatus;
    final isUpload = task.parsedDirection == TransferDirection.upload;
    return switch (status) {
      TransferTaskStatus.queued ||
      TransferTaskStatus.running =>
        () => controller.pauseTask(task.id),
      TransferTaskStatus.paused ||
      TransferTaskStatus.failed ||
      TransferTaskStatus.cancelled =>
        () => controller.resumeOrRetryTask(task.id),
      TransferTaskStatus.conflict => () =>
          controller.resumeOrRetryTask(task.id, overwrite: true),
      TransferTaskStatus.completed =>
        isUpload ? null : () => _openLocalFile(context, task),
    };
  }

  Future<void> _showTaskActionSheet({
    required BuildContext context,
    required TransferQueueController controller,
    required TransferTask task,
  }) async {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final status = task.parsedStatus;
    final isUpload = task.parsedDirection == TransferDirection.upload;

    final subtitleText = isUpload
        ? (task.remotePath.isEmpty
            ? l10n.transfersTargetRoot
            : l10n.transfersTargetFolder(task.remotePath))
        : (status == TransferTaskStatus.completed
            ? l10n.transfersSavedLocally
            : '/${task.remotePath}');
    final metaParts = <String>[
      _TransferTaskCard._modeChipLabel(l10n, task),
      _TransferTaskCard._statusLabel(l10n, status),
      if (task.totalBytes > 0) Formatters.fileSize(task.totalBytes),
      subtitleText,
    ];

    final action = await showModalBottomSheet<_LocalTransferMenuAction>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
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
              Text(
                task.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                metaParts.join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
              ),
              const SizedBox(height: 14),
              ..._buildMenuRows(ctx, l10n, status, isUpload),
            ],
          ),
        ),
      ),
    );

    if (action == null || !context.mounted) return;
    switch (action) {
      case _LocalTransferMenuAction.pause:
        await controller.pauseTask(task.id);
      case _LocalTransferMenuAction.resume:
        await controller.resumeOrRetryTask(task.id);
      case _LocalTransferMenuAction.overwrite:
        await controller.resumeOrRetryTask(task.id, overwrite: true);
      case _LocalTransferMenuAction.cancel:
        await controller.cancelTask(task);
      case _LocalTransferMenuAction.openLocal:
        await _openLocalFile(context, task);
      case _LocalTransferMenuAction.shareLocal:
        await _shareLocalFile(context, task);
      case _LocalTransferMenuAction.openLocation:
        _openUploadLocation(task);
      case _LocalTransferMenuAction.remove:
        await _confirmRemove(context, controller, task);
    }
  }

  /// Opens the built-in file browser at the uploaded file's target location.
  void _openUploadLocation(TransferTask task) {
    unawaited(
      ref.read(filesControllerProvider.notifier).revealEntry(
            storageId: task.storageId,
            directoryPath: task.remotePath,
            entryName: task.fileName,
          ),
    );
    context.go(AppDestination.files.routePath);
  }

  List<Widget> _buildMenuRows(
    BuildContext ctx,
    AppLocalizations l10n,
    TransferTaskStatus status,
    bool isUpload,
  ) {
    final rows = <Widget>[];
    void addRow(Widget row) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
      rows.add(row);
    }

    switch (status) {
      case TransferTaskStatus.queued:
      case TransferTaskStatus.running:
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.pause,
            label: l10n.transfersActionPause,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.pause),
          ),
        );
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.x,
            label: l10n.transfersActionCancel,
            danger: true,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.cancel),
          ),
        );
      case TransferTaskStatus.paused:
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.play,
            label: l10n.transfersActionResume,
            primary: true,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.resume),
          ),
        );
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.x,
            label: l10n.transfersActionCancel,
            danger: true,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.cancel),
          ),
        );
      case TransferTaskStatus.failed:
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.refreshCw,
            label: l10n.transfersActionRetry,
            primary: true,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.resume),
          ),
        );
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.trash2,
            label: l10n.transfersActionRemove,
            danger: true,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.remove),
          ),
        );
      case TransferTaskStatus.conflict:
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.checkCheck,
            label: l10n.transfersActionOverwrite,
            primary: true,
            onTap: () =>
                Navigator.of(ctx).pop(_LocalTransferMenuAction.overwrite),
          ),
        );
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.trash2,
            label: l10n.transfersActionRemove,
            danger: true,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.remove),
          ),
        );
      case TransferTaskStatus.completed:
        if (isUpload) {
          addRow(
            _LocalSheetActionRow(
              icon: LucideIcons.folderOpen,
              label: l10n.filesOpenLocationAction,
              primary: true,
              onTap: () => Navigator.of(ctx).pop(
                _LocalTransferMenuAction.openLocation,
              ),
            ),
          );
        } else {
          addRow(
            _LocalSheetActionRow(
              icon: LucideIcons.externalLink,
              label: l10n.transfersActionOpen,
              primary: true,
              onTap: () =>
                  Navigator.of(ctx).pop(_LocalTransferMenuAction.openLocal),
            ),
          );
          addRow(
            _LocalSheetActionRow(
              icon: LucideIcons.share2,
              label: l10n.transfersActionShare,
              onTap: () =>
                  Navigator.of(ctx).pop(_LocalTransferMenuAction.shareLocal),
            ),
          );
        }
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.trash2,
            label: l10n.transfersActionRemove,
            danger: true,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.remove),
          ),
        );
      case TransferTaskStatus.cancelled:
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.refreshCw,
            label: l10n.transfersActionRetry,
            primary: true,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.resume),
          ),
        );
        addRow(
          _LocalSheetActionRow(
            icon: LucideIcons.trash2,
            label: l10n.transfersActionRemove,
            danger: true,
            onTap: () => Navigator.of(ctx).pop(_LocalTransferMenuAction.remove),
          ),
        );
    }
    return rows;
  }

  static String _filterLabel(AppLocalizations l10n, TransferFilterTab tab) {
    return switch (tab) {
      TransferFilterTab.all => l10n.transfersFilterAll,
      TransferFilterTab.active => l10n.transfersFilterActive,
      TransferFilterTab.uploads => l10n.transfersFilterUploads,
      TransferFilterTab.downloads => l10n.transfersFilterDownloads,
      TransferFilterTab.completed => l10n.transfersFilterCompleted,
    };
  }

  Future<void> _openLocalFile(BuildContext context, TransferTask task) async {
    final l10n = AppLocalizations.of(context);
    final file = File(task.localPath);
    if (!await file.exists()) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.transfersFileMissing),
          backgroundColor: context.cloudAir.danger,
        ),
      );
      return;
    }
    await OpenFilex.open(file.path);
  }

  Future<void> _shareLocalFile(BuildContext context, TransferTask task) async {
    final l10n = AppLocalizations.of(context);
    final file = File(task.localPath);
    if (!await file.exists()) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.transfersFileMissing),
          backgroundColor: context.cloudAir.danger,
        ),
      );
      return;
    }
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
  }

  Future<void> _confirmRemove(
    BuildContext context,
    TransferQueueController controller,
    TransferTask task,
  ) async {
    final isCompletedDownload =
        task.parsedDirection == TransferDirection.download &&
            task.parsedStatus == TransferTaskStatus.completed;

    if (!isCompletedDownload) {
      await controller.removeTask(task);
      return;
    }

    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    var deleteLocal = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.transfersRemoveDialogTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.transfersRemoveDialogMessage(task.fileName)),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setDialogState(() => deleteLocal = !deleteLocal),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Checkbox(
                        value: deleteLocal,
                        onChanged: (v) =>
                            setDialogState(() => deleteLocal = v ?? false),
                      ),
                      Expanded(
                        child: Text(
                          l10n.transfersRemoveDeleteLocal,
                          style: TextStyle(fontSize: 13, color: tokens.ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancelAction),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: tokens.danger),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.transfersActionRemove),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      await controller.removeTask(task, deleteLocalFile: deleteLocal);
    }
  }
}

/// Two-segment pill switcher whose sliding indicator tracks [controller] in
/// real time during horizontal swipes and animated tab transitions.
class _SegmentedTabBar extends StatelessWidget {
  const _SegmentedTabBar({
    required this.controller,
    required this.activeIndex,
    required this.localLabel,
    required this.offlineLabel,
    required this.onSelectLocal,
    required this.onSelectOffline,
  });

  final PageController controller;
  final int activeIndex;
  final String localLabel;
  final String offlineLabel;
  final VoidCallback onSelectLocal;
  final VoidCallback onSelectOffline;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant,
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
      ),
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final rawPage = controller.positions.length == 1 &&
                  controller.position.haveDimensions
              ? (controller.page ?? activeIndex.toDouble())
              : activeIndex.toDouble();
          final progress = rawPage.clamp(0.0, 1.0);
          return Stack(
            children: [
              Positioned.fill(
                child: Align(
                  alignment: AlignmentDirectional(progress * 2 - 1, 0),
                  child: FractionallySizedBox(
                    widthFactor: 0.5,
                    heightFactor: 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(
                          CloudAirTokens.radiusPill,
                        ),
                        boxShadow: tokens.cardShadow,
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _SegmentPill(
                      label: localLabel,
                      selectionWeight: 1.0 - progress,
                      onTap: onSelectLocal,
                    ),
                  ),
                  Expanded(
                    child: _SegmentPill(
                      label: offlineLabel,
                      selectionWeight: progress,
                      onTap: onSelectOffline,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
    required this.label,
    required this.selectionWeight,
    required this.onTap,
  });

  final String label;
  final double selectionWeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final selected = selectionWeight >= 0.5;
    final textColor = Color.lerp(
      tokens.inkSecondary,
      tokens.brandText,
      selectionWeight,
    );
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
      child: InkWell(
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: textColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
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

enum _LocalTransferMenuAction {
  pause,
  resume,
  overwrite,
  cancel,
  openLocal,
  shareLocal,
  openLocation,
  remove,
}

class _TransferTaskCard extends StatelessWidget {
  const _TransferTaskCard({
    required this.task,
    required this.transferredBytes,
    required this.progress,
    required this.onPrimaryAction,
    required this.onOpenMenu,
  });

  final TransferTask task;
  final int transferredBytes;
  final double progress;
  final VoidCallback? onPrimaryAction;
  final VoidCallback onOpenMenu;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final status = task.parsedStatus;
    final isUpload = task.parsedDirection == TransferDirection.upload;

    final accentColor = switch (status) {
      TransferTaskStatus.completed => tokens.success,
      TransferTaskStatus.failed => tokens.danger,
      TransferTaskStatus.conflict => tokens.warning,
      TransferTaskStatus.cancelled => tokens.inkTertiary,
      TransferTaskStatus.paused => tokens.warning,
      TransferTaskStatus.queued || TransferTaskStatus.running => tokens.brand,
    };

    final modeLabel = _modeChipLabel(l10n, task);
    final statusLabel = _statusLabel(l10n, status);
    final subtitleText = isUpload
        ? (task.remotePath.isEmpty
            ? l10n.transfersTargetRoot
            : l10n.transfersTargetFolder(task.remotePath))
        : (status == TransferTaskStatus.completed
            ? l10n.transfersSavedLocally
            : '/${task.remotePath}');

    final progressText = task.totalBytes > 0
        ? '${Formatters.fileSize(transferredBytes)} / ${Formatters.fileSize(task.totalBytes)}'
        : Formatters.fileSize(transferredBytes);

    final showProgressBar = status == TransferTaskStatus.queued ||
        status == TransferTaskStatus.running ||
        status == TransferTaskStatus.paused;

    final totalSizeText =
        task.totalBytes > 0 ? Formatters.fileSize(task.totalBytes) : null;

    final IconData? primaryIcon = switch (status) {
      TransferTaskStatus.queued ||
      TransferTaskStatus.running =>
        LucideIcons.pause,
      TransferTaskStatus.paused => LucideIcons.play,
      TransferTaskStatus.failed ||
      TransferTaskStatus.cancelled =>
        LucideIcons.refreshCw,
      TransferTaskStatus.conflict => LucideIcons.checkCheck,
      TransferTaskStatus.completed =>
        isUpload ? null : LucideIcons.externalLink,
    };

    final String primaryTooltip = switch (status) {
      TransferTaskStatus.queued ||
      TransferTaskStatus.running =>
        l10n.transfersActionPause,
      TransferTaskStatus.paused => l10n.transfersActionResume,
      TransferTaskStatus.failed ||
      TransferTaskStatus.cancelled =>
        l10n.transfersActionRetry,
      TransferTaskStatus.conflict => l10n.transfersActionOverwrite,
      TransferTaskStatus.completed => l10n.transfersActionOpen,
    };

    final isPauseButton =
        status == TransferTaskStatus.queued ||
            status == TransferTaskStatus.running;

    Widget buildTrailingActions() {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (primaryIcon != null && onPrimaryAction != null) ...[
            _TransferFooterIconButton(
              icon: primaryIcon,
              tooltip: primaryTooltip,
              color: isPauseButton ? tokens.inkSecondary : tokens.brandText,
              onTap: onPrimaryAction!,
            ),
            const SizedBox(width: 2),
          ],
          _TransferFooterIconButton(
            icon: LucideIcons.ellipsis,
            tooltip: l10n.filesMoreActionsTooltip,
            color: tokens.inkSecondary,
            onTap: onOpenMenu,
          ),
        ],
      );
    }

    return CloudAirCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        child: InkWell(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
          onTap: onOpenMenu,
          onLongPress: onOpenMenu,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top row: icon centered strictly against the 2 full-width text lines.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        isUpload ? LucideIcons.upload : LucideIcons.download,
                        size: 18,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.fileName,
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
                            subtitleText,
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

                // Conflict or Error banner
                if (status == TransferTaskStatus.conflict) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      l10n.transfersConflictHint,
                      style: TextStyle(fontSize: 12, color: tokens.warning),
                    ),
                  ),
                ] else if (status == TransferTaskStatus.failed &&
                    task.errorKey != null &&
                    task.errorKey!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.danger.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      BackendErrorMapper.translate(task.errorKey!, locale),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: tokens.danger),
                    ),
                  ),
                ],

                // Bottom row: progress or status/size on the left, lightweight icons on the right.
                if (showProgressBar) ...[
                  const SizedBox(height: 11),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: status == TransferTaskStatus.queued &&
                              progress == 0
                          ? null
                          : progress,
                      minHeight: 4,
                      color: accentColor,
                      backgroundColor: tokens.surfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          '$progressText · $modeLabel${status == TransferTaskStatus.paused ? ' · $statusLabel' : ''} · ${(progress * 100).round()}%',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      buildTrailingActions(),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _MiniChip(
                              label: modeLabel,
                              color: tokens.inkSecondary,
                              background: tokens.surfaceVariant,
                            ),
                            _MiniChip(
                              label: statusLabel,
                              color: accentColor,
                              background: accentColor.withValues(alpha: 0.12),
                            ),
                            if (totalSizeText != null)
                              Text(
                                totalSizeText,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: tokens.inkSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      buildTrailingActions(),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _modeChipLabel(AppLocalizations l10n, TransferTask task) {
    if (task.parsedDirection == TransferDirection.download) {
      return l10n.transfersModeDownload;
    }
    return switch (task.parsedUploadMode) {
      UploadTransportMode.single => l10n.transfersModeSingle,
      UploadTransportMode.direct => l10n.transfersModeDirect,
      UploadTransportMode.chunked => l10n.transfersModeChunked(
          task.uploadedParts.length,
          task.totalChunks,
        ),
    };
  }

  static String _statusLabel(AppLocalizations l10n, TransferTaskStatus status) {
    return switch (status) {
      TransferTaskStatus.queued => l10n.transfersStatusQueued,
      TransferTaskStatus.running => l10n.transfersStatusRunning,
      TransferTaskStatus.paused => l10n.transfersStatusPaused,
      TransferTaskStatus.conflict => l10n.transfersStatusConflict,
      TransferTaskStatus.completed => l10n.transfersStatusCompleted,
      TransferTaskStatus.failed => l10n.transfersStatusFailed,
      TransferTaskStatus.cancelled => l10n.transfersStatusCancelled,
    };
  }
}

class _TransferFooterIconButton extends StatelessWidget {
  const _TransferFooterIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: SizedBox(
            width: 28,
            height: 28,
            child: Center(
              child: Icon(icon, size: 17, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

class _LocalSheetActionRow extends StatelessWidget {
  const _LocalSheetActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final bg = primary
        ? tokens.brandSoft
        : danger
            ? tokens.danger.withValues(alpha: 0.08)
            : tokens.surfaceVariant.withValues(alpha: 0.55);
    final fg = primary
        ? tokens.brandText
        : danger
            ? tokens.danger
            : tokens.ink;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({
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

class _EmptyTransferView extends StatelessWidget {
  const _EmptyTransferView({required this.isFiltered});

  final bool isFiltered;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: tokens.brandSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  LucideIcons.arrowLeftRight,
                  size: 26,
                  color: tokens.brand,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isFiltered
                    ? l10n.transfersEmptyFilterTitle
                    : l10n.transfersEmptyTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              if (!isFiltered) ...[
                const SizedBox(height: 6),
                Text(
                  l10n.transfersEmptySubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: tokens.inkSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
