import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../shared/models/share_inbox_models.dart';
import '../data/share_inbox_service.dart';

/// Immutable FIFO queue state of incoming OS-shared file batches awaiting user
/// destination selection.
class ShareInboxState {
  const ShareInboxState({
    this.queue = const [],
  });

  final List<SharedIncomingBatch> queue;

  SharedIncomingBatch? get activeBatch => queue.isEmpty ? null : queue.first;
  bool get hasPending => queue.isNotEmpty;
}

/// Manages incoming OS-shared file batches across cold launches and hot resumes.
class ShareInboxController extends Notifier<ShareInboxState> {
  StreamSubscription<SharedIncomingBatch>? _sub;
  bool _bootstrapped = false;

  @override
  ShareInboxState build() {
    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });

    if (!_bootstrapped) {
      _bootstrapped = true;
      Future.microtask(_bootstrap);
    }

    return const ShareInboxState();
  }

  Future<void> _bootstrap() async {
    final service = ref.read(shareInboxServiceProvider);
    _sub?.cancel();
    _sub = service.onBatch.listen(enqueueBatch);

    final initial = await service.initialize();
    if (initial != null) {
      enqueueBatch(initial);
    }
    unawaited(service.purgeExpiredOrphans());
  }

  /// Appends [batch] to the FIFO inbox queue, deduplicating by [batchId].
  void enqueueBatch(SharedIncomingBatch batch) {
    if (batch.files.isEmpty) return;
    if (state.queue.any((b) => b.batchId == batch.batchId)) return;
    state = ShareInboxState(queue: [...state.queue, batch]);
  }

  /// Completes or dismisses the front batch.
  ///
  /// Pass [deleteStagedFiles] = `true` when the user cancels or finishes a
  /// Vault upload (immediate wipe). Pass `false` when handed off to
  /// [TransferQueueController], which deletes each staged file once its upload
  /// completes or is cancelled.
  Future<void> dismissActiveBatch({required bool deleteStagedFiles}) async {
    final current = state.activeBatch;
    if (current == null) return;
    state = ShareInboxState(queue: state.queue.sublist(1));
    if (deleteStagedFiles) {
      await ShareInboxService.cleanupBatch(current);
    }
  }
}

final shareInboxControllerProvider =
    NotifierProvider<ShareInboxController, ShareInboxState>(
  ShareInboxController.new,
);
