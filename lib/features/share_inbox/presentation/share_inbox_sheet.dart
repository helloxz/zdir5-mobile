import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/share_inbox_models.dart';
import '../../../shared/models/storage_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../files/presentation/files_controller.dart';
import '../../transfers/presentation/transfer_queue_controller.dart';
import '../../vault/presentation/vault_controller.dart';
import '../data/share_inbox_service.dart';

/// Result returned when [ShareToZdirSheet] closes.
enum ShareSheetOutcome {
  cancelled,
  enqueuedToStorage,
  uploadedToVault,
}

/// Cloud Air modal sheet presented when external Android/iOS apps share files
/// (photos, videos, documents) to Zdir5.
///
/// - Regular users can upload to their bound eligible Local/S3 storage.
/// - Administrators can switch between eligible Local/S3 storages and the
///   Encrypted Vault (with inline biometric or password unlock when locked).
/// - Staged share files uploaded to Vault are deleted per file immediately upon
///   upload completion; cancelled batches are wiped immediately on dismiss.
class ShareToZdirSheet extends ConsumerStatefulWidget {
  const ShareToZdirSheet({
    super.key,
    required this.batch,
  });

  final SharedIncomingBatch batch;

  /// Presents the sheet and returns the [ShareSheetOutcome].
  static Future<ShareSheetOutcome> show({
    required BuildContext context,
    required SharedIncomingBatch batch,
  }) async {
    final result = await showModalBottomSheet<ShareSheetOutcome>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ShareToZdirSheet(batch: batch),
    );
    return result ?? ShareSheetOutcome.cancelled;
  }

  @override
  ConsumerState<ShareToZdirSheet> createState() => _ShareToZdirSheetState();
}

class _ShareToZdirSheetState extends ConsumerState<ShareToZdirSheet> {
  ShareUploadTarget _target = ShareUploadTarget.storage;

  // Storage mode state
  bool _loadingStorages = true;
  List<StorageInfo> _eligibleStorages = const [];
  int? _selectedStorageId;
  bool _loadingStorageDirs = false;
  List<String> _storageDirs = const [''];
  String _selectedStorageDir = '';

  // Vault mode state
  bool _vaultFoldersLoaded = false;
  bool _loadingVaultDirs = false;
  List<String> _vaultDirs = const [''];
  String _selectedVaultDir = '';
  final _vaultPasswordCtrl = TextEditingController();
  bool _obscureVaultPassword = true;
  bool _unlockingVault = false;
  String? _vaultAuthError;

