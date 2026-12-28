import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/offline_download_models.dart';
import '../../../shared/models/storage_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../files/presentation/files_controller.dart';
import 'offline_downloads_controller.dart';

enum _DownloadSourceMode { uri, torrent }

/// Bottom sheet for creating an `aria2-next` offline download task from an
/// HTTP/HTTPS/FTP/Magnet link or a `.torrent` file (≤ 512 KiB).
///
/// Presents a compact two-column dropdown row for choosing an enabled `local`
/// storage and either its storage root or one of its existing top-level
/// directories (always including `downloads` on the default local storage).
class CreateOfflineDownloadSheet extends ConsumerStatefulWidget {
  const CreateOfflineDownloadSheet({
    super.key,
    this.initialSource,
  });

  final String? initialSource;

  /// Presents the modal sheet and returns the created [OfflineDownloadTask].
  static Future<OfflineDownloadTask?> show({
    required BuildContext context,
    String? initialSource,
  }) {
    return showModalBottomSheet<OfflineDownloadTask>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CreateOfflineDownloadSheet(initialSource: initialSource),
    );
  }

  @override
  ConsumerState<CreateOfflineDownloadSheet> createState() =>
      _CreateOfflineDownloadSheetState();
}

class _CreateOfflineDownloadSheetState
    extends ConsumerState<CreateOfflineDownloadSheet> {
  static const int _maxTorrentBytes = 512 * 1024;

  final _sourceController = TextEditingController();

  _DownloadSourceMode _mode = _DownloadSourceMode.uri;
  String? _torrentFileName;
  String? _torrentBase64;

  List<StorageInfo> _localStorages = const [];
  int? _selectedStorageId;
  List<String> _rootDirs = const [];
  String? _selectedDir;
  bool _loadingStorages = true;
  bool _loadingDirs = false;
  bool _submitting = false;
  String? _errorText;
  int _dirLoadToken = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialSource != null &&
        widget.initialSource!.trim().isNotEmpty) {
      _sourceController.text = widget.initialSource!.trim();
    }
    _loadLocalStorages();
  }

  @override
  void dispose() {
    _sourceController.dispose();
    super.dispose();
  }

  Future<void> _loadLocalStorages() async {
    final server = ref.read(authControllerProvider).server;
    if (server == null) return;
    setState(() {
      _loadingStorages = true;
      _errorText = null;
    });

    try {
      var all = ref.read(filesControllerProvider).storages;
      if (all.isEmpty) {
        all = await ref.read(filesRepositoryProvider).listStorages(server);
      }
      if (!mounted) return;
      final locals = all
          .where((s) => s.enabled && s.type.toLowerCase() == 'local')
          .toList(growable: false);

      StorageInfo? preferred;
      if (locals.isNotEmpty) {
        preferred = locals.firstWhere(
          (s) => s.isDefault,
          orElse: () => locals.first,
        );
      }

      setState(() {
        _localStorages = locals;
        _selectedStorageId = preferred?.id;
        _loadingStorages = false;
      });

      if (preferred != null) {
        await _loadRootDirsForStorage(preferred);
      }
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _loadingStorages = false;
        _errorText = BackendErrorMapper.translate(
          err.errorKey,
          Localizations.localeOf(context),
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingStorages = false;
        _errorText = AppLocalizations.of(context).networkError;
      });
    }
  }

  Future<void> _loadRootDirsForStorage(StorageInfo storage) async {
    final server = ref.read(authControllerProvider).server;
    if (server == null) return;
    final token = ++_dirLoadToken;
    setState(() {
      _loadingDirs = true;
      _rootDirs = const [];
      _selectedDir = null;
      _errorText = null;
    });
    try {
      final list = await ref.read(filesRepositoryProvider).listEntries(
            server: server,
            storageId: storage.id,
            path: '',
            sort: FileSortField.name,
            order: SortOrder.asc,
            limit: 200,
          );
      if (!mounted || token != _dirLoadToken) return;
      final names = <String>{
        if (storage.isDefault) 'downloads',
        for (final entry in list.entries)
          if (entry.isDir && !entry.path.contains('/')) entry.name,
      }.toList()
        ..sort();

      // Empty string is the storage root option; keep it first.
      final initialDir = names.isEmpty
          ? ''
          : (storage.isDefault && names.contains('downloads')
              ? 'downloads'
              : names.first);

      setState(() {
        _rootDirs = ['', ...names];
        _selectedDir = initialDir;
        _loadingDirs = false;
      });
    } catch (_) {
      if (!mounted || token != _dirLoadToken) return;
      final fallback = storage.isDefault ? const ['downloads'] : const <String>[];
      setState(() {
        _rootDirs = ['', ...fallback];
        _selectedDir = fallback.isNotEmpty ? fallback.first : '';
        _loadingDirs = false;
      });
    }
  }

  Future<void> _pickTorrentFile() async {
    final l10n = AppLocalizations.of(context);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['torrent'],
      withData: false,
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.first;
    final path = picked.path;
    if (path == null) return;

    final file = File(path);
    final size = await file.length();
    if (!mounted) return;
    if (size <= 0 || size > _maxTorrentBytes) {
      setState(() => _errorText = l10n.offlineTorrentTooLarge);
      return;
    }

    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _torrentFileName = picked.name;
      _torrentBase64 = base64Encode(bytes);
      _errorText = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context);
    final storageId = _selectedStorageId;
    if (storageId == null) {
      setState(() => _errorText = l10n.offlineNoLocalStorage);
      return;
    }

    final selectedDir = _selectedDir;
    if (selectedDir == null ||
        !DownloadLinkDetector.isValidTarget(selectedDir)) {
      setState(() => _errorText = l10n.offlineNoTargetDir);
      return;
    }
    final targetDir = selectedDir.trim();

    String source = '';
    String torrentBase64 = '';
    if (_mode == _DownloadSourceMode.uri) {
      source = _sourceController.text.trim();
      if (source.isEmpty) {
        setState(() => _errorText = l10n.offlineSourceRequired);
        return;
      }
    } else {
      torrentBase64 = _torrentBase64 ?? '';
      if (torrentBase64.isEmpty) {
        setState(() => _errorText = l10n.offlineTorrentRequired);
        return;
      }
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final created = await ref
          .read(offlineDownloadsControllerProvider.notifier)
          .createTask(
            source: source,
            torrentBase64: torrentBase64,
            storageId: storageId,
            targetPath: targetDir,
          );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        // Older Zdir5 servers reject an empty target_path with
        // validation.download_target; show an actionable upgrade hint instead.
        _errorText = targetDir.isEmpty &&
                err.errorKey == 'validation.download_target'
            ? l10n.offlineRootUnsupported
            : BackendErrorMapper.translate(
                err.errorKey,
                Localizations.localeOf(context),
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
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    final canSubmit = !_submitting &&
        !_loadingStorages &&
        !_loadingDirs &&
        _localStorages.isNotEmpty &&
        _selectedDir != null;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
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
                l10n.offlineCreateTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 14),

              // Mode switcher: URL / Magnet vs Torrent file
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeTab(
                        label: l10n.offlineSourceModeUri,
                        selected: _mode == _DownloadSourceMode.uri,
                        onTap: () =>
                            setState(() => _mode = _DownloadSourceMode.uri),
                      ),
                    ),
                    Expanded(
                      child: _ModeTab(
                        label: l10n.offlineSourceModeTorrent,
                        selected: _mode == _DownloadSourceMode.torrent,
                        onTap: () =>
                            setState(() => _mode = _DownloadSourceMode.torrent),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (_mode == _DownloadSourceMode.uri) ...[
                TextField(
                  controller: _sourceController,
                  minLines: 2,
                  maxLines: 4,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: l10n.offlineSourceUrlLabel,
                    hintText: l10n.offlineSourceUrlHint,
                    alignLabelWithHint: true,
                    suffixIcon: IconButton(
                      tooltip: l10n.offlinePasteAction,
                      icon: const Icon(LucideIcons.clipboardPaste, size: 18),
                      onPressed: () async {
                        final data =
                            await Clipboard.getData(Clipboard.kTextPlain);
                        final text = data?.text?.trim();
                        if (text != null && text.isNotEmpty && mounted) {
                          _sourceController.text = text;
                        }
                      },
                    ),
                  ),
                ),
              ] else ...[
                Material(
                  color: tokens.surfaceVariant.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _pickTorrentFile,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: tokens.brandSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              LucideIcons.fileUp,
                              size: 19,
                              color: tokens.brand,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _torrentFileName ??
                                      l10n.offlinePickTorrentAction,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  l10n.offlineTorrentLimitHint,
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
                ),
              ],

              const SizedBox(height: 14),

              // Two-column dropdown row: Local Storage + Save Directory
              if (!_loadingStorages && _localStorages.isEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    l10n.offlineNoLocalStorage,
                    style: TextStyle(fontSize: 12, color: tokens.warning),
                  ),
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _DropdownFieldCard<int>(
                        label: l10n.offlineTargetStorageLabel,
                        icon: LucideIcons.hardDrive,
                        value: _selectedStorageId,
                        loading: _loadingStorages,
                        emptyText: l10n.offlineNoLocalStorageShort,
                        items: [
                          for (final storage in _localStorages)
                            DropdownMenuItem<int>(
                              value: storage.id,
                              child: Text(
                                storage.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (id) {
                          if (id == null || id == _selectedStorageId) return;
                          final picked = _localStorages.firstWhere(
                            (s) => s.id == id,
                          );
                          setState(() => _selectedStorageId = id);
                          _loadRootDirsForStorage(picked);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _DropdownFieldCard<String>(
                        label: l10n.offlineTargetDirLabel,
                        icon: LucideIcons.folder,
                        value: _selectedDir,
                        loading: _loadingStorages || _loadingDirs,
                        emptyText: l10n.offlineNoTargetDirShort,
                        items: [
                          for (final dir in _rootDirs)
                            DropdownMenuItem<String>(
                              value: dir,
                              child: Text(
                                dir.isEmpty
                                    ? l10n.offlineTargetRootOption
                                    : dir,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (dir) {
                          if (dir == null) return;
                          setState(() {
                            _selectedDir = dir;
                            _errorText = null;
                          });
                        },
                      ),
                    ),
                  ],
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
                          : () => Navigator.of(context).pop(),
                      child: Text(l10n.cancelAction),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: canSubmit ? _submit : null,
                      icon: _submitting
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(LucideIcons.cloudDownload, size: 16),
                      label: Text(l10n.offlineCreateConfirm),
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
}

class _DropdownFieldCard<T> extends StatelessWidget {
  const _DropdownFieldCard({
    required this.label,
    required this.icon,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.loading,
    required this.emptyText,
  });

  final String label;
  final IconData icon;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final bool loading;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final hasItems = items.isNotEmpty;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
        border: Border.all(color: tokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: tokens.inkSecondary),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: 30,
            child: loading
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.brand,
                      ),
                    ),
                  )
                : !hasItems
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          emptyText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: tokens.inkTertiary,
                          ),
                        ),
                      )
                    : DropdownButtonHideUnderline(
                        child: DropdownButton<T>(
                          value: value,
                          isExpanded: true,
                          isDense: true,
                          dropdownColor: tokens.surface,
                          borderRadius: BorderRadius.circular(14),
                          icon: Icon(
                            LucideIcons.chevronDown,
                            size: 16,
                            color: tokens.inkSecondary,
                          ),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.ink,
                          ),
                          items: items,
                          onChanged: onChanged,
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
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
      color: selected ? tokens.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? tokens.brandText : tokens.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
