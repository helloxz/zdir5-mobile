import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/entitlements/entitlements_controller.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_destinations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/offline_download_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../../shared/widgets/cloud_air_error_state.dart';
import '../../../shared/widgets/pro_feature_notice.dart';
import '../../files/presentation/files_controller.dart';
import 'create_offline_download_sheet.dart';
import 'offline_downloads_controller.dart';

/// Reusable Cloud Air Offline Downloads (`aria2-next`) body widget.
///
/// Embedded both inside the Phone/Tablet-Portrait Transfer Center segment
/// and inside the standalone Tablet-Landscape `/downloads` page.
///
/// Lifecycle guarantees:
/// - Acquires 4-second silent polling on mount (when [pollingEnabled] is
///   `true`) and when the app resumes.
/// - Immediately releases polling on `AppLifecycleState.inactive` / `paused`,
///   when [pollingEnabled] becomes `false`, and on widget disposal to save
///   battery and mobile data.
class OfflineDownloadsView extends ConsumerStatefulWidget {
  const OfflineDownloadsView({
    super.key,
    this.pollingEnabled = true,
  });

  /// Whether this view should actively hold a polling lease while mounted and
  /// in the foreground.
  ///
  /// Defaults to `true` for standalone routes (e.g., Tablet-Landscape
  /// `/downloads`). Swipeable containers such as the Transfer Center `PageView`
  /// can set this to `false` until the page is actually selected so uncommitted
  /// peek drags do not trigger background requests.
  final bool pollingEnabled;

  @override
  ConsumerState<OfflineDownloadsView> createState() =>
      _OfflineDownloadsViewState();
}