  // Upload progress state
  bool _submitting = false;
  int _uploadingIndex = 0;
  double _currentFileProgress = 0.0;
  CancelToken? _activeCancelToken;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authControllerProvider);
    final prefs = ref.read(preferencesServiceProvider);
    if (auth.isAdmin) {
      _target = ShareUploadTarget.fromStorage(prefs.getLastShareTarget());
    } else {
      _target = ShareUploadTarget.storage;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadEligibleStorages());
      if (auth.isAdmin && _target == ShareUploadTarget.vault) {
        unawaited(_prepareVaultTab());
      }
    });
  }

  @override
  void dispose() {
    final token = _activeCancelToken;
    if (token != null && !token.isCancelled) {
      token.cancel('sheet_disposed');
    }
    _vaultPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEligibleStorages() async {
    final auth = ref.read(authControllerProvider);
    final server = auth.server;
    if (server == null) {
      if (mounted) setState(() => _loadingStorages = false);
      return;
    }

    setState(() => _loadingStorages = true);
    try {
      var all = ref.read(filesControllerProvider).storages;
      if (all.isEmpty) {
        all = await ref.read(filesRepositoryProvider).listStorages(server);
      }
      var eligible = ShareInboxEligibility.filterEligibleStorages(all);
      if (!auth.isAdmin && auth.user?.storageId != null) {
        eligible = eligible
            .where((s) => s.id == auth.user!.storageId)
            .toList(growable: false);
      }

      if (!mounted) return;
      final prefs = ref.read(preferencesServiceProvider);
      final rememberedId = prefs.getLastShareStorageId(server.id);
      int? initialId;
      if (rememberedId != null && eligible.any((s) => s.id == rememberedId)) {
        initialId = rememberedId;
      } else if (eligible.isNotEmpty) {
        final activeId = ref.read(filesControllerProvider).selectedStorage?.id;
        initialId = (activeId != null && eligible.any((s) => s.id == activeId))
            ? activeId
            : eligible.first.id;
      }

      setState(() {
        _eligibleStorages = eligible;
        _selectedStorageId = initialId;
        _loadingStorages = false;
      });

      if (initialId != null) {
        await _loadStorageDirectories(server, initialId);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _eligibleStorages = const [];
          _selectedStorageId = null;
          _loadingStorages = false;
        });
      }
    }
  }

  Future<void> _loadStorageDirectories(Server server, int storageId) async {
    setState(() {
      _loadingStorageDirs = true;
      _storageDirs = const [''];
      _selectedStorageDir = '';
    });
    try {
      final result = await ref.read(filesRepositoryProvider).listEntries(
            server: server,
            storageId: storageId,
            path: '',
            sort: FileSortField.name,
            order: SortOrder.asc,
            limit: 100,
          );
      if (!mounted || _selectedStorageId != storageId) return;
      final dirs = <String>[
        '',
        ...result.entries.where((e) => e.isDir).map((e) => e.name),
      ];
      final remembered = ref
          .read(preferencesServiceProvider)
          .getLastShareDirectory(server.id, storageId);
      setState(() {
        _storageDirs = dirs;
        _selectedStorageDir = dirs.contains(remembered) ? remembered : '';
        _loadingStorageDirs = false;
      });
    } catch (_) {
      if (mounted && _selectedStorageId == storageId) {
        setState(() {
          _storageDirs = const [''];
          _selectedStorageDir = '';
          _loadingStorageDirs = false;
        });
      }
    }
  }

  Future<void> _prepareVaultTab() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAdmin) return;
    await ref.read(vaultControllerProvider.notifier).refreshStatus();
    if (!mounted) return;
    final vaultState = ref.read(vaultControllerProvider);
    if (vaultState.isUnlocked && !_vaultFoldersLoaded) {
      await _loadVaultDirectories();
    }
  }

  Future<void> _loadVaultDirectories() async {
    final server = ref.read(authControllerProvider).server;
    if (server == null) return;
    setState(() => _loadingVaultDirs = true);
    try {
      final result = await ref.read(vaultRepositoryProvider).listEntries(
            server: server,
            path: '',
            sort: FileSortField.name,
            order: SortOrder.asc,
            limit: 100,
          );
      if (!mounted) return;
      final dirs = <String>[
        '',
        ...result.entries.where((e) => e.isDir).map((e) => e.name),
      ];
      final remembered = ref
          .read(preferencesServiceProvider)
          .getLastShareVaultDirectory(server.id);
      setState(() {
        _vaultDirs = dirs;
        _selectedVaultDir = dirs.contains(remembered) ? remembered : '';
        _vaultFoldersLoaded = true;
        _loadingVaultDirs = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _vaultDirs = const [''];
          _selectedVaultDir = '';
          _loadingVaultDirs = false;
        });
      }
    }
  }

  Future<void> _unlockVaultWithPassword() async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final pwd = _vaultPasswordCtrl.text;
    if (pwd.length < 6 || pwd.length > 128) {
      setState(() => _vaultAuthError = l10n.vaultPasswordLengthRule);
      return;
    }
    setState(() {
      _unlockingVault = true;
      _vaultAuthError = null;
    });
    try {
      await ref.read(vaultControllerProvider.notifier).unlock(password: pwd);
      _vaultPasswordCtrl.clear();
      if (!mounted) return;
      setState(() => _unlockingVault = false);
      await _loadVaultDirectories();
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _unlockingVault = false;
        _vaultAuthError = BackendErrorMapper.translate(
          err.errorKey,
          locale,
          retryAfterSeconds: err.retryAfterSeconds,
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _unlockingVault = false;
        _vaultAuthError = l10n.networkError;
      });
    }
  }

  Future<void> _unlockVaultWithBiometrics() async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    setState(() {
      _unlockingVault = true;
      _vaultAuthError = null;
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
      setState(() {
        _unlockingVault = false;
        if (!ok) _vaultAuthError = l10n.biometricUnavailableOrCancelled;
      });
      if (ok) {
        await _loadVaultDirectories();
      }
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _unlockingVault = false;
        _vaultAuthError = BackendErrorMapper.translate(
          err.errorKey,
          locale,
          retryAfterSeconds: err.retryAfterSeconds,
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _unlockingVault = false;
        _vaultAuthError = l10n.networkError;
      });
    }
  }

  Future<void> _submitToStorage() async {
    final server = ref.read(authControllerProvider).server;
    final storage = _eligibleStorages
        .where((s) => s.id == _selectedStorageId)
        .firstOrNull;
    if (server == null || storage == null) return;

    setState(() => _submitting = true);
    final prefs = ref.read(preferencesServiceProvider);
    await prefs.setLastShareTarget(ShareUploadTarget.storage.name);
    await prefs.setLastShareStorageId(server.id, storage.id);
    await prefs.setLastShareDirectory(server.id, storage.id, _selectedStorageDir);

    final items = widget.batch.files
        .map(
          (f) => UploadQueueItem(
            localPath: f.path,
            fileName: f.name,
            sizeBytes: f.size,
          ),
        )
        .toList(growable: false);

    final count = await ref.read(transferQueueControllerProvider.notifier).enqueueUploads(
          storage: storage,
          directory: _selectedStorageDir,
          items: items,
        );

    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.shareInboxQueuedSuccess(count))),
    );
    Navigator.of(context).pop(ShareSheetOutcome.enqueuedToStorage);
  }

  Future<void> _submitToVault() async {
    final server = ref.read(authControllerProvider).server;
    final vaultState = ref.read(vaultControllerProvider);
    if (server == null || !vaultState.isUnlocked || !vaultState.canWrite) return;

    final prefs = ref.read(preferencesServiceProvider);
    await prefs.setLastShareTarget(ShareUploadTarget.vault.name);
    await prefs.setLastShareVaultDirectory(server.id, _selectedVaultDir);

    final repo = ref.read(vaultRepositoryProvider);
    final vaultCtrl = ref.read(vaultControllerProvider.notifier);
    final files = widget.batch.files;

    setState(() {
      _submitting = true;
      _uploadingIndex = 0;
      _currentFileProgress = 0.0;
    });

    var succeeded = 0;
    var failed = 0;
    String? lastErrorKey;

    for (var i = 0; i < files.length; i++) {
      if (!mounted) break;
      final item = files[i];
      final cancelToken = CancelToken();
      _activeCancelToken = cancelToken;

      setState(() {
        _uploadingIndex = i;
        _currentFileProgress = 0.0;
      });

      try {
        await repo.uploadFile(
          server: server,
          directory: _selectedVaultDir,
          file: File(item.path),
          fileName: item.name,
          cancelToken: cancelToken,
          onProgress: (sent, total) {
            if (!mounted || total <= 0) return;
            setState(() {
              _currentFileProgress = (sent / total).clamp(0.0, 1.0);
            });
          },
        );
        succeeded++;
        vaultCtrl.touchActivity();
      } on ApiException catch (err) {
        if (err.errorKey == 'vault.locked') {
          unawaited(vaultCtrl.refreshStatus());
          failed += files.length - i;
          lastErrorKey = err.errorKey;
          break;
        }
        failed++;
        lastErrorKey = err.errorKey;
      } catch (_) {
        failed++;
      } finally {
        // Delete each staged file immediately once processed so Vault media
        // never lingers on disk.
        await ShareInboxService.cleanupStagedFile(item.path);
      }
    }

    _activeCancelToken = null;
    if (succeeded > 0 && vaultState.currentPath == _selectedVaultDir) {
      unawaited(vaultCtrl.loadDirectory(_selectedVaultDir));
    }

    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final messenger = ScaffoldMessenger.of(context);

    if (failed == 0 && succeeded > 0) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.shareInboxVaultUploadDone(succeeded))),
      );
    } else if (succeeded > 0) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.shareInboxVaultUploadPartial(succeeded, failed)),
          backgroundColor: context.cloudAir.warning,
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            lastErrorKey != null
                ? BackendErrorMapper.translate(lastErrorKey, locale)
                : l10n.networkError,
          ),
          backgroundColor: context.cloudAir.danger,
        ),
      );
    }

    Navigator.of(context).pop(ShareSheetOutcome.uploadedToVault);
  }

  IconData _iconForIncoming(SharedIncomingFile file) {
    final mime = (file.mimeType ?? '').toLowerCase();
    if (mime.startsWith('image/')) return LucideIcons.image;
    if (mime.startsWith('video/')) return LucideIcons.film;
    if (mime.startsWith('audio/')) return LucideIcons.music;
    return LucideIcons.file;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authControllerProvider);
    final vaultState = auth.isAdmin ? ref.watch(vaultControllerProvider) : null;
    final appLock = ref.watch(appLockControllerProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final canSubmitStorage = !_submitting &&
        !_loadingStorages &&
        _selectedStorageId != null &&
        _eligibleStorages.isNotEmpty;
    final canSubmitVault = !_submitting &&
        vaultState != null &&
        vaultState.isUnlocked &&
        vaultState.canWrite &&
        !appLock.requiresVaultBiometricGate;

    return PopScope(
      canPop: !_submitting,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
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

              // Title & summary
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.shareInboxTitle,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: tokens.ink,
                      ),
                    ),
                  ),
                  Text(
                    l10n.shareInboxFileSummary(
                      widget.batch.files.length,
                      Formatters.fileSize(widget.batch.totalBytes),
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tokens.inkSecondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Compact file preview strip (up to 3 items)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0;
                        i < widget.batch.files.length && i < 3;
                        i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            _iconForIncoming(widget.batch.files[i]),
                            size: 15,
                            color: tokens.brand,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.batch.files[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: tokens.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            Formatters.fileSize(widget.batch.files[i].size),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: tokens.inkSecondary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (widget.batch.files.length > 3) ...[
                      const SizedBox(height: 4),
                      Text(
                        '+${widget.batch.files.length - 3} ...',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Admin target switch: Files (Local/S3) vs Encrypted Vault
              if (auth.isAdmin) ...[
                const SizedBox(height: 14),
                _TargetSegmentPill(
                  selected: _target,
                  enabled: !_submitting,
                  storageLabel: l10n.shareInboxTargetStorage,
                  vaultLabel: l10n.shareInboxTargetVault,
                  onChanged: (next) {
                    if (next == _target) return;
                    setState(() {
                      _target = next;
                      _vaultAuthError = null;
                    });
                    if (next == ShareUploadTarget.vault) {
                      unawaited(_prepareVaultTab());
                    }
                  },
                ),
              ],

              const SizedBox(height: 14),

              // Target body
              if (_target == ShareUploadTarget.storage || !auth.isAdmin)
                _buildStorageTargetBody(tokens, l10n)
              else
                _buildVaultTargetBody(tokens, l10n, vaultState!, appLock),

              // Live Vault upload progress bar
              if (_submitting && _target == ShareUploadTarget.vault) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.shareInboxVaultUploading(
                          _uploadingIndex + 1,
                          widget.batch.files.length,
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.ink,
                        ),
                      ),
                    ),
                    Text(
                      '${(_currentFileProgress * 100).round()}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: tokens.brand,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: _currentFileProgress > 0 ? _currentFileProgress : null,
                    minHeight: 6,
                    backgroundColor: tokens.surfaceVariant,
                    valueColor: AlwaysStoppedAnimation<Color>(tokens.brand),
                  ),
                ),
              ],

              const SizedBox(height: 18),

              // Footer buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context)
                              .pop(ShareSheetOutcome.cancelled),
                      child: Text(l10n.cancelAction),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _target == ShareUploadTarget.storage || !auth.isAdmin
                          ? (canSubmitStorage ? _submitToStorage : null)
                          : (canSubmitVault ? _submitToVault : null),
                      icon: Icon(
                        _target == ShareUploadTarget.vault && auth.isAdmin
                            ? LucideIcons.shieldCheck
                            : LucideIcons.upload,
                        size: 16,
                      ),
                      label: Text(
                        _target == ShareUploadTarget.vault && auth.isAdmin
                            ? l10n.shareInboxVaultUploadAction
                            : l10n.shareInboxUploadAction,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStorageTargetBody(CloudAirTokens tokens, AppLocalizations l10n) {
    if (_loadingStorages) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.2)),
      );
    }

    if (_eligibleStorages.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.info, size: 16, color: tokens.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.shareInboxNoEligibleStorage,
                style: TextStyle(fontSize: 12.5, color: tokens.warning),
              ),
            ),
          ],
        ),
      );
    }

    final server = ref.read(authControllerProvider).server;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: DropdownButtonFormField<int>(
            initialValue: _selectedStorageId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.shareInboxStorageLabel,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
            items: _eligibleStorages
                .map(
                  (s) => DropdownMenuItem<int>(
                    value: s.id,
                    child: Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                )
                .toList(growable: false),
            onChanged: _submitting || _eligibleStorages.length <= 1
                ? null
                : (nextId) {
                    if (nextId == null || nextId == _selectedStorageId) return;
                    setState(() => _selectedStorageId = nextId);
                    if (server != null) {
                      unawaited(_loadStorageDirectories(server, nextId));
                    }
                  },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: DropdownButtonFormField<String>(
            key: ValueKey('storage_dirs_${_selectedStorageId}_$_selectedStorageDir'),
            initialValue: _storageDirs.contains(_selectedStorageDir)
                ? _selectedStorageDir
                : '',
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.shareInboxFolderLabel,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
            items: _storageDirs
                .map(
                  (dir) => DropdownMenuItem<String>(
                    value: dir,
                    child: Text(
                      dir.isEmpty ? l10n.shareInboxRootFolder : '/$dir',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                )
                .toList(growable: false),
            onChanged: _submitting || _loadingStorageDirs
                ? null
                : (nextDir) {
                    if (nextDir == null) return;
                    setState(() => _selectedStorageDir = nextDir);
                  },
          ),
        ),
      ],
    );
  }

  Widget _buildVaultTargetBody(
    CloudAirTokens tokens,
    AppLocalizations l10n,
    VaultState vaultState,
    AppLockState appLock,
  ) {
    // Biometric Vault gate
    if (appLock.requiresVaultBiometricGate) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tokens.surfaceVariant.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(LucideIcons.fingerprint, size: 17, color: tokens.brand),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.vaultBiometricGateSubtitle,
                    style: TextStyle(fontSize: 12.5, color: tokens.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: appLock.authenticating
                  ? null
                  : () async {
                      final passed = await ref
                          .read(appLockControllerProvider.notifier)
                          .passVaultGate(
                            messages: BiometricPromptMessages.fromL10n(
                              l10n,
                              reason: l10n.biometricPromptVault,
                            ),
                          );
                      if (passed && mounted) {
                        await _prepareVaultTab();
                      }
                    },
              icon: const Icon(LucideIcons.fingerprint, size: 16),
              label: Text(l10n.biometricUnlockButton),
            ),
          ],
        ),
      );
    }

    if (vaultState.statusLoading && !vaultState.statusLoaded) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.2)),
      );
    }

    if (!vaultState.isInitialized) {
      return _buildNoticeBanner(
        tokens: tokens,
        color: tokens.warning,
        icon: LucideIcons.shieldAlert,
        text: l10n.shareInboxVaultUnavailable,
      );
    }

    if (vaultState.isReadOnly) {
      return _buildNoticeBanner(
        tokens: tokens,
        color: tokens.warning,
        icon: LucideIcons.info,
        text: l10n.shareInboxVaultReadOnly,
      );
    }

    // Inline Vault unlock when locked
    if (!vaultState.isUnlocked) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tokens.surfaceVariant.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(LucideIcons.lock, size: 15, color: tokens.brand),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.shareInboxVaultLockedHint,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.ink,
                    ),
                  ),
                ),
              ],
            ),
            if (vaultState.hasSavedBiometricPassword) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: _unlockingVault ? null : _unlockVaultWithBiometrics,
                icon: const Icon(LucideIcons.fingerprint, size: 16),
                label: Text(l10n.vaultBiometricUnlockAction),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _vaultPasswordCtrl,
                    obscureText: _obscureVaultPassword,
                    enabled: !_unlockingVault,
                    onSubmitted: (_) => _unlockVaultWithPassword(),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.vaultPasswordHint,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscureVaultPassword = !_obscureVaultPassword,
                        ),
                        icon: Icon(
                          _obscureVaultPassword
                              ? LucideIcons.eye
                              : LucideIcons.eyeOff,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    backgroundColor: tokens.brandSoft,
                    foregroundColor: tokens.brandText,
                  ),
                  onPressed: _unlockingVault ? null : _unlockVaultWithPassword,
                  child: _unlockingVault
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.brand,
                          ),
                        )
                      : Text(l10n.biometricUnlockButton),
                ),
              ],
            ),
            if (_vaultAuthError != null) ...[
              const SizedBox(height: 8),
              Text(
                _vaultAuthError!,
                style: TextStyle(fontSize: 12, color: tokens.danger),
              ),
            ],
          ],
        ),
      );
    }

    // Unlocked Vault folder picker
    if (!_vaultFoldersLoaded && !_loadingVaultDirs) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_vaultFoldersLoaded && !_loadingVaultDirs) {
          unawaited(_loadVaultDirectories());
        }
      });
    }

    return DropdownButtonFormField<String>(
      key: ValueKey('vault_dirs_$_selectedVaultDir'),
      initialValue:
          _vaultDirs.contains(_selectedVaultDir) ? _selectedVaultDir : '',
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l10n.shareInboxFolderLabel,
        prefixIcon: Icon(LucideIcons.shield, size: 16, color: tokens.brand),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
      items: _vaultDirs
          .map(
            (dir) => DropdownMenuItem<String>(
              value: dir,
              child: Text(
                dir.isEmpty ? l10n.shareInboxRootFolder : '/$dir',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
          )
          .toList(growable: false),
      onChanged: _submitting || _loadingVaultDirs
          ? null
          : (nextDir) {
              if (nextDir == null) return;
              setState(() => _selectedVaultDir = nextDir);
            },
    );
  }

  Widget _buildNoticeBanner({
    required CloudAirTokens tokens,
    required Color color,
    required IconData icon,
    required String text,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12.5, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _TargetSegmentPill extends StatelessWidget {
  const _TargetSegmentPill({
    required this.selected,
    required this.enabled,
    required this.storageLabel,
    required this.vaultLabel,
    required this.onChanged,
  });

  final ShareUploadTarget selected;
  final bool enabled;
  final String storageLabel;
  final String vaultLabel;
  final ValueChanged<ShareUploadTarget> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentButton(
              icon: LucideIcons.folder,
              label: storageLabel,
              active: selected == ShareUploadTarget.storage,
              onTap: enabled ? () => onChanged(ShareUploadTarget.storage) : null,
            ),
          ),
          Expanded(
            child: _SegmentButton(
              icon: LucideIcons.shield,
              label: vaultLabel,
              active: selected == ShareUploadTarget.vault,
              onTap: enabled ? () => onChanged(ShareUploadTarget.vault) : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.icon,
    required this.label,
    required this.active,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Material(
      color: active ? tokens.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? tokens.brand : tokens.inkSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? tokens.brandText : tokens.inkSecondary,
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
