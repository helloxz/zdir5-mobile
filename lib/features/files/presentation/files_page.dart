import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../core/config/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_destinations.dart';
import '../../../core/storage/preferences_service.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/file_operations_models.dart';
import '../../../shared/models/storage_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../preview/domain/preview_classifier.dart';
import '../../preview/presentation/preview_launcher.dart';
import '../../shares/presentation/share_form_sheet.dart';
import '../../transfers/presentation/transfer_queue_controller.dart';
import 'file_search_page.dart';
import 'files_controller.dart';
import 'widgets/file_detail_panel.dart';
import 'widgets/file_operation_dialogs.dart';
import 'widgets/file_thumbnail_badge.dart';

/// Primary Cloud Air file browser implementing:
/// - Role-aware storage switcher in the header (hidden for regular users)
/// - Header search trigger gated by `storage.capabilities.search` and inline
///   tappable sort summary bar
/// - Breadcrumb navigation with auto-scroll and right-swipe back-to-parent
/// - Cursor-paginated Sliver list & grid views with lazy disk-cached thumbnails
/// - Full M3 file operations (create, rename, copy/move clipboard, batch ops,
///   archive extract/compress with live task polling, and 24h direct links)
/// - Tablet landscape Master-Detail dual-pane layout
class FilesPage extends ConsumerStatefulWidget {
  const FilesPage({super.key});