class _OfflineDownloadsViewState extends ConsumerState<OfflineDownloadsView>
    with WidgetsBindingObserver {
  late final OfflineDownloadsController _downloadsController;
  bool _holdingPoll = false;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    _downloadsController =
        ref.read(offlineDownloadsControllerProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncPolling();
    });
  }

  @override
  void didUpdateWidget(covariant OfflineDownloadsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pollingEnabled != widget.pollingEnabled) {
      if (!widget.pollingEnabled) {
        _releasePoll();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncPolling();
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _releasePoll();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appResumed = true;
      _syncPolling();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _appResumed = false;
      _releasePoll();
    }
  }

  void _syncPolling() {
    if (widget.pollingEnabled && _appResumed) {
      _acquirePoll();
    } else {
      _releasePoll();
    }
  }

  void _acquirePoll() {
    if (_holdingPoll) return;
    _holdingPoll = true;
    _downloadsController.acquirePolling();
  }

  void _releasePoll() {
    if (!_holdingPoll) return;
    _holdingPoll = false;
    _downloadsController.releasePolling();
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

  Future<void> _openCreateSheet() async {
    final created = await CreateOfflineDownloadSheet.show(context: context);
    if (created == null || !mounted) return;
    _showSnack(AppLocalizations.of(context).offlineTaskCreated);
  }

  Future<void> _toggleEngine(DownloadEngineStatus engine) async {
    final l10n = AppLocalizations.of(context);
    try {
      if (engine.running) {
        await _downloadsController.stopEngine();
        _showSnack(l10n.offlineEngineStopped);
      } else {
        await _downloadsController.startEngine();
        _showSnack(l10n.offlineEngineStarted);
      }
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _runTaskAction(Future<void> Function() action) async {
    try {
      await action();
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _copySourceUrl(OfflineDownloadTask task) async {
    if (!task.hasCopyableSource) return;
    await Clipboard.setData(ClipboardData(text: task.sourceUrl));
    if (!mounted) return;
    _showSnack(AppLocalizations.of(context).offlineSourceCopied);
  }

  Future<void> _showTaskActionSheet(OfflineDownloadTask task) async {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final statusLabel = _statusLabel(l10n, task.status);
    final sizeText = task.totalBytes > 0
        ? Formatters.fileSize(task.totalBytes)
        : (task.completedBytes > 0
            ? Formatters.fileSize(task.completedBytes)
            : null);

    final metaParts = <String>[
      statusLabel,
      ?sizeText,
      l10n.offlineSavedTarget(task.targetPath),
    ];

    final action = await showModalBottomSheet<_OfflineTaskMenuAction>(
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
                task.displayName,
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
              if (task.canPause) ...[
                _SheetActionRow(
                  icon: LucideIcons.pause,
                  label: l10n.transfersActionPause,
                  onTap: () =>
                      Navigator.of(ctx).pop(_OfflineTaskMenuAction.pause),
                ),
                const SizedBox(height: 8),
              ],
              if (task.canResume) ...[
                _SheetActionRow(
                  icon: LucideIcons.play,
                  label: l10n.transfersActionResume,
                  primary: true,
                  onTap: () =>
                      Navigator.of(ctx).pop(_OfflineTaskMenuAction.resume),
                ),
                const SizedBox(height: 8),
              ],
              if (task.canRetry) ...[
                _SheetActionRow(
                  icon: LucideIcons.refreshCw,
                  label: l10n.transfersActionRetry,
                  primary: true,
                  onTap: () =>
                      Navigator.of(ctx).pop(_OfflineTaskMenuAction.retry),
                ),
                const SizedBox(height: 8),
              ],
              if (task.status == OfflineDownloadStatus.completed &&
                  task.storageId > 0) ...[
                _SheetActionRow(
                  icon: LucideIcons.folderOpen,
                  label: l10n.filesOpenLocationAction,
                  primary: true,
                  onTap: () =>
                      Navigator.of(ctx).pop(_OfflineTaskMenuAction.openLocation),
                ),
                const SizedBox(height: 8),
              ],
              if (task.hasCopyableSource) ...[
                _SheetActionRow(
                  icon: LucideIcons.copy,
                  label: l10n.offlineCopyLinkAction,
                  onTap: () =>
                      Navigator.of(ctx).pop(_OfflineTaskMenuAction.copyLink),
                ),
                const SizedBox(height: 8),
              ],
              _SheetActionRow(
                icon: LucideIcons.trash2,
                label: l10n.deleteAction,
                danger: true,
                onTap: () =>
                    Navigator.of(ctx).pop(_OfflineTaskMenuAction.delete),
              ),
            ],
          ),
        ),
      ),
    );

    if (action == null || !mounted) return;
    switch (action) {
      case _OfflineTaskMenuAction.pause:
        await _runTaskAction(() => _downloadsController.pauseTask(task.gid));
      case _OfflineTaskMenuAction.resume:
        await _runTaskAction(() => _downloadsController.resumeTask(task.gid));
      case _OfflineTaskMenuAction.retry:
        await _runTaskAction(() => _downloadsController.retryTask(task.gid));
      case _OfflineTaskMenuAction.copyLink:
        await _copySourceUrl(task);
      case _OfflineTaskMenuAction.openLocation:
        _openTaskLocation(task);
      case _OfflineTaskMenuAction.delete:
        await _confirmDelete(task);
    }
  }

  /// Opens the built-in file browser at the completed task's saved location.
  void _openTaskLocation(OfflineDownloadTask task) {
    unawaited(
      ref.read(filesControllerProvider.notifier).revealEntry(
            storageId: task.storageId,
            directoryPath: task.revealDirectory,
            entryName: task.revealEntryName,
          ),
    );
    context.go(AppDestination.files.routePath);
  }

  Future<void> _confirmDelete(OfflineDownloadTask task) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    var deleteFiles = false;
    final canDeleteFiles = task.status == OfflineDownloadStatus.completed &&
        task.savedPaths.isNotEmpty;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.offlineDeleteTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.offlineDeleteConfirm(task.displayName)),
              if (canDeleteFiles) ...[
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () =>
                      setDialogState(() => deleteFiles = !deleteFiles),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Checkbox(
                          value: deleteFiles,
                          onChanged: (v) =>
                              setDialogState(() => deleteFiles = v ?? false),
                        ),
                        Expanded(
                          child: Text(
                            l10n.offlineDeleteFilesOption,
                            style: TextStyle(fontSize: 13, color: tokens.ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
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
              child: Text(l10n.deleteAction),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _downloadsController.deleteTask(task.gid, deleteFiles: deleteFiles);
      _showSnack(l10n.offlineTaskDeleted);
    } catch (err) {
      _showApiError(err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(offlineDownloadsControllerProvider);
    final entitlements = ref.watch(entitlementsControllerProvider);

    final isNotPro = state.proRequired ||
        (entitlements.loaded && !entitlements.isPro && state.tasks.isEmpty);

    if (isNotPro) {
      return ProFeatureNoticeCard(
        featureTitle: l10n.offlineProNoticeTitle,
        description: l10n.proFeatureUnavailableMessage,
        icon: LucideIcons.cloudDownload,
        refreshing: entitlements.loading || state.loading,
        onRefresh: () async {
          await ref.read(entitlementsControllerProvider.notifier).refresh();
          await _downloadsController.refresh();
        },
      );
    }

    final filtered = state.filteredTasks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Compact aria2-next engine bar with equal-sized icon buttons
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: _EngineStatusBar(
            engine: state.engine,
            taskCount: state.tasks.length,
            initialized: state.initialized,
            busy: state.engineBusy,
            onToggle: () => _toggleEngine(state.engine),
            onNewTask: state.engine.running ? _openCreateSheet : null,
          ),
        ),

        // Filter pills
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final filter in OfflineDownloadFilter.values) ...[
                _FilterPill(
                  label: _filterLabel(l10n, filter),
                  selected: state.filter == filter,
                  onTap: () => _downloadsController.setFilter(filter),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Task list or empty/loading/error state
        Expanded(
          child: _buildListBody(context, state, filtered),
        ),
      ],
    );
  }

  Widget _buildListBody(
    BuildContext context,
    OfflineDownloadsState state,
    List<OfflineDownloadTask> filtered,
  ) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    if (state.loading && !state.initialized) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }

    if (state.errorKey != null && state.tasks.isEmpty) {
      return CloudAirErrorState(
        message: BackendErrorMapper.translate(
          state.errorKey!,
          Localizations.localeOf(context),
        ),
        retryLabel: l10n.retryAction,
        onRetry: _downloadsController.refresh,
      );
    }

    if (filtered.isEmpty) {
      return RefreshIndicator(
        onRefresh: _downloadsController.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(28),
          children: [
            const SizedBox(height: 36),
            Center(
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
                        LucideIcons.cloudDownload,
                        size: 26,
                        color: tokens.brand,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      state.tasks.isEmpty
                          ? l10n.offlineEmptyTitle
                          : l10n.offlineFilterEmptyTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: tokens.ink,
                      ),
                    ),
                    if (state.tasks.isEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        l10n.offlineEmptySubtitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: tokens.inkSecondary,
                        ),
                      ),
                      if (state.engine.running) ...[
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _openCreateSheet,
                          icon: const Icon(LucideIcons.plus, size: 16),
                          label: Text(l10n.offlineNewTaskAction),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _downloadsController.refresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
        itemCount: filtered.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final task = filtered[index];
          final busy = state.busyGids.contains(task.gid);
          return _OfflineTaskCard(
            task: task,
            busy: busy,
            onPrimaryAction: task.canPause
                ? () =>
                    _runTaskAction(() => _downloadsController.pauseTask(task.gid))
                : task.canResume
                    ? () => _runTaskAction(
                          () => _downloadsController.resumeTask(task.gid),
                        )
                    : task.canRetry
                        ? () => _runTaskAction(
                              () => _downloadsController.retryTask(task.gid),
                            )
                        : null,
            onOpenMenu: () => _showTaskActionSheet(task),
          );
        },
      ),
    );
  }

  static String _filterLabel(
    AppLocalizations l10n,
    OfflineDownloadFilter filter,
  ) {
    return switch (filter) {
      OfflineDownloadFilter.all => l10n.offlineFilterAll,
      OfflineDownloadFilter.active => l10n.offlineFilterActive,
      OfflineDownloadFilter.completed => l10n.offlineFilterCompleted,
      OfflineDownloadFilter.failed => l10n.offlineFilterFailed,
    };
  }

  static String _statusLabel(
    AppLocalizations l10n,
    OfflineDownloadStatus status,
  ) {
    return switch (status) {
      OfflineDownloadStatus.pending => l10n.offlineStatusPending,
      OfflineDownloadStatus.active => l10n.offlineStatusActive,
      OfflineDownloadStatus.waiting => l10n.offlineStatusWaiting,
      OfflineDownloadStatus.paused => l10n.offlineStatusPaused,
      OfflineDownloadStatus.completed => l10n.offlineStatusCompleted,
      OfflineDownloadStatus.failed => l10n.offlineStatusFailed,
      OfflineDownloadStatus.unknown => l10n.offlineStatusUnknown,
    };
  }
}

