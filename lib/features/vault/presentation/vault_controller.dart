import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/file_operations_models.dart';
import '../../../shared/models/vault_models.dart';
import '../../auth/presentation/auth_controller.dart';

/// Immutable UI state for the administrator Encrypted Vault screen.
class VaultState {
  const VaultState({
    this.status = VaultStatus.empty,
    this.statusLoaded = false,
    this.statusLoading = false,
    this.remainingSeconds = 0,
    this.currentPath = '',
    this.entries = const [],
    this.nextCursor,
    this.sortField = FileSortField.modified,
    this.sortOrder = SortOrder.desc,
    this.entriesLoading = false,
    this.loadingMore = false,
    this.operating = false,
    this.searchQuery = '',
    this.searchActive = false,
    this.searchResults = const [],
    this.searchTruncated = false,
    this.searchLoading = false,
    this.selectionMode = false,
    this.selectedPaths = const {},
    this.clipboardOperation,
    this.clipboardPaths = const [],
    this.uploadTasks = const [],
    this.hasSavedBiometricPassword = false,
    this.errorKey,
  });

  final VaultStatus status;
  final bool statusLoaded;
  final bool statusLoading;
  final int remainingSeconds;

  final String currentPath;
  final List<VaultEntry> entries;
  final String? nextCursor;
  final FileSortField sortField;
  final SortOrder sortOrder;
  final bool entriesLoading;
  final bool loadingMore;
  final bool operating;

  final String searchQuery;
  final bool searchActive;
  final List<VaultEntry> searchResults;
  final bool searchTruncated;
  final bool searchLoading;

  final bool selectionMode;
  final Set<String> selectedPaths;
  final VaultClipboardOperation? clipboardOperation;
  final List<String> clipboardPaths;

  /// In-memory upload queue rendered by the Vault upload summary and sheet.
  final List<VaultUploadTask> uploadTasks;
  final bool hasSavedBiometricPassword;
  final String? errorKey;

  bool get isUnlocked => status.unlocked;
  bool get isInitialized => status.initialized;
  bool get isReadOnly => status.readOnly;
  bool get canWrite => status.canWrite;
  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;
  bool get hasClipboard =>
      clipboardOperation != null && clipboardPaths.isNotEmpty;

  /// Breadcrumb path segments for [currentPath].
  List<String> get pathSegments => currentPath.isEmpty
      ? const []
      : currentPath.split('/').where((s) => s.isNotEmpty).toList();

  VaultState copyWith({
    VaultStatus? status,
    bool? statusLoaded,
    bool? statusLoading,
    int? remainingSeconds,
    String? currentPath,
    List<VaultEntry>? entries,
    String? nextCursor,
    bool clearNextCursor = false,
    FileSortField? sortField,
    SortOrder? sortOrder,
    bool? entriesLoading,
    bool? loadingMore,
    bool? operating,
    String? searchQuery,
    bool? searchActive,
    List<VaultEntry>? searchResults,
    bool? searchTruncated,
    bool? searchLoading,
    bool? selectionMode,
    Set<String>? selectedPaths,
    VaultClipboardOperation? clipboardOperation,
    List<String>? clipboardPaths,
    bool clearClipboard = false,
    List<VaultUploadTask>? uploadTasks,
    bool? hasSavedBiometricPassword,
    String? errorKey,
    bool clearError = false,
  }) {
    return VaultState(
      status: status ?? this.status,
      statusLoaded: statusLoaded ?? this.statusLoaded,
      statusLoading: statusLoading ?? this.statusLoading,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      currentPath: currentPath ?? this.currentPath,
      entries: entries ?? this.entries,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      sortField: sortField ?? this.sortField,
      sortOrder: sortOrder ?? this.sortOrder,
      entriesLoading: entriesLoading ?? this.entriesLoading,
      loadingMore: loadingMore ?? this.loadingMore,
      operating: operating ?? this.operating,
      searchQuery: searchQuery ?? this.searchQuery,
      searchActive: searchActive ?? this.searchActive,
      searchResults: searchResults ?? this.searchResults,
      searchTruncated: searchTruncated ?? this.searchTruncated,
      searchLoading: searchLoading ?? this.searchLoading,
      selectionMode: selectionMode ?? this.selectionMode,
      selectedPaths: selectedPaths ?? this.selectedPaths,
      clipboardOperation: clearClipboard
          ? null
          : (clipboardOperation ?? this.clipboardOperation),
      clipboardPaths:
          clearClipboard ? const [] : (clipboardPaths ?? this.clipboardPaths),
      uploadTasks: uploadTasks ?? this.uploadTasks,
      hasSavedBiometricPassword:
          hasSavedBiometricPassword ?? this.hasSavedBiometricPassword,
      errorKey: clearError ? null : (errorKey ?? this.errorKey),
    );
  }
}

