import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/vault_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import 'vault_controller.dart';

/// Compact Cloud Air upload summary card pinned below the Vault header.
///
/// Shows aggregate encrypted upload status and opens [VaultUploadQueueSheet]
/// on tap. Replaces per-file success SnackBars without blocking browsing.
class VaultUploadSummaryCard extends StatelessWidget {
  const VaultUploadSummaryCard({
    super.key,
    required this.tasks,
    required this.onTap,
    required this.onDismiss,
  });

  final List<VaultUploadTask> tasks;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    final activeTasks = tasks
        .where((task) => task.status != VaultUploadTaskStatus.cancelled)
        .toList(growable: false);
    final uploadingTask = _firstTask(
      tasks,
      (task) => task.status == VaultUploadTaskStatus.uploading,
    );
    final queuedTask = _firstTask(
      tasks,
      (task) => task.status == VaultUploadTaskStatus.queued,
    );
    final currentTask = uploadingTask ?? queuedTask;
    final pendingActionCount = tasks.where((task) => task.needsAttention).length;
    final completedCount = tasks
        .where((task) => task.status == VaultUploadTaskStatus.completed)
        .length;
    final totalCount = activeTasks.length;
    final hasActive = currentTask != null;

    var totalBytes = 0;
    var sentBytes = 0;
    for (final task in activeTasks) {
      if (task.totalBytes > 0) totalBytes += task.totalBytes;
      if (task.status == VaultUploadTaskStatus.completed) {
        sentBytes += task.totalBytes;
      } else {
        sentBytes += task.sentBytes;
      }
    }
    final fraction = totalBytes > 0
        ? (sentBytes / totalBytes).clamp(0.0, 1.0)
        : 0.0;

    late final String title;
    String? subtitle;
    late final IconData icon;
    late final Color iconColor;
    late final Color iconBackground;
    var showProgress = false;
    var showPercent = false;
    var showDismiss = false;

    if (hasActive) {
      final currentIndex =
          activeTasks.indexWhere((task) => task.id == currentTask.id) + 1;
      title = l10n.vaultUploadSummaryUploading(
        currentIndex,
        activeTasks.length,
      );
      subtitle = currentTask.fileName;
      icon = LucideIcons.upload;
      iconColor = tokens.brand;
      iconBackground = tokens.brandSoft;
      showProgress = true;
      showPercent = true;
    } else if (pendingActionCount > 0) {
      final firstPending = _firstTask(tasks, (task) => task.needsAttention)!;
      final hasConflict = tasks.any(
        (task) => task.status == VaultUploadTaskStatus.conflict,
      );
      title = l10n.vaultUploadPendingCount(pendingActionCount);
      subtitle = firstPending.fileName;
      icon = LucideIcons.alertTriangle;
      iconColor = hasConflict ? tokens.warning : tokens.danger;
      iconBackground = iconColor.withValues(alpha: 0.12);
    } else if (totalCount == 0) {
      title = l10n.transfersStatusCancelled;
      icon = LucideIcons.x;
      iconColor = tokens.inkTertiary;
      iconBackground = tokens.surfaceVariant;
      showDismiss = true;
    } else {
      title = l10n.vaultUploadSummaryDone(completedCount, totalCount);
      icon = LucideIcons.circleCheck;
      iconColor = tokens.success;
      iconBackground = tokens.success.withValues(alpha: 0.12);
      showDismiss = true;
    }

    final showPendingChip = hasActive && pendingActionCount > 0;
    final isCompactDone = showDismiss;

