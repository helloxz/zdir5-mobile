import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../../shared/models/entitlements_models.dart';
import '../database/app_database.dart';
import '../providers/app_providers.dart';

/// State snapshot for administrator Pro entitlements.
class EntitlementsState {
  const EntitlementsState({
    this.view = EntitlementsView.inactive,
    this.loaded = false,
    this.loading = false,
    this.serverId,
  });

  final EntitlementsView view;
  final bool loaded;
  final bool loading;
  final int? serverId;

  bool get isPro => view.pro;

  EntitlementsState copyWith({
    EntitlementsView? view,
    bool? loaded,
    bool? loading,
    int? serverId,
    bool clearServerId = false,
  }) {
    return EntitlementsState(
      view: view ?? this.view,
      loaded: loaded ?? this.loaded,
      loading: loading ?? this.loading,
      serverId: clearServerId ? null : (serverId ?? this.serverId),
    );
  }
}

/// Manages administrator-only Pro entitlement state synchronized with active
/// server authentication.
///
/// Strictly guarantees `/api/v1/entitlements` is NEVER called for regular
/// (`role == 'user'`) accounts.
class EntitlementsController extends Notifier<EntitlementsState> {
  int _generation = 0;

  @override
  EntitlementsState build() {
    final authState = ref.watch(authControllerProvider);
    final server = authState.server;
    if (!authState.isAuthenticated || !authState.isAdmin || server == null) {
      return const EntitlementsState();
    }
    Future.microtask(() => _load(server));
    return EntitlementsState(loading: true, serverId: server.id);
  }

  /// Refreshes entitlement status for the active administrator server.
  Future<void> refresh() async {
    final authState = ref.read(authControllerProvider);
    final server = authState.server;
    if (!authState.isAuthenticated || !authState.isAdmin || server == null) {
      state = const EntitlementsState();
      return;
    }
    await _load(server);
  }

  Future<void> _load(Server server) async {
    final gen = ++_generation;
    state = state.copyWith(loading: true, serverId: server.id);
    try {
      final view =
          await ref.read(entitlementsRepositoryProvider).fetchEntitlements(
                server,
              );
      if (gen != _generation) return;
      state = EntitlementsState(
        view: view,
        loaded: true,
        loading: false,
        serverId: server.id,
      );
    } catch (_) {
      if (gen != _generation) return;
      // Preserve prior known entitlement if transient network error occurs;
      // otherwise leave inactive so Pro UI degrades cleanly without crashing.
      state = state.copyWith(
        loading: false,
        loaded: true,
        serverId: server.id,
      );
    }
  }
}

/// Global provider for administrator Pro entitlement status.
final entitlementsControllerProvider =
    NotifierProvider<EntitlementsController, EntitlementsState>(
  EntitlementsController.new,
);
