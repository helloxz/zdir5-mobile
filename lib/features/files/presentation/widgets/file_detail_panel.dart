import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/cloud_air_tokens.dart';
import '../../../../shared/models/file_models.dart';
import '../../../../shared/models/file_operations_models.dart';
import '../../../../shared/models/storage_models.dart';
import '../../../../shared/utils/formatters.dart';
import '../../../preview/domain/preview_classifier.dart';
import 'file_thumbnail_badge.dart';

/// Action callbacks exposed by [FileDetailPanel] for single-entry operations.
class FileEntryActions {
  const FileEntryActions({
    this.onOpenFolder,
    this.onPreview,
    this.onDownload,
    this.onOpenExternal,
    this.onShareFile,
    this.onCreateShare,
    this.onCreateFileLink,
    this.onRename,
    this.onCopy,
    this.onMove,
    this.onExtract,
    this.onCompress,
    this.onDelete,
  });

  final VoidCallback? onOpenFolder;
  final VoidCallback? onPreview;
  final VoidCallback? onDownload;
  final VoidCallback? onOpenExternal;
  final VoidCallback? onShareFile;
  final VoidCallback? onCreateShare;
  final VoidCallback? onCreateFileLink;
  final VoidCallback? onRename;
  final VoidCallback? onCopy;
  final VoidCallback? onMove;
  final VoidCallback? onExtract;
  final VoidCallback? onCompress;
  final VoidCallback? onDelete;
}

/// Shared Cloud Air detail view rendered both inside phone bottom sheets and
/// inside the tablet landscape Master-Detail right pane.
class FileDetailPanel extends StatelessWidget {
  const FileDetailPanel({
    super.key,
    required this.entry,
    required this.server,
    required this.storageId,
    required this.isAdmin,
    this.capabilities,
    this.statusBadge,
    this.actions,
    this.onOpenFolder,
    this.showCloseButton = false,
    this.compact = false,
    this.onClose,
  });

  final FileEntry entry;
  final Server? server;
  final int? storageId;
  final bool isAdmin;
  final StorageCapabilities? capabilities;
  final EntryStatusBadge? statusBadge;
  final FileEntryActions? actions;
  final VoidCallback? onOpenFolder;
  final bool showCloseButton;

  /// When `true` (used inside phone modal bottom sheets), renders a compact
  /// metadata section and 3-column icon-top action grid to reduce sheet height.
  final bool compact;

  /// Optional callback invoked when the header close button is tapped.
  final VoidCallback? onClose;

