import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../shared/models/trash_models.dart';
import '../../auth/presentation/auth_controller.dart';

/// Immutable UI state for the administrator Trash management screen.
@immutable
class TrashState {
  const TrashState({
    this.items = const [],
    this.total = 0,
    this.page = 1,
    this.retentionDays = 30,
    this.hasMore = false,
    this.loading = false,
    this.loadingMore = false,
    this.operating = false,
    this.selectionMode = false,
    this.selectedIds = const {},
    this.errorKey,
  });

  final List<TrashItem> items;
  final int total;
  final int page;
  final int retentionDays;
  final bool hasMore;
  final bool loading;
  final bool loadingMore;
  final bool operating;
  final bool selectionMode;
  final Set<String> selectedIds;
  final String? errorKey;

  bool get allLoadedSelected =>
      items.isNotEmpty && selectedIds.length >= items.length;

  TrashState copyWith({
    List<TrashItem>? items,
    int? total,
    int? page,
    int? retentionDays,
    bool? hasMore,
    bool? loading,
    bool? loadingMore,
    bool? operating,
    bool? selectionMode,
    Set<String>? selectedIds,
    String? errorKey,
    bool clearError = false,
  }) {
    return TrashState(
      items: items ?? this.items,
      total: total ?? this.total,
      page: page ?? this.page,
      retentionDays: retentionDays ?? this.retentionDays,
      hasMore: hasMore ?? this.hasMore,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      operating: operating ?? this.operating,
      selectionMode: selectionMode ?? this.selectionMode,
      selectedIds: selectedIds ?? this.selectedIds,
      errorKey: clearError ? null : (errorKey ?? this.errorKey),
    );
  }
}

/// Manages administrator Trash listing, pagination, multi-select batch restore,
/// permanent purge, and emptying.
///
/// Strictly enforces administrator-only execution so regular users never call
/// `/api/v1/trash`.
class TrashController extends Notifier<TrashState> {
  static const int _pageSize = 30;
  int _generation = 0;

  @override
  TrashState build() {
    final auth = ref.watch(authControllerProvider);
    _generation++;
    if (!auth.isAuthenticated || !auth.isAdmin || auth.server == null) {
      return const TrashState();
    }
    Future.microtask(refresh);
    return const TrashState(loading: true);
  }

