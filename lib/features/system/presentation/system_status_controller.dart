import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../shared/models/system_status_models.dart';
import '../../auth/presentation/auth_controller.dart';

/// Immutable UI state for the administrator System Status monitoring screen.
class SystemStatusState {
  const SystemStatusState({
    this.snapshot,
    this.loading = false,
    this.refreshing = false,
    this.errorKey,
    this.lastUpdatedAt,
    this.autoRefresh = true,
  });

  final SystemStatusSnapshot? snapshot;
  final bool loading;
  final bool refreshing;
  final String? errorKey;
  final DateTime? lastUpdatedAt;
  final bool autoRefresh;

  bool get hasData => snapshot != null;

  SystemStatusState copyWith({
    SystemStatusSnapshot? snapshot,
    bool clearSnapshot = false,
    bool? loading,
    bool? refreshing,
    String? errorKey,
    bool clearError = false,
    DateTime? lastUpdatedAt,
    bool clearLastUpdated = false,
    bool? autoRefresh,
  }) {
    return SystemStatusState(
      snapshot: clearSnapshot ? null : (snapshot ?? this.snapshot),
      loading: loading ?? this.loading,
      refreshing: refreshing ?? this.refreshing,
      errorKey: clearError ? null : (errorKey ?? this.errorKey),
      lastUpdatedAt:
          clearLastUpdated ? null : (lastUpdatedAt ?? this.lastUpdatedAt),
      autoRefresh: autoRefresh ?? this.autoRefresh,
    );
  }
}

/// Manages live polling and manual refresh for `GET /api/v1/system/status`.
///
/// Strictly enforces administrator-only access: regular users never trigger
/// network requests. Polling only runs while the System Status page explicitly
/// activates it via [startPolling] and is torn down via [stopPolling] on exit
/// or app backgrounding.
class SystemStatusController extends Notifier<SystemStatusState> {
  static const Duration pollInterval = Duration(seconds: 5);

  Timer? _pollTimer;
  CancelToken? _activeCancelToken;
  bool _pollingActive = false;
  bool _inFlight = false;
  int _generation = 0;
  int? _boundServerId;

  @override
  SystemStatusState build() {
    final auth = ref.watch(authControllerProvider);
    final server = auth.isAuthenticated && auth.isAdmin ? auth.server : null;

    ref.onDispose(_cancelTimerAndRequest);

    if (_boundServerId != server?.id) {
      _boundServerId = server?.id;
      _generation++;
      _cancelTimerAndRequest();
    }

    return const SystemStatusState();
  }

  Server? _activeAdminServer() {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated || !auth.isAdmin) return null;
    return auth.server;
  }

  void _cancelTimerAndRequest() {
    _pollTimer?.cancel();
    _pollTimer = null;
    final token = _activeCancelToken;
    _activeCancelToken = null;
    if (token != null && !token.isCancelled) {
      token.cancel('system_status_cancelled');
    }
    _inFlight = false;
  }

  /// Begins foreground auto-polling and triggers an immediate refresh.
  Future<void> startPolling() async {
    _pollingActive = true;
    await refresh(silent: state.hasData);
    _scheduleNextPoll();
  }

  /// Stops foreground auto-polling and cancels any in-flight HTTP request.
  void stopPolling() {
    _pollingActive = false;
    _cancelTimerAndRequest();
  }

  /// Toggles the 5-second auto-refresh loop on or off.
  void toggleAutoRefresh() {
    final next = !state.autoRefresh;
    state = state.copyWith(autoRefresh: next);
    if (next && _pollingActive) {
      _scheduleNextPoll();
    } else {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _scheduleNextPoll() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (!_pollingActive || !state.autoRefresh) return;
    if (_activeAdminServer() == null) return;
    _pollTimer = Timer(pollInterval, () async {
      if (!_pollingActive || !state.autoRefresh) return;
      await refresh(silent: true);
      _scheduleNextPoll();
    });
  }

  /// Fetches the latest server status snapshot from `/api/v1/system/status`.
  Future<void> refresh({bool silent = false}) async {
    final server = _activeAdminServer();
    if (server == null) return;
    if (_inFlight) return;

    final gen = _generation;
    _inFlight = true;
    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;

    if (!silent) {
      state = state.copyWith(
        loading: !state.hasData,
        refreshing: state.hasData,
        clearError: true,
      );
    }

    try {
      final snapshot = await ref
          .read(systemStatusRepositoryProvider)
          .fetchStatus(server, cancelToken: cancelToken);
      if (gen != _generation || cancelToken.isCancelled) return;
      state = state.copyWith(
        snapshot: snapshot,
        loading: false,
        refreshing: false,
        clearError: true,
        lastUpdatedAt: DateTime.now(),
      );
    } on ApiException catch (err) {
      if (gen != _generation || cancelToken.isCancelled) return;
      state = state.copyWith(
        loading: false,
        refreshing: false,
        errorKey: err.errorKey,
      );
    } catch (_) {
      if (gen != _generation || cancelToken.isCancelled) return;
      state = state.copyWith(
        loading: false,
        refreshing: false,
        errorKey: 'ui.errors.network',
      );
    } finally {
      if (_activeCancelToken == cancelToken) {
        _activeCancelToken = null;
      }
      _inFlight = false;
    }
  }
}

final systemStatusControllerProvider =
    NotifierProvider<SystemStatusController, SystemStatusState>(
  SystemStatusController.new,
);