/// Manages Encrypted Vault lifecycle, server-synced idle auto-lock countdown,
/// isolated decrypted cache wiping, optional biometric quick-unlock, browsing,
/// search, streaming uploads, and CRUD operations.
///
/// Strictly refuses all API calls for non-administrator users.
class VaultController extends Notifier<VaultState> {
  /// Overridable clock hook used by unit tests to verify wall-clock idle
  /// auto-lock across background suspension.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  Timer? _countdownTimer;
  DateTime? _lockDeadline;
  int _generation = 0;
  int _uploadTaskSeq = 0;
  int _uploadQueueEpoch = 0;
  int? _uploadDrainEpoch;
  CancelToken? _uploadCancelToken;
  String? _uploadingTaskId;
  bool _disposed = false;

  @override
  VaultState build() {
    _disposed = false;
    _resetUploadQueue();
    ref.onDispose(() {
      _disposed = true;
      _lockDeadline = null;
      _stopCountdown();
      _resetUploadQueue();
    });
    final auth = ref.watch(authControllerProvider);
    final server = auth.server;
    _lockDeadline = null;
    _stopCountdown();

    if (!auth.isAuthenticated || !auth.isAdmin || server == null) {
      Future.microtask(
        () => ref.read(vaultCacheServiceProvider).clearAll(),
      );
      return const VaultState();
    }

    Future.microtask(() => _bootstrapForServer(server));
    return const VaultState(statusLoading: true);
  }

