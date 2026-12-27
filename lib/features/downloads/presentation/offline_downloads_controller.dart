import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers/app_providers.dart';
import '../../../shared/models/offline_download_models.dart';
import '../../auth/presentation/auth_controller.dart';

/// Immutable UI state for the administrator Offline Downloads view.
class OfflineDownloadsState {
  const OfflineDownloadsState({
    this.engine = DownloadEngineStatus.unknown,
    this.tasks = const [],
    this.filter = OfflineDownloadFilter.all,
    this.loading = false,
    this.engineBusy = false,
    this.initialized = false,
    this.proRequired = false,
    this.errorKey,
    this.busyGids = const {},
  });

  final DownloadEngineStatus engine;
  final List<OfflineDownloadTask> tasks;
  final OfflineDownloadFilter filter;
  final bool loading;
  final bool engineBusy;
  final bool initialized;
  final bool proRequired;
  final String? errorKey;
  final Set<String> busyGids;

  /// Number of tasks actively downloading or waiting in queue.
  int get activeCount =>
      tasks.where((t) => t.status.isRunningOrQueued).length;

  /// Whether at least one task warrants background status polling while visible.
  bool get hasPollableTasks => tasks.any((t) => t.status.isInFlight);

  List<OfflineDownloadTask> get filteredTasks {
    return switch (filter) {
      OfflineDownloadFilter.all => tasks,
      OfflineDownloadFilter.active =>
        tasks.where((t) => t.status.isInFlight).toList(),
      OfflineDownloadFilter.completed =>
        tasks.where((t) => t.status == OfflineDownloadStatus.completed).toList(),
      OfflineDownloadFilter.failed =>
        tasks.where((t) => t.status == OfflineDownloadStatus.failed).toList(),
    };
  }

  OfflineDownloadsState copyWith({
    DownloadEngineStatus? engine,
    List<OfflineDownloadTask>? tasks,
    OfflineDownloadFilter? filter,
    bool? loading,
    bool? engineBusy,
    bool? initialized,
    bool? proRequired,
    String? errorKey,
    bool clearError = false,
    Set<String>? busyGids,
  }) {
    return OfflineDownloadsState(
      engine: engine ?? this.engine,
      tasks: tasks ?? this.tasks,
      filter: filter ?? this.filter,
      loading: loading ?? this.loading,
      engineBusy: engineBusy ?? this.engineBusy,
      initialized: initialized ?? this.initialized,
      proRequired: proRequired ?? this.proRequired,
      errorKey: clearError ? null : (errorKey ?? this.errorKey),
      busyGids: busyGids ?? this.busyGids,
    );
  }
}

/// Manages aria2-next offline download state with battery-friendly lifecycle
/// polling.
///
/// Polling runs every [pollInterval] (4 seconds by default) ONLY while an
/// active UI consumer has acquired polling via [acquirePolling] and the engine
/// is running or in-flight tasks exist. Leaving the page or backgrounding the
/// app calls [releasePolling] to immediately stop timers.
class OfflineDownloadsController extends Notifier<OfflineDownloadsState> {
  static const Duration pollInterval = Duration(seconds: 4);

  Timer? _pollTimer;
  int _pollHolders = 0;
  int _generation = 0;
  bool _pollInFlight = false;

  @override
  OfflineDownloadsState build() {
    ref.onDispose(_cancelTimer);
    final auth = ref.watch(authControllerProvider);
    final server = auth.server;
    _cancelTimer();
    _pollHolders = 0;
    if (!auth.isAuthenticated || !auth.isAdmin || server == null) {
      return const OfflineDownloadsState();
    }
    return const OfflineDownloadsState();
  }

