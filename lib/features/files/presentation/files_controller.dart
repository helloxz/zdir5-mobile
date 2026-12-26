import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/storage/preferences_service.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/file_operations_models.dart';
import '../../../shared/models/storage_models.dart';
import '../../auth/presentation/auth_controller.dart';

/// Immutable UI state for the Cloud Air file browser and file operations.
@immutable
class FilesState {
  const FilesState({
    this.storages = const [],
    this.selectedStorage,
    this.isPro,
    this.currentPath = '',
    this.entries = const [],
    this.total = 0,
    this.nextCursor,
    this.statusByPath = const {},
    this.viewMode = FileViewMode.list,
    this.sortField = FileSortField.modified,
    this.sortOrder = SortOrder.desc,
    this.loadingStorages = false,
    this.loadingEntries = false,
    this.loadingMore = false,
    this.operating = false,
    this.errorKey,
    this.selectedEntry,
    this.selectionMode = false,
    this.selectedPaths = const {},
    this.clipboard,
    this.activeArchiveTask,
  });

  final List<StorageInfo> storages;
  final StorageInfo? selectedStorage;

  /// Populated strictly for administrator accounts; always `null` for regular users.
  final bool? isPro;
  final String currentPath;
  final List<FileEntry> entries;
  final int total;
  final String? nextCursor;

  /// Administrator-only publication & share badges keyed by relative entry path.
  final Map<String, EntryStatusBadge> statusByPath;
  final FileViewMode viewMode;
  final FileSortField sortField;
  final SortOrder sortOrder;
  final bool loadingStorages;
  final bool loadingEntries;
  final bool loadingMore;
  final bool operating;
  final String? errorKey;

  /// Highlighted entry for the tablet landscape Master-Detail right pane.
  final FileEntry? selectedEntry;

  /// Multi-select state for batch operations.
  final bool selectionMode;
  final Set<String> selectedPaths;

  /// Staged single/batch move or copy clipboard within the active storage.
  final FileClipboard? clipboard;

  /// Latest server-side archive extract/compress task being tracked.
  final ArchiveTask? activeArchiveTask;

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  /// Path segments for breadcrumb navigation (empty when at storage root).
  List<String> get breadcrumbs => currentPath.isEmpty
      ? const []
      : currentPath
          .split('/')
          .where((s) => s.isNotEmpty)
          .toList(growable: false);

  /// Currently selected entries matching [selectedPaths] in display order.
  List<FileEntry> get selectedEntries => entries
      .where((e) => selectedPaths.contains(e.path))
      .toList(growable: false);

  bool get allLoadedSelected =>
      entries.isNotEmpty && selectedPaths.length >= entries.length;

  /// Whether staged clipboard items can be pasted into the active folder.
  bool get canPasteHere {
    final clip = clipboard;
    final storage = selectedStorage;
    if (clip == null || storage == null) return false;
    return clip.canPasteInto(
      targetStorageId: storage.id,
      destinationDir: currentPath,
    );
  }

  FilesState copyWith({
    List<StorageInfo>? storages,
    StorageInfo? selectedStorage,
    bool clearSelectedStorage = false,
    bool? isPro,
    bool clearIsPro = false,
    String? currentPath,
    List<FileEntry>? entries,
    int? total,
    String? nextCursor,
    bool clearNextCursor = false,
    Map<String, EntryStatusBadge>? statusByPath,
    FileViewMode? viewMode,
    FileSortField? sortField,
    SortOrder? sortOrder,
    bool? loadingStorages,
    bool? loadingEntries,
    bool? loadingMore,
    bool? operating,
    String? errorKey,
    bool clearError = false,
    FileEntry? selectedEntry,
    bool clearSelectedEntry = false,
    bool? selectionMode,
    Set<String>? selectedPaths,
    FileClipboard? clipboard,
    bool clearClipboard = false,
    ArchiveTask? activeArchiveTask,
    bool clearArchiveTask = false,
  }) {
    return FilesState(
      storages: storages ?? this.storages,
      selectedStorage:
          clearSelectedStorage ? null : (selectedStorage ?? this.selectedStorage),
      isPro: clearIsPro ? null : (isPro ?? this.isPro),
      currentPath: currentPath ?? this.currentPath,
      entries: entries ?? this.entries,
      total: total ?? this.total,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      statusByPath: statusByPath ?? this.statusByPath,
      viewMode: viewMode ?? this.viewMode,
      sortField: sortField ?? this.sortField,
      sortOrder: sortOrder ?? this.sortOrder,
      loadingStorages: loadingStorages ?? this.loadingStorages,
      loadingEntries: loadingEntries ?? this.loadingEntries,
      loadingMore: loadingMore ?? this.loadingMore,
      operating: operating ?? this.operating,
      errorKey: clearError ? null : (errorKey ?? this.errorKey),
      selectedEntry:
          clearSelectedEntry ? null : (selectedEntry ?? this.selectedEntry),
      selectionMode: selectionMode ?? this.selectionMode,
      selectedPaths: selectedPaths ?? this.selectedPaths,
      clipboard: clearClipboard ? null : (clipboard ?? this.clipboard),
      activeArchiveTask: clearArchiveTask
          ? null
          : (activeArchiveTask ?? this.activeArchiveTask),
    );
  }
}

