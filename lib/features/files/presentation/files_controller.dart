import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/storage/preferences_service.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/file_operations_models.dart';
import '../../../shared/models/storage_models.dart';
import '../../auth/presentation/auth_controller.dart';

/// Mutating file operation currently in progress, surfaced as a loading state.
enum FileOperationKind { create, rename, delete, paste }

/// Result of a "Show in Files" locate request initiated from another feature.
enum FileRevealResult {
  /// The target entry was found, scrolled into view, and highlighted.
  found,

  /// The target folder opened successfully without a specific entry to select.
  openedDirectory,

  /// The folder opened but the requested entry was not among the fetched pages.
  notFound,

  /// The storage is missing, removed, or inaccessible to the current role.
  storageUnavailable,

  /// Loading the target folder failed.
  directoryUnavailable,

  /// A newer navigation or locate request superseded this one.
  cancelled,
}

/// Outcome kind for user-visible feedback after a locate request fails.
enum FileRevealOutcome { notFound, storageUnavailable, directoryUnavailable }

/// One-shot feedback payload emitted when a locate request cannot highlight
/// its target, consumed by [FilesPage] to show a SnackBar.
@immutable
class FileRevealFeedback {
  const FileRevealFeedback({
    required this.id,
    required this.outcome,
    required this.entryName,
  });

  final int id;
  final FileRevealOutcome outcome;
  final String entryName;
}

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
    this.activeOperation,
    this.errorKey,
    this.selectedEntry,
    this.selectionMode = false,
    this.selectedPaths = const {},
    this.clipboard,
    this.activeArchiveTask,
    this.revealedEntryPath,
    this.revealScrollToken = 0,
    this.revealFeedback,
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

  /// Kind of active mutation, used to show a specific loading state.
  final FileOperationKind? activeOperation;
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

  /// Entry path temporarily highlighted after a cross-feature locate request.
  final String? revealedEntryPath;

  /// Monotonic token incremented whenever a locate request finds its target so
  /// [FilesPage] scrolls to it even when the same path is located repeatedly.
  final int revealScrollToken;

  /// Pending one-shot feedback for the next [FilesPage] listener or mount.
  final FileRevealFeedback? revealFeedback;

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
    FileOperationKind? activeOperation,
    bool clearActiveOperation = false,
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
    String? revealedEntryPath,
    bool clearRevealedEntryPath = false,
    int? revealScrollToken,
    FileRevealFeedback? revealFeedback,
    bool clearRevealFeedback = false,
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
      activeOperation: clearActiveOperation
          ? null
          : (activeOperation ?? this.activeOperation),
      errorKey: clearError ? null : (errorKey ?? this.errorKey),
      selectedEntry:
          clearSelectedEntry ? null : (selectedEntry ?? this.selectedEntry),
      selectionMode: selectionMode ?? this.selectionMode,
      selectedPaths: selectedPaths ?? this.selectedPaths,
      clipboard: clearClipboard ? null : (clipboard ?? this.clipboard),
      activeArchiveTask: clearArchiveTask
          ? null
          : (activeArchiveTask ?? this.activeArchiveTask),
      revealedEntryPath: clearRevealedEntryPath
          ? null
          : (revealedEntryPath ?? this.revealedEntryPath),
      revealScrollToken: revealScrollToken ?? this.revealScrollToken,
      revealFeedback: clearRevealFeedback
          ? null
          : (revealFeedback ?? this.revealFeedback),
    );
  }
}

/// Cached directory listing snapshot stored in memory with LRU eviction.
class _DirectoryCacheEntry {
  const _DirectoryCacheEntry({
    required this.entries,
    required this.total,
    required this.nextCursor,
    required this.cachedAt,
  });

  final List<FileEntry> entries;
  final int total;
  final String? nextCursor;
  final DateTime cachedAt;

  bool isFresh(DateTime now) =>
      now.difference(cachedAt) < FilesController.directoryCacheTtl;
}

/// Cached admin publication/share status snapshot for a single storage.
class _AdminStatusCacheEntry {
  const _AdminStatusCacheEntry({
    required this.statusByPath,
    required this.cachedAt,
  });

  final Map<String, EntryStatusBadge> statusByPath;
  final DateTime cachedAt;

  bool isFresh(DateTime now) =>
      now.difference(cachedAt) < FilesController.directoryCacheTtl;
}

