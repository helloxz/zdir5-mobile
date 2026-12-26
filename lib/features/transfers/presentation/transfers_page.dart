import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/transfer_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import 'transfer_queue_controller.dart';

/// Cloud Air Transfer Center displaying persistent upload and download tasks
/// backed by Drift SQLite with live progress, transport mode chips, 409
/// overwrite conflict resolution, and local file open/share/delete actions.
class TransfersPage extends ConsumerWidget {
  const TransfersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final queueState = ref.watch(transferQueueControllerProvider);
    final controller = ref.read(transferQueueControllerProvider.notifier);
    final filtered = queueState.filteredTasks;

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
                        l10n.transfersTitle,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          color: tokens.ink,
                        ),
                      ),
                      if (queueState.activeCount > 0) ...[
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
                      ],
                    ],
                  ),
                ),
                if (queueState.finishedCount > 0)
                  TextButton.icon(
                    onPressed: controller.clearFinished,
                    icon: const Icon(LucideIcons.eraser, size: 15),
                    label: Text(l10n.transfersClearFinished),
                  ),
              ],
            ),
          ),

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
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final task = filtered[index];
                      return _TransferTaskCard(
                        task: task,
                        transferredBytes: queueState.transferredBytesFor(task),
                        progress: queueState.progressFor(task),
                        onPause: () => controller.pauseTask(task.id),
                        onResume: () => controller.resumeOrRetryTask(task.id),
                        onOverwrite: () => controller.resumeOrRetryTask(
                          task.id,
                          overwrite: true,
                        ),
                        onCancel: () => controller.cancelTask(task),
                        onRemove: () =>
                            _confirmRemove(context, controller, task),
                        onOpenLocal: () => _openLocalFile(context, task),
                        onShareLocal: () => _shareLocalFile(context, task),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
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

class _TransferTaskCard extends StatelessWidget {
  const _TransferTaskCard({
    required this.task,
    required this.transferredBytes,
    required this.progress,
    required this.onPause,
    required this.onResume,
    required this.onOverwrite,
    required this.onCancel,
    required this.onRemove,
    required this.onOpenLocal,
    required this.onShareLocal,
  });

  final TransferTask task;
  final int transferredBytes;
  final double progress;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onOverwrite;
  final VoidCallback onCancel;
  final VoidCallback onRemove;
  final VoidCallback onOpenLocal;
  final VoidCallback onShareLocal;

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
      TransferTaskStatus.paused => tokens.inkSecondary,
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

    return CloudAirCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Direction badge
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
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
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
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (showProgressBar) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: status == TransferTaskStatus.queued && progress == 0
                    ? null
                    : progress,
                minHeight: 5,
                color: accentColor,
                backgroundColor: tokens.surfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  progressText,
                  style: TextStyle(fontSize: 11, color: tokens.inkSecondary),
                ),
                const Spacer(),
                Text(
                  '${(progress * 100).round()}%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: accentColor,
                  ),
                ),
              ],
            ),
          ] else if (task.totalBytes > 0) ...[
            const SizedBox(height: 8),
            Text(
              Formatters.fileSize(task.totalBytes),
              style: TextStyle(fontSize: 11, color: tokens.inkSecondary),
            ),
          ],

          // Conflict or Error banner
          if (status == TransferTaskStatus.conflict) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.danger.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                BackendErrorMapper.translate(task.errorKey!, locale),
                style: TextStyle(fontSize: 12, color: tokens.danger),
              ),
            ),
          ],

          const SizedBox(height: 10),
          // Status-specific actions
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.end,
            children: _buildActions(context, l10n, tokens, status, isUpload),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildActions(
    BuildContext context,
    AppLocalizations l10n,
    CloudAirTokens tokens,
    TransferTaskStatus status,
    bool isUpload,
  ) {
    switch (status) {
      case TransferTaskStatus.queued:
      case TransferTaskStatus.running:
        return [
          _ActionPill(
            icon: LucideIcons.pause,
            label: l10n.transfersActionPause,
            onTap: onPause,
          ),
          _ActionPill(
            icon: LucideIcons.x,
            label: l10n.transfersActionCancel,
            danger: true,
            onTap: onCancel,
          ),
        ];
      case TransferTaskStatus.paused:
        return [
          _ActionPill(
            icon: LucideIcons.play,
            label: l10n.transfersActionResume,
            primary: true,
            onTap: onResume,
          ),
          _ActionPill(
            icon: LucideIcons.x,
            label: l10n.transfersActionCancel,
            danger: true,
            onTap: onCancel,
          ),
        ];
      case TransferTaskStatus.failed:
        return [
          _ActionPill(
            icon: LucideIcons.refreshCw,
            label: l10n.transfersActionRetry,
            primary: true,
            onTap: onResume,
          ),
          _ActionPill(
            icon: LucideIcons.trash2,
            label: l10n.transfersActionRemove,
            danger: true,
            onTap: onRemove,
          ),
        ];
      case TransferTaskStatus.conflict:
        return [
          _ActionPill(
            icon: LucideIcons.checkCheck,
            label: l10n.transfersActionOverwrite,
            primary: true,
            onTap: onOverwrite,
          ),
          _ActionPill(
            icon: LucideIcons.trash2,
            label: l10n.transfersActionRemove,
            danger: true,
            onTap: onRemove,
          ),
        ];
      case TransferTaskStatus.completed:
        return [
          if (!isUpload) ...[
            _ActionPill(
              icon: LucideIcons.externalLink,
              label: l10n.transfersActionOpen,
              primary: true,
              onTap: onOpenLocal,
            ),
            _ActionPill(
              icon: LucideIcons.share2,
              label: l10n.transfersActionShare,
              onTap: onShareLocal,
            ),
          ],
          _ActionPill(
            icon: LucideIcons.trash2,
            label: l10n.transfersActionRemove,
            onTap: onRemove,
          ),
        ];
      case TransferTaskStatus.cancelled:
        return [
          _ActionPill(
            icon: LucideIcons.refreshCw,
            label: l10n.transfersActionRetry,
            onTap: onResume,
          ),
          _ActionPill(
            icon: LucideIcons.trash2,
            label: l10n.transfersActionRemove,
            onTap: onRemove,
          ),
        ];
    }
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

class _ActionPill extends StatelessWidget {
  const _ActionPill({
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
        ? tokens.brand
        : danger
            ? tokens.danger.withValues(alpha: 0.10)
            : tokens.surfaceVariant;
    final fg = primary
        ? Colors.white
        : danger
            ? tokens.danger
            : tokens.ink;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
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