  Server? _requireAdminServer() {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated || !auth.isAdmin) return null;
    return auth.server;
  }

  Future<void> _bootstrapForServer(Server server) async {
    final savedPw =
        await ref.read(secureStorageServiceProvider).readVaultPassword(
              server.id,
            );
    state = state.copyWith(
      hasSavedBiometricPassword: savedPw != null && savedPw.isNotEmpty,
    );
    await refreshStatus();
  }

  /// Fetches `/api/v1/vault/status` (does not refresh the server idle timer).
  Future<void> refreshStatus() async {
    final server = _requireAdminServer();
    if (server == null) return;
    final gen = ++_generation;
    state = state.copyWith(statusLoading: true, clearError: true);

    try {
      final status = await ref.read(vaultRepositoryProvider).getStatus(server);
      if (gen != _generation) return;
      await _applyStatus(
        status,
        server: server,
        loadRootIfUnlocked: true,
        expectedGen: gen,
      );
    } on ApiException catch (err) {
      if (gen != _generation) return;
      state = state.copyWith(
        statusLoading: false,
        statusLoaded: true,
        errorKey: err.errorKey,
      );
    } catch (_) {
      if (gen != _generation) return;
      state = state.copyWith(
        statusLoading: false,
        statusLoaded: true,
        errorKey: 'ui.errors.network',
      );
    }
  }

  Future<void> _applyStatus(
    VaultStatus status, {
    required Server server,
    required bool loadRootIfUnlocked,
    required int expectedGen,
    bool markGatePassed = false,
  }) async {
    if (!status.unlocked) {
      _lockDeadline = null;
      _stopCountdown();
      _resetUploadQueue();
      await ref.read(vaultCacheServiceProvider).clearAll();
      if (expectedGen != _generation) return;
      state = state.copyWith(
        status: status,
        statusLoaded: true,
        statusLoading: false,
        remainingSeconds: 0,
        entries: const [],
        currentPath: '',
        clearNextCursor: true,
        searchActive: false,
        searchQuery: '',
        searchResults: const [],
        selectionMode: false,
        selectedPaths: const {},
        clearClipboard: true,
        uploadTasks: const [],
        clearError: true,
      );
      return;
    }

    if (expectedGen != _generation) return;
    // Mark the Vault-only biometric gate passed *before* exposing the unlocked
    // state or awaiting loadDirectory() so slow/offline networks never trigger
    // a duplicate biometric prompt while entries are still loading.
    if (markGatePassed) {
      ref.read(appLockControllerProvider.notifier).markVaultGatePassed();
    }
    final remaining = status.remainingSeconds > 0
        ? status.remainingSeconds
        : status.idleTimeoutSeconds;
    _lockDeadline = clock().add(Duration(seconds: remaining));
    state = state.copyWith(
      status: status,
      statusLoaded: true,
      statusLoading: false,
      remainingSeconds: remaining,
      clearError: true,
    );
    _startCountdown();

    if (loadRootIfUnlocked) {
      await loadDirectory(state.currentPath);
    }
  }

  void _startCountdown() {
    _stopCountdown();
    if (!state.status.unlocked || _lockDeadline == null) return;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      syncIdleTimeout();
    });
  }

  void _stopCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  /// Recomputes remaining idle time against the wall-clock deadline so OS
  /// background suspension on iOS/Android cannot freeze Vault auto-lock or
  /// leave decrypted local files on disk past the 30-minute timeout.
  void syncIdleTimeout() {
    if (_disposed || !state.status.unlocked) {
      _stopCountdown();
      return;
    }
    final deadline = _lockDeadline;
    if (deadline == null) {
      _stopCountdown();
      return;
    }
    final remainingMs = deadline.difference(clock()).inMilliseconds;
    if (remainingMs <= 0) {
      unawaited(_handleLockedLocally());
      return;
    }
    final remainingSeconds = (remainingMs + 999) ~/ 1000;
    if (remainingSeconds != state.remainingSeconds) {
      state = state.copyWith(remainingSeconds: remainingSeconds);
    }
  }

  /// Resets the local idle countdown after any active Vault API operation
  /// (mirrors server-side 30-minute sliding idle TTL renewal).
  void touchActivity() {
    if (!state.status.unlocked) return;
    final ttl = state.status.idleTimeoutSeconds > 0
        ? state.status.idleTimeoutSeconds
        : 1800;
    _lockDeadline = clock().add(Duration(seconds: ttl));
    state = state.copyWith(remainingSeconds: ttl);
  }

  /// Immediately locks local Vault state and wipes decrypted temporary files
  /// when a Vault endpoint reports `vault.locked`.
  Future<void> handleRemoteLocked() => _handleLockedLocally();

  Future<void> _handleLockedLocally() async {
    _lockDeadline = null;
    _stopCountdown();
    _resetUploadQueue();
    final server = _requireAdminServer();
    if (server != null) {
      await ref.read(secureStorageServiceProvider).clearVaultCookie(server.id);
    }
    await ref.read(vaultCacheServiceProvider).clearAll();
    state = state.copyWith(
      status: VaultStatus(
        initialized: state.status.initialized,
        unlocked: false,
        pro: state.status.pro,
        readOnly: state.status.readOnly,
        idleTimeoutSeconds: state.status.idleTimeoutSeconds,
        remainingSeconds: 0,
      ),
      remainingSeconds: 0,
      entries: const [],
      currentPath: '',
      clearNextCursor: true,
      searchActive: false,
      searchQuery: '',
      searchResults: const [],
      selectionMode: false,
      selectedPaths: const {},
      clearClipboard: true,
      uploadTasks: const [],
      entriesLoading: false,
      loadingMore: false,
      operating: false,
    );
  }

  /// Initializes the Vault with [password] and optionally saves it for
  /// biometric quick-unlock in platform Keychain/Keystore.
  Future<void> initVault({
    required String password,
    bool saveForBiometric = false,
  }) async {
    final server = _requireAdminServer();
    if (server == null) {
      throw const ApiException(errorKey: 'auth.scope_forbidden');
    }
    final gen = ++_generation;
    final status = await ref.read(vaultRepositoryProvider).initVault(
          server: server,
          password: password,
        );
    if (saveForBiometric) {
      await ref
          .read(secureStorageServiceProvider)
          .writeVaultPassword(server.id, password);
      state = state.copyWith(hasSavedBiometricPassword: true);
    }
    await _applyStatus(
      status,
      server: server,
      loadRootIfUnlocked: true,
      expectedGen: gen,
      markGatePassed: true,
    );
  }

  /// Unlocks the Vault with [password] and optionally saves/updates biometric
  /// quick-unlock credentials in platform Keychain/Keystore.
  Future<void> unlock({
    required String password,
    bool saveForBiometric = false,
  }) async {
    final server = _requireAdminServer();
    if (server == null) {
      throw const ApiException(errorKey: 'auth.scope_forbidden');
    }
    final gen = ++_generation;
    final status = await ref.read(vaultRepositoryProvider).unlock(
          server: server,
          password: password,
        );
    if (saveForBiometric) {
      await ref
          .read(secureStorageServiceProvider)
          .writeVaultPassword(server.id, password);
      state = state.copyWith(hasSavedBiometricPassword: true);
    }
    await _applyStatus(
      status,
      server: server,
      loadRootIfUnlocked: true,
      expectedGen: gen,
      markGatePassed: true,
    );
  }

  /// Authenticates using device biometrics and automatically unlocks the Vault
  /// with the Keychain/Keystore-stored master password.
  Future<bool> unlockWithBiometrics({
    required BiometricPromptMessages messages,
  }) async {
    final server = _requireAdminServer();
    if (server == null) return false;
    final savedPassword = await ref
        .read(secureStorageServiceProvider)
        .readVaultPassword(server.id);
    if (savedPassword == null || savedPassword.isEmpty) {
      state = state.copyWith(hasSavedBiometricPassword: false);
      return false;
    }

    final ok = await ref
        .read(appLockControllerProvider.notifier)
        .authenticateWithGuard(messages: messages);
    if (!ok) return false;

    try {
      await unlock(password: savedPassword, saveForBiometric: false);
      return true;
    } on ApiException catch (err) {
      // If the Vault password was changed elsewhere, discard stale saved copy.
      if (err.errorKey == 'vault.password_invalid') {
        await clearSavedBiometricPassword();
      }
      rethrow;
    }
  }

  /// Clears any biometric-stored Vault password for the active server.
  Future<void> clearSavedBiometricPassword() async {
    final server = _requireAdminServer();
    if (server == null) return;
    await ref.read(secureStorageServiceProvider).clearVaultPassword(server.id);
    state = state.copyWith(hasSavedBiometricPassword: false);
  }

  /// Locks the Vault on the server, clears local session cookies, and wipes
  /// all decrypted temporary files.
  ///
  /// Locking is a privilege-reducing action and intentionally never resets or
  /// triggers the Vault-only biometric gate; the locked screen is protected by
  /// the Vault master password and optional biometric quick unlock.
  Future<void> lock() async {
    final server = _requireAdminServer();
    ++_generation;
    _lockDeadline = null;
    _stopCountdown();
    _resetUploadQueue();
    if (state.uploadTasks.isNotEmpty) {
      state = state.copyWith(uploadTasks: const []);
    }
    if (server != null) {
      try {
        await ref.read(vaultRepositoryProvider).lock(server);
      } catch (_) {
        // Repo finally block already clears local cookie & cache.
      }
    } else {
      await ref.read(vaultCacheServiceProvider).clearAll();
    }
    await _handleLockedLocally();
  }

  /// Changes the Vault master password and updates saved biometric password
  /// if previously enabled.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final server = _requireAdminServer();
    if (server == null) {
      throw const ApiException(errorKey: 'auth.scope_forbidden');
    }
    final gen = ++_generation;
    final status = await ref.read(vaultRepositoryProvider).changePassword(
          server: server,
          currentPassword: currentPassword,
          newPassword: newPassword,
        );
    if (state.hasSavedBiometricPassword) {
      await ref
          .read(secureStorageServiceProvider)
          .writeVaultPassword(server.id, newPassword);
    }
    await _applyStatus(
      status,
      server: server,
      loadRootIfUnlocked: false,
      expectedGen: gen,
    );
  }

  /// Loads entries in [path] (relative to Vault root).
  Future<void> loadDirectory(String path) async {
    final server = _requireAdminServer();
    if (server == null || !state.status.unlocked) return;
    final clean = path.replaceAll(RegExp(r'^/+|/+$'), '');
    final gen = ++_generation;

    state = state.copyWith(
      currentPath: clean,
      entriesLoading: true,
      loadingMore: false,
      selectionMode: false,
      selectedPaths: const {},
      clearError: true,
    );

    try {
      final result = await ref.read(vaultRepositoryProvider).listEntries(
            server: server,
            path: clean,
            sort: state.sortField,
            order: state.sortOrder,
          );
      if (gen != _generation) return;
      touchActivity();
      state = state.copyWith(
        entries: result.entries,
        nextCursor: result.nextCursor,
        clearNextCursor: !result.hasMore,
        entriesLoading: false,
        clearError: true,
      );
    } on ApiException catch (err) {
      if (gen != _generation) return;
      if (err.errorKey == 'vault.locked') {
        await _handleLockedLocally();
        return;
      }
      state = state.copyWith(entriesLoading: false, errorKey: err.errorKey);
    } catch (_) {
      if (gen != _generation) return;
      state = state.copyWith(
        entriesLoading: false,
        errorKey: 'ui.errors.network',
      );
    }
  }

  /// Loads the next cursor page for the active directory.
  Future<void> loadMore() async {
    final server = _requireAdminServer();
    if (server == null ||
        !state.status.unlocked ||
        state.loadingMore ||
        state.entriesLoading ||
        !state.hasMore) {
      return;
    }
    final cursor = state.nextCursor!;
    final targetPath = state.currentPath;
    state = state.copyWith(loadingMore: true);

    try {
      final result = await ref.read(vaultRepositoryProvider).listEntries(
            server: server,
            path: targetPath,
            sort: state.sortField,
            order: state.sortOrder,
            cursor: cursor,
          );
      if (state.currentPath != targetPath) return;
      touchActivity();
      state = state.copyWith(
        entries: [...state.entries, ...result.entries],
        nextCursor: result.nextCursor,
        clearNextCursor: !result.hasMore,
        loadingMore: false,
      );
    } on ApiException catch (err) {
      if (err.errorKey == 'vault.locked') {
        await _handleLockedLocally();
        return;
      }
      state = state.copyWith(loadingMore: false);
    } catch (_) {
      state = state.copyWith(loadingMore: false);
    }
  }

  /// Navigates up to the parent directory.
  Future<void> goUp() async {
    if (state.currentPath.isEmpty) return;
    final slash = state.currentPath.lastIndexOf('/');
    final parent = slash <= 0 ? '' : state.currentPath.substring(0, slash);
    await loadDirectory(parent);
  }

  /// Changes directory sort field or toggles order when selecting the active field.
  Future<void> setSort(FileSortField field) async {
    final nextOrder = state.sortField == field
        ? state.sortOrder.toggled
        : (field == FileSortField.name ? SortOrder.asc : SortOrder.desc);
    state = state.copyWith(sortField: field, sortOrder: nextOrder);
    await loadDirectory(state.currentPath);
  }

  /// Executes a recursive Vault filename search.
  Future<void> search(String query) async {
    final server = _requireAdminServer();
    final trimmed = query.trim();
    if (server == null || !state.status.unlocked) return;
    if (trimmed.isEmpty) {
      clearSearch();
      return;
    }
    state = state.copyWith(
      searchActive: true,
      searchQuery: trimmed,
      searchLoading: true,
      clearError: true,
    );
    try {
      final res = await ref.read(vaultRepositoryProvider).searchEntries(
            server: server,
            query: trimmed,
          );
      touchActivity();
      state = state.copyWith(
        searchResults: res.entries,
        searchTruncated: res.truncated,
        searchLoading: false,
      );
    } on ApiException catch (err) {
      if (err.errorKey == 'vault.locked') {
        await _handleLockedLocally();
        return;
      }
      state = state.copyWith(searchLoading: false, errorKey: err.errorKey);
    } catch (_) {
      state = state.copyWith(
        searchLoading: false,
        errorKey: 'ui.errors.network',
      );
    }
  }

  /// Exits search mode and returns to normal directory browsing.
  void clearSearch() {
    state = state.copyWith(
      searchActive: false,
      searchQuery: '',
      searchResults: const [],
      searchTruncated: false,
      searchLoading: false,
    );
  }

  /// Toggles multi-select mode on [path].
  void toggleSelection(String path) {
    final updated = Set<String>.from(state.selectedPaths);
    if (updated.contains(path)) {
      updated.remove(path);
    } else {
      updated.add(path);
    }
    state = state.copyWith(
      selectionMode: updated.isNotEmpty,
      selectedPaths: updated,
    );
  }

  /// Selects all loaded entries or clears selection.
  void toggleSelectAll() {
    if (state.selectedPaths.length >= state.entries.length) {
      exitSelectionMode();
    } else {
      state = state.copyWith(
        selectionMode: true,
        selectedPaths: state.entries.map((e) => e.path).toSet(),
      );
    }
  }

  /// Exits multi-select mode.
  void exitSelectionMode() {
    state = state.copyWith(selectionMode: false, selectedPaths: const {});
  }

  /// Stages [paths] for copy or move paste inside the Vault.
  void stageClipboard(VaultClipboardOperation op, List<String> paths) {
    if (paths.isEmpty) return;
    state = state.copyWith(
      clipboardOperation: op,
      clipboardPaths: List.unmodifiable(paths),
      selectionMode: false,
      selectedPaths: const {},
    );
  }

  /// Clears the staged Vault copy/move clipboard.
  void clearClipboard() {
    state = state.copyWith(clearClipboard: true);
  }

  /// Pastes staged clipboard entries into [state.currentPath].
  Future<BatchOperationResult?> pasteClipboard() async {
    final server = _requireAdminServer();
    final op = state.clipboardOperation;
    final sources = state.clipboardPaths;
    if (server == null || op == null || sources.isEmpty) return null;

    state = state.copyWith(operating: true);
    try {
      final res = await ref.read(vaultRepositoryProvider).batchTransfer(
            server: server,
            operation: op,
            sources: sources,
            destination: state.currentPath,
          );
      touchActivity();
      state = state.copyWith(operating: false, clearClipboard: true);
      await loadDirectory(state.currentPath);
      return res;
    } on ApiException catch (err) {
      state = state.copyWith(operating: false);
      if (err.errorKey == 'vault.locked') {
        await _handleLockedLocally();
      }
      rethrow;
    } catch (_) {
      state = state.copyWith(operating: false);
      rethrow;
    }
  }

  /// Creates a new folder [name] under [state.currentPath].
  Future<void> createFolder(String name) async {
    final server = _requireAdminServer();
    if (server == null) return;
    final cleanName = name.trim();
    final targetPath = state.currentPath.isEmpty
        ? cleanName
        : '${state.currentPath}/$cleanName';

    state = state.copyWith(operating: true);
    try {
      await ref.read(vaultRepositoryProvider).createDirectory(
            server: server,
            path: targetPath,
          );
      touchActivity();
      state = state.copyWith(operating: false);
      await loadDirectory(state.currentPath);
    } on ApiException catch (err) {
      state = state.copyWith(operating: false);
      if (err.errorKey == 'vault.locked') {
        await _handleLockedLocally();
      }
      rethrow;
    } catch (_) {
      state = state.copyWith(operating: false);
      rethrow;
    }
  }

  /// Renames [entry] to [newName] within the same directory.
  Future<void> renameEntry(VaultEntry entry, String newName) async {
    final server = _requireAdminServer();
    if (server == null) return;
    final cleanName = newName.trim();
    final parent = entry.parentPath;
    final dest = parent.isEmpty ? cleanName : '$parent/$cleanName';

    state = state.copyWith(operating: true);
    try {
      await ref.read(vaultRepositoryProvider).moveEntry(
            server: server,
            source: entry.path,
            destination: dest,
          );
      touchActivity();
      state = state.copyWith(operating: false);
      await loadDirectory(state.currentPath);
    } on ApiException catch (err) {
      state = state.copyWith(operating: false);
      if (err.errorKey == 'vault.locked') {
        await _handleLockedLocally();
      }
      rethrow;
    } catch (_) {
      state = state.copyWith(operating: false);
      rethrow;
    }
  }

  /// Permanently deletes a single Vault [entry].
  Future<void> deleteEntry(VaultEntry entry) async {
    final server = _requireAdminServer();
    if (server == null) return;
    state = state.copyWith(operating: true);
    try {
      await ref.read(vaultRepositoryProvider).deleteEntry(
            server: server,
            path: entry.path,
            recursive: entry.isDir,
          );
      touchActivity();
      state = state.copyWith(
        operating: false,
        entries: state.entries
            .where((e) => e.path != entry.path)
            .toList(growable: false),
      );
    } on ApiException catch (err) {
      state = state.copyWith(operating: false);
      if (err.errorKey == 'vault.locked') {
        await _handleLockedLocally();
      }
      rethrow;
    } catch (_) {
      state = state.copyWith(operating: false);
      rethrow;
    }
  }

  /// Permanently batch-deletes all selected Vault paths.
  Future<BatchOperationResult?> deleteSelected() async {
    final server = _requireAdminServer();
    final paths = state.selectedPaths.toList(growable: false);
    if (server == null || paths.isEmpty) return null;

    state = state.copyWith(operating: true);
    try {
      final res = await ref.read(vaultRepositoryProvider).batchDelete(
            server: server,
            sources: paths,
            recursive: true,
          );
      touchActivity();
      state = state.copyWith(
        operating: false,
        selectionMode: false,
        selectedPaths: const {},
      );
      await loadDirectory(state.currentPath);
      return res;
    } on ApiException catch (err) {
      state = state.copyWith(operating: false);
      if (err.errorKey == 'vault.locked') {
        await _handleLockedLocally();
      }
      rethrow;
    } catch (_) {
      state = state.copyWith(operating: false);
      rethrow;
    }
  }

  /// Enqueues local files for sequential encrypted streaming upload.
  ///
  /// Every task snapshots [VaultState.currentPath] at enqueue time so folder
  /// navigation never redirects already-queued uploads. Completed and
  /// cancelled rows from a previous batch are pruned automatically.
  Future<void> enqueueUploads(List<VaultUploadSource> sources) async {
    if (sources.isEmpty) return;
    final server = _requireAdminServer();
    if (server == null || !state.isUnlocked || !state.canWrite) return;

    final targetDirectory = state.currentPath;
    final base = DateTime.now().microsecondsSinceEpoch;
    final newTasks = <VaultUploadTask>[];
    for (final source in sources) {
      var totalBytes = 0;
      try {
        totalBytes = await File(source.localPath).length();
      } catch (_) {
        // Keep zero size; the worker reports the file read failure.
      }
      newTasks.add(
        VaultUploadTask(
          id: 'vault_upload_${base}_${_uploadTaskSeq++}',
          fileName: source.fileName,
          localPath: source.localPath,
          totalBytes: totalBytes,
          targetDirectory: targetDirectory,
          overwrite: false,
          status: VaultUploadTaskStatus.queued,
        ),
      );
    }
    if (newTasks.isEmpty || !state.isUnlocked || !state.canWrite) return;

    final kept = state.uploadTasks
        .where(
          (task) =>
              task.status != VaultUploadTaskStatus.completed &&
              task.status != VaultUploadTaskStatus.cancelled,
        )
        .toList(growable: false);
    state = state.copyWith(
      uploadTasks: List.unmodifiable([...kept, ...newTasks]),
    );
    unawaited(_drainUploadQueue());
  }

  /// Resolves an existing-name conflict task by overwriting or skipping it.
  void resolveUploadConflict(String taskId, {required bool overwrite}) {
    final index = state.uploadTasks.indexWhere((task) => task.id == taskId);
    if (index < 0) return;
    final task = state.uploadTasks[index];
    if (task.status != VaultUploadTaskStatus.conflict) return;

    if (!overwrite) {
      _updateUploadTask(
        taskId,
        (current) => current.copyWith(
          status: VaultUploadTaskStatus.cancelled,
          clearError: true,
        ),
      );
      return;
    }
    _updateUploadTask(
      taskId,
      (current) => current.copyWith(
        overwrite: true,
        status: VaultUploadTaskStatus.queued,
        sentBytes: 0,
        clearError: true,
      ),
    );
    unawaited(_drainUploadQueue());
  }

  /// Re-queues a failed upload task for another attempt.
  void retryUploadTask(String taskId) {
    final index = state.uploadTasks.indexWhere((task) => task.id == taskId);
    if (index < 0) return;
    final task = state.uploadTasks[index];
    if (task.status != VaultUploadTaskStatus.failed) return;
    _updateUploadTask(
      taskId,
      (current) => current.copyWith(
        status: VaultUploadTaskStatus.queued,
        sentBytes: 0,
        clearError: true,
      ),
    );
    unawaited(_drainUploadQueue());
  }

  /// Cancels a queued or currently uploading task.
  void cancelUploadTask(String taskId) {
    final index = state.uploadTasks.indexWhere((task) => task.id == taskId);
    if (index < 0) return;
    final task = state.uploadTasks[index];
    if (task.status == VaultUploadTaskStatus.queued) {
      _updateUploadTask(
        taskId,
        (current) => current.copyWith(
          status: VaultUploadTaskStatus.cancelled,
          clearError: true,
        ),
      );
      return;
    }
    if (task.status != VaultUploadTaskStatus.uploading) return;
    _updateUploadTask(
      taskId,
      (current) => current.copyWith(status: VaultUploadTaskStatus.cancelled),
    );
    if (_uploadingTaskId == taskId) {
      _uploadCancelToken?.cancel('user_cancelled');
    }
  }

  /// Removes a task row, cancelling it first when still active.
  void removeUploadTask(String taskId) {
    final exists = state.uploadTasks.any((task) => task.id == taskId);
    if (!exists) return;
    final task = state.uploadTasks.firstWhere((task) => task.id == taskId);
    if (task.isActive) {
      cancelUploadTask(taskId);
    }
    final remaining = state.uploadTasks
        .where((current) => current.id != taskId)
        .toList(growable: false);
    state = state.copyWith(
      uploadTasks: remaining.isEmpty
          ? const []
          : List.unmodifiable(remaining),
    );
  }

  /// Clears completed and cancelled tasks from the upload queue.
  void clearFinishedUploads() {
    final remaining = state.uploadTasks
        .where(
          (task) =>
              task.status != VaultUploadTaskStatus.completed &&
              task.status != VaultUploadTaskStatus.cancelled,
        )
        .toList(growable: false);
    if (remaining.length == state.uploadTasks.length) return;
    state = state.copyWith(
      uploadTasks: remaining.isEmpty
          ? const []
          : List.unmodifiable(remaining),
    );
  }

  /// Cancels all queued, uploading, and conflict-pending upload tasks.
  void cancelAllUploads() {
    final hasCancellable = state.uploadTasks.any(
      (task) =>
          task.status == VaultUploadTaskStatus.queued ||
          task.status == VaultUploadTaskStatus.uploading ||
          task.status == VaultUploadTaskStatus.conflict,
    );
    if (!hasCancellable) return;
    final updated = state.uploadTasks
        .map(
          (task) =>
              task.status == VaultUploadTaskStatus.queued ||
                  task.status == VaultUploadTaskStatus.uploading ||
                  task.status == VaultUploadTaskStatus.conflict
              ? task.copyWith(
                  status: VaultUploadTaskStatus.cancelled,
                  clearError: true,
                )
              : task,
        )
        .toList(growable: false);
    state = state.copyWith(uploadTasks: List.unmodifiable(updated));
    _uploadCancelToken?.cancel('user_cancelled');
  }

  /// Cancels any in-flight upload request and invalidates the active worker.
  void _resetUploadQueue() {
    _uploadQueueEpoch++;
    _uploadCancelToken?.cancel('vault_queue_reset');
    _uploadCancelToken = null;
    _uploadingTaskId = null;
  }

  Future<void> _drainUploadQueue() async {
    if (_disposed || _uploadDrainEpoch != null) return;
    final epoch = _uploadQueueEpoch;
    _uploadDrainEpoch = epoch;
    final succeededDirectories = <String>{};
    try {
      while (!_disposed && epoch == _uploadQueueEpoch) {
        final server = _requireAdminServer();
        if (server == null || !state.isUnlocked) break;
        final next = _nextQueuedUpload();
        if (next == null) break;
        final directory = await _runUploadTask(server, next, epoch);
        if (directory != null) {
          succeededDirectories.add(directory);
        }
      }
    } finally {
      if (_uploadDrainEpoch == epoch) {
        _uploadDrainEpoch = null;
      }
      if (!_disposed) {
        if (epoch != _uploadQueueEpoch) {
          if (_nextQueuedUpload() != null) {
            unawaited(_drainUploadQueue());
          }
        } else if (succeededDirectories.isNotEmpty) {
          await _refreshAfterUploadDrain(succeededDirectories, epoch);
        }
      }
    }
  }

  VaultUploadTask? _nextQueuedUpload() {
    for (final task in state.uploadTasks) {
      if (task.status == VaultUploadTaskStatus.queued) return task;
    }
    return null;
  }

  Future<String?> _runUploadTask(
    Server server,
    VaultUploadTask task,
    int epoch,
  ) async {
    final token = CancelToken();
    _uploadCancelToken = token;
    _uploadingTaskId = task.id;
    _updateUploadTask(
      task.id,
      (current) => current.copyWith(
        status: VaultUploadTaskStatus.uploading,
        sentBytes: 0,
        clearError: true,
      ),
    );

    try {
      await ref.read(vaultRepositoryProvider).uploadFile(
            server: server,
            directory: task.targetDirectory,
            file: File(task.localPath),
            fileName: task.fileName,
            overwrite: task.overwrite,
            cancelToken: token,
            onProgress: (sent, total) =>
                _updateUploadProgress(task.id, sent, total),
          );
      if (_disposed || token.isCancelled || epoch != _uploadQueueEpoch) {
        return null;
      }
      touchActivity();
      _updateUploadTask(
        task.id,
        (current) => current.copyWith(
          status: VaultUploadTaskStatus.completed,
          sentBytes: current.totalBytes > 0
              ? current.totalBytes
              : current.sentBytes,
          clearError: true,
        ),
      );
      return task.targetDirectory;
    } on ApiException catch (err) {
      if (_disposed) return null;
      if (token.isCancelled || epoch != _uploadQueueEpoch) {
        _markUploadCancelled(task.id);
        return null;
      }
      if (err.errorKey == 'vault.locked') {
        await _handleLockedLocally();
        return null;
      }
      final isConflict =
          err.statusCode == 409 ||
          err.errorKey == 'files.already_exists' ||
          err.errorKey == 'files.conflict';
      _updateUploadTask(
        task.id,
        (current) => current.copyWith(
          status: isConflict
              ? VaultUploadTaskStatus.conflict
              : VaultUploadTaskStatus.failed,
          errorKey: isConflict ? null : err.errorKey,
          retryAfterSeconds: isConflict ? null : err.retryAfterSeconds,
          clearError: isConflict,
        ),
      );
      return null;
    } catch (_) {
      if (_disposed) return null;
      if (token.isCancelled || epoch != _uploadQueueEpoch) {
        _markUploadCancelled(task.id);
        return null;
      }
      _updateUploadTask(
        task.id,
        (current) => current.copyWith(
          status: VaultUploadTaskStatus.failed,
          errorKey: 'ui.errors.network',
          clearError: false,
        ),
      );
      return null;
    } finally {
      if (_uploadingTaskId == task.id) {
        _uploadingTaskId = null;
        _uploadCancelToken = null;
      }
    }
  }

  void _markUploadCancelled(String taskId) {
    _updateUploadTask(
      taskId,
      (current) => current.copyWith(status: VaultUploadTaskStatus.cancelled),
    );
  }

  void _updateUploadProgress(String taskId, int sent, int total) {
    if (_disposed) return;
    final index = state.uploadTasks.indexWhere((task) => task.id == taskId);
    if (index < 0) return;
    final task = state.uploadTasks[index];
    if (task.status != VaultUploadTaskStatus.uploading) return;
    final totalBytes = total > 0 ? total : task.totalBytes;
    final oldPercent = task.totalBytes > 0
        ? (task.sentBytes * 100) ~/ task.totalBytes
        : -1;
    final newPercent = totalBytes > 0 ? (sent * 100) ~/ totalBytes : -1;
    if (sent != totalBytes && oldPercent == newPercent) return;
    _updateUploadTask(
      taskId,
      (current) => current.copyWith(
        sentBytes: sent,
        totalBytes: totalBytes,
      ),
    );
  }

  void _updateUploadTask(
    String taskId,
    VaultUploadTask Function(VaultUploadTask task) update,
  ) {
    if (_disposed) return;
    final index = state.uploadTasks.indexWhere((task) => task.id == taskId);
    if (index < 0) return;
    final updated = List<VaultUploadTask>.of(state.uploadTasks);
    updated[index] = update(updated[index]);
    state = state.copyWith(uploadTasks: List.unmodifiable(updated));
  }

  Future<void> _refreshAfterUploadDrain(
    Set<String> directories,
    int epoch,
  ) async {
    if (_disposed || epoch != _uploadQueueEpoch || !state.isUnlocked) return;
    if (state.searchActive) {
      if (state.searchQuery.trim().isNotEmpty) {
        await search(state.searchQuery);
      }
      return;
    }
    if (directories.contains(state.currentPath)) {
      await loadDirectory(state.currentPath);
    }
  }
}

/// Global Riverpod provider for the administrator Encrypted Vault.
final vaultControllerProvider =
    NotifierProvider<VaultController, VaultState>(VaultController.new);