    return CloudAirCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        child: InkWell(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              13,
              isCompactDone ? 10 : 11,
              8,
              isCompactDone ? 10 : 9,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: iconBackground,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, size: 17, color: iconColor),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.ink,
                            ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: tokens.inkSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (showPercent)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Text(
                          '${(fraction * 100).round()}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: tokens.brandText,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      )
                    else if (showDismiss) ...[
                      _SummaryViewQueueButton(
                        label: l10n.vaultUploadViewQueue,
                        onTap: onTap,
                      ),
                      const SizedBox(width: 2),
                      IconButton(
                        tooltip: l10n.transfersClearFinished,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 28,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: onDismiss,
                        icon: Icon(
                          LucideIcons.x,
                          size: 16,
                          color: tokens.inkTertiary,
                        ),
                      ),
                    ] else
                      const SizedBox(width: 4),
                  ],
                ),
                if (!isCompactDone) ...[
                  if (showProgress) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: 4,
                        color: tokens.brand,
                        backgroundColor: tokens.surfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      if (showPendingChip)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.warning.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.alertTriangle,
                                size: 11,
                                color: tokens.warning,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                l10n.vaultUploadPendingCount(
                                  pendingActionCount,
                                ),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.warning,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Spacer(),
                      Text(
                        l10n.vaultUploadViewQueue,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.brandText,
                        ),
                      ),
                      const SizedBox(width: 1),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 13,
                        color: tokens.brandText,
                      ),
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

class _SummaryViewQueueButton extends StatelessWidget {
  const _SummaryViewQueueButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: tokens.brandText,
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: 1),
          Icon(LucideIcons.chevronRight, size: 13, color: tokens.brandText),
        ],
      ),
    );
  }
}

/// Bottom sheet listing every in-memory encrypted Vault upload task.
///
/// Supports inline conflict resolution (overwrite / skip), retry, cancel, and
/// removing finished rows without blocking the page with modal dialogs.
class VaultUploadQueueSheet extends ConsumerWidget {
  const VaultUploadQueueSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(vaultControllerProvider);
    final controller = ref.read(vaultControllerProvider.notifier);
    final tasks = state.uploadTasks;

    final uploadingCount = tasks
        .where((task) => task.status == VaultUploadTaskStatus.uploading)
        .length;
    final queuedCount = tasks
        .where((task) => task.status == VaultUploadTaskStatus.queued)
        .length;
    final conflictCount = tasks
        .where((task) => task.status == VaultUploadTaskStatus.conflict)
        .length;
    final completedCount = tasks
        .where((task) => task.status == VaultUploadTaskStatus.completed)
        .length;
    final failedCount = tasks
        .where((task) => task.status == VaultUploadTaskStatus.failed)
        .length;
    final cancelledCount = tasks
        .where((task) => task.status == VaultUploadTaskStatus.cancelled)
        .length;

    final canCancelAll = tasks.any(
      (task) =>
          task.status == VaultUploadTaskStatus.queued ||
          task.status == VaultUploadTaskStatus.uploading ||
          task.status == VaultUploadTaskStatus.conflict,
    );
    final canClearFinished = tasks.any(
      (task) =>
          task.status == VaultUploadTaskStatus.completed ||
          task.status == VaultUploadTaskStatus.cancelled,
    );