enum _OfflineTaskMenuAction {
  pause,
  resume,
  retry,
  copyLink,
  openLocation,
  delete,
}

class _EngineStatusBar extends StatelessWidget {
  const _EngineStatusBar({
    required this.engine,
    required this.taskCount,
    required this.initialized,
    required this.busy,
    required this.onToggle,
    required this.onNewTask,
  });

  /// Matches `service.MaxDownloadTasks` on the Zdir5 server.
  static const int maxTasks = 50;

  final DownloadEngineStatus engine;
  final int taskCount;
  final bool initialized;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback? onNewTask;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    final statusColor = !initialized
        ? tokens.inkTertiary
        : engine.running
            ? tokens.success
            : engine.installed
                ? tokens.warning
                : tokens.danger;

    final nearQuotaLimit = initialized && engine.installed && taskCount >= 45;
    final statusText = !initialized
        ? l10n.offlineEngineChecking
        : engine.running
            ? l10n.offlineEngineRunningQuota(taskCount, maxTasks)
            : engine.installed
                ? l10n.offlineEngineStoppedQuota(taskCount, maxTasks)
                : l10n.offlineEngineNotInstalled;

    return CloudAirCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: statusColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'aria2-next',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: tokens.ink,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: nearQuotaLimit
                        ? tokens.warning
                        : tokens.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (initialized && engine.installed) ...[
            if (onNewTask != null) ...[
              _SquareIconButton(
                size: 30,
                iconSize: 15,
                radius: 9,
                icon: LucideIcons.plus,
                tooltip: l10n.offlineNewTaskAction,
                backgroundColor: tokens.brandSoft,
                iconColor: tokens.brandText,
                onTap: onNewTask,
              ),
              const SizedBox(width: 6),
            ],
            _SquareIconButton(
              size: 30,
              iconSize: 14,
              radius: 9,
              icon: engine.running ? LucideIcons.square : LucideIcons.play,
              tooltip: engine.running
                  ? l10n.offlineEngineStopAction
                  : l10n.offlineEngineStartAction,
              backgroundColor: engine.running
                  ? tokens.danger.withValues(alpha: 0.10)
                  : tokens.success.withValues(alpha: 0.12),
              iconColor: engine.running ? tokens.danger : tokens.success,
              loading: busy,
              onTap: busy ? null : onToggle,
            ),
          ],
        ],
      ),
    );
  }
}