/// Manages storage selection, cursor-paginated directory browsing with a
/// 10-minute in-memory LRU cache (supporting instant navigation, SWR background
/// revalidation after expiry, pull-to-refresh bypass, and automatic write
/// invalidation), sorting, list/grid preferences, multi-select batch
/// operations, clipboard staging, temporary direct links, and archive polling.
class FilesController extends Notifier<FilesState> {
  static const int _pageSize = 50;
  static const int _maxCachedDirectories = 50;
  static const Duration _archivePollInterval = Duration(milliseconds: 1200);

  /// Maximum number of cursor pages fetched while locating a remote entry
  /// (20 pages * 50 entries = up to 1000 entries), matching the web admin.
  static const int maxRevealPages = 20;

  /// Time-to-live for cached directory listings before background revalidation.
  static const Duration directoryCacheTtl = Duration(minutes: 10);

  /// Duration the located entry remains highlighted before fading back.
  @visibleForTesting
  static Duration revealHighlightDuration = const Duration(seconds: 3);

  /// Overridable clock hook used by unit tests to verify cache expiry/SWR.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  int _requestGeneration = 0;
  int _revealToken = 0;
  int _revealFeedbackSerial = 0;
  Timer? _archivePollTimer;
  Timer? _revealHighlightTimer;
  Future<void>? _initialLoadFuture;
  final LinkedHashMap<String, _DirectoryCacheEntry> _dirCache =
      LinkedHashMap<String, _DirectoryCacheEntry>();
  final Map<String, _AdminStatusCacheEntry> _adminStatusCache = {};

  @override
  FilesState build() {
    ref.onDispose(_stopArchivePolling);
    ref.onDispose(_cancelRevealHighlightTimer);
    _stopArchivePolling();
    _cancelRevealHighlightTimer();
    _clearAllCaches();
    _initialLoadFuture = null;
    _revealToken++;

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

  void _cancelRevealHighlightTimer() {
    _revealHighlightTimer?.cancel();
    _revealHighlightTimer = null;
  }

  /// Cancels any in-flight locate request and clears transient highlight state.
  void _cancelActiveReveal() {
    _revealToken++;
    _cancelRevealHighlightTimer();
    if (state.revealedEntryPath != null) {
      state = state.copyWith(clearRevealedEntryPath: true);
    }
  }

  /// Clears the pending one-shot locate feedback after the UI has shown it.
  void consumeRevealFeedback() {
    if (state.revealFeedback == null) return;
    state = state.copyWith(clearRevealFeedback: true);
  }

  void _publishRevealFeedback(
    FileRevealOutcome outcome, {
    required String entryName,
  }) {
    state = state.copyWith(
      revealFeedback: FileRevealFeedback(
        id: ++_revealFeedbackSerial,
        outcome: outcome,
        entryName: entryName,
      ),
      clearRevealedEntryPath: true,
    );
  }

  void _clearAllCaches() {
    _dirCache.clear();
    _adminStatusCache.clear();
  }

  /// Invalidates cached directory listings for [storageId] at [path] across all
  /// sort orders. When [includeDescendants] is `true`, nested subdirectories
  /// under [path] are invalidated as well (used after directory moves/deletes).
  void invalidateDirectoryCache({
    required int storageId,
    required String path,
    bool includeDescendants = false,
  }) {
    final serverId = ref.read(authControllerProvider).server?.id;
    if (serverId == null) return;
    final clean = _cleanPath(path);
    final prefix = '$serverId|$storageId|';

    _dirCache.removeWhere((key, _) {
      if (!key.startsWith(prefix)) return false;
      final parts = key.split('|');
      if (parts.length < 5) return false;
      final cachedPath = parts[2];
      if (cachedPath == clean) return true;
      if (includeDescendants) {
        if (clean.isEmpty) return true;
        return cachedPath.startsWith('$clean/');
      }
      return false;
    });
  }

  void _invalidateAdminStatusCache({
    required int serverId,
    required int storageId,
  }) {
    _adminStatusCache.remove('$serverId|$storageId');
  }

  String _dirCacheKey({
    required int serverId,
    required int storageId,
    required String path,
    required FileSortField sort,
    required SortOrder order,
  }) {
    return '$serverId|$storageId|${_cleanPath(path)}|${sort.wireValue}|${order.wireValue}';
  }

  _DirectoryCacheEntry? _readDirCache(String key) {
    final entry = _dirCache.remove(key);
    if (entry != null) {
      _dirCache[key] = entry;
    }
    return entry;
  }

  void _writeDirCache(String key, _DirectoryCacheEntry entry) {
    _dirCache.remove(key);
    _dirCache[key] = entry;
    while (_dirCache.length > _maxCachedDirectories) {
      _dirCache.remove(_dirCache.keys.first);
    }
  }

  void _stopArchivePolling() {
    _archivePollTimer?.cancel();
    _archivePollTimer = null;
  }

  /// Single-flight wrapper around [_loadInitialForSessionImpl] so concurrent
  /// callers (e.g. a locate request racing the initial session load) share the
  /// same storage discovery request.
  Future<void> _loadInitialForSession() {
    final inFlight = _initialLoadFuture;
    if (inFlight != null) return inFlight;
    final future = _loadInitialForSessionImpl();
    _initialLoadFuture = future;
    unawaited(
      future.whenComplete(() {
        if (identical(_initialLoadFuture, future)) {
          _initialLoadFuture = null;
        }
      }),
    );
    return future;
  }

  /// Resolves accessible storages and loads the initial root directory.
  ///
  /// Strictly enforces role boundaries: regular users lock onto their bound
  /// storage and never invoke `/api/v1/entitlements`, `/public-entries`, or `/shares`.
  Future<void> _loadInitialForSessionImpl() async {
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
      clearRevealedEntryPath: true,
      clearRevealFeedback: true,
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

      final preferredStorageId = user.role.isAdmin
          ? ref.read(preferencesServiceProvider).getLastStorageId(server.id)
          : null;
      final selected = _pickInitialStorage(
        storages: storages,
        boundStorageId: user.role.isRegularUser ? user.storageId : null,
        preferredStorageId: preferredStorageId,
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
    int? preferredStorageId,
  }) {
    if (storages.isEmpty) return null;
    if (boundStorageId != null) {
      for (final s in storages) {
        if (s.id == boundStorageId) return s;
      }
    }
    if (preferredStorageId != null) {
      for (final s in storages) {
        if (s.id == preferredStorageId) return s;
      }
    }
    for (final s in storages) {
      if (s.isDefault) return s;
    }
    return storages.first;
  }

  /// Switches the active storage (admin-only action), persists the choice per
  /// server, and resets directory state to the storage root.
  Future<void> selectStorage(StorageInfo storage) async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAdmin) return;
    _cancelActiveReveal();
    final server = auth.server;
    if (server != null) {
      unawaited(
        ref
            .read(preferencesServiceProvider)
            .setLastStorageId(server.id, storage.id),
      );
    }
    if (state.selectedStorage?.id == storage.id && state.currentPath.isEmpty) {
      return;
    }