/// Manages storage selection, cursor-paginated directory browsing, sorting,
/// list/grid preferences, multi-select batch operations, clipboard staging,
/// temporary direct links, and asynchronous archive task polling.
class FilesController extends Notifier<FilesState> {
  static const int _pageSize = 50;
  static const Duration _archivePollInterval = Duration(milliseconds: 1200);

  int _requestGeneration = 0;
  Timer? _archivePollTimer;

  @override
  FilesState build() {
    ref.onDispose(_stopArchivePolling);
    _stopArchivePolling();

    final prefs = ref.read(preferencesServiceProvider);
    final auth = ref.watch(authControllerProvider);

    final initial = FilesState(
      viewMode: prefs.getFileViewMode(),
      sortField: FileSortField.fromStorage(prefs.getSortField()),
      sortOrder: SortOrder.fromStorage(prefs.getSortOrder()),
      loadingStorages: auth.isAuthenticated,
    );

    if (auth.isAuthenticated && auth.server != null && auth.user != null) {
      Future.microtask(_loadInitialForSession);
    }

    return initial;
  }

  void _stopArchivePolling() {
    _archivePollTimer?.cancel();
    _archivePollTimer = null;
  }

  /// Resolves accessible storages and loads the initial root directory.
  ///
  /// Strictly enforces role boundaries: regular users lock onto their bound
  /// storage and never invoke `/api/v1/entitlements`, `/public-entries`, or `/shares`.
  Future<void> _loadInitialForSession() async {
    final auth = ref.read(authControllerProvider);
    final server = auth.server;
    final user = auth.user;
    if (!auth.isAuthenticated || server == null || user == null) return;

    final gen = ++_requestGeneration;
    _stopArchivePolling();
    state = state.copyWith(
      loadingStorages: true,
      loadingEntries: false,
      selectionMode: false,
      selectedPaths: const {},
      clearClipboard: true,
      clearArchiveTask: true,
      clearError: true,
      clearSelectedEntry: true,
    );

    final repo = ref.read(filesRepositoryProvider);
    try {
      final storages = await repo.listStorages(server);
      if (gen != _requestGeneration) return;

      bool? isPro;
      if (user.role.isAdmin) {
        try {
          final entitlements = await repo.fetchEntitlements(server);
          isPro = entitlements.pro;
        } catch (_) {
          isPro = null;
        }
      }
      if (gen != _requestGeneration) return;

      final selected = _pickInitialStorage(
        storages: storages,
        boundStorageId: user.role.isRegularUser ? user.storageId : null,
      );

      state = state.copyWith(
        storages: storages,
        selectedStorage: selected,
        clearSelectedStorage: selected == null,
        isPro: isPro,
        clearIsPro: !user.role.isAdmin,
        currentPath: '',
        entries: const [],
        total: 0,
        clearNextCursor: true,
        statusByPath: const {},
        loadingStorages: false,
      );

      if (selected != null) {
        await _loadEntries(
          storage: selected,
          path: '',
          refresh: false,
          reloadAdminStatus: true,
        );
      }
    } on ApiException catch (err) {
      if (gen != _requestGeneration) return;
      state = state.copyWith(
        loadingStorages: false,
        errorKey: err.errorKey,
      );
    } catch (_) {
      if (gen != _requestGeneration) return;
      state = state.copyWith(
        loadingStorages: false,
        errorKey: 'ui.errors.network',
      );
    }
  }

