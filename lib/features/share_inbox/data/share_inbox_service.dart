import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../shared/models/share_inbox_models.dart';

/// Platform-agnostic bridge for incoming OS share intents/extensions and
/// zero-residue lifecycle management of staged share files.
///
/// Android delivers `ACTION_SEND` / `ACTION_SEND_MULTIPLE` batches through the
/// `pro.zdir.mobile/share_inbox` [MethodChannel]. Platforms without a native
/// share receiver yet (e.g. iOS prior to Share Extension integration) degrade
/// gracefully with zero errors.
class ShareInboxService {
  ShareInboxService({
    MethodChannel? channel,
    Future<Directory> Function()? tempDirProvider,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _tempDirProvider = tempDirProvider ?? getTemporaryDirectory;

  static const String channelName = 'pro.zdir.mobile/share_inbox';
  static const String stagingDirName = 'zdir5_share_inbox';

  final MethodChannel _channel;
  final Future<Directory> Function() _tempDirProvider;
  final StreamController<SharedIncomingBatch> _batchController =
      StreamController<SharedIncomingBatch>.broadcast();
  bool _initialized = false;

  /// Broadcast stream of batches received while the app is already running.
  Stream<SharedIncomingBatch> get onBatch => _batchController.stream;

  /// Attaches the native method call handler and fetches any cold-start batch.
  Future<SharedIncomingBatch?> initialize() async {
    if (!_initialized) {
      _initialized = true;
      _channel.setMethodCallHandler(_handleNativeCall);
    }
    try {
      final raw = await _channel.invokeMethod<Object?>('getInitialSharedBatch');
      return SharedIncomingBatch.fromPlatformMap(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onSharedBatch') return;
    final batch = SharedIncomingBatch.fromPlatformMap(call.arguments);
    if (batch != null && !_batchController.isClosed) {
      _batchController.add(batch);
    }
  }

  /// Disposes stream and native handler resources.
  Future<void> dispose() async {
    if (_initialized) {
      _channel.setMethodCallHandler(null);
      _initialized = false;
    }
    await _batchController.close();
  }

  /// Returns `true` strictly when [filePath] resides inside our private
  /// `zdir5_share_inbox` staging directory (never user gallery paths).
  static bool isOwnedStagedPath(String filePath) {
    if (filePath.isEmpty) return false;
    final segments = p.split(p.normalize(filePath));
    return segments.contains(stagingDirName);
  }

  /// Deletes a single staged share file if owned by [stagingDirName], and
  /// prunes its empty batch subfolder.
  static Future<void> cleanupStagedFile(String filePath) async {
    if (!isOwnedStagedPath(filePath)) return;
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
      final parent = file.parent;
      if (isOwnedStagedPath(parent.path) &&
          p.basename(parent.path) != stagingDirName &&
          await parent.exists()) {
        final remaining = await parent.list().take(1).toList();
        if (remaining.isEmpty) {
          await parent.delete();
        }
      }
    } catch (_) {
      // Best-effort cleanup; ignore races with concurrent deletion.
    }
  }

  /// Immediately deletes every staged file belonging to [batch].
  static Future<void> cleanupBatch(SharedIncomingBatch batch) async {
    for (final item in batch.files) {
      await cleanupStagedFile(item.path);
    }
  }

  /// Removes orphaned staged batch folders older than [maxAge] (e.g. left over
  /// from a prior crash) without touching newly arrived cold-start batches.
  Future<void> purgeExpiredOrphans({
    Duration maxAge = const Duration(hours: 24),
  }) async {
    try {
      final base = await _tempDirProvider();
      final root = Directory(p.join(base.path, stagingDirName));
      if (!await root.exists()) return;
      final cutoff = DateTime.now().subtract(maxAge);
      await for (final entity in root.list(followLinks: false)) {
        try {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete(recursive: true);
          }
        } catch (_) {}
      }
    } catch (_) {}
  }
}