    final media = MediaQuery.of(context);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.68),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.vaultUploadQueueTitle,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: tokens.ink,
                      ),
                    ),
                  ),
                  if (canCancelAll)
                    _SheetHeaderButton(
                      label: l10n.vaultUploadActionCancelAll,
                      color: tokens.danger,
                      onTap: controller.cancelAllUploads,
                    ),
                  if (canClearFinished)
                    _SheetHeaderButton(
                      label: l10n.transfersClearFinished,
                      color: tokens.brandText,
                      onTap: controller.clearFinishedUploads,
                    ),
                ],
              ),
              if (tasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 34),
                  child: Center(
                    child: Text(
                      l10n.vaultUploadQueueEmpty,
                      style: TextStyle(
                        fontSize: 13,
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ),
                )
              else ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (uploadingCount > 0)
                      _QueueCountChip(
                        label:
                            '${l10n.vaultUploadStatusUploading} $uploadingCount',
                        foreground: tokens.brandText,
                        background: tokens.brandSoft,
                      ),
                    if (queuedCount > 0)
                      _QueueCountChip(
                        label: '${l10n.transfersStatusQueued} $queuedCount',
                        foreground: tokens.inkSecondary,
                        background: tokens.surfaceVariant,
                      ),
                    if (conflictCount > 0)
                      _QueueCountChip(
                        label: '${l10n.transfersStatusConflict} $conflictCount',
                        foreground: tokens.warning,
                        background: tokens.warning.withValues(alpha: 0.12),
                      ),
                    if (completedCount > 0)
                      _QueueCountChip(
                        label: '${l10n.transfersStatusCompleted} $completedCount',
                        foreground: tokens.success,
                        background: tokens.success.withValues(alpha: 0.12),
                      ),
                    if (failedCount > 0)
                      _QueueCountChip(
                        label: '${l10n.transfersStatusFailed} $failedCount',
                        foreground: tokens.danger,
                        background: tokens.danger.withValues(alpha: 0.10),
                      ),
                    if (cancelledCount > 0)
                      _QueueCountChip(
                        label: '${l10n.transfersStatusCancelled} $cancelledCount',
                        foreground: tokens.inkTertiary,
                        background: tokens.surfaceVariant,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: tasks.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: tokens.hairline),
                    itemBuilder: (_, index) =>
                        _VaultUploadTaskRow(task: tasks[index]),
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

class _VaultUploadTaskRow extends ConsumerWidget {
  const _VaultUploadTaskRow({required this.task});

  final VaultUploadTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(vaultControllerProvider.notifier);

    final directoryLabel = task.targetDirectory.isEmpty
        ? l10n.filesRootLabel
        : '/${task.targetDirectory}';
    final meta = '$directoryLabel · ${Formatters.fileSize(task.totalBytes)}';

    late final IconData icon;
    late final Color iconColor;
    late final Color iconBackground;
    switch (task.status) {
      case VaultUploadTaskStatus.queued:
        icon = LucideIcons.clock;
        iconColor = tokens.inkSecondary;
        iconBackground = tokens.surfaceVariant;
      case VaultUploadTaskStatus.uploading:
        icon = LucideIcons.upload;
        iconColor = tokens.brand;
        iconBackground = tokens.brandSoft;
      case VaultUploadTaskStatus.conflict:
        icon = LucideIcons.alertTriangle;
        iconColor = tokens.warning;
        iconBackground = tokens.warning.withValues(alpha: 0.12);
      case VaultUploadTaskStatus.completed:
        icon = LucideIcons.circleCheck;
        iconColor = tokens.success;
        iconBackground = tokens.success.withValues(alpha: 0.12);
      case VaultUploadTaskStatus.failed:
        icon = LucideIcons.circleAlert;
        iconColor = tokens.danger;
        iconBackground = tokens.danger.withValues(alpha: 0.10);
      case VaultUploadTaskStatus.cancelled:
        icon = LucideIcons.x;
        iconColor = tokens.inkTertiary;
        iconBackground = tokens.surfaceVariant;
    }

    final canCancel =
        task.status == VaultUploadTaskStatus.queued ||
        task.status == VaultUploadTaskStatus.uploading;
    final canRemove =
        task.status == VaultUploadTaskStatus.completed ||
        task.status == VaultUploadTaskStatus.failed ||
        task.status == VaultUploadTaskStatus.cancelled;
    final isSingleLineRow =
        task.status == VaultUploadTaskStatus.completed ||
        task.status == VaultUploadTaskStatus.queued ||
        task.status == VaultUploadTaskStatus.cancelled;
    Widget? trailingStatusBadge;
    if (task.status == VaultUploadTaskStatus.queued) {
      trailingStatusBadge = _TaskStatusBadge(
        label: l10n.transfersStatusQueued,
        foreground: tokens.inkSecondary,
        background: tokens.surfaceVariant,
      );
    } else if (task.status == VaultUploadTaskStatus.cancelled) {
      trailingStatusBadge = _TaskStatusBadge(
        label: l10n.transfersStatusCancelled,
        foreground: tokens.inkTertiary,
        background: tokens.surfaceVariant,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: isSingleLineRow
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        task.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: task.status == VaultUploadTaskStatus.cancelled
                              ? tokens.inkTertiary
                              : tokens.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (task.status == VaultUploadTaskStatus.uploading)
                      Text(
                        '${(task.fraction * 100).round()}%',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: tokens.brandText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      )
                    else if (task.status == VaultUploadTaskStatus.conflict)
                      _TaskStatusBadge(
                        label: l10n.transfersStatusConflict,
                        foreground: tokens.warning,
                        background: tokens.warning.withValues(alpha: 0.12),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: tokens.inkTertiary),
                ),
                if (task.status == VaultUploadTaskStatus.uploading) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: task.fraction,
                      minHeight: 3,
                      color: tokens.brand,
                      backgroundColor: tokens.surfaceVariant,
                    ),
                  ),
                ],
                if (task.status == VaultUploadTaskStatus.conflict) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _TaskActionButton(
                        label: l10n.vaultUploadActionSkip,
                        background: tokens.surfaceVariant,
                        foreground: tokens.inkSecondary,
                        onTap: () => controller.resolveUploadConflict(
                          task.id,
                          overwrite: false,
                        ),
                      ),
                      _TaskActionButton(
                        label: l10n.transfersActionOverwrite,
                        background: tokens.brand,
                        foreground: Colors.white,
                        onTap: () => controller.resolveUploadConflict(
                          task.id,
                          overwrite: true,
                        ),
                      ),
                    ],
                  ),
                ],
                if (task.status == VaultUploadTaskStatus.failed) ...[
                  const SizedBox(height: 4),
                  Text(
                    _errorText(context, l10n, task),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: tokens.danger),
                  ),
                  const SizedBox(height: 6),
                  _TaskActionButton(
                    label: l10n.transfersActionRetry,
                    icon: LucideIcons.refreshCw,
                    background: Colors.transparent,
                    foreground: tokens.brandText,
                    outlined: true,
                    onTap: () => controller.retryUploadTask(task.id),
                  ),
                ],
              ],
            ),
          ),
          if (trailingStatusBadge != null) ...[
            const SizedBox(width: 6),
            trailingStatusBadge,
            if (canCancel || canRemove) const SizedBox(width: 6),
          ],
          if (canCancel)
            _TaskTrailingButton(
              tooltip: l10n.cancelAction,
              icon: LucideIcons.x,
              onTap: () => controller.cancelUploadTask(task.id),
            )
          else if (canRemove)
            _TaskTrailingButton(
              tooltip: l10n.transfersActionRemove,
              icon: LucideIcons.x,
              onTap: () => controller.removeUploadTask(task.id),
            )
          else if (trailingStatusBadge == null)
            const SizedBox(width: 2),
        ],
      ),
    );
  }

  String _errorText(
    BuildContext context,
    AppLocalizations l10n,
    VaultUploadTask task,
  ) {
    final errorKey = task.errorKey;
    if (errorKey == null || errorKey.isEmpty) {
      return l10n.transfersStatusFailed;
    }
    return BackendErrorMapper.translate(
      errorKey,
      Localizations.localeOf(context),
      retryAfterSeconds: task.retryAfterSeconds,
    );
  }
}