  static StorageInfo? _pickInitialStorage({
    required List<StorageInfo> storages,
    int? boundStorageId,
  }) {
    if (storages.isEmpty) return null;
    if (boundStorageId != null) {
      for (final s in storages) {
        if (s.id == boundStorageId) return s;
      }
    }
    for (final s in storages) {
      if (s.isDefault) return s;
    }
    return storages.first;
  }

  /// Switches the active storage (admin-only action) and resets directory state.
  Future<void> selectStorage(StorageInfo storage) async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAdmin) return;
    if (state.selectedStorage?.id == storage.id && state.currentPath.isEmpty) {
      return;
    }

    state = state.copyWith(
      selectedStorage: storage,
      currentPath: '',
      entries: const [],
      total: 0,
      clearNextCursor: true,
      statusByPath: const {},
      selectionMode: false,
      selectedPaths: const {},
      clearClipboard: true,
      clearSelectedEntry: true,
      clearError: true,
    );

    await _loadEntries(
      storage: storage,
      path: '',
      refresh: false,
      reloadAdminStatus: true,
    );
  }

  /// Navigates into a directory at [path] within the active storage.
  Future<void> openDirectory(String path) async {
    final storage = state.selectedStorage;
    if (storage == null) return;
    final cleanPath = _cleanPath(path);

    state = state.copyWith(
      currentPath: cleanPath,
      entries: const [],
      total: 0,
      clearNextCursor: true,
      selectionMode: false,
      selectedPaths: const {},
      clearSelectedEntry: true,
      clearError: true,
    );

    await _loadEntries(storage: storage, path: cleanPath, refresh: false);
  }

  /// Navigates up one parent level. Returns `true` if navigation occurred.
  Future<bool> goUp() async {
    if (state.currentPath.isEmpty) return false;
    final segments = state.breadcrumbs;
    if (segments.length <= 1) {
      await openDirectory('');
    } else {
      await openDirectory(segments.sublist(0, segments.length - 1).join('/'));
    }
    return true;
  }

  /// Jumps directly to breadcrumb index [depth] (`-1` navigates to root).
  Future<void> jumpToBreadcrumb(int depth) async {
    if (depth < 0) {
      if (state.currentPath.isNotEmpty) {
        await openDirectory('');
      }
      return;
    }
    final segments = state.breadcrumbs;
    if (depth >= segments.length) return;
    await openDirectory(segments.sublist(0, depth + 1).join('/'));
  }

  /// Refreshes the active directory (or reloads storages if none loaded yet).
  Future<void> refresh() async {
    final storage = state.selectedStorage;
    if (storage == null) {
      await _loadInitialForSession();
      return;
    }
    await _loadEntries(
      storage: storage,
      path: state.currentPath,
      refresh: true,
      reloadAdminStatus: true,
    );
  }

  /// Appends the next cursor page if more entries are available.
  Future<void> loadMore() async {
    final storage = state.selectedStorage;
    final cursor = state.nextCursor;
    final server = ref.read(authControllerProvider).server;
    if (storage == null ||
        server == null ||
        cursor == null ||
        cursor.isEmpty ||
        state.loadingEntries ||
        state.loadingMore) {
      return;
    }

    final gen = _requestGeneration;
    state = state.copyWith(loadingMore: true);
    try {
      final page = await ref.read(filesRepositoryProvider).listEntries(
            server: server,
            storageId: storage.id,
            path: state.currentPath,
            sort: state.sortField,
            order: state.sortOrder,
            limit: _pageSize,
            cursor: cursor,
          );
      if (gen != _requestGeneration) return;
      state = state.copyWith(
        entries: [...state.entries, ...page.entries],
        total: page.total,
        nextCursor: page.nextCursor,
        clearNextCursor: !page.hasMore,
        loadingMore: false,
      );
    } catch (_) {
      if (gen != _requestGeneration) return;
      state = state.copyWith(loadingMore: false);
    }
  }

  /// Toggles between list and grid views and persists the preference.
  Future<void> toggleViewMode() async {
    final next = state.viewMode == FileViewMode.list
        ? FileViewMode.grid
        : FileViewMode.list;
    state = state.copyWith(viewMode: next);
    await ref.read(preferencesServiceProvider).setFileViewMode(next);
  }

  /// Changes the server-side sort field and order, persists preferences, and reloads.
  Future<void> setSort(FileSortField field, SortOrder order) async {
    if (state.sortField == field && state.sortOrder == order) return;
    state = state.copyWith(sortField: field, sortOrder: order);
    final prefs = ref.read(preferencesServiceProvider);
    await Future.wait([
      prefs.setSortField(field.wireValue),
      prefs.setSortOrder(order.wireValue),
    ]);

    final storage = state.selectedStorage;
    if (storage != null) {
      await _loadEntries(
        storage: storage,
        path: state.currentPath,
        refresh: false,
      );
    }
  }

  /// Selects an entry for inspection in the tablet landscape detail pane.
  void selectEntry(FileEntry? entry) {
    state = state.copyWith(
      selectedEntry: entry,
      clearSelectedEntry: entry == null,
    );
  }

  // ---------- Multi-select ----------

  /// Enters multi-select mode, optionally pre-selecting [initial].
  void enterSelectionMode([FileEntry? initial]) {
    state = state.copyWith(
      selectionMode: true,
      selectedPaths: initial != null ? {initial.path} : const {},
    );
  }

  /// Toggles selection membership for [entry]. Exits selection mode if empty.
  void toggleSelection(FileEntry entry) {
    final next = Set<String>.from(state.selectedPaths);
    if (!next.remove(entry.path)) {
      next.add(entry.path);
    }
    state = state.copyWith(
      selectionMode: next.isNotEmpty,
      selectedPaths: next,
    );
  }

  /// Selects all currently loaded entries, or clears selection if all are selected.
  void toggleSelectAllLoaded() {
    if (state.allLoadedSelected) {
      state = state.copyWith(selectedPaths: const {});
    } else {
      state = state.copyWith(
        selectionMode: true,
        selectedPaths: state.entries.map((e) => e.path).toSet(),
      );
    }
  }

  /// Leaves multi-select mode and clears selected paths.
  void exitSelectionMode() {
    if (!state.selectionMode && state.selectedPaths.isEmpty) return;
    state = state.copyWith(
      selectionMode: false,
      selectedPaths: const {},
    );
  }

  // ---------- Single-entry write operations ----------

  /// Creates a subdirectory named [name] inside the current directory.
  Future<FileEntry> createDirectory(String name) async {
    final (server, storage) = _requireServerAndStorage();
    final targetPath = _joinPath(state.currentPath, name.trim());
    state = state.copyWith(operating: true);
    try {
      final created = await ref.read(filesRepositoryProvider).createDirectory(
            server: server,
            storageId: storage.id,
            path: targetPath,
          );
      await _loadEntries(
        storage: storage,
        path: state.currentPath,
        refresh: true,
      );
      return created;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Creates an empty file named [name] inside the current directory.
  Future<FileEntry> createFile(String name) async {
    final (server, storage) = _requireServerAndStorage();
    final targetPath = _joinPath(state.currentPath, name.trim());
    state = state.copyWith(operating: true);
    try {
      final created = await ref.read(filesRepositoryProvider).createFile(
            server: server,
            storageId: storage.id,
            path: targetPath,
          );
      await _loadEntries(
        storage: storage,
        path: state.currentPath,
        refresh: true,
      );
      return created;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Renames [entry] to [newName] within its current parent directory.
  Future<FileEntry> renameEntry(
    FileEntry entry,
    String newName, {
    bool confirmUnpublish = false,
  }) async {
    final (server, storage) = _requireServerAndStorage();
    final destination = _joinPath(entry.parentPath, newName.trim());
    state = state.copyWith(operating: true);
    try {
      final renamed = await ref.read(filesRepositoryProvider).moveEntry(
            server: server,
            storageId: storage.id,
            source: entry.path,
            destination: destination,
            confirmUnpublish: confirmUnpublish,
          );
      await _loadEntries(
        storage: storage,
        path: state.currentPath,
        refresh: true,
        reloadAdminStatus: true,
      );
      if (state.selectedEntry?.path == entry.path) {
        state = state.copyWith(selectedEntry: renamed);
      }
      return renamed;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Deletes a single [entry] (passing `recursive: true` for directories).
  Future<void> deleteSingleEntry(FileEntry entry) async {
    final (server, storage) = _requireServerAndStorage();
    state = state.copyWith(operating: true);
    try {
      await ref.read(filesRepositoryProvider).deleteEntry(
            server: server,
            storageId: storage.id,
            path: entry.path,
            recursive: entry.isDir,
          );
      if (state.selectedEntry?.path == entry.path) {
        state = state.copyWith(clearSelectedEntry: true);
      }
      await _loadEntries(
        storage: storage,
        path: state.currentPath,
        refresh: true,
        reloadAdminStatus: true,
      );
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Generates a 24-hour temporary read-only direct link for [entry].
  Future<FileLinkResult> createFileLink(FileEntry entry) async {
    final (server, storage) = _requireServerAndStorage();
    return ref.read(filesRepositoryProvider).createFileLink(
          server: server,
          storageId: storage.id,
          path: entry.path,
        );
  }

  // ---------- Clipboard & Batch Transfer / Delete ----------

  /// Stages [entries] into the move/copy clipboard and exits selection mode.
  void stageClipboard(
    BatchTransferOperation operation,
    List<FileEntry> entries,
  ) {
    final storage = state.selectedStorage;
    if (storage == null || entries.isEmpty) return;
    state = state.copyWith(
      selectionMode: false,
      selectedPaths: const {},
      clipboard: FileClipboard(
        storageId: storage.id,
        storageName: storage.name,
        operation: operation,
        sourceDir: state.currentPath,
        entries: List<FileEntry>.unmodifiable(entries),
      ),
    );
  }

  /// Clears the staged move/copy clipboard.
  void clearClipboard() {
    state = state.copyWith(clearClipboard: true);
  }

  /// Pastes staged clipboard entries into the active directory using Zdir5's
  /// unified `/entries/batch` endpoint.
  Future<BatchOperationResult> pasteClipboard({
    bool confirmUnpublish = false,
  }) async {
    final (server, storage) = _requireServerAndStorage();
    final clip = state.clipboard;
    if (clip == null || !state.canPasteHere) {
      throw const ApiException(errorKey: 'files.invalid_move');
    }

    state = state.copyWith(operating: true);
    try {
      final result = await ref.read(filesRepositoryProvider).batchTransfer(
            server: server,
            storageId: storage.id,
            operation: clip.operation,
            sources: clip.entries.map((e) => e.path).toList(growable: false),
            destination: state.currentPath,
            confirmUnpublish: confirmUnpublish,
          );
      if (result.succeeded > 0 || !result.hasFailures) {
        state = state.copyWith(clearClipboard: true);
      }
      await _loadEntries(
        storage: storage,
        path: state.currentPath,
        refresh: true,
        reloadAdminStatus: true,
      );
      return result;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Deletes all currently selected entries via `/entries/batch-delete`.
  Future<BatchOperationResult> deleteSelectedEntries() async {
    final (server, storage) = _requireServerAndStorage();
    final items = state.selectedEntries;
    if (items.isEmpty) {
      throw const ApiException(errorKey: 'validation.transfer_sources');
    }
    final hasDirs = items.any((e) => e.isDir);

    state = state.copyWith(operating: true);
    try {
      final result = await ref.read(filesRepositoryProvider).batchDelete(
            server: server,
            storageId: storage.id,
            sources: items.map((e) => e.path).toList(growable: false),
            recursive: hasDirs,
          );
      state = state.copyWith(
        selectionMode: false,
        selectedPaths: const {},
        clearSelectedEntry: true,
      );
      await _loadEntries(
        storage: storage,
        path: state.currentPath,
        refresh: true,
        reloadAdminStatus: true,
      );
      return result;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  // ---------- Archive Extract & Compress ----------

  /// Starts extracting [entry] on the server and polls task progress until done.
  Future<ArchiveTask> extractArchive(FileEntry entry) async {
    final (server, storage) = _requireServerAndStorage();
    final task = await ref.read(filesRepositoryProvider).extractArchive(
          server: server,
          storageId: storage.id,
          path: entry.path,
        );
    _trackArchiveTask(serverId: server.id, task: task);
    return task;
  }

  /// Starts compressing a single [entry] into a ZIP archive and polls progress.
  Future<ArchiveTask> compressSingle(FileEntry entry) async {
    final (server, storage) = _requireServerAndStorage();
    final task = await ref.read(filesRepositoryProvider).compressArchive(
          server: server,
          storageId: storage.id,
          path: entry.path,
        );
    _trackArchiveTask(serverId: server.id, task: task);
    return task;
  }

  /// Starts compressing currently selected entries into `[archiveName].zip`.
  Future<ArchiveTask> compressSelected(String archiveName) async {
    final (server, storage) = _requireServerAndStorage();
    final items = state.selectedEntries;
    if (items.isEmpty) {
      throw const ApiException(errorKey: 'validation.archive_sources');
    }
    final cleanName = archiveName.trim();
    final task = await ref.read(filesRepositoryProvider).compressArchiveBatch(
          server: server,
          storageId: storage.id,
          sources: items.map((e) => e.path).toList(growable: false),
          name: cleanName,
        );
    state = state.copyWith(
      selectionMode: false,
      selectedPaths: const {},
    );
    _trackArchiveTask(serverId: server.id, task: task);
    return task;
  }

  /// Dismisses the archive progress/status banner.
  void dismissArchiveTask() {
    _stopArchivePolling();
    state = state.copyWith(clearArchiveTask: true);
  }

  void _trackArchiveTask({
    required int serverId,
    required ArchiveTask task,
  }) {
    _stopArchivePolling();
    state = state.copyWith(activeArchiveTask: task);

    if (task.status.isTerminal) {
      if (task.status == ArchiveTaskStatus.completed) {
        Future.microtask(refresh);
      }
      return;
    }

    _archivePollTimer = Timer.periodic(_archivePollInterval, (_) async {
      final auth = ref.read(authControllerProvider);
      final server = auth.server;
      if (!auth.isAuthenticated || server == null || server.id != serverId) {
        _stopArchivePolling();
        return;
      }
      try {
        final latest = await ref.read(filesRepositoryProvider).getArchiveTask(
              server: server,
              storageId: task.storageId,
              taskId: task.id,
            );
        state = state.copyWith(activeArchiveTask: latest);
        if (latest.status.isTerminal) {
          _stopArchivePolling();
          if (latest.status == ArchiveTaskStatus.completed &&
              state.selectedStorage?.id == latest.storageId) {
            await _loadEntries(
              storage: state.selectedStorage!,
              path: state.currentPath,
              refresh: true,
            );
          }
        }
      } catch (_) {
        _stopArchivePolling();
      }
    });
  }

  (dynamic, StorageInfo) _requireServerAndStorage() {
    final server = ref.read(authControllerProvider).server;
    final storage = state.selectedStorage;
    if (server == null || storage == null) {
      throw const ApiException(errorKey: 'storage.unavailable');
    }
    return (server, storage);
  }

  Future<void> _loadEntries({
    required StorageInfo storage,
    required String path,
    required bool refresh,
    bool reloadAdminStatus = false,
  }) async {
    final auth = ref.read(authControllerProvider);
    final server = auth.server;
    if (server == null) return;

    final gen = ++_requestGeneration;
    state = state.copyWith(
      loadingEntries: true,
      loadingMore: false,
      clearError: true,
    );

    final repo = ref.read(filesRepositoryProvider);
    try {
      final pageFuture = repo.listEntries(
        server: server,
        storageId: storage.id,
        path: path,
        sort: state.sortField,
        order: state.sortOrder,
        limit: _pageSize,
        refresh: refresh,
      );

      final Future<Map<String, EntryStatusBadge>>? statusFuture =
          (auth.isAdmin && reloadAdminStatus)
              ? repo.fetchAdminStatusMap(
                  server: server,
                  storageId: storage.id,
                  includePublic: storage.capabilities.public,
                  includeShares:
                      storage.capabilities.share && (state.isPro ?? true),
                )
              : null;

      final page = await pageFuture;
      final statusMap =
          statusFuture != null ? await statusFuture : state.statusByPath;

      if (gen != _requestGeneration) return;
      state = state.copyWith(
        entries: page.entries,
        total: page.total,
        nextCursor: page.nextCursor,
        clearNextCursor: !page.hasMore,
        statusByPath: auth.isAdmin ? statusMap : const {},
        loadingEntries: false,
        clearError: true,
      );
    } on ApiException catch (err) {
      if (gen != _requestGeneration) return;
      state = state.copyWith(
        loadingEntries: false,
        errorKey: err.errorKey,
      );
    } catch (_) {
      if (gen != _requestGeneration) return;
      state = state.copyWith(
        loadingEntries: false,
        errorKey: 'ui.errors.network',
      );
    }
  }

  static String _cleanPath(String raw) {
    var p = raw.trim();
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    while (p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  static String _joinPath(String parent, String child) {
    final cleanParent = _cleanPath(parent);
    if (cleanParent.isEmpty) return child;
    return '$cleanParent/$child';
  }
}

final filesControllerProvider =
    NotifierProvider<FilesController, FilesState>(FilesController.new);
