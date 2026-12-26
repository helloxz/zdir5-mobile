import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../shared/models/share_models.dart';
import '../../../shared/models/storage_models.dart';
import '../../auth/presentation/auth_controller.dart';

/// Immutable UI state for the administrator Shares management screen.
@immutable
class SharesState {
  const SharesState({
    this.items = const [],
    this.total = 0,
    this.allTotal = 0,
    this.expiredTotal = 0,
    this.page = 1,
    this.hasMore = false,
    this.filter = ShareStatusFilter.all,
    this.loading = false,
    this.loadingMore = false,
    this.operating = false,
    this.isPro = true,
    this.errorKey,
  });

  final List<ShareItem> items;
  final int total;
  final int allTotal;
  final int expiredTotal;
  final int page;
  final bool hasMore;
  final ShareStatusFilter filter;
  final bool loading;
  final bool loadingMore;
  final bool operating;
  final bool isPro;
  final String? errorKey;

  SharesState copyWith({
    List<ShareItem>? items,
    int? total,
    int? allTotal,
    int? expiredTotal,
    int? page,
    bool? hasMore,
    ShareStatusFilter? filter,
    bool? loading,
    bool? loadingMore,
    bool? operating,
    bool? isPro,
    String? errorKey,
    bool clearError = false,
  }) {
    return SharesState(
      items: items ?? this.items,
      total: total ?? this.total,
      allTotal: allTotal ?? this.allTotal,
      expiredTotal: expiredTotal ?? this.expiredTotal,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      filter: filter ?? this.filter,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      operating: operating ?? this.operating,
      isPro: isPro ?? this.isPro,
      errorKey: clearError ? null : (errorKey ?? this.errorKey),
    );
  }
}

/// Manages administrator share listing, filtering, pagination, editing,
/// deletion, and expired cleanup.
///
/// Guards every network call behind `auth.isAdmin` so regular users never hit
/// administrator share or entitlement endpoints.
class SharesController extends Notifier<SharesState> {
  static const int _pageSize = 30;
  int _generation = 0;

  @override
  SharesState build() {
    final auth = ref.watch(authControllerProvider);
    _generation++;
    if (!auth.isAuthenticated || !auth.isAdmin || auth.server == null) {
      return const SharesState();
    }
    Future.microtask(refresh);
    return const SharesState(loading: true);
  }

  Server? get _adminServer {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated || !auth.isAdmin) return null;
    return auth.server;
  }

  /// Reloads the first page of shares for the active filter and refreshes Pro status.
  Future<void> refresh() async {
    final server = _adminServer;
    if (server == null) return;
    final gen = ++_generation;

    state = state.copyWith(loading: true, clearError: true);

    try {
      final listFuture = ref.read(sharesRepositoryProvider).listShares(
            server: server,
            status: state.filter,
            page: 1,
            pageSize: _pageSize,
          );
      final entFuture = _fetchEntitlementsSafely(server);
      final list = await listFuture;
      final entitlement = await entFuture;
      if (gen != _generation) return;

      final isPro = entitlement?.pro ?? state.isPro;

      state = state.copyWith(
        items: list.items,
        total: list.total,
        allTotal: list.allTotal,
        expiredTotal: list.expiredTotal,
        page: list.page,
        hasMore: list.hasMore,
        isPro: isPro,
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

  /// Switches the active status filter and fetches page 1.
  Future<void> setFilter(ShareStatusFilter filter) async {
    if (state.filter == filter && !state.loading) return;
    state = state.copyWith(filter: filter);
    await refresh();
  }

  /// Fetches the next page of shares when scrolled near the bottom.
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
      final next = await ref.read(sharesRepositoryProvider).listShares(
            server: server,
            status: state.filter,
            page: state.page + 1,
            pageSize: _pageSize,
          );
      if (gen != _generation) return;
      state = state.copyWith(
        items: [...state.items, ...next.items],
        total: next.total,
        allTotal: next.allTotal,
        expiredTotal: next.expiredTotal,
        page: next.page,
        hasMore: next.hasMore,
        loadingMore: false,
      );
    } catch (_) {
      if (gen != _generation) return;
      state = state.copyWith(loadingMore: false);
    }
  }

  /// Creates a share and refreshes the list if loaded.
  Future<ShareItem> createShare({
    required int storageId,
    required String targetPath,
    String? name,
    String? description,
    String? password,
    DateTime? expiresAt,
  }) async {
    final server = _adminServer;
    if (server == null) {
      throw const ApiException(errorKey: 'auth.scope_forbidden');
    }
    state = state.copyWith(operating: true);
    try {
      final created = await ref.read(sharesRepositoryProvider).createShare(
            server: server,
            storageId: storageId,
            targetPath: targetPath,
            name: name,
            description: description,
            password: password,
            expiresAt: expiresAt,
          );
      await refresh();
      return created;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Updates an existing share's fields and syncs local state.
  Future<ShareItem> updateShare({
    required int id,
    String? name,
    String? description,
    String? password,
    DateTime? expiresAt,
    bool includeExpiresAt = false,
  }) async {
    final server = _adminServer;
    if (server == null) {
      throw const ApiException(errorKey: 'auth.scope_forbidden');
    }
    state = state.copyWith(operating: true);
    try {
      final updated = await ref.read(sharesRepositoryProvider).updateShare(
            server: server,
            id: id,
            name: name,
            description: description,
            password: password,
            expiresAt: expiresAt,
            includeExpiresAt: includeExpiresAt,
          );
      await refresh();
      return updated;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Deletes share [id] and refreshes the list.
  Future<void> deleteShare(int id) async {
    final server = _adminServer;
    if (server == null) return;
    state = state.copyWith(operating: true);
    try {
      await ref.read(sharesRepositoryProvider).deleteShare(
            server: server,
            id: id,
          );
      await refresh();
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  /// Cleans up all expired shares and returns the deleted count.
  Future<int> cleanupExpired() async {
    final server = _adminServer;
    if (server == null) return 0;
    state = state.copyWith(operating: true);
    try {
      final deleted =
          await ref.read(sharesRepositoryProvider).cleanupExpiredShares(server);
      await refresh();
      return deleted;
    } finally {
      state = state.copyWith(operating: false);
    }
  }

  Future<EntitlementsView?> _fetchEntitlementsSafely(Server server) async {
    try {
      return await ref.read(filesRepositoryProvider).fetchEntitlements(server);
    } catch (_) {
      return null;
    }
  }
}

final sharesControllerProvider =
    NotifierProvider<SharesController, SharesState>(SharesController.new);