class _SheetHeaderButton extends StatelessWidget {
  const _SheetHeaderButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );
  }
}

class _QueueCountChip extends StatelessWidget {
  const _QueueCountChip({
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

class _TaskStatusBadge extends StatelessWidget {
  const _TaskStatusBadge({
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

class _TaskActionButton extends StatelessWidget {
  const _TaskActionButton({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.icon,
    this.outlined = false,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final textStyle = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      color: foreground,
    );
    if (outlined) {
      return OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: foreground,
          minimumSize: const Size(0, 28),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          side: BorderSide(color: foreground.withValues(alpha: 0.35)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(99),
          ),
          textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: foreground),
              const SizedBox(width: 4),
            ],
            Text(label, style: textStyle),
          ],
        ),
      );
    }
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: const Size(0, 28),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
        textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
      ),
      child: Text(label, style: textStyle),
    );
  }
}

class _TaskTrailingButton extends StatelessWidget {
  const _TaskTrailingButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return IconButton(
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      icon: Icon(icon, size: 15, color: tokens.inkTertiary),
    );
  }
}

VaultUploadTask? _firstTask(
  List<VaultUploadTask> tasks,
  bool Function(VaultUploadTask task) test,
) {
  for (final task in tasks) {
    if (test(task)) return task;
  }
  return null;
}