  Server? get _adminServer {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated || !auth.isAdmin) return null;
    return auth.server;
  }

  /// Reloads page 1 of trash records and exits selection mode.
  Future<void> refresh() async {
    final server = _adminServer;
    if (server == null) return;
    final gen = ++_generation;

    state = state.copyWith(
      loading: true,
      selectionMode: false,
      selectedIds: const {},
      clearError: true,
    );

    try {
      final result = await ref.read(trashRepositoryProvider).listTrash(
            server: server,
            page: 1,
            pageSize: _pageSize,
          );
      if (gen != _generation) return;
      state = state.copyWith(
        items: result.items,
        total: result.total,
        page: result.page,
        retentionDays: result.retentionDays,
        hasMore: result.hasMore,
        loading: false,
        clearError: true,
      );
    } on ApiException catch (err) {
      if (gen != _generation) return;
      state = state.copyWith(loading: false, errorKey: err.errorKey);
    } catch (_) {
      if (gen != _generation) return;
      state = state.copyWith(loading: false, errorKey: 'ui.errors.network');
    }
  }

  /// Loads the next page when scrolled near the bottom.
  Future<void> loadMore() async {
    final server = _adminServer;
    if (server == null ||
        state.loading ||
        state.loadingMore ||
        !state.hasMore) {
      return;
    }

    final gen = _generation;
    state = state.copyWith(loadingMore: true);

    try {
      final next = await ref.read(trashRepositoryProvider).listTrash(
            server: server,
            page: state.page + 1,
            pageSize: _pageSize,
          );
      if (gen != _generation) return;
      state = state.copyWith(
        items: [...state.items, ...next.items],
        total: next.total,
        page: next.page,
        retentionDays: next.retentionDays,
        hasMore: next.hasMore,
        loadingMore: false,
      );
    } catch (_) {
      if (gen != _generation) return;
      state = state.copyWith(loadingMore: false);
    }
  }

  /// Enters multi-select mode, optionally pre-selecting [initialId].
  void enterSelectionMode([String? initialId]) {
    state = state.copyWith(
      selectionMode: true,
      selectedIds: initialId != null ? {initialId} : const {},
    );
  }

  /// Exits multi-select mode and clears selection.
  void exitSelectionMode() {
    state = state.copyWith(selectionMode: false, selectedIds: const {});
  }

  /// Toggles selection of trash record [id].
  void toggleSelect(String id) {
    final next = Set<String>.from(state.selectedIds);
    if (!next.add(id)) {
      next.remove(id);
    }
    state = state.copyWith(
      selectionMode: next.isNotEmpty || state.selectionMode,
      selectedIds: next,
    );
  }

  /// Selects all loaded trash items or clears selection if already all selected.
  void toggleSelectAll() {
    if (state.allLoadedSelected) {
      state = state.copyWith(selectedIds: const {});
    } else {
      state = state.copyWith(
        selectedIds: state.items.map((e) => e.id).toSet(),
      );
    }
  }

  /// Restores a single trash item with [conflict] policy.
  Future<TrashRestoreResult> restoreItem(
    String id, {
    TrashConflictPolicy conflict = TrashConflictPolicy.fail,
  }) async {
    final server = _adminServer;
    if (server == null) {
      throw const ApiException(errorKey: 'auth.scope_forbidden');
    }
    state = state.copyWith(operating: true);
    try {
      final result = await ref.read(trashRepositoryProvider).restoreItem(
            server: server,
            id: id,
            conflict: conflict,
          );
      await refresh();
      return result;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Permanently purges a single trash record [id].
  Future<void> purgeItem(String id) async {
    final server = _adminServer;
    if (server == null) return;
    state = state.copyWith(operating: true);
    try {
      await ref.read(trashRepositoryProvider).purgeItem(server: server, id: id);
      await refresh();
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Batch-restores all selected items using [conflict] policy (defaults to auto-rename).
  Future<TrashBatchResult> batchRestoreSelected({
    TrashConflictPolicy conflict = TrashConflictPolicy.rename,
  }) async {
    final server = _adminServer;
    final ids = state.selectedIds.toList(growable: false);
    if (server == null || ids.isEmpty) {
      return const TrashBatchResult(succeeded: 0, failed: 0, results: []);
    }
    state = state.copyWith(operating: true);
    try {
      final result = await ref.read(trashRepositoryProvider).batchRestore(
            server: server,
            ids: ids,
            conflict: conflict,
          );
      await refresh();
      return result;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Permanently deletes all selected trash items.
  Future<TrashBatchResult> batchPurgeSelected() async {
    final server = _adminServer;
    final ids = state.selectedIds.toList(growable: false);
    if (server == null || ids.isEmpty) {
      return const TrashBatchResult(succeeded: 0, failed: 0, results: []);
    }
    state = state.copyWith(operating: true);
    try {
      final result = await ref.read(trashRepositoryProvider).batchPurge(
            server: server,
            ids: ids,
          );
      await refresh();
      return result;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Permanently empties the entire trash bin.
  Future<TrashEmptyResult> emptyTrash() async {
    final server = _adminServer;
    if (server == null) {
      return const TrashEmptyResult(deleted: 0, failed: 0);
    }
    state = state.copyWith(operating: true);
    try {
      final result =
          await ref.read(trashRepositoryProvider).emptyTrash(server: server);
      await refresh();
      return result;
    } finally {
      state = state.copyWith(operating: false);
    }
  }
}

final trashControllerProvider =
    NotifierProvider<TrashController, TrashState>(TrashController.new);
