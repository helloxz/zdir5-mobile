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
/// Automatically filters target storages to enabled `local` storages and
/// assists with selecting a top-level destination directory.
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
  final _targetDirController = TextEditingController(text: 'downloads');

  _DownloadSourceMode _mode = _DownloadSourceMode.uri;
  String? _torrentFileName;
  String? _torrentBase64;

  List<StorageInfo> _localStorages = const [];
  int? _selectedStorageId;
  List<String> _rootDirSuggestions = const [];
  bool _loadingStorages = true;
  bool _loadingDirs = false;
  bool _submitting = false;
  String? _errorText;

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
    _targetDirController.dispose();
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
    setState(() => _loadingDirs = true);
    try {
      final list = await ref.read(filesRepositoryProvider).listEntries(
            server: server,
            storageId: storage.id,
            path: '',
            sort: FileSortField.name,
            order: SortOrder.asc,
            limit: 200,
          );
      if (!mounted) return;
      final names = <String>{
        if (storage.isDefault) 'downloads',
        for (final entry in list.entries)
          if (entry.isDir && !entry.path.contains('/')) entry.name,
      }.toList()
        ..sort();

      setState(() {
        _rootDirSuggestions = names;
        _loadingDirs = false;
        if (names.isNotEmpty &&
            !names.contains(_targetDirController.text.trim())) {
          _targetDirController.text =
              storage.isDefault && names.contains('downloads')
                  ? 'downloads'
                  : names.first;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _rootDirSuggestions = storage.isDefault ? const ['downloads'] : const [];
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

    final targetDir = _targetDirController.text.trim();
    if (!DownloadLinkDetector.isValidTopLevelTarget(targetDir)) {
      setState(() => _errorText = l10n.offlineTargetDirInvalid);
      return;
    }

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
        _errorText = BackendErrorMapper.translate(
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

              const SizedBox(height: 16),

              // Local storage selector
              Text(
                l10n.offlineTargetStorageLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: tokens.inkSecondary,
                ),
              ),
              const SizedBox(height: 8),
              if (_loadingStorages)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (_localStorages.isEmpty)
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
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final storage in _localStorages)
                      ChoiceChip(
                        label: Text(storage.name),
                        selected: _selectedStorageId == storage.id,
                        onSelected: (selected) {
                          if (!selected || _selectedStorageId == storage.id) {
                            return;
                          }
                          setState(() => _selectedStorageId = storage.id);
                          _loadRootDirsForStorage(storage);
                        },
                      ),
                  ],
                ),

              const SizedBox(height: 14),

              // Destination top-level folder
              TextField(
                controller: _targetDirController,
                decoration: InputDecoration(
                  labelText: l10n.offlineTargetDirLabel,
                  hintText: 'downloads',
                  helperText: l10n.offlineTargetDirHelper,
                  prefixIcon: const Icon(LucideIcons.folder, size: 18),
                ),
              ),
              if (_loadingDirs) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(minHeight: 2),
              ] else if (_rootDirSuggestions.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 32,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _rootDirSuggestions.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final dir = _rootDirSuggestions[idx];
                      return ActionChip(
                        label: Text('/$dir', style: const TextStyle(fontSize: 12)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          _targetDirController.text = dir;
                        },
                      );
                    },
                  ),
                ),
              ],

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
                      onPressed:
                          (_submitting || _localStorages.isEmpty) ? null : _submit,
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
