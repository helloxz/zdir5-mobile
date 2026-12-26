import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/backend_error_mapper.dart';
import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/cloud_air_tokens.dart';
import '../../../../shared/models/file_operations_models.dart';
import '../../../../shared/models/storage_models.dart';
import '../../../../shared/utils/formatters.dart';

/// User selection from the "+" create/upload bottom sheet.
enum CreateEntryKind { uploadFiles, uploadMedia, folder, file }

/// Shows the Cloud Air bottom sheet for uploading files/media or creating a new
/// folder or empty file.
Future<CreateEntryKind?> showCreateMenuSheet({
  required BuildContext context,
  required StorageCapabilities capabilities,
}) {
  final tokens = context.cloudAir;
  final l10n = AppLocalizations.of(context);
  final canUpload = capabilities.upload;
  final canMkdir = EntryActionGuard.canCreateDirectory(capabilities);
  final canCreateFile = EntryActionGuard.canCreateFile(capabilities);

  return showModalBottomSheet<CreateEntryKind>(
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
              l10n.filesCreateTitle,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
            const SizedBox(height: 12),
            if (canUpload) ...[
              _SheetActionRow(
                icon: LucideIcons.upload,
                title: l10n.filesCreateUploadFiles,
                subtitle: l10n.filesCreateUploadFilesSubtitle,
                onTap: () => Navigator.of(ctx).pop(CreateEntryKind.uploadFiles),
              ),
              const SizedBox(height: 8),
              _SheetActionRow(
                icon: LucideIcons.imagePlus,
                title: l10n.filesCreateUploadMedia,
                subtitle: l10n.filesCreateUploadMediaSubtitle,
                onTap: () => Navigator.of(ctx).pop(CreateEntryKind.uploadMedia),
              ),
              if (canMkdir || canCreateFile) const SizedBox(height: 8),
            ],
            if (canMkdir) ...[
              _SheetActionRow(
                icon: LucideIcons.folderPlus,
                title: l10n.filesCreateFolder,
                subtitle: l10n.filesCreateFolderSubtitle,
                onTap: () => Navigator.of(ctx).pop(CreateEntryKind.folder),
              ),
              const SizedBox(height: 8),
            ],
            if (canCreateFile)
              _SheetActionRow(
                icon: LucideIcons.filePlus,
                title: l10n.filesCreateFile,
                subtitle: l10n.filesCreateFileSubtitle,
                onTap: () => Navigator.of(ctx).pop(CreateEntryKind.file),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Prompts for a validated single-segment file, folder, or archive name.
///
/// When [selectBaseName] is `true`, highlights only the stem before the last
/// extension dot to streamline renaming files.
Future<String?> showEntryNameDialog({
  required BuildContext context,
  required String title,
  required String hint,
  required String confirmLabel,
  String initialValue = '',
  bool selectBaseName = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _EntryNameDialog(
      title: title,
      hint: hint,
      confirmLabel: confirmLabel,
      initialValue: initialValue,
      selectBaseName: selectBaseName,
    ),
  );
}

class _EntryNameDialog extends StatefulWidget {
  const _EntryNameDialog({
    required this.title,
    required this.hint,
    required this.confirmLabel,
    required this.initialValue,
    required this.selectBaseName,
  });

  final String title;
  final String hint;
  final String confirmLabel;
  final String initialValue;
  final bool selectBaseName;

  @override
  State<_EntryNameDialog> createState() => _EntryNameDialogState();
}

class _EntryNameDialogState extends State<_EntryNameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    if (widget.initialValue.isNotEmpty) {
      final dot =
          widget.selectBaseName ? widget.initialValue.lastIndexOf('.') : -1;
      final extent = dot > 0 ? dot : widget.initialValue.length;
      _controller.selection = TextSelection(baseOffset: 0, extentOffset: extent);
    }
  }

  @override
  void dispose() {
    // Disposing inside State guarantees the controller outlives the dialog's
    // exit transition and its TextFormField dependents.
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          validator: (raw) {
            final value = raw?.trim() ?? '';
            if (value.isEmpty) return l10n.validationRequired;
            if (value == '.' ||
                value == '..' ||
                value.contains('/') ||
                value.contains('\\')) {
              return l10n.filesInvalidName;
            }
            return null;
          },
          onFieldSubmitted: (_) => _submit(),
          decoration: InputDecoration(hintText: widget.hint),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancelAction),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// Shows a role-aware and storage-trash-aware deletion confirmation dialog.
Future<bool> showDeleteConfirmDialog({
  required BuildContext context,
  required int count,
  required bool includesDirectory,
  required bool supportsTrash,
  required bool isAdmin,
  String? singleName,
}) async {
  final tokens = context.cloudAir;
  final l10n = AppLocalizations.of(context);

  final headline = count == 1 && singleName != null
      ? l10n.filesDeleteSingleConfirm(singleName)
      : l10n.filesDeleteBatchConfirm(count);

  final note = supportsTrash
      ? (isAdmin ? l10n.filesDeleteTrashAdminNote : l10n.filesDeleteTrashUserNote)
      : l10n.filesDeletePermanentNote;

  final dirNote = includesDirectory ? '\n${l10n.filesDeleteRecursiveNote}' : '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.filesDeleteTitle),
      content: Text('$headline\n\n$note$dirNote'),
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
  return confirmed == true;
}

/// Prompts administrator confirmation when moving a published top-level directory
/// into a subfolder (which unpublishes the public entry on the server).
Future<bool> showPublicUnpublishConfirmDialog(BuildContext context) async {
  final tokens = context.cloudAir;
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.filesUnpublishConfirmTitle),
      content: Text(l10n.filesUnpublishConfirmMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.cancelAction),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: tokens.warning),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(l10n.confirmAction),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Displays a per-item summary dialog when a batch transfer/delete has failures.
Future<void> showBatchFailuresDialog({
  required BuildContext context,
  required BatchOperationResult result,
}) {
  final tokens = context.cloudAir;
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context);
  final failures = result.failedItems;

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        l10n.filesBatchResultSummary(result.succeeded, result.failed),
      ),
      content: SizedBox(
        width: 360,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: failures.length,
            separatorBuilder: (_, _) =>
                Divider(height: 12, color: tokens.hairline),
            itemBuilder: (_, idx) {
              final item = failures[idx];
              final reason = item.errorKey != null
                  ? BackendErrorMapper.translate(item.errorKey!, locale)
                  : l10n.unknownError;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.source,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    reason,
                    style: TextStyle(fontSize: 12, color: tokens.danger),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(l10n.confirmAction),
        ),
      ],
    ),
  );
}

/// Presents a generated 24-hour temporary direct link with one-tap copy.
Future<void> showFileLinkSheet({
  required BuildContext context,
  required String fileName,
  required FileLinkResult link,
}) {
  final tokens = context.cloudAir;
  final l10n = AppLocalizations.of(context);

  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: tokens.brandSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    LucideIcons.link2,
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
                        l10n.filesDirectLinkTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: tokens.ink,
                        ),
                      ),
                      Text(
                        fileName,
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
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tokens.canvas,
                borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
                border: Border.all(color: tokens.hairline),
              ),
              child: SelectableText(
                link.url,
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: tokens.ink,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.filesDirectLinkExpires(Formatters.fullDateTime(link.expiresAt)),
              style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: link.url));
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.filesDirectLinkCopied)),
                );
              },
              icon: const Icon(LucideIcons.copy, size: 16),
              label: Text(l10n.filesDirectLinkCopy),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SheetActionRow extends StatelessWidget {
  const _SheetActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Material(
      color: tokens.surfaceVariant.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
      child: InkWell(
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: tokens.brandSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 18, color: tokens.brand),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: tokens.inkTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