  @override
  ConsumerState<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends ConsumerState<FilesPage> {
  static const double _swipeTriggerDistance = 72.0;
  static const double _swipeTriggerVelocity = 550.0;
  static const double _swipeMaxOffset = 92.0;

  final _scrollController = ScrollController();
  final _swipeDxNotifier = ValueNotifier<double>(0);
  final _isScrolledNotifier = ValueNotifier<bool>(false);
  final _scrollViewKey = GlobalKey();
  final _revealEntryKey = GlobalKey();
  bool _swipeHapticFired = false;
  int _handledRevealScrollToken = 0;
  int _handledRevealFeedbackId = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _handleRevealState(ref.read(filesControllerProvider));
    });
  }

  /// Reacts to locate requests from the transfer center / offline downloads.
  ///
  /// Handles both state transitions while mounted and a pending locate result
  /// present when this page is freshly mounted after tab navigation.
  void _handleRevealState(FilesState filesState) {
    final feedback = filesState.revealFeedback;
    if (feedback != null && feedback.id != _handledRevealFeedbackId) {
      _handledRevealFeedbackId = feedback.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showRevealFeedback(feedback);
        ref.read(filesControllerProvider.notifier).consumeRevealFeedback();
      });
    }

    final revealedPath = filesState.revealedEntryPath;
    if (revealedPath != null &&
        filesState.revealScrollToken != _handledRevealScrollToken) {
      _handledRevealScrollToken = filesState.revealScrollToken;
      _scheduleRevealScroll(revealedPath);
    }
  }

  void _showRevealFeedback(FileRevealFeedback feedback) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final message = switch (feedback.outcome) {
      FileRevealOutcome.notFound => l10n.filesRevealNotFound(feedback.entryName),
      FileRevealOutcome.storageUnavailable =>
        l10n.filesRevealStorageUnavailable,
      FileRevealOutcome.directoryUnavailable =>
        l10n.filesRevealDirectoryUnavailable,
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: feedback.outcome == FileRevealOutcome.notFound
            ? null
            : tokens.danger,
      ),
    );
  }

  void _scheduleRevealScroll(String entryPath) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final filesState = ref.read(filesControllerProvider);
      if (filesState.revealedEntryPath != entryPath) return;
      final index = filesState.entries.indexWhere((e) => e.path == entryPath);
      if (index < 0 || !_scrollController.hasClients) return;
      final targetOffset = _estimateRevealOffset(filesState, index);
      unawaited(_animateToReveal(targetOffset));
    });
  }

  double _estimateRevealOffset(FilesState filesState, int index) {
    final position = _scrollController.position;
    final viewportHeight = position.viewportDimension;
    final fullWidth = MediaQuery.sizeOf(context).width;
    final scrollWidth = _scrollViewKey.currentContext?.size?.width ?? fullWidth;
    final showSortMetaRow = !filesState.loadingStorages &&
        !filesState.loadingEntries &&
        filesState.errorKey == null &&
        filesState.selectedStorage != null;
    var headerHeight = 4.0;
    if (showSortMetaRow) headerHeight += 34;
    if (filesState.activeArchiveTask != null) headerHeight += 72;

    if (filesState.viewMode == FileViewMode.grid) {
      final crossAxisCount = fullWidth >= 1150
          ? 4
          : (fullWidth >= AppConstants.phoneMaxWidth ? 3 : 2);
      const horizontalPadding = 32.0;
      const spacing = 12.0;
      final usableWidth =
          (scrollWidth - horizontalPadding - spacing * (crossAxisCount - 1))
              .clamp(1.0, double.infinity);
      final itemWidth = usableWidth / crossAxisCount;
      final itemHeight = itemWidth / 0.98;
      final rowIndex = index ~/ crossAxisCount;
      return headerHeight +
          rowIndex * (itemHeight + spacing) -
          viewportHeight * 0.25;
    }

    const rowHeight = 64.0;
    return headerHeight + index * rowHeight - viewportHeight * 0.3;
  }

  Future<void> _animateToReveal(double estimatedOffset) async {
    if (!mounted || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    final target = estimatedOffset.clamp(0.0, position.maxScrollExtent);
    await _scrollController.animateTo(
      target.toDouble(),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
    if (!mounted) return;
    final targetContext = _revealEntryKey.currentContext;
    if (targetContext != null && targetContext.mounted) {
      await Scrollable.ensureVisible(
        targetContext,
        alignment: 0.3,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _swipeDxNotifier.dispose();
    _isScrolledNotifier.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final scrolled = position.pixels > 2;
    if (scrolled != _isScrolledNotifier.value) {
      _isScrolledNotifier.value = scrolled;
    }
    if (position.pixels >= position.maxScrollExtent - 320) {
      ref.read(filesControllerProvider.notifier).loadMore();
    }
  }

  void _onSwipeBackStart(DragStartDetails details) {
    _swipeHapticFired = false;
    if (_swipeDxNotifier.value != 0) {
      _swipeDxNotifier.value = 0;
    }
  }

  void _onSwipeBackUpdate(DragUpdateDetails details) {
    final current = _swipeDxNotifier.value;
    final next = (current + details.delta.dx).clamp(0.0, _swipeMaxOffset);
    if (next >= _swipeTriggerDistance && !_swipeHapticFired) {
      _swipeHapticFired = true;
      HapticFeedback.lightImpact();
    } else if (next < _swipeTriggerDistance * 0.8) {
      _swipeHapticFired = false;
    }
    if (next != current) {
      _swipeDxNotifier.value = next;
    }
  }

  void _onSwipeBackEnd(DragEndDetails details) {
    final dx = _swipeDxNotifier.value;
    final velocity = details.primaryVelocity ?? 0;
    final shouldGoUp =
        dx >= _swipeTriggerDistance ||
        (dx >= 24 && velocity >= _swipeTriggerVelocity);
    _swipeHapticFired = false;
    _swipeDxNotifier.value = 0;
    if (shouldGoUp) {
      ref.read(filesControllerProvider.notifier).goUp();
    }
  }

  void _resetSwipeBack() {
    _swipeHapticFired = false;
    if (_swipeDxNotifier.value != 0) {
      _swipeDxNotifier.value = 0;
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    final tokens = context.cloudAir;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? tokens.danger : null,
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

  Future<void> _openSearch({
    required Server server,
    required StorageInfo storage,
    required bool isAdmin,
    required String currentPath,
  }) async {
    final targetDir = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => FileSearchPage(
          server: server,
          storage: storage,
          isAdmin: isAdmin,
          initialScopePath: currentPath,
        ),
      ),
    );
    if (targetDir != null && mounted) {
      await ref.read(filesControllerProvider.notifier).openDirectory(targetDir);
    }
  }

  Future<void> _showStoragePicker(FilesState filesState) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final selectedId = filesState.selectedStorage?.id;

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) {
        final maxSheetHeight = MediaQuery.sizeOf(ctx).height * 0.65;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: SafeArea(
            top: false,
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
                    l10n.filesSwitchStorageTitle,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: filesState.storages.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final storage = filesState.storages[index];
                        final selected = storage.id == selectedId;
                        return _StorageOptionTile(
                          storage: storage,
                          typeLabel: _storageTypeLabel(l10n, storage.type),
                          typeIcon: _storageTypeIcon(storage.type),
                          selected: selected,
                          onTap: () {
                            Navigator.of(ctx).pop();
                            if (!selected) {
                              ref
                                  .read(filesControllerProvider.notifier)
                                  .selectStorage(storage);
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static IconData _storageTypeIcon(String type) {
    return switch (type.toLowerCase()) {
      'local' => LucideIcons.hardDrive,
      's3' => LucideIcons.cloud,
      'webdav' => LucideIcons.globe,
      'sftp' => LucideIcons.server,
      '115' => LucideIcons.database,
      _ => LucideIcons.hardDrive,
    };
  }

  static String _storageTypeLabel(AppLocalizations l10n, String type) {
    return switch (type.toLowerCase()) {
      'local' => l10n.filesStorageTypeLocal,
      's3' => l10n.filesStorageTypeS3,
      'webdav' => l10n.filesStorageTypeWebdav,
      'sftp' => l10n.filesStorageTypeSftp,
      '115' => l10n.filesStorageType115,
      _ => type.toUpperCase(),
    };
  }

  Future<void> _showSortPicker(FilesState filesState) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;

    await showModalBottomSheet<void>(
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
                l10n.filesSortTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 12),
              for (final field in FileSortField.values) ...[
                _SortOptionTile(
                  label: _sortFieldLabel(l10n, field),
                  selected: filesState.sortField == field,
                  order: filesState.sortField == field
                      ? filesState.sortOrder
                      : null,
                  onTap: () {
                    final nextOrder = filesState.sortField == field
                        ? filesState.sortOrder.toggled
                        : (field == FileSortField.name
                            ? SortOrder.asc
                            : SortOrder.desc);
                    Navigator.of(ctx).pop();
                    ref
                        .read(filesControllerProvider.notifier)
                        .setSort(field, nextOrder);
                  },
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ---------- M3 Operation Handlers ----------

  Future<void> _handleCreate(
    StorageInfo storage,
    String currentPath,
  ) async {
    final l10n = AppLocalizations.of(context);
    final kind = await showCreateMenuSheet(
      context: context,
      capabilities: storage.capabilities,
    );
    if (kind == null || !mounted) return;

    if (kind == CreateEntryKind.uploadFiles) {
      await _pickAndEnqueueFiles(storage, currentPath);
      return;
    }
    if (kind == CreateEntryKind.uploadMedia) {
      await _pickAndEnqueueMedia(storage, currentPath);
      return;
    }

    final name = await showEntryNameDialog(
      context: context,
      title: kind == CreateEntryKind.folder
          ? l10n.filesCreateFolder
          : l10n.filesCreateFile,
      hint: kind == CreateEntryKind.folder
          ? l10n.filesCreateFolderHint
          : l10n.filesCreateFileHint,
      confirmLabel: l10n.filesCreateAction,
    );
    if (name == null || !mounted) return;

    try {
      final notifier = ref.read(filesControllerProvider.notifier);
      if (kind == CreateEntryKind.folder) {
        await notifier.createDirectory(name);
      } else {
        await notifier.createFile(name);
      }
      _showSnack(l10n.filesCreatedSuccess(name));
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _pickAndEnqueueFiles(
    StorageInfo storage,
    String currentPath,
  ) async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (result == null || result.files.isEmpty || !mounted) return;

    final items = <UploadQueueItem>[];
    for (final picked in result.files) {
      final path = picked.path;
      if (path == null || path.isEmpty) continue;
      final file = File(path);
      if (!await file.exists()) continue;
      final size = await file.length();
      items.add(
        UploadQueueItem(
          localPath: path,
          fileName: picked.name.isNotEmpty ? picked.name : p.basename(path),
          sizeBytes: size,
        ),
      );
    }
    if (items.isEmpty || !mounted) return;
    await _enqueueUploadsWithFeedback(storage, currentPath, items);
  }

  Future<void> _pickAndEnqueueMedia(
    StorageInfo storage,
    String currentPath,
  ) async {
    final picked = await ImagePicker().pickMultipleMedia();
    if (picked.isEmpty || !mounted) return;

    final items = <UploadQueueItem>[];
    for (final media in picked) {
      final file = File(media.path);
      if (!await file.exists()) continue;
      final size = await file.length();
      items.add(
        UploadQueueItem(
          localPath: media.path,
          fileName:
              media.name.isNotEmpty ? media.name : p.basename(media.path),
          sizeBytes: size,
        ),
      );
    }
    if (items.isEmpty || !mounted) return;
    await _enqueueUploadsWithFeedback(storage, currentPath, items);
  }

  Future<void> _enqueueUploadsWithFeedback(
    StorageInfo storage,
    String currentPath,
    List<UploadQueueItem> items,
  ) async {
    final added = await ref
        .read(transferQueueControllerProvider.notifier)
        .enqueueUploads(
          storage: storage,
          directory: currentPath,
          items: items,
        );
    if (!mounted || added <= 0) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.transfersEnqueuedUploads(added)),
        action: SnackBarAction(
          label: l10n.transfersViewQueue,
          onPressed: () {
            if (mounted) context.go(AppDestination.transfers.routePath);
          },
        ),
      ),
    );
  }

  Future<void> _enqueueDownloadsWithFeedback(
    StorageInfo storage,
    List<FileEntry> entries,
  ) async {
    final added = await ref
        .read(transferQueueControllerProvider.notifier)
        .enqueueDownloads(
          storage: storage,
          entries: entries,
        );
    if (!mounted || added <= 0) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.transfersEnqueuedDownloads(added)),
        action: SnackBarAction(
          label: l10n.transfersViewQueue,
          onPressed: () {
            if (mounted) context.go(AppDestination.transfers.routePath);
          },
        ),
      ),
    );
  }

  Future<void> _handleRename(FileEntry entry) async {
    final l10n = AppLocalizations.of(context);
    final newName = await showEntryNameDialog(
      context: context,
      title: l10n.filesRenameTitle,
      hint: entry.name,
      confirmLabel: l10n.saveAction,
      initialValue: entry.name,
      selectBaseName: !entry.isDir,
    );
    if (newName == null || newName == entry.name || !mounted) return;

    try {
      await ref.read(filesControllerProvider.notifier).renameEntry(
            entry,
            newName,
          );
      _showSnack(l10n.filesRenamedSuccess(newName));
    } on ApiException catch (err) {
      if (err.errorKey == 'validation.public_unpublish_required' && mounted) {
        final confirmed = await showPublicUnpublishConfirmDialog(context);
        if (confirmed && mounted) {
          try {
            await ref.read(filesControllerProvider.notifier).renameEntry(
                  entry,
                  newName,
                  confirmUnpublish: true,
                );
            _showSnack(l10n.filesRenamedSuccess(newName));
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

  Future<void> _handleDeleteSingle(
    FileEntry entry,
    StorageCapabilities caps,
    bool isAdmin,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDeleteConfirmDialog(
      context: context,
      count: 1,
      singleName: entry.name,
      includesDirectory: entry.isDir,
      supportsTrash: caps.trash,
      isAdmin: isAdmin,
    );
    if (!confirmed || !mounted) return;

    try {
      await ref.read(filesControllerProvider.notifier).deleteSingleEntry(entry);
      _showSnack(l10n.filesDeletedSuccess);
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _handleDeleteSelected(
    FilesState filesState,
    StorageCapabilities caps,
    bool isAdmin,
  ) async {
    final l10n = AppLocalizations.of(context);
    final items = filesState.selectedEntries;
    if (items.isEmpty) return;

    final confirmed = await showDeleteConfirmDialog(
      context: context,
      count: items.length,
      singleName: items.length == 1 ? items.first.name : null,
      includesDirectory: items.any((e) => e.isDir),
      supportsTrash: caps.trash,
      isAdmin: isAdmin,
    );
    if (!confirmed || !mounted) return;

    try {
      final result = await ref
          .read(filesControllerProvider.notifier)
          .deleteSelectedEntries();
      if (!mounted) return;
      if (result.hasFailures) {
        await showBatchFailuresDialog(context: context, result: result);
      } else {
        _showSnack(l10n.filesDeletedSuccess);
      }
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _handlePasteClipboard() async {
    final l10n = AppLocalizations.of(context);
    try {
      final result =
          await ref.read(filesControllerProvider.notifier).pasteClipboard();
      if (!mounted) return;
      if (result.hasFailures) {
        await showBatchFailuresDialog(context: context, result: result);
      } else {
        _showSnack(l10n.filesPasteSuccess(result.succeeded));
      }
    } on ApiException catch (err) {
      if (err.errorKey == 'validation.public_unpublish_required' && mounted) {
        final confirmed = await showPublicUnpublishConfirmDialog(context);
        if (confirmed && mounted) {
          try {
            final result = await ref
                .read(filesControllerProvider.notifier)
                .pasteClipboard(confirmUnpublish: true);
            if (!mounted) return;
            if (result.hasFailures) {
              await showBatchFailuresDialog(context: context, result: result);
            } else {
              _showSnack(l10n.filesPasteSuccess(result.succeeded));
            }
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

  Future<void> _handleCreateShare(StorageInfo storage, FileEntry entry) async {
    final created = await ShareFormSheet.show(
      context: context,
      storageId: storage.id,
      targetPath: entry.path,
      targetName: entry.name,
    );
    if (created == null || !mounted) return;
    await showShareCreatedSheet(context: context, ref: ref, share: created);
    if (mounted) {
      await ref.read(filesControllerProvider.notifier).refresh();
    }
  }

  Future<void> _handleCreateFileLink(FileEntry entry) async {
    try {
      final link = await ref
          .read(filesControllerProvider.notifier)
          .createFileLink(entry);
      if (!mounted) return;
      await showFileLinkSheet(
        context: context,
        fileName: entry.name,
        link: link,
      );
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _handleExtractArchive(FileEntry entry) async {
    try {
      await ref.read(filesControllerProvider.notifier).extractArchive(entry);
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _handleCompressSingle(FileEntry entry) async {
    try {
      await ref.read(filesControllerProvider.notifier).compressSingle(entry);
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _handleCompressSelected(FilesState filesState) async {
    final l10n = AppLocalizations.of(context);
    final items = filesState.selectedEntries;
    if (items.isEmpty) return;

    final defaultName =
        items.length == 1 ? '${items.first.name}.zip' : 'archive.zip';
    final name = await showEntryNameDialog(
      context: context,
      title: l10n.filesCompressBatchTitle,
      hint: l10n.filesCompressBatchHint,
      confirmLabel: l10n.confirmAction,
      initialValue: defaultName,
      selectBaseName: true,
    );
    if (name == null || !mounted) return;

    try {
      await ref.read(filesControllerProvider.notifier).compressSelected(name);
    } catch (err) {
      _showApiError(err);
    }
  }

  Future<void> _openNativePreview({
    required Server server,
    required StorageInfo storage,
    required FileEntry entry,
    required List<FileEntry> siblings,
  }) async {
    final modified = await PreviewLauncher.openPreview(
      context: context,
      server: server,
      storageId: storage.id,
      entry: entry,
      capabilities: storage.capabilities,
      siblingEntries: siblings,
    );
    if (modified && mounted) {
      await ref.read(filesControllerProvider.notifier).refresh();
    }
  }

  FileEntryActions _actionsForEntry({
    required Server? server,
    required StorageInfo storage,
    required FileEntry entry,
    required List<FileEntry> siblings,
    required bool isAdmin,
  }) {
    final notifier = ref.read(filesControllerProvider.notifier);
    final caps = storage.capabilities;
    return FileEntryActions(
      onOpenFolder:
          entry.isDir ? () => notifier.openDirectory(entry.path) : null,
      onPreview: (!entry.isDir && server != null)
          ? () => _openNativePreview(
                server: server,
                storage: storage,
                entry: entry,
                siblings: siblings,
              )
          : null,
      onDownload: !entry.isDir
          ? () => _enqueueDownloadsWithFeedback(storage, [entry])
          : null,
      onOpenExternal: (!entry.isDir && server != null)
          ? () => PreviewLauncher.downloadAndDispatch(
                context: context,
                ref: ref,
                server: server,
                storageId: storage.id,
                entry: entry,
                share: false,
              )
          : null,
      onShareFile: (!entry.isDir && server != null)
          ? () => PreviewLauncher.downloadAndDispatch(
                context: context,
                ref: ref,
                server: server,
                storageId: storage.id,
                entry: entry,
                share: true,
              )
          : null,
      onCreateShare: (isAdmin && caps.share)
          ? () => _handleCreateShare(storage, entry)
          : null,
      onCreateFileLink:
          !entry.isDir ? () => _handleCreateFileLink(entry) : null,
      onRename: () => _handleRename(entry),
      onCopy: () => notifier.stageClipboard(
        BatchTransferOperation.copy,
        [entry],
      ),
      onMove: () => notifier.stageClipboard(
        BatchTransferOperation.move,
        [entry],
      ),
      onExtract: () => _handleExtractArchive(entry),
      onCompress: () => _handleCompressSingle(entry),
      onDelete: () => _handleDeleteSingle(entry, caps, isAdmin),
    );
  }

  static String _sortFieldLabel(AppLocalizations l10n, FileSortField field) {
    return switch (field) {
      FileSortField.name => l10n.filesSortName,
      FileSortField.size => l10n.filesSortSize,
      FileSortField.modified => l10n.filesSortModified,
    };
  }

  void _handleEntryTap({
    required FileEntry entry,
    required FilesState filesState,
    required bool isTabletLandscape,
    required Server? server,
    required StorageInfo storage,
    required bool isAdmin,
    required EntryStatusBadge? statusBadge,
  }) {
    final notifier = ref.read(filesControllerProvider.notifier);
    if (filesState.selectionMode) {
      notifier.toggleSelection(entry);
      return;
    }

    if (entry.isDir) {
      notifier.openDirectory(entry.path);
      return;
    }

    if (isTabletLandscape) {
      notifier.selectEntry(entry);
    } else if (server != null &&
        storage.capabilities.preview &&
        PreviewClassifier.classify(entry).isSupported) {
      _openNativePreview(
        server: server,
        storage: storage,
        entry: entry,
        siblings: filesState.entries,
      );
    } else {
      FileDetailPanel.showBottomSheet(
        context: context,
        entry: entry,
        server: server,
        storageId: storage.id,
        isAdmin: isAdmin,
        capabilities: storage.capabilities,
        statusBadge: statusBadge,
        actions: _actionsForEntry(
          server: server,
          storage: storage,
          entry: entry,
          siblings: filesState.entries,
          isAdmin: isAdmin,
        ),
      );
    }
  }

  void _handleEntrySecondaryAction({
    required FileEntry entry,
    required List<FileEntry> siblings,
    required bool isTabletLandscape,
    required Server? server,
    required StorageInfo storage,
    required bool isAdmin,
    required EntryStatusBadge? statusBadge,
  }) {
    final notifier = ref.read(filesControllerProvider.notifier);
    if (isTabletLandscape) {
      notifier.selectEntry(entry);
    } else {
      FileDetailPanel.showBottomSheet(
        context: context,
        entry: entry,
        server: server,
        storageId: storage.id,
        isAdmin: isAdmin,
        capabilities: storage.capabilities,
        statusBadge: statusBadge,
        actions: _actionsForEntry(
          server: server,
          storage: storage,
          entry: entry,
          siblings: siblings,
          isAdmin: isAdmin,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final isZh = locale.languageCode.startsWith('zh');
    final viewportSize = MediaQuery.sizeOf(context);
    final width = viewportSize.width;
    final isTabletLandscape =
        viewportSize.shortestSide >= AppConstants.phoneMaxWidth &&
        width >= AppConstants.tabletPortraitMaxWidth;

    final auth = ref.watch(authControllerProvider);
    final filesState = ref.watch(filesControllerProvider);
    ref.listen<FilesState>(filesControllerProvider, (_, next) {
      _handleRevealState(next);
    });
    final server = auth.server;
    final isAdmin = auth.isAdmin;
    final selectedStorage = filesState.selectedStorage;
    final caps = selectedStorage?.capabilities ?? const StorageCapabilities();

    final showBatchBar =
        filesState.selectionMode && filesState.selectedPaths.isNotEmpty;
    final showClipboardBar = !filesState.selectionMode &&
        filesState.clipboard != null &&
        selectedStorage != null;
    final canSwipeBack =
        !filesState.selectionMode && filesState.currentPath.isNotEmpty;

    final showSortMetaRow = !filesState.loadingStorages &&
        !filesState.loadingEntries &&
        filesState.errorKey == null &&
        selectedStorage != null;

    final masterPane = SafeArea(
      bottom: false,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Pinned Header (Selection bar or Title + Search/View/Create + Breadcrumbs)
              ValueListenableBuilder<bool>(
                valueListenable: _isScrolledNotifier,
                builder: (context, isScrolled, child) => AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  decoration: BoxDecoration(
                    color: tokens.canvas,
                    border: Border(
                      bottom: BorderSide(
                        color:
                            isScrolled ? tokens.hairline : Colors.transparent,
                      ),
                    ),
                  ),
                  child: child,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    filesState.breadcrumbs.isNotEmpty ? 10 : 8,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (filesState.selectionMode)
                        _buildSelectionHeader(context, filesState)
                      else
                        _buildHeaderRow(
                          context: context,
                          server: server,
                          isAdmin: isAdmin,
                          storageName: isAdmin
                              ? (selectedStorage?.name ?? l10n.navFiles)
                              : l10n.filesMySpace,
                          filesState: filesState,
                          caps: caps,
                        ),
                      if (filesState.breadcrumbs.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _BreadcrumbStrip(
                          rootLabel: l10n.filesRootLabel,
                          segments: filesState.breadcrumbs,
                          onSelectDepth: (depth) => ref
                              .read(filesControllerProvider.notifier)
                              .jumpToBreadcrumb(depth),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // 2. Scrollable Body (Archive Banner + Sort/Count row + List/Grid + Footer)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragStart:
                      canSwipeBack ? _onSwipeBackStart : null,
                  onHorizontalDragUpdate:
                      canSwipeBack ? _onSwipeBackUpdate : null,
                  onHorizontalDragEnd: canSwipeBack ? _onSwipeBackEnd : null,
                  onHorizontalDragCancel:
                      canSwipeBack ? _resetSwipeBack : null,
                  child: RefreshIndicator(
                    color: tokens.brand,
                    onRefresh: () =>
                        ref.read(filesControllerProvider.notifier).refresh(),
                    child: CustomScrollView(
                      key: _scrollViewKey,
                      controller: _scrollController,
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      slivers: [
                        if (filesState.activeArchiveTask != null ||
                            showSortMetaRow)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 4, 16, 6),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  if (filesState.activeArchiveTask !=
                                      null) ...[
                                    _ArchiveTaskBanner(
                                      task: filesState.activeArchiveTask!,
                                      onDismiss: () => ref
                                          .read(
                                            filesControllerProvider.notifier,
                                          )
                                          .dismissArchiveTask(),
                                    ),
                                    if (showSortMetaRow)
                                      const SizedBox(height: 8),
                                  ],
                                  if (showSortMetaRow)
                                    Row(
                                      children: [
                                        Tooltip(
                                          message: l10n.filesSortTitle,
                                          child: Material(
                                            color: Colors.transparent,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              onTap: () =>
                                                  _showSortPicker(filesState),
                                              child: Padding(
                                                padding: const EdgeInsets
                                                    .symmetric(
                                                  horizontal: 4,
                                                  vertical: 4,
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      LucideIcons.arrowUpDown,
                                                      size: 13,
                                                      color:
                                                          tokens.inkSecondary,
                                                    ),
                                                    const SizedBox(width: 5),
                                                    Text(
                                                      '${_sortFieldLabel(l10n, filesState.sortField)} · ${filesState.sortOrder == SortOrder.asc ? l10n.filesSortAsc : l10n.filesSortDesc}',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: tokens
                                                            .inkSecondary,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 3),
                                                    Icon(
                                                      LucideIcons.chevronDown,
                                                      size: 13,
                                                      color:
                                                          tokens.inkTertiary,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          l10n.filesItemCount(
                                            filesState.total,
                                          ),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: tokens.inkSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),

                        // Content State: Loading / Error / Empty / List or Grid
                        ..._buildBodySlivers(
                          context: context,
                          filesState: filesState,
                          server: server,
                          isAdmin: isAdmin,
                          isZh: isZh,
                          isTabletLandscape: isTabletLandscape,
                          viewportWidth: width,
                        ),

                        // Cursor Pagination Footer + clearance for floating bars
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: 12,
                              bottom: (showBatchBar || showClipboardBar)
                                  ? 92
                                  : 28,
                            ),
                            child: filesState.loadingMore
                                ? Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: tokens.brand,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        l10n.filesLoadingMore,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: tokens.inkSecondary,
                                        ),
                                      ),
                                    ],
                                  )
                                : const SizedBox(height: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Tactile left-edge feedback pill while right-swiping to parent folder.
          // Scoped to a ValueListenableBuilder so dragging never rebuilds the list/grid.
          if (canSwipeBack)
            Positioned(
              left: 12,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: ValueListenableBuilder<double>(
                  valueListenable: _swipeDxNotifier,
                  builder: (_, swipeDx, _) {
                    if (swipeDx <= 6) return const SizedBox.shrink();
                    return Center(
                      child: _SwipeBackIndicator(
                        progress: (swipeDx / _swipeTriggerDistance)
                            .clamp(0.0, 1.0),
                        ready: swipeDx >= _swipeTriggerDistance,
                      ),
                    );
                  },
                ),
              ),
            ),

          // Floating Multi-select Batch Action Bar
          if (showBatchBar && selectedStorage != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: _BatchActionBar(
                entries: filesState.selectedEntries,
                capabilities: caps,
                busy: filesState.operating,
                onDownload: () {
                  final selected = filesState.selectedEntries;
                  ref.read(filesControllerProvider.notifier).exitSelectionMode();
                  _enqueueDownloadsWithFeedback(selectedStorage, selected);
                },
                onCopy: () => ref
                    .read(filesControllerProvider.notifier)
                    .stageClipboard(
                      BatchTransferOperation.copy,
                      filesState.selectedEntries,
                    ),
                onMove: () => ref
                    .read(filesControllerProvider.notifier)
                    .stageClipboard(
                      BatchTransferOperation.move,
                      filesState.selectedEntries,
                    ),
                onCompress: () => _handleCompressSelected(filesState),
                onDelete: () =>
                    _handleDeleteSelected(filesState, caps, isAdmin),
              ),
            ),

          // Floating Clipboard Paste Bar
          if (showClipboardBar)
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: _ClipboardBar(
                clipboard: filesState.clipboard!,
                canPaste: filesState.canPasteHere && !filesState.operating,
                busy: filesState.operating,
                onPaste: _handlePasteClipboard,
                onCancel: () => ref
                    .read(filesControllerProvider.notifier)
                    .clearClipboard(),
              ),
            ),
        ],
      ),
    );

    if (!isTabletLandscape) return masterPane;

    // Tablet Landscape Master-Detail dual pane
    final selectedEntry = filesState.selectedEntry;
    final detailBadge = selectedEntry != null
        ? filesState.statusByPath[selectedEntry.path]
        : null;

    return Row(
      children: [
        Expanded(child: masterPane),
        Container(
          width: 320,
          decoration: BoxDecoration(
            color: tokens.surface,
            border: Border(left: BorderSide(color: tokens.hairline)),
          ),
          child: SafeArea(
            left: false,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.filesDetailHeader,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: tokens.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: selectedEntry == null || selectedStorage == null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.panelRightOpen,
                                  size: 36,
                                  color: tokens.inkTertiary,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  l10n.filesDetailEmptyHint,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: tokens.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : SingleChildScrollView(
                            child: FileDetailPanel(
                              entry: selectedEntry,
                              server: server,
                              storageId: selectedStorage.id,
                              isAdmin: isAdmin,
                              capabilities: selectedStorage.capabilities,
                              statusBadge: detailBadge,
                              actions: _actionsForEntry(
                                server: server,
                                storage: selectedStorage,
                                entry: selectedEntry,
                                siblings: filesState.entries,
                                isAdmin: isAdmin,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectionHeader(BuildContext context, FilesState filesState) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(filesControllerProvider.notifier);

    return CloudAirCard(
      radius: CloudAirTokens.radiusItem,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: notifier.exitSelectionMode,
            icon: Icon(LucideIcons.x, size: 18, color: tokens.ink),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              l10n.filesSelectionCount(filesState.selectedPaths.length),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
          ),
          TextButton(
            onPressed: notifier.toggleSelectAllLoaded,
            child: Text(
              filesState.allLoadedSelected
                  ? l10n.filesDeselectAll
                  : l10n.filesSelectAll,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderRow({
    required BuildContext context,
    required Server? server,
    required bool isAdmin,
    required String storageName,
    required FilesState filesState,
    required StorageCapabilities caps,
  }) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final isGrid = filesState.viewMode == FileViewMode.grid;
    final storage = filesState.selectedStorage;
    final canSwitchStorage = isAdmin && filesState.storages.length > 1;
    final canSearch = storage != null && caps.search && server != null;
    final canCreate = storage != null &&
        (caps.upload ||
            EntryActionGuard.canCreateDirectory(caps) ||
            EntryActionGuard.canCreateFile(caps));

    final titleStyle = TextStyle(
      fontSize: 23,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      color: tokens.ink,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: canSwitchStorage
                ? Tooltip(
                    message: l10n.filesSwitchStorageTitle,
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _showStoragePicker(filesState),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  storageName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: titleStyle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: tokens.surfaceVariant,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  LucideIcons.chevronsUpDown,
                                  size: 14,
                                  color: tokens.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : Text(
                    storageName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle,
                  ),
          ),
        ),
        const SizedBox(width: 8),
        if (canSearch) ...[
          _CircleActionButton(
            icon: LucideIcons.search,
            tooltip: l10n.filesSearchTitle,
            onTap: () => _openSearch(
              server: server,
              storage: storage,
              isAdmin: isAdmin,
              currentPath: filesState.currentPath,
            ),
          ),
          const SizedBox(width: 8),
        ],
        _CircleActionButton(
          icon: isGrid ? LucideIcons.list : LucideIcons.layoutGrid,
          tooltip:
              isGrid ? l10n.filesViewListTooltip : l10n.filesViewGridTooltip,
          onTap: () =>
              ref.read(filesControllerProvider.notifier).toggleViewMode(),
        ),
        if (canCreate) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: l10n.filesCreateTitle,
            child: Material(
              color: tokens.brand,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: filesState.operating
                    ? null
                    : () => _handleCreate(storage, filesState.currentPath),
                child: const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(LucideIcons.plus, size: 20, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _buildBodySlivers({
    required BuildContext context,
    required FilesState filesState,
    required Server? server,
    required bool isAdmin,
    required bool isZh,
    required bool isTabletLandscape,
    required double viewportWidth,
  }) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);

    if (filesState.loadingStorages ||
        (filesState.loadingEntries && filesState.entries.isEmpty)) {
      return [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          sliver: SliverToBoxAdapter(
            child: _SkeletonFileList(
              isGrid: filesState.viewMode == FileViewMode.grid,
            ),
          ),
        ),
      ];
    }

    if (filesState.errorKey != null && filesState.entries.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: CloudAirCard(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.circleAlert,
                        size: 34,
                        color: tokens.danger,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.filesLoadFailed,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: tokens.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        BackendErrorMapper.translate(
                          filesState.errorKey!,
                          locale,
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: tokens.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () =>
                            ref.read(filesControllerProvider.notifier).refresh(),
                        child: Text(l10n.retryAction),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ];
    }

    final storage = filesState.selectedStorage;
    if (storage == null) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.hardDrive,
                    size: 40,
                    color: tokens.inkTertiary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.filesNoStorageTitle,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.filesNoStorageSubtitle,
                    style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    final entries = filesState.entries;

    if (entries.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.folderOpen,
                    size: 42,
                    color: tokens.inkTertiary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.filesEmptyFolderTitle,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.filesEmptyFolderSubtitle,
                    style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    // Grid View
    if (filesState.viewMode == FileViewMode.grid) {
      final crossAxisCount = viewportWidth >= 1150
          ? 4
          : (viewportWidth >= AppConstants.phoneMaxWidth ? 3 : 2);
      return [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          sliver: SliverGrid.builder(
            itemCount: entries.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.98,
            ),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final statusBadge =
                  isAdmin ? filesState.statusByPath[entry.path] : null;
              final isBatchChecked =
                  filesState.selectedPaths.contains(entry.path);
              final isRevealed =
                  filesState.revealedEntryPath == entry.path;
              final isHighlighted = isBatchChecked ||
                  isRevealed ||
                  (isTabletLandscape &&
                      filesState.selectedEntry?.path == entry.path);

              final card = _FileGridCard(
                entry: entry,
                server: server,
                storageId: storage.id,
                isZh: isZh,
                isAdmin: isAdmin,
                statusBadge: statusBadge,
                selectionMode: filesState.selectionMode,
                checked: isBatchChecked,
                selected: isHighlighted,
                revealed: isRevealed,
                onTap: () => _handleEntryTap(
                  entry: entry,
                  filesState: filesState,
                  isTabletLandscape: isTabletLandscape,
                  server: server,
                  storage: storage,
                  isAdmin: isAdmin,
                  statusBadge: statusBadge,
                ),
                onLongPress: () => ref
                    .read(filesControllerProvider.notifier)
                    .enterSelectionMode(entry),
                onSecondaryAction: () => _handleEntrySecondaryAction(
                  entry: entry,
                  siblings: entries,
                  isTabletLandscape: isTabletLandscape,
                  server: server,
                  storage: storage,
                  isAdmin: isAdmin,
                  statusBadge: statusBadge,
                ),
              );
              return KeyedSubtree(
                key: isRevealed ? _revealEntryKey : null,
                child: card,
              );
            },
          ),
        ),
      ];
    }

    // List View
    final totalRows = entries.length;
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        sliver: SliverList.builder(
          itemCount: totalRows,
          itemBuilder: (context, index) {
            final isFirst = index == 0;
            final isLast = index == totalRows - 1;

            final entry = entries[index];
            final statusBadge =
                isAdmin ? filesState.statusByPath[entry.path] : null;
            final isBatchChecked = filesState.selectedPaths.contains(entry.path);
            final isRevealed = filesState.revealedEntryPath == entry.path;
            final isHighlighted = isBatchChecked ||
                isRevealed ||
                (isTabletLandscape &&
                    filesState.selectedEntry?.path == entry.path);

            final row = _GroupedRowWrapper(
              isFirst: isFirst,
              isLast: isLast,
              highlighted: isHighlighted,
              child: InkWell(
                onTap: () => _handleEntryTap(
                  entry: entry,
                  filesState: filesState,
                  isTabletLandscape: isTabletLandscape,
                  server: server,
                  storage: storage,
                  isAdmin: isAdmin,
                  statusBadge: statusBadge,
                ),
                onLongPress: () => ref
                    .read(filesControllerProvider.notifier)
                    .enterSelectionMode(entry),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      if (filesState.selectionMode) ...[
                        _SelectionCircle(checked: isBatchChecked),
                        const SizedBox(width: 10),
                      ],
                      FileThumbnailBadge(
                        entry: entry,
                        server: server,
                        storageId: storage.id,
                        size: 42,
                        iconSize: 20,
                        radius: 14,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: tokens.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    entry.isDir
                                        ? Formatters.relativeDateTime(
                                            entry.modifiedAt,
                                            isZh: isZh,
                                          )
                                        : '${Formatters.fileSize(entry.size)} · ${Formatters.relativeDateTime(entry.modifiedAt, isZh: isZh)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: tokens.inkSecondary,
                                    ),
                                  ),
                                ),
                                if (isAdmin &&
                                    statusBadge != null &&
                                    statusBadge.hasStatus) ...[
                                  const SizedBox(width: 8),
                                  _StatusIndicator(badge: statusBadge),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!filesState.selectionMode)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _handleEntrySecondaryAction(
                            entry: entry,
                            siblings: entries,
                            isTabletLandscape: isTabletLandscape,
                            server: server,
                            storage: storage,
                            isAdmin: isAdmin,
                            statusBadge: statusBadge,
                          ),
                          icon: Icon(
                            LucideIcons.ellipsis,
                            size: 16,
                            color: tokens.inkTertiary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
            return KeyedSubtree(
              key: isRevealed ? _revealEntryKey : null,
              child: row,
            );
          },
        ),
      ),
    ];
  }
}

class _SelectionCircle extends StatelessWidget {
  const _SelectionCircle({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: checked ? tokens.brand : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(
          color: checked ? tokens.brand : tokens.inkTertiary,
          width: 1.8,
        ),
      ),
      child: checked
          ? const Icon(LucideIcons.check, size: 13, color: Colors.white)
          : null,
    );
  }
}

class _BatchActionBar extends StatelessWidget {
  const _BatchActionBar({
    required this.entries,
    required this.capabilities,
    required this.busy,
    required this.onDownload,
    required this.onCopy,
    required this.onMove,
    required this.onCompress,
    required this.onDelete,
  });

  final List<FileEntry> entries;
  final StorageCapabilities capabilities;
  final bool busy;
  final VoidCallback onDownload;
  final VoidCallback onCopy;
  final VoidCallback onMove;
  final VoidCallback onCompress;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final canDownload =
        capabilities.download && entries.any((entry) => !entry.isDir);
    final canCopy = EntryActionGuard.canBatchCopy(entries, capabilities);
    final canMove = EntryActionGuard.canBatchMove(entries, capabilities);
    final canCompress = EntryActionGuard.canCompress(capabilities);
    final canDelete = EntryActionGuard.canDelete(capabilities);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        border: Border.all(color: tokens.hairline),
        boxShadow: tokens.navShadow,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          if (canDownload)
            _BatchBarButton(
              icon: LucideIcons.download,
              label: l10n.filesActionDownload,
              onTap: busy ? null : onDownload,
            ),
          if (canCopy)
            _BatchBarButton(
              icon: LucideIcons.copy,
              label: l10n.filesActionCopy,
              onTap: busy ? null : onCopy,
            ),
          if (canMove)
            _BatchBarButton(
              icon: LucideIcons.folderInput,
              label: l10n.filesActionMove,
              onTap: busy ? null : onMove,
            ),
          if (canCompress)
            _BatchBarButton(
              icon: LucideIcons.fileArchive,
              label: l10n.filesActionCompress,
              onTap: busy ? null : onCompress,
            ),
          if (canDelete)
            _BatchBarButton(
              icon: LucideIcons.trash2,
              label: l10n.filesActionDelete,
              danger: true,
              onTap: busy ? null : onDelete,
            ),
        ],
      ),
    );
  }
}

class _BatchBarButton extends StatelessWidget {
  const _BatchBarButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final color = danger ? tokens.danger : tokens.ink;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClipboardBar extends StatelessWidget {
  const _ClipboardBar({
    required this.clipboard,
    required this.canPaste,
    required this.busy,
    required this.onPaste,
    required this.onCancel,
  });

  final FileClipboard clipboard;
  final bool canPaste;
  final bool busy;
  final VoidCallback onPaste;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final isMove = clipboard.operation == BatchTransferOperation.move;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
        border: Border.all(color: tokens.hairline),
        boxShadow: tokens.navShadow,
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
              isMove ? LucideIcons.folderInput : LucideIcons.copy,
              size: 15,
              color: tokens.brand,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isMove
                  ? l10n.filesClipboardMoving(clipboard.count)
                  : l10n.filesClipboardCopied(clipboard.count),
              maxLines: 2,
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
            onPressed: canPaste ? onPaste : null,
            child: busy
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
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            visualDensity: VisualDensity.compact,
            onPressed: busy ? null : onCancel,
            icon: Icon(LucideIcons.x, size: 16, color: tokens.inkSecondary),
          ),
        ],
      ),
    );
  }
}

class _ArchiveTaskBanner extends StatelessWidget {
  const _ArchiveTaskBanner({
    required this.task,
    required this.onDismiss,
  });

  final ArchiveTask task;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final isFailed = task.status == ArchiveTaskStatus.failed;
    final isCompleted = task.status == ArchiveTaskStatus.completed;

    final accent = isFailed
        ? tokens.danger
        : isCompleted
            ? tokens.success
            : tokens.brand;

    final title = isCompleted
        ? l10n.filesArchiveCompleted(task.target)
        : isFailed
            ? (task.errorKey != null
                ? BackendErrorMapper.translate(task.errorKey!, locale)
                : l10n.filesArchiveFailed)
            : (task.operation == ArchiveOperation.extract
                ? l10n.filesArchiveExtracting(task.source)
                : l10n.filesArchiveCompressing(task.target));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
      ),
      child: Row(
        children: [
          if (task.status.isActive)
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: accent,
              ),
            )
          else
            Icon(
              isCompleted ? LucideIcons.circleCheck : LucideIcons.circleAlert,
              size: 17,
              color: accent,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
                if (task.processedBytes > 0 && task.status.isActive)
                  Text(
                    l10n.filesArchiveProcessed(
                      Formatters.fileSize(task.processedBytes),
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: tokens.inkSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (task.status.isTerminal)
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onDismiss,
              icon: Icon(LucideIcons.x, size: 15, color: accent),
            ),
        ],
      ),
    );
  }
}

class _CircleActionButton extends StatelessWidget {
  const _CircleActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: Container(
        decoration: BoxDecoration(
          color: tokens.surface,
          shape: BoxShape.circle,
          border: isDark ? Border.all(color: tokens.hairline) : null,
          boxShadow: tokens.cardShadow,
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, size: 18, color: tokens.ink),
            ),
          ),
        ),
      ),
    );
  }
}

class _StorageOptionTile extends StatelessWidget {
  const _StorageOptionTile({
    required this.storage,
    required this.typeLabel,
    required this.typeIcon,
    required this.selected,
    required this.onTap,
  });

  final StorageInfo storage;
  final String typeLabel;
  final IconData typeIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Material(
      color: selected
          ? tokens.brandSoft
          : tokens.surfaceVariant.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
      child: InkWell(
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: selected
                      ? tokens.brand.withValues(alpha: 0.16)
                      : tokens.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(
                  typeIcon,
                  size: 18,
                  color: selected ? tokens.brand : tokens.inkSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      storage.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: selected ? tokens.brandText : tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      typeLabel,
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
              if (selected)
                Icon(
                  LucideIcons.check,
                  size: 18,
                  color: tokens.brand,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwipeBackIndicator extends StatelessWidget {
  const _SwipeBackIndicator({
    required this.progress,
    required this.ready,
  });

  final double progress;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Opacity(
      opacity: (0.35 + progress * 0.65).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset((progress - 1) * 18, 0),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: ready ? tokens.brand : tokens.surface,
            shape: BoxShape.circle,
            border: !ready && isDark ? Border.all(color: tokens.hairline) : null,
            boxShadow: tokens.navShadow,
          ),
          alignment: Alignment.center,
          child: Icon(
            LucideIcons.chevronLeft,
            size: 20,
            color: ready ? Colors.white : tokens.ink,
          ),
        ),
      ),
    );
  }
}

class _BreadcrumbStrip extends StatefulWidget {
  const _BreadcrumbStrip({
    required this.rootLabel,
    required this.segments,
    required this.onSelectDepth,
  });

  final String rootLabel;
  final List<String> segments;
  final ValueChanged<int> onSelectDepth;

  @override
  State<_BreadcrumbStrip> createState() => _BreadcrumbStripState();
}

class _BreadcrumbStripState extends State<_BreadcrumbStrip> {
  /// Share of the available strip width a single pill may occupy.
  static const _chipWidthFactor = 0.42;

  /// Lower bound for the pill max width on narrow phones.
  static const _minChipMaxWidth = 110.0;

  /// Upper bound for the pill max width so pills stay compact on tablets.
  static const _maxChipMaxWidth = 168.0;

  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollToEnd();
  }

  @override
  void didUpdateWidget(covariant _BreadcrumbStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.segments.join('/') != widget.segments.join('/')) {
      _scrollToEnd();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (target > 0) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return SizedBox(
      height: 30,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Bound each pill relative to the strip width so long names never
          // monopolize the row on phones or inside narrow tablet panes.
          final maxChipWidth = constraints.maxWidth.isFinite
              ? (constraints.maxWidth * _chipWidthFactor)
                  .clamp(_minChipMaxWidth, _maxChipMaxWidth)
                  .toDouble()
              : _maxChipMaxWidth;
          return ListView.separated(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            itemCount: widget.segments.length + 1,
            separatorBuilder: (_, _) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                LucideIcons.chevronRight,
                size: 14,
                color: tokens.inkTertiary,
              ),
            ),
            itemBuilder: (context, index) {
              final isRoot = index == 0;
              final isCurrent = index == widget.segments.length;
              final label =
                  isRoot ? widget.rootLabel : widget.segments[index - 1];
              return Tooltip(
                message: label,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxChipWidth),
                  child: Material(
                    color: isCurrent
                        ? tokens.brandSoft
                        : tokens.surfaceVariant.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(
                      CloudAirTokens.radiusPill,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(
                        CloudAirTokens.radiusPill,
                      ),
                      onTap: isCurrent
                          ? null
                          : () => widget.onSelectDepth(index - 1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isRoot) ...[
                              Icon(
                                LucideIcons.house,
                                size: 13,
                                color: isCurrent
                                    ? tokens.brandText
                                    : tokens.inkSecondary,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isCurrent
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: isCurrent
                                      ? tokens.brandText
                                      : tokens.inkSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _GroupedRowWrapper extends StatelessWidget {
  const _GroupedRowWrapper({
    required this.isFirst,
    required this.isLast,
    required this.child,
    this.highlighted = false,
  });

  final bool isFirst;
  final bool isLast;
  final bool highlighted;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.vertical(
      top: isFirst
          ? const Radius.circular(CloudAirTokens.radiusCard)
          : Radius.zero,
      bottom: isLast
          ? const Radius.circular(CloudAirTokens.radiusCard)
          : Radius.zero,
    );

    final materialChild = Material(color: Colors.transparent, child: child);
    return Container(
      decoration: BoxDecoration(
        color: highlighted ? tokens.brandSoft : tokens.surface,
        borderRadius: radius,
        border: Border(
          top: isFirst && isDark
              ? BorderSide(color: tokens.hairline)
              : BorderSide.none,
          left: isDark ? BorderSide(color: tokens.hairline) : BorderSide.none,
          right: isDark ? BorderSide(color: tokens.hairline) : BorderSide.none,
          bottom: isLast
              ? (isDark ? BorderSide(color: tokens.hairline) : BorderSide.none)
              : BorderSide(color: tokens.hairline),
        ),
      ),
      child: (isFirst || isLast)
          ? ClipRRect(borderRadius: radius, child: materialChild)
          : materialChild,
    );
  }
}

class _FileGridCard extends StatelessWidget {
  const _FileGridCard({
    required this.entry,
    required this.server,
    required this.storageId,
    required this.isZh,
    required this.isAdmin,
    required this.statusBadge,
    required this.selectionMode,
    required this.checked,
    required this.selected,
    this.revealed = false,
    required this.onTap,
    required this.onLongPress,
    required this.onSecondaryAction,
  });

  final FileEntry entry;
  final Server? server;
  final int storageId;
  final bool isZh;
  final bool isAdmin;
  final EntryStatusBadge? statusBadge;
  final bool selectionMode;
  final bool checked;
  final bool selected;
  final bool revealed;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showStatusBadge =
        !selectionMode && isAdmin && statusBadge != null && statusBadge!.hasStatus;

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: (checked || revealed) ? tokens.brandSoft : tokens.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? tokens.brand
                : (isDark ? tokens.hairline : Colors.transparent),
            width: selected ? 1.8 : 1,
          ),
          boxShadow: tokens.cardShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Upper visual preview canvas (full-bleed thumbnail or centered icon)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            FileThumbnailBadge(
                              entry: entry,
                              server: server,
                              storageId: storageId,
                              size: 62,
                              iconSize: 29,
                              radius: 17,
                              loadThumbnail: true,
                              fillContainer: true,
                            ),
                            if (selectionMode)
                              Positioned(
                                top: 7,
                                right: 7,
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color:
                                        tokens.surface.withValues(alpha: 0.82),
                                    shape: BoxShape.circle,
                                  ),
                                  child: _SelectionCircle(checked: checked),
                                ),
                              )
                            else if (showStatusBadge)
                              Positioned(
                                top: 9,
                                right: 9,
                                child: _StatusIndicator(
                                  badge: statusBadge!,
                                  compact: true,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Lower compact single-line metadata section (preserves extension)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(11, 9, 6, 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: _SingleLineFileName(
                            name: entry.name,
                            isDir: entry.isDir,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                              color: tokens.ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.isDir
                                    ? Formatters.relativeDateTime(
                                        entry.modifiedAt,
                                        isZh: isZh,
                                      )
                                    : Formatters.fileSize(entry.size),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: tokens.inkSecondary,
                                ),
                              ),
                            ),
                            if (!selectionMode)
                              Tooltip(
                                message: l10n.filesMoreActionsTooltip,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: onSecondaryAction,
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      LucideIcons.ellipsis,
                                      size: 15,
                                      color: tokens.inkTertiary,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders a crisp single-line file or folder name that truncates long file
/// stems with an ellipsis while keeping the trailing extension (e.g. `.mp3`)
/// always visible.
class _SingleLineFileName extends StatelessWidget {
  const _SingleLineFileName({
    required this.name,
    required this.isDir,
    required this.style,
  });

  final String name;
  final bool isDir;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    if (!isDir) {
      final dot = name.lastIndexOf('.');
      final extLen = dot > 0 ? name.length - dot : 0;
      if (dot > 0 && extLen >= 2 && extLen <= 9) {
        final ext = name.substring(dot);
        if (!ext.contains(' ')) {
          final stem = name.substring(0, dot);
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  stem,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              Text(
                ext,
                maxLines: 1,
                softWrap: false,
                style: style,
              ),
            ],
          );
        }
      }
    }

    return Text(
      name,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

class _StatusIndicator extends StatelessWidget {
  const _StatusIndicator({
    required this.badge,
    this.compact = false,
  });

  final EntryStatusBadge badge;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    if (badge.isPublic) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 7.5 : 6,
            height: compact ? 7.5 : 6,
            decoration: BoxDecoration(
              color: tokens.successDot,
              shape: BoxShape.circle,
              boxShadow: compact
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14),
                        blurRadius: 3,
                      ),
                    ]
                  : null,
            ),
          ),
          if (!compact) ...[
            const SizedBox(width: 4),
            Text(
              l10n.filesStatusPublic,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tokens.success,
              ),
            ),
          ],
        ],
      );
    }

    if (badge.shareCount > 0) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.link2,
            size: compact ? 13 : 12,
            color: tokens.inkSecondary,
            shadows: compact
                ? [
                    Shadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 3,
                    ),
                  ]
                : null,
          ),
          if (!compact) ...[
            const SizedBox(width: 3),
            Text(
              l10n.filesStatusShares(badge.shareCount),
              style: TextStyle(
                fontSize: 11,
                color: tokens.inkSecondary,
              ),
            ),
          ],
        ],
      );
    }

    return const SizedBox.shrink();
  }
}

class _SortOptionTile extends StatelessWidget {
  const _SortOptionTile({
    required this.label,
    required this.selected,
    required this.order,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final SortOrder? order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    return Material(
      color: selected
          ? tokens.brandSoft
          : tokens.surfaceVariant.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
      child: InkWell(
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? tokens.brandText : tokens.ink,
                  ),
                ),
              ),
              if (selected && order != null) ...[
                Text(
                  order == SortOrder.asc
                      ? l10n.filesSortAsc
                      : l10n.filesSortDesc,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.brandText,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  order == SortOrder.asc
                      ? LucideIcons.arrowUp
                      : LucideIcons.arrowDown,
                  size: 16,
                  color: tokens.brand,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SkeletonFileList extends StatelessWidget {
  const _SkeletonFileList({required this.isGrid});

  final bool isGrid;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    if (isGrid) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 6,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.98,
        ),
        itemBuilder: (_, _) => CloudAirCard(
          radius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: tokens.surfaceVariant.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: tokens.surfaceVariant,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 12,
                      width: 96,
                      decoration: BoxDecoration(
                        color: tokens.surfaceVariant,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 10,
                      width: 56,
                      decoration: BoxDecoration(
                        color: tokens.surfaceVariant.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return CloudAirCard(
      child: Column(
        children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) Divider(height: 1, color: tokens.hairline),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: tokens.surfaceVariant,
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 13,
                          width: 140 + (i % 3) * 32,
                          decoration: BoxDecoration(
                            color: tokens.surfaceVariant,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Container(
                          height: 10,
                          width: 92,
                          decoration: BoxDecoration(
                            color: tokens.surfaceVariant.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
