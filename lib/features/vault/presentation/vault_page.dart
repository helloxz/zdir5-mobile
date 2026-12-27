import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../core/theme/file_type_style.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/vault_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../../shared/widgets/pro_feature_notice.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../files/presentation/widgets/file_operation_dialogs.dart';
import 'vault_controller.dart';
import 'vault_preview_pages.dart';
import 'vault_sheets.dart';

/// Administrator-only Cloud Air Encrypted Vault screen supporting:
/// - Optional biometric entry gate (`BiometricLockMode.vaultOnly`)
/// - Pro entitlement / read-only downgrade handling (store-compliant)
/// - First-time Vault initialization & password / biometric quick unlock
/// - Live server-synced idle auto-lock countdown and manual lock
/// - Directory browsing, cursor pagination, recursive search, streaming
///   single/chunked uploads, native preview, copy/move/rename/delete, and
///   master password updates.
class VaultPage extends ConsumerStatefulWidget {
  const VaultPage({super.key});

  @override
  ConsumerState<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends ConsumerState<VaultPage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  bool _showSearchBar = false;
  bool _autoGateTriggered = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 280) {
      ref.read(vaultControllerProvider.notifier).loadMore();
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
        BackendErrorMapper.translate(
          error.errorKey,
          locale,
          retryAfterSeconds: error.retryAfterSeconds,
        ),
        isError: true,
      );
    } else {
      _showSnack(AppLocalizations.of(context).networkError, isError: true);
    }
  }

  String _formatCountdown(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final mins = safe ~/ 60;
    final secs = safe % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  Future<void> _openCreateMenu() async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final chosen = await showModalBottomSheet<_VaultCreateChoice>(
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
              _CreateActionTile(
                icon: LucideIcons.upload,
                title: l10n.filesCreateUploadFiles,
                subtitle: l10n.vaultUploadEncryptedHint,
                onTap: () => Navigator.of(ctx).pop(_VaultCreateChoice.files),
              ),
              const SizedBox(height: 8),
              _CreateActionTile(
                icon: LucideIcons.imagePlus,
                title: l10n.filesCreateUploadMedia,
                subtitle: l10n.filesCreateUploadMediaSubtitle,
                onTap: () => Navigator.of(ctx).pop(_VaultCreateChoice.media),
              ),
              const SizedBox(height: 8),
              _CreateActionTile(
                icon: LucideIcons.folderPlus,
                title: l10n.filesCreateFolder,
                subtitle: l10n.filesCreateFolderSubtitle,
                onTap: () => Navigator.of(ctx).pop(_VaultCreateChoice.folder),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;

    switch (chosen) {
      case _VaultCreateChoice.files:
        await _pickAndUploadFiles();
      case _VaultCreateChoice.media:
        await _pickAndUploadMedia();
      case _VaultCreateChoice.folder:
        await _createFolder();
    }
  }

  Future<void> _pickAndUploadFiles() async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (result == null || result.files.isEmpty || !mounted) return;
    for (final picked in result.files) {
      final path = picked.path;
      if (path == null) continue;
      await _uploadSingleWithConflictRetry(
        file: File(path),
        fileName: picked.name,
      );
    }
  }

  Future<void> _pickAndUploadMedia() async {
    final picker = ImagePicker();
    final files = await picker.pickMultipleMedia();
    if (files.isEmpty || !mounted) return;
    for (final item in files) {
      final name = item.name.isNotEmpty ? item.name : p.basename(item.path);
      await _uploadSingleWithConflictRetry(
        file: File(item.path),
        fileName: name,
      );
    }
  }

  Future<void> _uploadSingleWithConflictRetry({
    required File file,
    required String fileName,
  }) async {
    final l10n = AppLocalizations.of(context);
    try {
      await ref.read(vaultControllerProvider.notifier).uploadLocalFile(
            file: file,
            fileName: fileName,
          );
      _showSnack(l10n.vaultUploadSuccess(fileName));
    } on ApiException catch (err) {
      if ((err.statusCode == 409 || err.errorKey == 'files.already_exists') &&
          mounted) {
        final overwrite = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.transfersStatusConflict),
            content: Text('$fileName\n\n${l10n.transfersConflictHint}'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l10n.transfersActionOverwrite),
              ),
            ],
          ),
        );
        if (overwrite == true && mounted) {
          try {
            await ref.read(vaultControllerProvider.notifier).uploadLocalFile(
                  file: file,
                  fileName: fileName,
                  overwrite: true,
                );
            _showSnack(l10n.vaultUploadSuccess(fileName));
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

  Future<void> _createFolder() async {
    final l10n = AppLocalizations.of(context);
    final name = await showEntryNameDialog(
      context: context,
      title: l10n.filesCreateFolder,
      hint: l10n.filesCreateFolderHint,
      confirmLabel: l10n.confirmAction,
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await ref.read(vaultControllerProvider.notifier).createFolder(name);
      _showSnack(l10n.filesCreatedSuccess(name));
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _handleEntryTap(VaultEntry entry) async {
    final state = ref.read(vaultControllerProvider);
    if (state.selectionMode) {
      ref.read(vaultControllerProvider.notifier).toggleSelection(entry.path);
      return;
    }
    if (entry.isDir) {
      if (state.searchActive) {
        setState(() => _showSearchBar = false);
        _searchController.clear();
        ref.read(vaultControllerProvider.notifier).clearSearch();
      }
      await ref.read(vaultControllerProvider.notifier).loadDirectory(entry.path);
      return;
    }
    if (entry.corrupted) {
      _showSnack(
        BackendErrorMapper.translate(
          'vault.corrupted',
          Localizations.localeOf(context),
        ),
        isError: true,
      );
      return;
    }
    final server = ref.read(authControllerProvider).server;
    if (server == null) return;
    final siblings = state.searchActive ? state.searchResults : state.entries;
    await VaultPreviewLauncher.openPreview(
      context: context,
      ref: ref,
      server: server,
      entry: entry,
      siblingEntries: siblings,
    );
  }

  Future<void> _openEntryMenu(VaultEntry entry) async {
    final state = ref.read(vaultControllerProvider);
    final server = ref.read(authControllerProvider).server;
    final action = await showVaultEntryActionSheet(
      context: context,
      entry: entry,
      canWrite: state.canWrite,
    );
    if (action == null || !mounted) return;

    final l10n = AppLocalizations.of(context);
    final controller = ref.read(vaultControllerProvider.notifier);

    switch (action) {
      case VaultEntryAction.openFolder:
        await controller.loadDirectory(entry.path);
      case VaultEntryAction.preview:
        if (server != null) {
          final siblings =
              state.searchActive ? state.searchResults : state.entries;
          await VaultPreviewLauncher.openPreview(
            context: context,
            ref: ref,
            server: server,
            entry: entry,
            siblingEntries: siblings,
          );
        }
      case VaultEntryAction.rename:
        final newName = await showEntryNameDialog(
          context: context,
          title: l10n.filesRenameTitle,
          hint: l10n.filesCreateFolderHint,
          confirmLabel: l10n.saveAction,
          initialValue: entry.name,
          selectBaseName: !entry.isDir,
        );
        if (newName == null || newName == entry.name || !mounted) return;
        try {
          await controller.renameEntry(entry, newName);
          _showSnack(l10n.filesRenamedSuccess(newName));
        } catch (err) {
          _showApiError(err);
        }
      case VaultEntryAction.copy:
        controller.stageClipboard(VaultClipboardOperation.copy, [entry.path]);
        _showSnack(l10n.filesClipboardCopied(1));
      case VaultEntryAction.move:
        controller.stageClipboard(VaultClipboardOperation.move, [entry.path]);
        _showSnack(l10n.filesClipboardMoving(1));
      case VaultEntryAction.delete:
        await _confirmDeleteSingle(entry);
    }
  }

  Future<void> _confirmDeleteSingle(VaultEntry entry) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.vaultDeleteTitle),
        content: Text(l10n.vaultDeleteConfirm(entry.name)),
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
      await ref.read(vaultControllerProvider.notifier).deleteEntry(entry);
      _showSnack(l10n.filesDeletedSuccess);
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _confirmDeleteSelected(int count) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.vaultDeleteTitle),
        content: Text(l10n.vaultDeleteBatchConfirm(count)),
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
      final res =
          await ref.read(vaultControllerProvider.notifier).deleteSelected();
      if (res != null && mounted) {
        _showSnack(l10n.filesBatchResultSummary(res.succeeded, res.failed));
      }
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _pasteClipboard() async {
    final l10n = AppLocalizations.of(context);
    try {
      final res =
          await ref.read(vaultControllerProvider.notifier).pasteClipboard();
      if (res != null && mounted) {
        _showSnack(l10n.filesBatchResultSummary(res.succeeded, res.failed));
      }
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _openVaultSettingsMenu(VaultState state) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final choice = await showModalBottomSheet<_VaultSettingsChoice>(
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
                l10n.navVault,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 12),
              if (state.canWrite) ...[
                _CreateActionTile(
                  icon: LucideIcons.keyRound,
                  title: l10n.vaultChangePasswordTitle,
                  subtitle: l10n.vaultChangePasswordSubtitle,
                  onTap: () => Navigator.of(ctx)
                      .pop(_VaultSettingsChoice.changePassword),
                ),
                const SizedBox(height: 8),
              ],
              if (state.hasSavedBiometricPassword) ...[
                _CreateActionTile(
                  icon: LucideIcons.fingerprint,
                  title: l10n.vaultClearBiometricTitle,
                  subtitle: l10n.vaultClearBiometricSubtitle,
                  onTap: () => Navigator.of(ctx)
                      .pop(_VaultSettingsChoice.clearBiometric),
                ),
                const SizedBox(height: 8),
              ],
              _CreateActionTile(
                icon: LucideIcons.lock,
                title: l10n.vaultLockNowAction,
                subtitle: l10n.vaultLockNowSubtitle,
                danger: true,
                onTap: () => Navigator.of(ctx).pop(_VaultSettingsChoice.lock),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    switch (choice) {
      case _VaultSettingsChoice.changePassword:
        final ok = await VaultChangePasswordSheet.show(context);
        if (ok == true && mounted) {
          _showSnack(l10n.vaultPasswordChangedSuccess);
        }
      case _VaultSettingsChoice.clearBiometric:
        await ref
            .read(vaultControllerProvider.notifier)
            .clearSavedBiometricPassword();
        _showSnack(l10n.vaultBiometricCleared);
      case _VaultSettingsChoice.lock:
        await ref.read(vaultControllerProvider.notifier).lock();
        _showSnack(l10n.vaultLockedSuccess);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final appLock = ref.watch(appLockControllerProvider);
    final vaultState = ref.watch(vaultControllerProvider);
    final controller = ref.read(vaultControllerProvider.notifier);

    // 1. Optional biometric gate protecting unlocked Vault content only.
    // Locked Vault screens and the lock action never go through this gate.
    if (vaultState.isUnlocked && appLock.requiresVaultBiometricGate) {
      if (!_autoGateTriggered && !appLock.authenticating) {
        _autoGateTriggered = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(appLockControllerProvider.notifier).passVaultGate(
                messages: BiometricPromptMessages.fromL10n(
                  l10n,
                  reason: l10n.biometricPromptVault,
                ),
              );
        });
      }
      return SafeArea(
        bottom: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: CloudAirCard(
                padding: const EdgeInsets.all(26),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: tokens.brandSoft,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        LucideIcons.fingerprint,
                        size: 28,
                        color: tokens.brand,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.vaultBiometricGateTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.vaultBiometricGateSubtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: tokens.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: appLock.authenticating
                            ? null
                            : () => ref
                                .read(appLockControllerProvider.notifier)
                                .passVaultGate(
                                  messages: BiometricPromptMessages.fromL10n(
                                    l10n,
                                    reason: l10n.biometricPromptVault,
                                  ),
                                ),
                        icon: const Icon(LucideIcons.fingerprint, size: 18),
                        label: Text(l10n.biometricUnlockButton),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: appLock.authenticating
                          ? null
                          : () async {
                              await controller.lock();
                              _showSnack(l10n.vaultLockedSuccess);
                            },
                      icon: const Icon(LucideIcons.lock, size: 16),
                      label: Text(l10n.vaultLockNowAction),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    _autoGateTriggered = false;

    // 2. Loading initial status
    if (vaultState.statusLoading && !vaultState.statusLoaded) {
      return SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSimpleHeader(tokens, l10n.navVault),
            const Expanded(
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
            ),
          ],
        ),
      );
    }

    // 3. Initial load error
    if (vaultState.errorKey != null &&
        !vaultState.isUnlocked &&
        !vaultState.isInitialized &&
        !vaultState.status.pro) {
      return SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSimpleHeader(tokens, l10n.navVault),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.circleAlert,
                        size: 36,
                        color: tokens.danger,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        BackendErrorMapper.translate(
                          vaultState.errorKey!,
                          Localizations.localeOf(context),
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: tokens.inkSecondary),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.tonalIcon(
                        onPressed: controller.refreshStatus,
                        icon: const Icon(LucideIcons.refreshCw, size: 15),
                        label: Text(l10n.retryAction),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // 4. Uninitialized & non-Pro -> neutral store-compliant Pro notice
    if (!vaultState.isInitialized && !vaultState.status.pro) {
      return SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSimpleHeader(tokens, l10n.navVault),
            Expanded(
              child: ProFeatureNoticeCard(
                featureTitle: l10n.vaultProNoticeTitle,
                description: l10n.proFeatureUnavailableMessage,
                icon: LucideIcons.shield,
                refreshing: vaultState.statusLoading,
                onRefresh: controller.refreshStatus,
              ),
            ),
          ],
        ),
      );
    }

    // 5. Locked or Uninitialized (Pro) -> Init / Unlock form
    if (!vaultState.isUnlocked) {
      return SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSimpleHeader(tokens, l10n.navVault),
            Expanded(
              child: _VaultAuthCard(
                initialized: vaultState.isInitialized,
                readOnly: vaultState.isReadOnly,
                hasSavedBiometricPassword: vaultState.hasSavedBiometricPassword,
              ),
            ),
          ],
        ),
      );
    }

    // 6. Unlocked Vault browser
    final displayEntries =
        vaultState.searchActive ? vaultState.searchResults : vaultState.entries;
    final isListLoading = vaultState.searchActive
        ? vaultState.searchLoading
        : vaultState.entriesLoading;

    return PopScope(
      canPop: !vaultState.selectionMode &&
          !vaultState.searchActive &&
          vaultState.currentPath.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (vaultState.selectionMode) {
          controller.exitSelectionMode();
        } else if (vaultState.searchActive) {
          setState(() => _showSearchBar = false);
          _searchController.clear();
          controller.clearSearch();
        } else if (vaultState.currentPath.isNotEmpty) {
          controller.goUp();
        }
      },
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header bar or Selection bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: vaultState.selectionMode
                  ? CloudAirCard(
                      radius: CloudAirTokens.radiusItem,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: controller.exitSelectionMode,
                            icon: Icon(LucideIcons.x, size: 18, color: tokens.ink),
                          ),
                          Expanded(
                            child: Text(
                              l10n.filesSelectionCount(
                                vaultState.selectedPaths.length,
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
                              vaultState.selectedPaths.length >=
                                      vaultState.entries.length
                                  ? l10n.filesDeselectAll
                                  : l10n.filesSelectAll,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Text(
                                l10n.navVault,
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.4,
                                  color: tokens.ink,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.success.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.clock,
                                      size: 11,
                                      color: tokens.success,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _formatCountdown(
                                        vaultState.remainingSeconds,
                                      ),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: tokens.success,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.filesSearchHint,
                          onPressed: () {
                            setState(() => _showSearchBar = !_showSearchBar);
                            if (!_showSearchBar) {
                              _searchController.clear();
                              controller.clearSearch();
                            }
                          },
                          icon: Icon(
                            _showSearchBar ? LucideIcons.x : LucideIcons.search,
                            size: 19,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        if (vaultState.canWrite)
                          IconButton(
                            tooltip: l10n.filesCreateTitle,
                            onPressed: _openCreateMenu,
                            icon: Icon(
                              LucideIcons.plus,
                              size: 20,
                              color: tokens.brand,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        IconButton(
                          tooltip: l10n.vaultLockNowAction,
                          onPressed: () async {
                            await controller.lock();
                            _showSnack(l10n.vaultLockedSuccess);
                          },
                          icon: Icon(
                            LucideIcons.lock,
                            size: 18,
                            color: tokens.inkSecondary,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          tooltip: l10n.filesMoreActionsTooltip,
                          onPressed: () => _openVaultSettingsMenu(vaultState),
                          icon: const Icon(LucideIcons.ellipsis, size: 19),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
            ),

            // Read-only notice banner when Pro downgraded
            if (vaultState.isReadOnly)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.info, size: 15, color: tokens.warning),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.vaultReadOnlyBanner,
                          style: TextStyle(fontSize: 12, color: tokens.warning),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Active upload progress bar
            if (vaultState.activeUpload != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: CloudAirCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            LucideIcons.upload,
                            size: 14,
                            color: tokens.brand,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              vaultState.activeUpload!.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: tokens.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${(vaultState.activeUpload!.fraction * 100).round()}%',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: tokens.brandText,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: vaultState.activeUpload!.fraction,
                          minHeight: 4,
                          color: tokens.brand,
                          backgroundColor: tokens.surfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Search input or Breadcrumb + Sort bar
            if (_showSearchBar)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onSubmitted: controller.search,
                  decoration: InputDecoration(
                    hintText: l10n.vaultSearchHint,
                    prefixIcon: const Icon(LucideIcons.search, size: 17),
                    suffixIcon: IconButton(
                      onPressed: () {
                        _searchController.clear();
                        controller.clearSearch();
                      },
                      icon: const Icon(LucideIcons.x, size: 16),
                    ),
                    isDense: true,
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _BreadcrumbChip(
                              label: l10n.filesRootLabel,
                              active: vaultState.currentPath.isEmpty,
                              onTap: () => controller.loadDirectory(''),
                            ),
                            for (var i = 0;
                                i < vaultState.pathSegments.length;
                                i++) ...[
                              Icon(
                                LucideIcons.chevronRight,
                                size: 14,
                                color: tokens.inkTertiary,
                              ),
                              _BreadcrumbChip(
                                label: vaultState.pathSegments[i],
                                active: i == vaultState.pathSegments.length - 1,
                                onTap: () => controller.loadDirectory(
                                  vaultState.pathSegments
                                      .sublist(0, i + 1)
                                      .join('/'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        final next = switch (vaultState.sortField) {
                          FileSortField.modified => FileSortField.name,
                          FileSortField.name => FileSortField.size,
                          FileSortField.size => FileSortField.modified,
                        };
                        controller.setSort(next);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              vaultState.sortOrder == SortOrder.asc
                                  ? LucideIcons.arrowUpNarrowWide
                                  : LucideIcons.arrowDownWideNarrow,
                              size: 14,
                              color: tokens.inkSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              switch (vaultState.sortField) {
                                FileSortField.name => l10n.filesSortName,
                                FileSortField.size => l10n.filesSortSize,
                                FileSortField.modified => l10n.filesSortModified,
                              },
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Staged clipboard paste bar
            if (vaultState.hasClipboard && vaultState.canWrite)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: CloudAirCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: tokens.brandSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          vaultState.clipboardOperation ==
                                  VaultClipboardOperation.move
                              ? LucideIcons.folderInput
                              : LucideIcons.copy,
                          size: 15,
                          color: tokens.brand,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          vaultState.clipboardOperation ==
                                  VaultClipboardOperation.move
                              ? l10n.filesClipboardMoving(
                                  vaultState.clipboardPaths.length,
                                )
                              : l10n.filesClipboardCopied(
                                  vaultState.clipboardPaths.length,
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          backgroundColor: tokens.brandSoft,
                          foregroundColor: tokens.brandText,
                          disabledBackgroundColor: tokens.surfaceVariant,
                          disabledForegroundColor: tokens.inkTertiary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed:
                            vaultState.operating ? null : _pasteClipboard,
                        child: vaultState.operating
                            ? SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: tokens.brand,
                                ),
                              )
                            : Text(l10n.filesPasteHere),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: l10n.cancelAction,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 30,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: vaultState.operating
                            ? null
                            : controller.clearClipboard,
                        icon: Icon(
                          LucideIcons.x,
                          size: 16,
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Multi-select batch actions bar
            if (vaultState.selectionMode && vaultState.canWrite)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      avatar: const Icon(LucideIcons.copy, size: 14),
                      label: Text(l10n.filesActionCopy),
                      onPressed: () {
                        final paths =
                            vaultState.selectedPaths.toList(growable: false);
                        controller.stageClipboard(
                          VaultClipboardOperation.copy,
                          paths,
                        );
                        _showSnack(l10n.filesClipboardCopied(paths.length));
                      },
                    ),
                    ActionChip(
                      avatar: const Icon(LucideIcons.folderInput, size: 14),
                      label: Text(l10n.filesActionMove),
                      onPressed: () {
                        final paths =
                            vaultState.selectedPaths.toList(growable: false);
                        controller.stageClipboard(
                          VaultClipboardOperation.move,
                          paths,
                        );
                        _showSnack(l10n.filesClipboardMoving(paths.length));
                      },
                    ),
                    ActionChip(
                      avatar: Icon(
                        LucideIcons.trash2,
                        size: 14,
                        color: tokens.danger,
                      ),
                      label: Text(
                        l10n.filesActionDelete,
                        style: TextStyle(color: tokens.danger),
                      ),
                      onPressed: () =>
                          _confirmDeleteSelected(vaultState.selectedPaths.length),
                    ),
                  ],
                ),
              ),

            // Directory / Search list
            Expanded(
              child: isListLoading && displayEntries.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : vaultState.errorKey != null && displayEntries.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.circleAlert,
                                  size: 36,
                                  color: tokens.danger,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  BackendErrorMapper.translate(
                                    vaultState.errorKey!,
                                    Localizations.localeOf(context),
                                  ),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: tokens.inkSecondary,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                FilledButton.tonalIcon(
                                  onPressed: () => vaultState.searchActive
                                      ? controller.search(vaultState.searchQuery)
                                      : controller.loadDirectory(
                                          vaultState.currentPath,
                                        ),
                                  icon: const Icon(
                                    LucideIcons.refreshCw,
                                    size: 15,
                                  ),
                                  label: Text(l10n.retryAction),
                                ),
                              ],
                            ),
                          ),
                        )
                      : displayEntries.isEmpty
                      ? RefreshIndicator(
                          onRefresh: () => vaultState.searchActive
                              ? controller.search(vaultState.searchQuery)
                              : controller.loadDirectory(vaultState.currentPath),
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(28),
                            children: [
                              const SizedBox(height: 44),
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 58,
                                      height: 58,
                                      decoration: BoxDecoration(
                                        color: tokens.brandSoft,
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Icon(
                                        vaultState.searchActive
                                            ? LucideIcons.search
                                            : LucideIcons.shieldCheck,
                                        size: 26,
                                        color: tokens.brand,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      vaultState.searchActive
                                          ? l10n.filesSearchNoResults
                                          : l10n.vaultEmptyDirTitle,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: tokens.ink,
                                      ),
                                    ),
                                    if (!vaultState.searchActive) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        l10n.vaultEmptyDirSubtitle,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: tokens.inkSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => vaultState.searchActive
                              ? controller.search(vaultState.searchQuery)
                              : controller.loadDirectory(vaultState.currentPath),
                          child: ListView.separated(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                            itemCount: displayEntries.length +
                                (vaultState.loadingMore ? 1 : 0),
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              if (index >= displayEntries.length) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 14),
                                  child: Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                );
                              }
                              final entry = displayEntries[index];
                              final selected =
                                  vaultState.selectedPaths.contains(entry.path);
                              return _VaultEntryTile(
                                entry: entry,
                                selectionMode: vaultState.selectionMode,
                                selected: selected,
                                showPathSubtitle: vaultState.searchActive,
                                onTap: () => _handleEntryTap(entry),
                                onLongPress: vaultState.canWrite
                                    ? () =>
                                        controller.toggleSelection(entry.path)
                                    : () => _openEntryMenu(entry),
                                onMenuTap: () => _openEntryMenu(entry),
                              );
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSimpleHeader(CloudAirTokens tokens, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: tokens.ink,
        ),
      ),
    );
  }
}

enum _VaultCreateChoice { files, media, folder }

enum _VaultSettingsChoice { changePassword, clearBiometric, lock }

/// Init / Unlock form displayed when the Vault is locked or uninitialized.
class _VaultAuthCard extends ConsumerStatefulWidget {
  const _VaultAuthCard({
    required this.initialized,
    required this.readOnly,
    required this.hasSavedBiometricPassword,
  });

  final bool initialized;
  final bool readOnly;
  final bool hasSavedBiometricPassword;

  @override
  ConsumerState<_VaultAuthCard> createState() => _VaultAuthCardState();
}

class _VaultAuthCardState extends ConsumerState<_VaultAuthCard> {
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _saveBiometric = false;
  bool _biometricSupported = false;
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkBiometrics() async {
    final ok = await ref
        .read(appLockControllerProvider.notifier)
        .isDeviceSupported();
    if (!mounted) return;
    setState(() => _biometricSupported = ok);
  }

  Future<void> _submitPassword() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context);
    final password = _passwordCtrl.text;

    if (password.runes.length < 6 || password.runes.length > 128) {
      setState(() => _errorText = l10n.vaultPasswordLengthRule);
      return;
    }
    if (!widget.initialized && password != _confirmCtrl.text) {
      setState(() => _errorText = l10n.settingsPasswordMismatch);
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      final controller = ref.read(vaultControllerProvider.notifier);
      if (widget.initialized) {
        await controller.unlock(
          password: password,
          saveForBiometric: _biometricSupported && _saveBiometric,
        );
      } else {
        await controller.initVault(
          password: password,
          saveForBiometric: _biometricSupported && _saveBiometric,
        );
      }
      if (!mounted) return;
      _passwordCtrl.clear();
      _confirmCtrl.clear();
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

  Future<void> _unlockBiometric() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final ok = await ref
          .read(vaultControllerProvider.notifier)
          .unlockWithBiometrics(
            messages: BiometricPromptMessages.fromL10n(
              l10n,
              reason: l10n.biometricPromptVault,
            ),
          );
      if (!mounted) return;
      if (!ok) {
        setState(() => _submitting = false);
      }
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

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: CloudAirCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: tokens.brandSoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(
                      widget.initialized
                          ? LucideIcons.lock
                          : LucideIcons.shieldPlus,
                      size: 26,
                      color: tokens.brand,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  widget.initialized
                      ? l10n.vaultLockedTitle
                      : l10n.vaultInitTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: tokens.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.initialized
                      ? (widget.readOnly
                          ? l10n.vaultLockedReadOnlySubtitle
                          : l10n.vaultLockedSubtitle)
                      : l10n.vaultInitSubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: tokens.inkSecondary,
                  ),
                ),

                // One-tap biometric quick unlock when saved in Keychain/Keystore
                if (widget.initialized &&
                    widget.hasSavedBiometricPassword &&
                    _biometricSupported) ...[
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _submitting ? null : _unlockBiometric,
                    icon: const Icon(LucideIcons.fingerprint, size: 18),
                    label: Text(l10n.vaultBiometricUnlockAction),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: Divider(color: tokens.hairline)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          l10n.vaultOrUsePassword,
                          style: TextStyle(
                            fontSize: 11,
                            color: tokens.inkTertiary,
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: tokens.hairline)),
                    ],
                  ),
                ],

                const SizedBox(height: 16),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: _obscure,
                  textInputAction: widget.initialized
                      ? TextInputAction.done
                      : TextInputAction.next,
                  onSubmitted:
                      widget.initialized ? (_) => _submitPassword() : null,
                  decoration: InputDecoration(
                    labelText: l10n.vaultPasswordLabel,
                    hintText: l10n.vaultPasswordHint,
                    prefixIcon: const Icon(LucideIcons.keyRound, size: 18),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure ? LucideIcons.eye : LucideIcons.eyeOff,
                        size: 18,
                      ),
                    ),
                  ),
                ),

                if (!widget.initialized) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirmCtrl,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submitPassword(),
                    decoration: InputDecoration(
                      labelText: l10n.settingsConfirmPassword,
                      prefixIcon: const Icon(LucideIcons.check, size: 18),
                    ),
                  ),
                ],

                if (_biometricSupported &&
                    !widget.hasSavedBiometricPassword) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () =>
                        setState(() => _saveBiometric = !_saveBiometric),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _saveBiometric,
                            onChanged: (v) =>
                                setState(() => _saveBiometric = v ?? false),
                          ),
                          Expanded(
                            child: Text(
                              l10n.vaultEnableBiometricUnlock,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: tokens.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                if (_errorText != null) ...[
                  const SizedBox(height: 10),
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

                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _submitting ? null : _submitPassword,
                  child: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          widget.initialized
                              ? l10n.vaultUnlockAction
                              : l10n.vaultInitAction,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VaultEntryTile extends StatelessWidget {
  const _VaultEntryTile({
    required this.entry,
    required this.selectionMode,
    required this.selected,
    required this.showPathSubtitle,
    required this.onTap,
    required this.onLongPress,
    required this.onMenuTap,
  });

  final VaultEntry entry;
  final bool selectionMode;
  final bool selected;
  final bool showPathSubtitle;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMenuTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
    final typeStyle = FileTypeStyleResolver.resolve(
      fileName: entry.name,
      isDir: entry.isDir,
      brightness: Theme.of(context).brightness,
    );

    final subtitle = showPathSubtitle
        ? '/${entry.path}'
        : (entry.isDir
            ? Formatters.relativeDateTime(entry.modifiedAt, isZh: isZh)
            : '${Formatters.fileSize(entry.size)} · ${Formatters.relativeDateTime(entry.modifiedAt, isZh: isZh)}');

    return CloudAirCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: selected ? tokens.brandSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        child: InkWell(
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
            child: Row(
              children: [
                if (selectionMode) ...[
                  Icon(
                    selected
                        ? LucideIcons.circleCheck
                        : LucideIcons.circle,
                    size: 20,
                    color: selected ? tokens.brand : tokens.inkTertiary,
                  ),
                  const SizedBox(width: 10),
                ],
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: typeStyle.background,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    typeStyle.icon,
                    size: 19,
                    color: typeStyle.foreground,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: entry.corrupted
                                    ? tokens.danger
                                    : tokens.ink,
                              ),
                            ),
                          ),
                          if (entry.corrupted) ...[
                            const SizedBox(width: 6),
                            Icon(
                              LucideIcons.triangleAlert,
                              size: 14,
                              color: tokens.danger,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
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
                if (!selectionMode)
                  IconButton(
                    onPressed: onMenuTap,
                    icon: Icon(
                      LucideIcons.ellipsis,
                      size: 18,
                      color: tokens.inkSecondary,
                    ),
                    tooltip: l10n.filesMoreActionsTooltip,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BreadcrumbChip extends StatelessWidget {
  const _BreadcrumbChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: active ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? tokens.ink : tokens.inkSecondary,
          ),
        ),
      ),
    );
  }
}

class _CreateActionTile extends StatelessWidget {
  const _CreateActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final accent = danger ? tokens.danger : tokens.brand;
    return Material(
      color: danger
          ? tokens.danger.withValues(alpha: 0.08)
          : tokens.surfaceVariant.withValues(alpha: 0.48),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 19, color: accent),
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
                        color: danger ? tokens.danger : tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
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
        ),
      ),
    );
  }
}