  Server? _requireAdminServer() {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated || !auth.isAdmin) return null;
    return auth.server;
  }

  /// Registers an active visible view and begins silent 4-second polling.
  void acquirePolling() {
    if (_requireAdminServer() == null) return;
    _pollHolders++;
    if (_pollHolders == 1) {
      refresh(silent: state.initialized);
      _schedulePollTimer();
    }
  }

  /// Unregisters a view; immediately stops polling when no view is visible.
  void releasePolling() {
    if (_pollHolders > 0) _pollHolders--;
    if (_pollHolders <= 0) {
      _pollHolders = 0;
      _cancelTimer();
    }
  }

  void _schedulePollTimer() {
    _cancelTimer();
    if (_pollHolders <= 0) return;
    _pollTimer = Timer.periodic(pollInterval, (_) {
      if (_pollHolders <= 0) {
        _cancelTimer();
        return;
      }
      if (!state.proRequired && (state.hasPollableTasks || state.engine.running)) {
        refresh(silent: true);
      }
    });
  }

  void _cancelTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Switches the task filter pill.
  void setFilter(OfflineDownloadFilter filter) {
    if (state.filter == filter) return;
    state = state.copyWith(filter: filter);
  }

  /// Fetches engine status and task list in parallel.
  Future<void> refresh({bool silent = false}) async {
    final server = _requireAdminServer();
    if (server == null) return;
    if (silent && _pollInFlight) return;
    _pollInFlight = true;
    final gen = ++_generation;

    if (!silent) {
      state = state.copyWith(loading: true, clearError: true);
    }

    try {
      final repo = ref.read(offlineDownloadsRepositoryProvider);
      final results = await Future.wait<dynamic>([
        repo.getEngineStatus(server),
        repo.listTasks(server),
      ]);
      if (gen != _generation) return;
      state = state.copyWith(
        engine: results[0] as DownloadEngineStatus,
        tasks: results[1] as List<OfflineDownloadTask>,
        loading: false,
        initialized: true,
        proRequired: false,
        clearError: true,
      );
    } on ApiException catch (err) {
      if (gen != _generation) return;
      final isProError = err.errorKey == 'entitlement.pro_required';
      state = state.copyWith(
        loading: false,
        initialized: true,
        proRequired: isProError,
        errorKey: isProError ? null : (silent ? state.errorKey : err.errorKey),
      );
    } catch (_) {
      if (gen != _generation) return;
      state = state.copyWith(
        loading: false,
        initialized: true,
        errorKey: silent ? state.errorKey : 'ui.errors.network',
      );
    } finally {
      _pollInFlight = false;
    }
  }

  /// Starts the server-side `aria2-next` engine.
  Future<void> startEngine() async {
    final server = _requireAdminServer();
    if (server == null || state.engineBusy) return;
    state = state.copyWith(engineBusy: true, clearError: true);
    try {
      final status = await ref
          .read(offlineDownloadsRepositoryProvider)
          .startEngine(server);
      state = state.copyWith(
        engine: status,
        engineBusy: false,
        proRequired: false,
      );
      await refresh(silent: true);
    } on ApiException catch (err) {
      state = state.copyWith(
        engineBusy: false,
        proRequired: err.errorKey == 'entitlement.pro_required',
      );
      rethrow;
    } catch (_) {
      state = state.copyWith(engineBusy: false);
      rethrow;
    }
  }

  /// Stops the server-side `aria2-next` engine.
  Future<void> stopEngine() async {
    final server = _requireAdminServer();
    if (server == null || state.engineBusy) return;
    state = state.copyWith(engineBusy: true, clearError: true);
    try {
      final status = await ref
          .read(offlineDownloadsRepositoryProvider)
          .stopEngine(server);
      state = state.copyWith(engine: status, engineBusy: false);
      await refresh(silent: true);
    } catch (_) {
      state = state.copyWith(engineBusy: false);
      rethrow;
    }
  }

  /// Submits a new offline download task and refreshes the list.
  Future<OfflineDownloadTask> createTask({
    String source = '',
    String torrentBase64 = '',
    required int storageId,
    required String targetPath,
  }) async {
    final server = _requireAdminServer();
    if (server == null) {
      throw const ApiException(errorKey: 'auth.scope_forbidden');
    }
    final created =
        await ref.read(offlineDownloadsRepositoryProvider).createTask(
              server: server,
              source: source,
              torrentBase64: torrentBase64,
              storageId: storageId,
              targetPath: targetPath,
            );
    state = state.copyWith(
      tasks: [created, ...state.tasks.where((t) => t.gid != created.gid)],
      initialized: true,
    );
    Future.microtask(() => refresh(silent: true));
    return created;
  }

  /// Pauses a running/queued task.
  Future<void> pauseTask(String gid) => _runTaskAction(
        gid,
        (server) => ref
            .read(offlineDownloadsRepositoryProvider)
            .pauseTask(server: server, gid: gid),
      );

  /// Resumes a paused task.
  Future<void> resumeTask(String gid) => _runTaskAction(
        gid,
        (server) => ref
            .read(offlineDownloadsRepositoryProvider)
            .resumeTask(server: server, gid: gid),
      );

  /// Retries a failed task.
  Future<void> retryTask(String gid) => _runTaskAction(
        gid,
        (server) => ref
            .read(offlineDownloadsRepositoryProvider)
            .retryTask(server: server, gid: gid),
      );

  /// Deletes a task record and optionally its downloaded files on disk.
  Future<void> deleteTask(String gid, {bool deleteFiles = false}) async {
    final server = _requireAdminServer();
    if (server == null) return;
    state = state.copyWith(busyGids: {...state.busyGids, gid});
    try {
      await ref.read(offlineDownloadsRepositoryProvider).deleteTask(
            server: server,
            gid: gid,
            deleteFiles: deleteFiles,
          );
      state = state.copyWith(
        tasks: state.tasks.where((t) => t.gid != gid).toList(growable: false),
        busyGids: state.busyGids.where((id) => id != gid).toSet(),
      );
    } catch (_) {
      state = state.copyWith(
        busyGids: state.busyGids.where((id) => id != gid).toSet(),
      );
      rethrow;
    }
  }

  Future<void> _runTaskAction(
    String gid,
    Future<void> Function(Server server) action,
  ) async {
    final server = _requireAdminServer();
    if (server == null) return;
    state = state.copyWith(busyGids: {...state.busyGids, gid});
    try {
      await action(server);
      await refresh(silent: true);
    } finally {
      state = state.copyWith(
        busyGids: state.busyGids.where((id) => id != gid).toSet(),
      );
    }
  }
}

/// Global Riverpod provider for administrator offline downloads.
final offlineDownloadsControllerProvider =
    NotifierProvider<OfflineDownloadsController, OfflineDownloadsState>(
  OfflineDownloadsController.new,
);
