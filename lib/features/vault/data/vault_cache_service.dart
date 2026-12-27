import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Isolated temporary cache exclusively for decrypted Vault preview/export files.
///
/// Kept completely separate from standard file preview and thumbnail caches so
/// locking the Vault, timing out, switching servers, or signing out can wipe
/// every decrypted local byte immediately without touching normal app caches.
class VaultCacheService {
  VaultCacheService({Future<Directory> Function()? tempDirProvider})
      : _tempDirProvider = tempDirProvider ?? getTemporaryDirectory;

  static const String _dirName = 'zdir5_vault_decrypted_cache';

  final Future<Directory> Function() _tempDirProvider;

  Future<Directory> _resolveCacheDir({bool create = false}) async {
    final base = await _tempDirProvider();
    final dir = Directory(p.join(base.path, _dirName));
    if (create && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Allocates a unique isolated file path inside the Vault cache directory
  /// preserving [fileName]'s sanitized extension for native viewers/openers.
  Future<File> allocateTempFile({
    required int serverId,
    required String vaultPath,
    required String fileName,
  }) async {
    final dir = await _resolveCacheDir(create: true);
    final sanitizedName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._\-\u4e00-\u9fff]'), '_');
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final hash = '${serverId}_$vaultPath'.hashCode.abs();
    return File(p.join(dir.path, '${hash}_${stamp}_$sanitizedName'));
  }

  /// Immediately deletes the entire isolated Vault decrypted cache directory.
  Future<void> clearAll() async {
    try {
      final dir = await _resolveCacheDir(create: false);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Best-effort cleanup; ignore races if already removed.
    }
  }

  /// Returns the total bytes currently occupied by Vault temporary files.
  Future<int> calculateBytes() async {
    try {
      final dir = await _resolveCacheDir(create: false);
      if (!await dir.exists()) return 0;
      var total = 0;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          try {
            total += await entity.length();
          } catch (_) {}
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }
}
