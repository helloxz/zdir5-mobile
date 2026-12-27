import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/vault_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../preview/domain/preview_classifier.dart';
import 'vault_controller.dart';

/// Action chosen from a Vault entry's bottom action sheet.
enum VaultEntryAction {
  openFolder,
  preview,
  openExternal,
  shareFile,
  rename,
  copy,
  move,
  delete,
}

/// Presents a compact Cloud Air action sheet for a single [VaultEntry].
Future<VaultEntryAction?> showVaultEntryActionSheet({
  required BuildContext context,
  required VaultEntry entry,
  required bool canWrite,
}) {
  final tokens = context.cloudAir;
  final l10n = AppLocalizations.of(context);
  final canPreview =
      !entry.isDir &&
      !entry.corrupted &&
      PreviewClassifier.classify(entry.toFileEntry()).isSupported;

  final metaParts = <String>[
    if (entry.isDir)
      l10n.filesDetailTypeFolder
    else
      Formatters.fileSize(entry.size),
    Formatters.fullDateTime(entry.modifiedAt),
  ];

  return showModalBottomSheet<VaultEntryAction>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SingleChildScrollView(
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
                entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                metaParts.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
              ),
              const SizedBox(height: 14),
              if (entry.isDir) ...[
                _VaultSheetRow(
                  icon: LucideIcons.folderOpen,
                  label: l10n.filesDetailOpenFolder,
                  primary: true,
                  onTap: () =>
                      Navigator.of(ctx).pop(VaultEntryAction.openFolder),
                ),
                const SizedBox(height: 8),
              ] else if (!entry.corrupted) ...[
                if (canPreview) ...[
                  _VaultSheetRow(
                    icon: LucideIcons.eye,
                    label: l10n.previewOpenAction,
                    primary: true,
                    onTap: () =>
                        Navigator.of(ctx).pop(VaultEntryAction.preview),
                  ),
                  const SizedBox(height: 8),
                ],
                _VaultSheetRow(
                  icon: LucideIcons.externalLink,
                  label: l10n.previewOpenExternal,
                  onTap: () =>
                      Navigator.of(ctx).pop(VaultEntryAction.openExternal),
                ),
                const SizedBox(height: 8),
                _VaultSheetRow(
                  icon: LucideIcons.share2,
                  label: l10n.previewShareFile,
                  onTap: () =>
                      Navigator.of(ctx).pop(VaultEntryAction.shareFile),
                ),
                const SizedBox(height: 8),
              ],
              if (canWrite) ...[
                _VaultSheetRow(
                  icon: LucideIcons.pencil,
                  label: l10n.filesActionRename,
                  onTap: () => Navigator.of(ctx).pop(VaultEntryAction.rename),
                ),
                const SizedBox(height: 8),
                _VaultSheetRow(
                  icon: LucideIcons.copy,
                  label: l10n.filesActionCopy,
                  onTap: () => Navigator.of(ctx).pop(VaultEntryAction.copy),
                ),
                const SizedBox(height: 8),
                _VaultSheetRow(
                  icon: LucideIcons.folderInput,
                  label: l10n.filesActionMove,
                  onTap: () => Navigator.of(ctx).pop(VaultEntryAction.move),
                ),
                const SizedBox(height: 8),
                _VaultSheetRow(
                  icon: LucideIcons.trash2,
                  label: l10n.filesActionDelete,
                  danger: true,
                  onTap: () => Navigator.of(ctx).pop(VaultEntryAction.delete),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Bottom sheet for changing the Vault master password (6–128 characters).
class VaultChangePasswordSheet extends ConsumerStatefulWidget {
  const VaultChangePasswordSheet({super.key});

  /// Presents the sheet and returns `true` if the password was updated.
  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const VaultChangePasswordSheet(),
    );
  }

  @override
  ConsumerState<VaultChangePasswordSheet> createState() =>
      _VaultChangePasswordSheetState();
}

class _VaultChangePasswordSheetState
    extends ConsumerState<VaultChangePasswordSheet> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context);
    final current = _currentCtrl.text;
    final next = _newCtrl.text;
    final confirm = _confirmCtrl.text;

    if (next.runes.length < 6 || next.runes.length > 128) {
      setState(() => _errorText = l10n.vaultPasswordLengthRule);
      return;
    }
    if (next != confirm) {
      setState(() => _errorText = l10n.settingsPasswordMismatch);
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await ref.read(vaultControllerProvider.notifier).changePassword(
            currentPassword: current,
            newPassword: next,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = BackendErrorMapper.translate(
          err.errorKey,
          Localizations.localeOf(context),
          retryAfterSeconds: err.retryAfterSeconds,
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = l10n.networkError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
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
              l10n.vaultChangePasswordTitle,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.vaultChangePasswordSubtitle,
              style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _currentCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: l10n.settingsCurrentPassword,
                prefixIcon: const Icon(LucideIcons.lock, size: 18),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure ? LucideIcons.eye : LucideIcons.eyeOff,
                    size: 18,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _newCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: l10n.settingsNewPassword,
                helperText: l10n.vaultPasswordLengthRule,
                prefixIcon: const Icon(LucideIcons.keyRound, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: l10n.settingsConfirmPassword,
                prefixIcon: const Icon(LucideIcons.check, size: 18),
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: tokens.danger.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _errorText!,
                  style: TextStyle(fontSize: 12, color: tokens.danger),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: Text(l10n.cancelAction),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(l10n.saveAction),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VaultSheetRow extends StatelessWidget {
  const _VaultSheetRow({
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