class _OfflineTaskCard extends StatelessWidget {
  const _OfflineTaskCard({
    required this.task,
    required this.busy,
    required this.onPrimaryAction,
    required this.onOpenMenu,
  });

  final OfflineDownloadTask task;
  final bool busy;
  final VoidCallback? onPrimaryAction;
  final VoidCallback onOpenMenu;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);

    final accent = switch (task.status) {
      OfflineDownloadStatus.completed => tokens.success,
      OfflineDownloadStatus.failed => tokens.danger,
      OfflineDownloadStatus.paused => tokens.warning,
      OfflineDownloadStatus.active ||
      OfflineDownloadStatus.waiting ||
      OfflineDownloadStatus.pending =>
        tokens.brand,
      OfflineDownloadStatus.unknown => tokens.inkSecondary,
    };

    final statusLabel = _OfflineDownloadsViewState._statusLabel(
      l10n,
      task.status,
    );
    final showProgress = task.status.isInFlight;
    final totalSizeText = task.totalBytes > 0
        ? Formatters.fileSize(task.totalBytes)
        : (task.completedBytes > 0
            ? Formatters.fileSize(task.completedBytes)
            : null);

    // Compact live metadata line shown beneath the progress bar.
    final progressLeftParts = <String>[
      if (task.totalBytes > 0)
        '${Formatters.fileSize(task.completedBytes)} / ${Formatters.fileSize(task.totalBytes)}'
      else if (task.completedBytes > 0)
        Formatters.fileSize(task.completedBytes),
      if (task.downloadSpeed > 0)
        '${Formatters.fileSize(task.downloadSpeed)}/s'
      else
        statusLabel,
      if (task.totalBytes > 0) '${(task.progress * 100).round()}%',
    ];

    final IconData? primaryIcon = task.canPause
        ? LucideIcons.pause
        : task.canResume
            ? LucideIcons.play
            : task.canRetry
                ? LucideIcons.refreshCw
                : null;
    final String? primaryTooltip = task.canPause
        ? l10n.transfersActionPause
        : task.canResume
            ? l10n.transfersActionResume
            : task.canRetry
                ? l10n.transfersActionRetry
                : null;

    Widget buildTrailingActions() {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (primaryIcon != null && onPrimaryAction != null) ...[
            _FooterIconButton(
              icon: primaryIcon,
              tooltip: primaryTooltip ?? '',
              color: task.canPause ? tokens.inkSecondary : tokens.brandText,
              loading: busy,
              onTap: busy ? null : onPrimaryAction,
            ),
            const SizedBox(width: 2),
          ],
          _FooterIconButton(
            icon: LucideIcons.ellipsis,
            tooltip: l10n.filesMoreActionsTooltip,
            color: tokens.inkSecondary,
            onTap: busy ? null : onOpenMenu,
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
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        task.sourceKind == 'torrent'
                            ? LucideIcons.magnet
                            : LucideIcons.cloudDownload,
                        size: 18,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.displayName,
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
                            l10n.offlineSavedTarget(task.targetPath),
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

                // Optional failure reason banner.
                if (task.status == OfflineDownloadStatus.failed &&
                    task.errorKey.isNotEmpty) ...[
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
                      BackendErrorMapper.translate(task.errorKey, locale),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: tokens.danger),
                    ),
                  ),
                ],

                // Bottom row: progress or status/size on the left, lightweight icons on the right.
                if (showProgress) ...[
                  const SizedBox(height: 11),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: task.totalBytes > 0 ? task.progress : null,
                      minHeight: 4,
                      color: accent,
                      backgroundColor: tokens.surfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          progressLeftParts.join(' · '),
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
                        child: Row(
                          children: [
                            _MiniChip(
                              label: statusLabel,
                              color: accent,
                              background: accent.withValues(alpha: 0.12),
                            ),
                            if (totalSizeText != null) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  totalSizeText,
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
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    required this.icon,
    required this.tooltip,
    required this.backgroundColor,
    required this.iconColor,
    required this.onTap,
    this.size = 30,
    this.iconSize = 15,
    this.radius = 9,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final double radius;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: loading
                  ? SizedBox(
                      width: iconSize - 2,
                      height: iconSize - 2,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: iconColor,
                      ),
                    )
                  : Icon(icon, size: iconSize, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _FooterIconButton extends StatelessWidget {
  const _FooterIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback? onTap;
  final bool loading;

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
              child: loading
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  : Icon(icon, size: 17, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetActionRow extends StatelessWidget {
  const _SheetActionRow({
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