  /// Presents this detail view in a height-capped root-modal Cloud Air bottom
  /// sheet on phone viewports with a pinned drag handle and compact header.
  static Future<void> showBottomSheet({
    required BuildContext context,
    required FileEntry entry,
    required Server? server,
    required int? storageId,
    required bool isAdmin,
    StorageCapabilities? capabilities,
    EntryStatusBadge? statusBadge,
    FileEntryActions? actions,
    VoidCallback? onOpenFolder,
  }) {
    final rootNavigator = Navigator.of(context, rootNavigator: true);

    VoidCallback? wrap(VoidCallback? fn) {
      if (fn == null) return null;
      return () {
        rootNavigator.pop();
        fn();
      };
    }

    final wrappedActions = actions == null
        ? null
        : FileEntryActions(
            onOpenFolder: wrap(actions.onOpenFolder ?? onOpenFolder),
            onPreview: wrap(actions.onPreview),
            onDownload: wrap(actions.onDownload),
            onOpenExternal: wrap(actions.onOpenExternal),
            onShareFile: wrap(actions.onShareFile),
            onCreateShare: wrap(actions.onCreateShare),
            onCreateFileLink: wrap(actions.onCreateFileLink),
            onRename: wrap(actions.onRename),
            onCopy: wrap(actions.onCopy),
            onMove: wrap(actions.onMove),
            onExtract: wrap(actions.onExtract),
            onCompress: wrap(actions.onCompress),
            onDelete: wrap(actions.onDelete),
          );

    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;

    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(maxHeight: maxHeight),
      builder: (ctx) {
        final tokens = ctx.cloudAir;
        final l10n = AppLocalizations.of(ctx);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Pinned drag handle & compact horizontal header (outside scroll)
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
                  FileThumbnailBadge(
                    entry: entry,
                    server: server,
                    storageId: storageId,
                    size: 48,
                    iconSize: 23,
                    radius: 14,
                    loadThumbnail: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          entry.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: tokens.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          entry.isDir
                              ? l10n.filesDetailTypeFolder
                              : '${Formatters.fileSize(entry.size)} · ${entry.extension.isEmpty ? l10n.filesDetailTypeFile : entry.extension.toUpperCase()}',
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
              const SizedBox(height: 12),

              // Scrollable metadata & actions body
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: FileDetailPanel(
                    entry: entry,
                    server: server,
                    storageId: storageId,
                    isAdmin: isAdmin,
                    capabilities: capabilities,
                    statusBadge: statusBadge,
                    actions: wrappedActions,
                    compact: true,
                    onOpenFolder: wrap(onOpenFolder),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final displayPath =
        entry.path.startsWith('/') ? entry.path : '/${entry.path}';
    final caps = capabilities ?? const StorageCapabilities();
    final effectiveOpenFolder = actions?.onOpenFolder ?? onOpenFolder;
    final canPreviewNative = !entry.isDir &&
        caps.preview &&
        PreviewClassifier.classify(entry).isSupported &&
        actions?.onPreview != null;

    final secondaryButtons = <_ActionSpec>[
      if (!entry.isDir && actions?.onDownload != null && caps.download)
        _ActionSpec(
          icon: LucideIcons.download,
          label: l10n.filesActionDownload,
          onTap: actions!.onDownload!,
        ),
      if (!entry.isDir && actions?.onOpenExternal != null && caps.download)
        _ActionSpec(
          icon: LucideIcons.externalLink,
          label: l10n.previewOpenExternal,
          onTap: actions!.onOpenExternal!,
        ),
      if (!entry.isDir && actions?.onShareFile != null && caps.download)
        _ActionSpec(
          icon: LucideIcons.share2,
          label: l10n.previewShareFile,
          onTap: actions!.onShareFile!,
        ),
      if (isAdmin && caps.share && actions?.onCreateShare != null)
        _ActionSpec(
          icon: LucideIcons.link,
          label: l10n.sharesCreateTitle,
          onTap: actions!.onCreateShare!,
        ),
      if (!entry.isDir &&
          canPreviewNative &&
          actions?.onCreateFileLink != null &&
          EntryActionGuard.canCreateFileLink(entry, caps))
        _ActionSpec(
          icon: LucideIcons.link2,
          label: l10n.filesActionDirectLink,
          onTap: actions!.onCreateFileLink!,
        ),
      if (actions?.onRename != null && EntryActionGuard.canRename(entry, caps))
        _ActionSpec(
          icon: LucideIcons.pencil,
          label: l10n.filesActionRename,
          onTap: actions!.onRename!,
        ),
      if (actions?.onCopy != null && EntryActionGuard.canCopy(entry, caps))
        _ActionSpec(
          icon: LucideIcons.copy,
          label: l10n.filesActionCopy,
          onTap: actions!.onCopy!,
        ),
      if (actions?.onMove != null && EntryActionGuard.canMove(entry, caps))
        _ActionSpec(
          icon: LucideIcons.folderInput,
          label: l10n.filesActionMove,
          onTap: actions!.onMove!,
        ),
      if (actions?.onExtract != null &&
          EntryActionGuard.canExtract(entry, caps))
        _ActionSpec(
          icon: LucideIcons.folderOutput,
          label: l10n.filesActionExtract,
          onTap: actions!.onExtract!,
        ),
      if (actions?.onCompress != null &&
          EntryActionGuard.canCompressEntry(entry, caps))
        _ActionSpec(
          icon: LucideIcons.fileArchive,
          label: l10n.filesActionCompress,
          onTap: actions!.onCompress!,
        ),
      if (actions?.onDelete != null && EntryActionGuard.canDelete(caps))
        _ActionSpec(
          icon: LucideIcons.trash2,
          label: l10n.filesActionDelete,
          onTap: actions!.onDelete!,
          danger: true,
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero thumbnail / semantic icon + name (shown in non-compact side pane)
        if (!compact) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: tokens.canvas,
              borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
              border: Border.all(color: tokens.hairline),
            ),
            child: Column(
              children: [
                FileThumbnailBadge(
                  entry: entry,
                  server: server,
                  storageId: storageId,
                  size: 72,
                  iconSize: 34,
                  radius: 20,
                  loadThumbnail: true,
                ),
                const SizedBox(height: 14),
                Text(
                  entry.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: tokens.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  entry.isDir
                      ? l10n.filesDetailTypeFolder
                      : '${Formatters.fileSize(entry.size)} · ${entry.extension.isEmpty ? l10n.filesDetailTypeFile : entry.extension.toUpperCase()}',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Structured metadata rows
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: compact ? 8 : 10,
          ),
          decoration: BoxDecoration(
            color: tokens.surfaceVariant.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
          ),
          child: Column(
            children: [
              if (!compact && !entry.isDir)
                _MetaRow(
                  label: l10n.filesDetailSize,
                  value: Formatters.fileSize(entry.size),
                ),
              _MetaRow(
                label: l10n.filesDetailModified,
                value: Formatters.fullDateTime(entry.modifiedAt),
                compact: compact,
              ),
              _MetaRow(
                label: l10n.filesDetailPath,
                value: displayPath,
                compact: compact,
              ),
              if (isAdmin)
                _MetaRow(
                  label: l10n.filesDetailStatus,
                  value: _statusSummary(l10n),
                  compact: compact,
                ),
            ],
          ),
        ),

        SizedBox(height: compact ? 12 : 14),

        // Primary CTA: Open Folder, Native Preview, or 24h Temporary Direct Link
        if (entry.isDir && effectiveOpenFolder != null)
          FilledButton.icon(
            onPressed: effectiveOpenFolder,
            icon: const Icon(LucideIcons.folderOpen, size: 17),
            label: Text(l10n.filesDetailOpenFolder),
          )
        else if (canPreviewNative)
          FilledButton.icon(
            onPressed: actions!.onPreview,
            icon: const Icon(LucideIcons.eye, size: 17),
            label: Text(l10n.previewOpenAction),
          )
        else if (!entry.isDir &&
            actions?.onCreateFileLink != null &&
            EntryActionGuard.canCreateFileLink(entry, caps))
          FilledButton.icon(
            onPressed: actions!.onCreateFileLink,
            icon: const Icon(LucideIcons.link2, size: 17),
            label: Text(l10n.filesActionDirectLink),
          ),

        // Capability-gated action grid (compact 3-col icon-top in sheet, 2-col in side pane)
        if (secondaryButtons.isNotEmpty) ...[
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: secondaryButtons.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: compact ? 3 : 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              mainAxisExtent: compact ? 60 : 44,
            ),
            itemBuilder: (context, idx) {
              final spec = secondaryButtons[idx];
              final fg = spec.danger ? tokens.danger : tokens.ink;
              final bg = spec.danger
                  ? tokens.danger.withValues(alpha: 0.10)
                  : tokens.surfaceVariant.withValues(alpha: 0.72);
              return Material(
                color: bg,
                borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
                child: InkWell(
                  borderRadius:
                      BorderRadius.circular(CloudAirTokens.radiusItem),
                  onTap: spec.onTap,
                  child: compact
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(spec.icon, size: 18, color: fg),
                              const SizedBox(height: 5),
                              Text(
                                spec.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: fg,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(spec.icon, size: 15, color: fg),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  spec.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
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
            },
          ),
        ],
      ],
    );
  }

  String _statusSummary(AppLocalizations l10n) {
    final badge = statusBadge;
    if (badge == null || !badge.hasStatus) return l10n.filesDetailPrivate;
    final parts = <String>[];
    if (badge.isPublic) parts.add(l10n.filesStatusPublic);
    if (badge.shareCount > 0) {
      parts.add(l10n.filesStatusShares(badge.shareCount));
    }
    return parts.join(' · ');
  }
}

class _ActionSpec {
  const _ActionSpec({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.label,
    required this.value,
    this.compact = false,
  });

  final String label;
  final String value;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 3.5 : 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: tokens.inkSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: compact ? 2 : null,
              overflow: compact ? TextOverflow.ellipsis : null,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: tokens.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