    state = state.copyWith(
      selectedStorage: storage,
      currentPath: '',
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
      useCache: true,
    );
  }

  /// Navigates into a directory at [path] within the active storage.
  Future<void> openDirectory(String path) async {
    final storage = state.selectedStorage;
    if (storage == null) return;
    _cancelActiveReveal();
    final cleanPath = _cleanPath(path);

    state = state.copyWith(
      currentPath: cleanPath,
      selectionMode: false,
      selectedPaths: const {},
      clearSelectedEntry: true,
      clearError: true,
    );

    await _loadEntries(
      storage: storage,
      path: cleanPath,
      refresh: false,
      useCache: true,
    );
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

  /// Refreshes the active directory (bypassing and updating its client cache).
  Future<void> refresh() async {
    _cancelActiveReveal();
    unawaited(
      ref.read(authControllerProvider.notifier).retryPendingVerification(),
    );
    final storage = state.selectedStorage;
    if (storage == null) {
      await _loadInitialForSession();
      return;
    }
    final server = ref.read(authControllerProvider).server;
    if (server != null) {
      invalidateDirectoryCache(
        storageId: storage.id,
        path: state.currentPath,
      );
      _invalidateAdminStatusCache(serverId: server.id, storageId: storage.id);
    }
    await _loadEntries(
      storage: storage,
      path: state.currentPath,
      refresh: true,
      reloadAdminStatus: true,
      useCache: false,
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

    await _appendNextPage(gen: _requestGeneration);
  }

  /// Fetches and appends one cursor page for the active directory.
  ///
  /// Returns `true` when a page was appended, and `false` when no page is
  /// available, another load is in flight, the request was superseded, or the
  /// network call failed. Shared by scroll pagination and locate lookups.
  Future<bool> _appendNextPage({required int gen}) async {
    final storage = state.selectedStorage;
    final cursor = state.nextCursor;
    final server = ref.read(authControllerProvider).server;
    if (storage == null ||
        server == null ||
        cursor == null ||
        cursor.isEmpty ||
        state.loadingEntries ||
        state.loadingMore) {
      return false;
    }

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
      if (gen != _requestGeneration) return false;
      final merged = [...state.entries, ...page.entries];
      final key = _dirCacheKey(
        serverId: server.id,
        storageId: storage.id,
        path: state.currentPath,
        sort: state.sortField,
        order: state.sortOrder,
      );
      final existing = _readDirCache(key);
      _writeDirCache(
        key,
        _DirectoryCacheEntry(
          entries: List<FileEntry>.unmodifiable(merged),
          total: page.total,
          nextCursor: page.hasMore ? page.nextCursor : null,
          cachedAt: existing?.cachedAt ?? clock(),
        ),
      );
      state = state.copyWith(
        entries: merged,
        total: page.total,
        nextCursor: page.nextCursor,
        clearNextCursor: !page.hasMore,
        loadingMore: false,
      );
      return true;
    } catch (_) {
      if (gen != _requestGeneration) return false;
      state = state.copyWith(loadingMore: false);
      return false;
    }
  }

  /// Locates a remote entry inside the built-in file browser.
  ///
  /// Switches to [storageId], loads [directoryPath], and searches for
  /// [entryName]. When the entry is not among the first loaded page, up to
  /// [maxRevealPages] cursor pages are fetched. On success the entry path is
  /// stored in [FilesState.revealedEntryPath] so the files page scrolls to and
  /// highlights it. When [entryName] is null or empty, the target directory is
  /// simply opened without highlighting a specific entry.
  ///
  /// Enforces role boundaries: regular users may only locate entries inside
  /// their bound storage. Any manual navigation cancels an in-flight locate.
  Future<FileRevealResult> revealEntry({
    required int storageId,
    required String directoryPath,
    String? entryName,
  }) async {
    final cleanDir = _cleanPath(directoryPath);
    final cleanName = entryName?.trim() ?? '';
    final token = ++_revealToken;
    _cancelRevealHighlightTimer();
    if (state.revealedEntryPath != null) {
      state = state.copyWith(clearRevealedEntryPath: true);
    }

    final auth = ref.read(authControllerProvider);
    final server = auth.server;
    final user = auth.user;
    if (!auth.isAuthenticated || server == null || user == null) {
      _publishRevealFeedback(
        FileRevealOutcome.storageUnavailable,
        entryName: cleanName,
      );
      return FileRevealResult.storageUnavailable;
    }

    if (state.storages.isEmpty) {
      await _loadInitialForSession();
      if (token != _revealToken) return FileRevealResult.cancelled;
    }

    StorageInfo? storage;
    for (final candidate in state.storages) {
      if (candidate.id == storageId) {
        storage = candidate;
        break;
      }
    }
    if (user.role.isRegularUser &&
        user.storageId != null &&
        user.storageId != storageId) {
      storage = null;
    }
    if (storage == null) {
      _publishRevealFeedback(
        FileRevealOutcome.storageUnavailable,
        entryName: cleanName,
      );
      return FileRevealResult.storageUnavailable;
    }

    final switchingStorage = state.selectedStorage?.id != storage.id;
    if (switchingStorage && user.role.isAdmin) {
      unawaited(
        ref
            .read(preferencesServiceProvider)
            .setLastStorageId(server.id, storage.id),
      );
    }

    // Bypass the local directory cache so freshly completed server-side
    // uploads/offline downloads are visible even if this folder was viewed
    // within the cache TTL.
    invalidateDirectoryCache(storageId: storage.id, path: cleanDir);

    state = state.copyWith(
      selectedStorage: storage,
      currentPath: cleanDir,
      selectionMode: false,
      selectedPaths: const {},
      clearSelectedEntry: true,
      clearError: true,
      loadingMore: false,
      clearRevealFeedback: true,
      clearRevealedEntryPath: true,
      clearClipboard: switchingStorage,
    );

    await _loadEntries(
      storage: storage,
      path: cleanDir,
      refresh: false,
      reloadAdminStatus: switchingStorage,
      useCache: true,
    );
    if (token != _revealToken) return FileRevealResult.cancelled;
    if (state.selectedStorage?.id != storage.id ||
        state.currentPath != cleanDir) {
      return FileRevealResult.cancelled;
    }
    if (state.errorKey != null && state.entries.isEmpty) {
      _publishRevealFeedback(
        FileRevealOutcome.directoryUnavailable,
        entryName: cleanName,
      );
      return FileRevealResult.directoryUnavailable;
    }
    if (cleanName.isEmpty) {
      return FileRevealResult.openedDirectory;
    }

    final targetPath = _joinPath(cleanDir, cleanName);
    FileEntry? findTarget() {
      for (final entry in state.entries) {
        if (entry.name == cleanName || _cleanPath(entry.path) == targetPath) {
          return entry;
        }
      }
      return null;
    }

    var match = findTarget();
    var pagesLoaded = 1;
    while (match == null && state.hasMore && pagesLoaded < maxRevealPages) {
      if (token != _revealToken) return FileRevealResult.cancelled;
      final gen = _requestGeneration;
      final appended = await _appendNextPage(gen: gen);
      if (token != _revealToken || gen != _requestGeneration) {
        return FileRevealResult.cancelled;
      }
      if (!appended) break;
      pagesLoaded++;
      match = findTarget();
    }
    if (token != _revealToken) return FileRevealResult.cancelled;

    if (match == null) {
      _publishRevealFeedback(
        FileRevealOutcome.notFound,
        entryName: cleanName,
      );
      return FileRevealResult.notFound;
    }

    final foundPath = match.path;
    state = state.copyWith(
      revealedEntryPath: foundPath,
      revealScrollToken: state.revealScrollToken + 1,
      clearRevealFeedback: true,
    );
    _cancelRevealHighlightTimer();
    _revealHighlightTimer = Timer(revealHighlightDuration, () {
      if (state.revealedEntryPath == foundPath) {
        state = state.copyWith(clearRevealedEntryPath: true);
      }
    });
    return FileRevealResult.found;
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
    _cancelActiveReveal();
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
        useCache: true,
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
    final listPath = state.currentPath;
    _beginOperation(FileOperationKind.create);
    try {
      final created = await ref.read(filesRepositoryProvider).createDirectory(
            server: server,
            storageId: storage.id,
            path: targetPath,
          );
      invalidateDirectoryCache(storageId: storage.id, path: listPath);
      _applyLocalCreate(created);
      _revalidateDirectorySilently(storage: storage, path: listPath);
      return created;
    } catch (err) {
      _revalidateDirectorySilently(storage: storage, path: listPath);
      rethrow;
    } finally {
      _endOperation();
    }
  }

  /// Creates an empty file named [name] inside the current directory.
  Future<FileEntry> createFile(String name) async {
    final (server, storage) = _requireServerAndStorage();
    final targetPath = _joinPath(state.currentPath, name.trim());
    final listPath = state.currentPath;
    _beginOperation(FileOperationKind.create);
    try {
      final created = await ref.read(filesRepositoryProvider).createFile(
            server: server,
            storageId: storage.id,
            path: targetPath,
          );
      invalidateDirectoryCache(storageId: storage.id, path: listPath);
      _applyLocalCreate(created);
      _revalidateDirectorySilently(storage: storage, path: listPath);
      return created;
    } catch (err) {
      _revalidateDirectorySilently(storage: storage, path: listPath);
      rethrow;
    } finally {
      _endOperation();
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
    final listPath = state.currentPath;
    _beginOperation(FileOperationKind.rename);
    try {
      final renamed = await ref.read(filesRepositoryProvider).moveEntry(
            server: server,
            storageId: storage.id,
            source: entry.path,
            destination: destination,
            confirmUnpublish: confirmUnpublish,
          );
      invalidateDirectoryCache(
        storageId: storage.id,
        path: listPath,
        includeDescendants: entry.isDir,
      );
      _invalidateAdminStatusCache(serverId: server.id, storageId: storage.id);
      _applyLocalRename(entry, renamed);
      _revalidateDirectorySilently(storage: storage, path: listPath);
      return renamed;
    } catch (err) {
      if (!_isUnpublishConfirmationError(err)) {
        _revalidateDirectorySilently(storage: storage, path: listPath);
      }
      rethrow;
    } finally {
      _endOperation();
    }
  }

  /// Deletes a single [entry] (passing `recursive: true` for directories).
  Future<void> deleteSingleEntry(FileEntry entry) async {
    final (server, storage) = _requireServerAndStorage();
    final listPath = state.currentPath;
    _beginOperation(FileOperationKind.delete);
    try {
      await ref.read(filesRepositoryProvider).deleteEntry(
            server: server,
            storageId: storage.id,
            path: entry.path,
            recursive: entry.isDir,
          );
      invalidateDirectoryCache(
        storageId: storage.id,
        path: listPath,
        includeDescendants: entry.isDir,
      );
      _invalidateAdminStatusCache(serverId: server.id, storageId: storage.id);
      _applyLocalDelete({entry.path});
      _revalidateDirectorySilently(storage: storage, path: listPath);
    } catch (err) {
      _revalidateDirectorySilently(storage: storage, path: listPath);
      rethrow;
    } finally {
      _endOperation();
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

    final listPath = state.currentPath;
    _beginOperation(FileOperationKind.paste);
    try {
      final result = await ref.read(filesRepositoryProvider).batchTransfer(
            server: server,
            storageId: storage.id,
            operation: clip.operation,
            sources: clip.entries.map((e) => e.path).toList(growable: false),
            destination: listPath,
            confirmUnpublish: confirmUnpublish,
          );
      if (result.succeeded > 0 || !result.hasFailures) {
        state = state.copyWith(clearClipboard: true);
      }
      final movedDirs = clip.operation == BatchTransferOperation.move &&
          clip.entries.any((e) => e.isDir);
      invalidateDirectoryCache(
        storageId: storage.id,
        path: clip.sourceDir,
        includeDescendants: movedDirs,
      );
      invalidateDirectoryCache(
        storageId: storage.id,
        path: listPath,
      );
      _invalidateAdminStatusCache(serverId: server.id, storageId: storage.id);
      _revalidateDirectorySilently(storage: storage, path: listPath);
      return result;
    } catch (err) {
      if (!_isUnpublishConfirmationError(err)) {
        _revalidateDirectorySilently(storage: storage, path: listPath);
      }
      rethrow;
    } finally {
      _endOperation();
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
    final listPath = state.currentPath;

    _beginOperation(FileOperationKind.delete);
    try {
      final result = await ref.read(filesRepositoryProvider).batchDelete(
            server: server,
            storageId: storage.id,
            sources: items.map((e) => e.path).toList(growable: false),
            recursive: hasDirs,
          );
      final failedItems = result.failedItems;
      final failedPaths =
          failedItems.map((item) => _cleanPath(item.source)).toSet();
      final Set<String> deletedPaths;
      if (!result.hasFailures) {
        deletedPaths = {for (final item in items) item.path};
      } else if (failedItems.isNotEmpty) {
        deletedPaths = {
          for (final item in items)
            if (!failedPaths.contains(_cleanPath(item.path))) item.path,
        };
      } else {
        deletedPaths = const {};
      }
      state = state.copyWith(
        selectionMode: false,
        selectedPaths: const {},
      );
      invalidateDirectoryCache(
        storageId: storage.id,
        path: listPath,
        includeDescendants: hasDirs,
      );
      _invalidateAdminStatusCache(serverId: server.id, storageId: storage.id);
      _applyLocalDelete(deletedPaths);
      _revalidateDirectorySilently(storage: storage, path: listPath);
      return result;
    } catch (err) {
      _revalidateDirectorySilently(storage: storage, path: listPath);
      rethrow;
    } finally {
      _endOperation();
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
          if (latest.status == ArchiveTaskStatus.completed) {
            invalidateDirectoryCache(
              storageId: latest.storageId,
              path: state.currentPath,
              includeDescendants: true,
            );
            if (state.selectedStorage?.id == latest.storageId) {
              await _loadEntries(
                storage: state.selectedStorage!,
                path: state.currentPath,
                refresh: true,
                useCache: false,
              );
            }
          }
        }
      } catch (_) {
        _stopArchivePolling();
      }
    });
  }

  void _beginOperation(FileOperationKind kind) {
    state = state.copyWith(
      operating: true,
      activeOperation: kind,
    );
  }

  void _endOperation() {
    state = state.copyWith(
      operating: false,
      clearActiveOperation: true,
    );
  }

  /// Applies a confirmed rename to the loaded list immediately.
  void _applyLocalRename(FileEntry source, FileEntry renamed) {
    final updatedEntries = <FileEntry>[
      for (final entry in state.entries)
        if (entry.path == source.path) renamed else entry,
    ];
    final updatedStatus =
        Map<String, EntryStatusBadge>.from(state.statusByPath);
    _removeStatusFor(
      updatedStatus,
      _cleanPath(source.path),
      source.isDir,
    );
    state = state.copyWith(
      entries: List<FileEntry>.unmodifiable(updatedEntries),
      statusByPath: Map<String, EntryStatusBadge>.unmodifiable(updatedStatus),
      selectedEntry: state.selectedEntry?.path == source.path ? renamed : null,
    );
  }

  bool _isUnpublishConfirmationError(Object error) {
    return error is ApiException &&
        error.errorKey == 'validation.public_unpublish_required';
  }

  /// Appends a confirmed created entry to the loaded list immediately.
  void _applyLocalCreate(FileEntry created) {
    final normalizedPath = _cleanPath(created.path);
    final exists = state.entries.any(
      (entry) => _cleanPath(entry.path) == normalizedPath,
    );
    if (exists) return;
    state = state.copyWith(
      entries: List<FileEntry>.unmodifiable([...state.entries, created]),
      total: state.total + 1,
    );
  }

  /// Removes confirmed deleted entries from the loaded list immediately.
  void _applyLocalDelete(Set<String> deletedPaths) {
    if (deletedPaths.isEmpty) return;
    final normalizedDeleted = deletedPaths.map(_cleanPath).toSet();
    final remaining = <FileEntry>[
      for (final entry in state.entries)
        if (!normalizedDeleted.contains(_cleanPath(entry.path))) entry,
    ];
    final removedCount = state.entries.length - remaining.length;
    final nextTotal = state.total > removedCount
        ? state.total - removedCount
        : 0;
    final selected = state.selectedEntry;
    final selectedDeleted = selected != null &&
        normalizedDeleted.contains(_cleanPath(selected.path));
    final updatedStatus =
        Map<String, EntryStatusBadge>.from(state.statusByPath);
    for (final path in normalizedDeleted) {
      _removeStatusFor(updatedStatus, path, true);
    }
    state = state.copyWith(
      entries: List<FileEntry>.unmodifiable(remaining),
      total: nextTotal,
      statusByPath: Map<String, EntryStatusBadge>.unmodifiable(updatedStatus),
      clearSelectedEntry: selectedDeleted,
    );
  }

  void _removeStatusFor(
    Map<String, EntryStatusBadge> statusMap,
    String path,
    bool includeDescendants,
  ) {
    statusMap.remove(path);
    if (includeDescendants) {
      final prefix = '$path/';
      statusMap.removeWhere((key, _) => key.startsWith(prefix));
    }
  }

  /// Refreshes the current directory after a confirmed mutation without
  /// blocking success feedback; failures keep the local list update.
  void _revalidateDirectorySilently({
    required StorageInfo storage,
    required String path,
  }) {
    unawaited(
      _loadEntries(
        storage: storage,
        path: path,
        refresh: true,
        reloadAdminStatus: true,
        useCache: false,
        silent: true,
      ),
    );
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
    bool useCache = false,
    bool silent = false,
  }) async {
    final auth = ref.read(authControllerProvider);
    final server = auth.server;
    if (server == null) return;

    final now = clock();
    final cacheKey = _dirCacheKey(
      serverId: server.id,
      storageId: storage.id,
      path: path,
      sort: state.sortField,
      order: state.sortOrder,
    );
    final statusCacheKey = '${server.id}|${storage.id}';
    final cachedDir = useCache ? _readDirCache(cacheKey) : null;
    final cachedStatus = auth.isAdmin ? _adminStatusCache[statusCacheKey] : null;
    final hasFreshStatus = cachedStatus != null && cachedStatus.isFresh(now);

    // 1. Fresh cache hit (< 10 min): display instantaneously with zero API calls.
    if (cachedDir != null && cachedDir.isFresh(now)) {
      final gen = ++_requestGeneration;
      final needAdminStatusFetch =
          auth.isAdmin && reloadAdminStatus && !hasFreshStatus;
      state = state.copyWith(
        entries: cachedDir.entries,
        total: cachedDir.total,
        nextCursor: cachedDir.nextCursor,
        clearNextCursor:
            cachedDir.nextCursor == null || cachedDir.nextCursor!.isEmpty,
        statusByPath: auth.isAdmin
            ? (cachedStatus?.statusByPath ?? state.statusByPath)
            : const {},
        loadingEntries: false,
        loadingMore: false,
        clearError: true,
      );
      if (needAdminStatusFetch) {
        unawaited(
          _refreshAdminStatusSilently(
            gen: gen,
            server: server,
            storage: storage,
          ),
        );
      }
      return;
    }

    // 2. Stale cache hit (>= 10 min): show cached entries immediately (SWR)
    //    and revalidate silently in the background without skeleton flicker.
    final isStaleWhileRevalidate = cachedDir != null;
    final gen = ++_requestGeneration;
    if (isStaleWhileRevalidate) {
      state = state.copyWith(
        entries: cachedDir.entries,
        total: cachedDir.total,
        nextCursor: cachedDir.nextCursor,
        clearNextCursor:
            cachedDir.nextCursor == null || cachedDir.nextCursor!.isEmpty,
        statusByPath: auth.isAdmin
            ? (cachedStatus?.statusByPath ?? state.statusByPath)
            : const {},
        loadingEntries: false,
        loadingMore: false,
        clearError: true,
      );
    } else if (!refresh) {
      state = state.copyWith(
        entries: const [],
        total: 0,
        clearNextCursor: true,
        statusByPath:
            auth.isAdmin && reloadAdminStatus ? const {} : state.statusByPath,
        loadingEntries: true,
        loadingMore: false,
        clearError: true,
      );
    } else if (!silent) {
      state = state.copyWith(
        loadingEntries: true,
        loadingMore: false,
        clearError: true,
      );
    }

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

      final shouldFetchAdminStatus = auth.isAdmin &&
          (reloadAdminStatus || isStaleWhileRevalidate) &&
          (refresh || !hasFreshStatus);
      final Future<Map<String, EntryStatusBadge>>? statusFuture =
          shouldFetchAdminStatus
              ? repo.fetchAdminStatusMap(
                  server: server,
                  storageId: storage.id,
                  includePublic: storage.capabilities.public,
                  includeShares:
                      storage.capabilities.share && (state.isPro ?? true),
                )
              : null;

      final page = await pageFuture;
      final statusMap = statusFuture != null
          ? await statusFuture
          : (cachedStatus?.statusByPath ?? state.statusByPath);

      if (gen != _requestGeneration) return;
      final fetchedAt = clock();
      final immutableEntries = List<FileEntry>.unmodifiable(page.entries);
      _writeDirCache(
        cacheKey,
        _DirectoryCacheEntry(
          entries: immutableEntries,
          total: page.total,
          nextCursor: page.hasMore ? page.nextCursor : null,
          cachedAt: fetchedAt,
        ),
      );
      if (auth.isAdmin && statusFuture != null) {
        _adminStatusCache[statusCacheKey] = _AdminStatusCacheEntry(
          statusByPath: Map<String, EntryStatusBadge>.unmodifiable(statusMap),
          cachedAt: fetchedAt,
        );
      }

      state = state.copyWith(
        entries: immutableEntries,
        total: page.total,
        nextCursor: page.nextCursor,
        clearNextCursor: !page.hasMore,
        statusByPath: auth.isAdmin ? statusMap : const {},
        loadingEntries: false,
        clearError: true,
      );
    } on ApiException catch (err) {
      if (gen != _requestGeneration) return;
      if (isStaleWhileRevalidate || silent) return;
      state = state.copyWith(
        loadingEntries: false,
        errorKey: err.errorKey,
      );
    } catch (_) {
      if (gen != _requestGeneration) return;
      if (isStaleWhileRevalidate || silent) return;
      state = state.copyWith(
        loadingEntries: false,
        errorKey: 'ui.errors.network',
      );
    }
  }

  Future<void> _refreshAdminStatusSilently({
    required int gen,
    required dynamic server,
    required StorageInfo storage,
  }) async {
    try {
      final statusMap = await ref.read(filesRepositoryProvider).fetchAdminStatusMap(
            server: server,
            storageId: storage.id,
            includePublic: storage.capabilities.public,
            includeShares: storage.capabilities.share && (state.isPro ?? true),
          );
      if (gen != _requestGeneration) return;
      final key = '${server.id}|${storage.id}';
      _adminStatusCache[key] = _AdminStatusCacheEntry(
        statusByPath: Map<String, EntryStatusBadge>.unmodifiable(statusMap),
        cachedAt: clock(),
      );
      state = state.copyWith(statusByPath: statusMap);
    } catch (_) {
      // Non-fatal background status refresh failure.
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
