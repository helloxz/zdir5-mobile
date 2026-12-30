import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/errors/preview_download_too_large_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/vault_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../preview/domain/image_preview_limits.dart';
import '../../preview/domain/preview_classifier.dart';
import '../../preview/presentation/widgets/image_preview_blocked_view.dart';
import 'vault_controller.dart';

/// Dispatches 100% native in-app Vault previews using isolated
/// [VaultCacheService] temp storage (or memory-only text fetch).
///
/// Decrypted Vault files are intentionally kept strictly inside the app sandbox
/// and are never exported via system Open-With or Share sheets.
abstract final class VaultPreviewLauncher {
  /// Filters [siblings] down to valid, non-corrupted image entries for the
  /// swipeable Vault gallery, guaranteeing [target] is always included.
  static ({List<VaultEntry> images, int initialIndex}) resolveImageGallery({
    required VaultEntry target,
    required List<VaultEntry> siblings,
  }) {
    final images = siblings
        .where(
          (e) =>
              !e.isDir &&
              !e.corrupted &&
              PreviewClassifier.classify(e.toFileEntry()) == PreviewKind.image,
        )
        .toList(growable: false);
    final idx = images.indexWhere((e) => e.path == target.path);
    if (idx >= 0) {
      return (images: images, initialIndex: idx);
    }
    return (images: [target], initialIndex: 0);
  }

  static bool _canDisplayVaultPreview(WidgetRef ref) {
    final vault = ref.read(vaultControllerProvider);
    final lock = ref.read(appLockControllerProvider);
    return vault.isUnlocked && !lock.requiresVaultBiometricGate;
  }

  /// Opens a native viewer for [entry] when supported, or falls back to
  /// streaming to isolated temp cache for system Open-With.
  ///
  /// When [entry] is an image, [siblingEntries] enables horizontal swiping
  /// across adjacent Vault images with isolated decrypted caching.
  static Future<void> openPreview({
    required BuildContext context,
    required WidgetRef ref,
    required Server server,
    required VaultEntry entry,
    List<VaultEntry> siblingEntries = const [],
  }) async {
    if (!_canDisplayVaultPreview(ref)) return;
    final kind = PreviewClassifier.classify(entry.toFileEntry());
    switch (kind) {
      case PreviewKind.markdown:
      case PreviewKind.code:
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultPreviewGuard(
              child: _VaultTextPreviewPage(
                server: server,
                entry: entry,
                isMarkdown: kind == PreviewKind.markdown,
              ),
            ),
          ),
        );
      case PreviewKind.image:
        final gallery = resolveImageGallery(
          target: entry,
          siblings: siblingEntries,
        );
        if (!context.mounted || !_canDisplayVaultPreview(ref)) return;
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultPreviewGuard(
              child: _VaultImageGalleryPage(
                server: server,
                images: gallery.images,
                initialIndex: gallery.initialIndex,
              ),
            ),
          ),
        );
      case PreviewKind.pdf:
        final file = await _downloadWithProgress(
          context: context,
          ref: ref,
          server: server,
          entry: entry,
          title: AppLocalizations.of(context).vaultPreparingPreview,
        );
        if (file == null || !context.mounted || !_canDisplayVaultPreview(ref)) {
          return;
        }
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultPreviewGuard(
              child: _VaultPdfPreviewPage(
                title: entry.name,
                file: file,
              ),
            ),
          ),
        );
      case PreviewKind.video:
        final file = await _downloadWithProgress(
          context: context,
          ref: ref,
          server: server,
          entry: entry,
          title: AppLocalizations.of(context).vaultPreparingPreview,
        );
        if (file == null || !context.mounted || !_canDisplayVaultPreview(ref)) {
          return;
        }
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultPreviewGuard(
              child: _VaultVideoPreviewPage(
                title: entry.name,
                file: file,
              ),
            ),
          ),
        );
      case PreviewKind.audio:
        final file = await _downloadWithProgress(
          context: context,
          ref: ref,
          server: server,
          entry: entry,
          title: AppLocalizations.of(context).vaultPreparingPreview,
        );
        if (file == null || !context.mounted || !_canDisplayVaultPreview(ref)) {
          return;
        }
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultPreviewGuard(
              child: _VaultAudioPreviewPage(
                title: entry.name,
                file: file,
              ),
            ),
          ),
        );
      case PreviewKind.unsupported:
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).previewLoadFailed),
          ),
        );
    }
  }

  static Future<File?> _downloadWithProgress({
    required BuildContext context,
    required WidgetRef ref,
    required Server server,
    required VaultEntry entry,
    required String title,
  }) async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final cancelToken = CancelToken();
    final progress = ValueNotifier<double?>(null);
    var dialogOpen = true;
    BuildContext? dialogContext;

    void closeDialog() {
      if (!dialogOpen) return;
      dialogOpen = false;
      final ctx = dialogContext;
      if (ctx != null && ctx.mounted) {
        Navigator.of(ctx).pop();
      }
    }

    final dialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            cancelToken.cancel();
            closeDialog();
          },
          child: AlertDialog(
            title: Text(title),
            content: ValueListenableBuilder<double?>(
              valueListenable: progress,
              builder: (_, value, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: ctx.cloudAir.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: value,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  cancelToken.cancel();
                  closeDialog();
                },
                child: Text(l10n.cancelAction),
              ),
            ],
          ),
        );
      },
    );
    dialogFuture.whenComplete(() {
      dialogOpen = false;
    });

    try {
      final file = await ref.read(vaultRepositoryProvider).downloadToVaultCache(
            server: server,
            entry: entry,
            cancelToken: cancelToken,
            onProgress: (received, total) {
              if (total > 0) {
                progress.value = (received / total).clamp(0.0, 1.0);
              }
            },
          );
      ref.read(vaultControllerProvider.notifier).touchActivity();
      closeDialog();
      return file;
    } on ApiException catch (err) {
      closeDialog();
      if (err.errorKey == 'vault.locked') {
        await ref.read(vaultControllerProvider.notifier).handleRemoteLocked();
      }
      if (!cancelToken.isCancelled && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(BackendErrorMapper.translate(err.errorKey, locale)),
            backgroundColor: context.cloudAir.danger,
          ),
        );
      }
      return null;
    } catch (_) {
      closeDialog();
      if (!cancelToken.isCancelled && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.networkError),
            backgroundColor: context.cloudAir.danger,
          ),
        );
      }
      return null;
    } finally {
      progress.dispose();
    }
  }
}

/// Guards every root-navigator Vault preview route so decrypted content is
/// immediately unmounted (releasing PDF/audio/video resources) and the route
/// is dismissed whenever the Vault locks or the Vault-only biometric gate
/// re-arms after backgrounding.
class _VaultPreviewGuard extends ConsumerStatefulWidget {
  const _VaultPreviewGuard({required this.child});

  final Widget child;

  @override
  ConsumerState<_VaultPreviewGuard> createState() => _VaultPreviewGuardState();
}

class _VaultPreviewGuardState extends ConsumerState<_VaultPreviewGuard> {
  bool _closing = false;

  void _closeRouteIfNeeded() {
    if (_closing || !mounted) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route == null || !route.isActive) return;
      if (route.isCurrent) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).removeRoute(route);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      vaultControllerProvider.select((s) => s.isUnlocked),
      (_, isUnlocked) {
        if (!isUnlocked) {
          _closeRouteIfNeeded();
        }
      },
    );
    ref.listen<bool>(
      appLockControllerProvider.select((s) => s.requiresVaultBiometricGate),
      (_, requiresGate) {
        if (requiresGate) {
          _closeRouteIfNeeded();
        }
      },
    );

    final isUnlocked = ref.watch(
      vaultControllerProvider.select((s) => s.isUnlocked),
    );
    final requiresGate = ref.watch(
      appLockControllerProvider.select((s) => s.requiresVaultBiometricGate),
    );

    if (_closing || !isUnlocked || requiresGate) {
      _closeRouteIfNeeded();
      return const ColoredBox(color: Color(0xFF090B10));
    }

    return widget.child;
  }
}

class _VaultTextPreviewPage extends ConsumerStatefulWidget {
  const _VaultTextPreviewPage({
    required this.server,
    required this.entry,
    required this.isMarkdown,
  });

  final Server server;
  final VaultEntry entry;
  final bool isMarkdown;

  @override
  ConsumerState<_VaultTextPreviewPage> createState() =>
      _VaultTextPreviewPageState();
}

class _VaultTextPreviewPageState extends ConsumerState<_VaultTextPreviewPage> {
  String? _content;
  String? _errorKey;
  bool _loading = true;
  bool _renderMarkdown = true;

  @override
  void initState() {
    super.initState();
    _renderMarkdown = widget.isMarkdown;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _errorKey = null;
    });
    try {
      final text = await ref.read(vaultRepositoryProvider).readTextPreview(
            server: widget.server,
            path: widget.entry.path,
          );
      ref.read(vaultControllerProvider.notifier).touchActivity();
      if (!mounted) return;
      setState(() {
        _content = text;
        _loading = false;
      });
    } on ApiException catch (err) {
      if (err.errorKey == 'vault.locked') {
        await ref.read(vaultControllerProvider.notifier).handleRemoteLocked();
        return;
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorKey = err.errorKey;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorKey = 'ui.errors.network';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Text(
          widget.entry.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (widget.isMarkdown && _content != null)
            IconButton(
              onPressed: () =>
                  setState(() => _renderMarkdown = !_renderMarkdown),
              icon: Icon(
                _renderMarkdown ? LucideIcons.code : LucideIcons.eye,
                size: 19,
              ),
              tooltip: _renderMarkdown
                  ? l10n.previewMarkdownSource
                  : l10n.previewMarkdownRendered,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.2))
          : _errorKey != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      BackendErrorMapper.translate(
                        _errorKey!,
                        Localizations.localeOf(context),
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: tokens.inkSecondary),
                    ),
                  ),
                )
              : _renderMarkdown
                  ? Markdown(
                      data: _content ?? '',
                      selectable: true,
                      padding: const EdgeInsets.all(16),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: SelectableText(
                        _content ?? '',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          height: 1.5,
                          color: tokens.ink,
                        ),
                      ),
                    ),
    );
  }
}

/// Full-screen native image gallery for Encrypted Vault entries supporting
/// horizontal swiping, pinch/double-tap zoom, adjacent preloading into the
/// isolated Vault temp cache, and immediate exit if the Vault locks.
class _VaultImageGalleryPage extends ConsumerStatefulWidget {
  const _VaultImageGalleryPage({
    required this.server,
    required this.images,
    required this.initialIndex,
  });

  final Server server;
  final List<VaultEntry> images;
  final int initialIndex;

  @override
  ConsumerState<_VaultImageGalleryPage> createState() =>
      _VaultImageGalleryPageState();
}

class _VaultImageGalleryPageState
    extends ConsumerState<_VaultImageGalleryPage> {
  late final PageController _pageController;
  late int _currentIndex;
  bool _chromeVisible = true;
  bool _isZoomed = false;
  bool _closingOnLock = false;
  final Map<int, File> _downloadedFiles = {};
  final Map<int, Future<File?>> _preloadFutures = {};
  final Map<int, CancelToken> _preloadTokens = {};
  final Map<int, ImagePreviewBlockReason> _blockedImages = {};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.images.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
    _preloadAround(_currentIndex);
  }

  /// Silently decrypts and caches adjacent Vault images (`index - 1` and
  /// `index + 1`) exclusively inside [VaultCacheService].
  ///
  /// Entries over the preview byte limit or already known to exceed preview
  /// limits are never preloaded, avoiding unnecessary decryption work.
  void _preloadAround(int index) {
    for (final neighbor in [index - 1, index + 1]) {
      if (neighbor < 0 || neighbor >= widget.images.length) continue;
      if (_blockedImages.containsKey(neighbor) ||
          _downloadedFiles.containsKey(neighbor) ||
          _preloadFutures.containsKey(neighbor)) {
        continue;
      }
      final entry = widget.images[neighbor];
      if (ImagePreviewLimits.exceedsSourceSize(entry.size)) {
        continue;
      }
      final token = CancelToken();
      _preloadTokens[neighbor] = token;
      final repository = ref.read(vaultRepositoryProvider);
      final future = repository
          .downloadToVaultCache(
            server: widget.server,
            entry: entry,
            cancelToken: token,
            maxBytes: ImagePreviewLimits.maxSourceBytes,
          )
          .then<File?>((file) {
            if (!mounted) return file;
            ref.read(vaultControllerProvider.notifier).touchActivity();
            if (_downloadedFiles[neighbor]?.path != file.path) {
              setState(() => _downloadedFiles[neighbor] = file);
            }
            return file;
          }, onError: (Object err) {
            if (err is ApiException && err.errorKey == 'vault.locked') {
              _handleVaultLocked();
            }
            return null;
          })
          .whenComplete(() {
            _preloadFutures.remove(neighbor);
            _preloadTokens.remove(neighbor);
          });
      _preloadFutures[neighbor] = future;
    }
  }

  /// Caches the over-limit verdict for [index] and forgets any preloaded file
  /// reference so revisiting the slide does not decrypt or probe it again.
  void _recordBlocked(int index, ImagePreviewBlockReason reason) {
    if (!mounted) return;
    setState(() {
      _blockedImages[index] = reason;
      _downloadedFiles.remove(index);
    });
  }

  void _handleVaultLocked() {
    if (_closingOnLock || !mounted) return;
    _closingOnLock = true;
    ref.read(vaultControllerProvider.notifier).handleRemoteLocked();
  }

  @override
  void dispose() {
    for (final token in _preloadTokens.values) {
      if (!token.isCancelled) {
        token.cancel();
      }
    }
    _preloadTokens.clear();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.images[_currentIndex];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF090B10),
        body: Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              physics: _isZoomed ? const NeverScrollableScrollPhysics() : null,
              itemCount: widget.images.length,
              onPageChanged: (idx) {
                setState(() {
                  _currentIndex = idx;
                  _isZoomed = false;
                });
                _preloadAround(idx);
              },
              itemBuilder: (context, index) {
                return _VaultZoomableImageSlide(
                  server: widget.server,
                  entry: widget.images[index],
                  initialFile: _downloadedFiles[index],
                  preloadFuture: _preloadFutures[index],
                  initialBlocked: _blockedImages[index],
                  onTapCanvas: () =>
                      setState(() => _chromeVisible = !_chromeVisible),
                  onZoomChanged: (zoomed) {
                    if (index != _currentIndex || zoomed == _isZoomed) return;
                    setState(() => _isZoomed = zoomed);
                  },
                  onVaultLocked: _handleVaultLocked,
                  onFileReady: (file) {
                    if (!mounted) return;
                    if (_downloadedFiles[index]?.path != file.path) {
                      setState(() => _downloadedFiles[index] = file);
                    }
                  },
                  onFileBlocked: (reason) => _recordBlocked(index, reason),
                );
              },
            ),

            // Top bar overlay
            AnimatedPositioned(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              top: _chromeVisible ? 0 : -110,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xCC090B10), Color(0x00090B10)],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(
                            LucideIcons.arrowLeft,
                            color: Colors.white,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                current.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${_currentIndex + 1} / ${widget.images.length} · ${Formatters.fileSize(current.size)}',
                                style: const TextStyle(
                                  color: Color(0xB8FFFFFF),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VaultZoomableImageSlide extends ConsumerStatefulWidget {
  const _VaultZoomableImageSlide({
    required this.server,
    required this.entry,
    required this.onTapCanvas,
    required this.onZoomChanged,
    required this.onVaultLocked,
    required this.onFileReady,
    required this.onFileBlocked,
    this.initialFile,
    this.preloadFuture,
    this.initialBlocked,
  });

  final Server server;
  final VaultEntry entry;
  final File? initialFile;
  final Future<File?>? preloadFuture;
  final ImagePreviewBlockReason? initialBlocked;
  final VoidCallback onTapCanvas;
  final ValueChanged<bool> onZoomChanged;
  final VoidCallback onVaultLocked;
  final ValueChanged<File> onFileReady;
  final ValueChanged<ImagePreviewBlockReason> onFileBlocked;

  @override
  ConsumerState<_VaultZoomableImageSlide> createState() =>
      _VaultZoomableImageSlideState();
}

class _VaultZoomableImageSlideState
    extends ConsumerState<_VaultZoomableImageSlide> {
  final _transformController = TransformationController();
  final _cancelToken = CancelToken();

  File? _file;
  ImagePixelSize? _pixelSize;
  ImagePreviewBlockReason? _blocked;
  double? _progress;
  int _lastProgressPct = -1;
  String? _errorKey;
  bool _loading = true;
  bool _triedPreload = false;
  bool _zoomed = false;
  Offset _doubleTapPosition = Offset.zero;

  @override
  void initState() {
    super.initState();
    _transformController.addListener(_handleTransformChanged);
    final blocked = widget.initialBlocked ??
        (ImagePreviewLimits.exceedsSourceSize(widget.entry.size)
            ? const ImageSourceTooLarge()
            : null);
    if (blocked != null) {
      _blocked = blocked;
      _loading = false;
      return;
    }
    final cached = widget.initialFile;
    if (cached != null) {
      _prepareFile(cached);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _transformController.removeListener(_handleTransformChanged);
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel();
    }
    _transformController.dispose();
    super.dispose();
  }

  void _handleTransformChanged() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    final nextZoomed = scale > 1.02;
    if (nextZoomed != _zoomed) {
      _zoomed = nextZoomed;
      widget.onZoomChanged(nextZoomed);
    }
  }

  /// Probes only the decrypted image header to enforce pixel limits before
  /// decoding, then either marks the slide ready (with a bounded decode target)
  /// or removes the oversized decrypted cache file immediately.
  Future<void> _prepareFile(File file) async {
    final size = await ImagePreviewLimits.probeDimensions(file);
    if (!mounted || _cancelToken.isCancelled) return;

    if (size == null) {
      setState(() {
        _file = null;
        _pixelSize = null;
        _loading = false;
        _errorKey = null;
      });
      return;
    }

    if (ImagePreviewLimits.exceedsDimensions(size.width, size.height)) {
      final reason = ImageDimensionsTooLarge(
        width: size.width,
        height: size.height,
      );
      setState(() {
        _file = null;
        _pixelSize = null;
        _loading = false;
        _errorKey = null;
        _blocked = reason;
      });
      widget.onFileBlocked(reason);
      await _deleteDecryptedFileQuietly(file);
      return;
    }

    ref.read(vaultControllerProvider.notifier).touchActivity();
    setState(() {
      _file = file;
      _pixelSize = size;
      _blocked = null;
      _errorKey = null;
      _loading = false;
    });
    widget.onFileReady(file);
  }

  Future<void> _deleteDecryptedFileQuietly(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup; oversized decrypted files never reach decoding.
    }
  }

  Future<void> _load() async {
    if (ImagePreviewLimits.exceedsSourceSize(widget.entry.size)) {
      const reason = ImageSourceTooLarge();
      setState(() {
        _blocked = reason;
        _file = null;
        _pixelSize = null;
        _loading = false;
        _errorKey = null;
      });
      widget.onFileBlocked(reason);
      return;
    }

    setState(() {
      _loading = true;
      _blocked = null;
      _errorKey = null;
      _progress = null;
      _lastProgressPct = -1;
    });

    try {
      final pendingPreload = widget.preloadFuture;
      if (!_triedPreload && pendingPreload != null) {
        _triedPreload = true;
        File? preloaded;
        try {
          preloaded = await pendingPreload;
        } catch (_) {
          preloaded = null;
        }
        if (!mounted || _cancelToken.isCancelled) return;
        if (preloaded != null) {
          await _prepareFile(preloaded);
          return;
        }
      }

      final file = await ref.read(vaultRepositoryProvider).downloadToVaultCache(
            server: widget.server,
            entry: widget.entry,
            cancelToken: _cancelToken,
            maxBytes: ImagePreviewLimits.maxSourceBytes,
            onProgress: (received, total) {
              if (!mounted || total <= 0) return;
              final ratio = (received / total).clamp(0.0, 1.0);
              final pct = (ratio * 100).round();
              if (pct == _lastProgressPct) return;
              _lastProgressPct = pct;
              setState(() => _progress = ratio);
            },
          );
      if (!mounted || _cancelToken.isCancelled) return;
      await _prepareFile(file);
    } on PreviewDownloadTooLargeException {
      if (!mounted || _cancelToken.isCancelled) return;
      const reason = ImageSourceTooLarge();
      setState(() {
        _blocked = reason;
        _file = null;
        _pixelSize = null;
        _loading = false;
        _errorKey = null;
      });
      widget.onFileBlocked(reason);
    } on ApiException catch (err) {
      if (!mounted || _cancelToken.isCancelled) return;
      if (err.errorKey == 'vault.locked') {
        widget.onVaultLocked();
        return;
      }
      setState(() {
        _errorKey = err.errorKey;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || _cancelToken.isCancelled) return;
      setState(() {
        _errorKey = 'ui.errors.network';
        _loading = false;
      });
    }
  }

  void _handleDoubleTap() {
    if (!_transformController.value.isIdentity()) {
      _transformController.value = Matrix4.identity();
      return;
    }
    const scale = 2.5;
    final pos = _doubleTapPosition;
    _transformController.value = Matrix4.identity()
      ..translateByDouble(-pos.dx * (scale - 1), -pos.dy * (scale - 1), 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);

    if (_loading) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTapCanvas,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(
                  value: _progress,
                  strokeWidth: 2.8,
                  color: Colors.white,
                ),
              ),
              if (_progress != null) ...[
                const SizedBox(height: 10),
                Text(
                  '${(_progress! * 100).round()}%',
                  style: const TextStyle(
                    color: Color(0xB8FFFFFF),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final blocked = _blocked;
    if (blocked != null) {
      return ImagePreviewBlockedView(
        reason: blocked,
        onTapCanvas: widget.onTapCanvas,
        isVault: true,
      );
    }

    final file = _file;
    final pixelSize = _pixelSize;
    if (_errorKey != null || file == null || pixelSize == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.imageOff,
                size: 40,
                color: Color(0xB8FFFFFF),
              ),
              const SizedBox(height: 12),
              Text(
                _errorKey != null
                    ? BackendErrorMapper.translate(_errorKey!, locale)
                    : l10n.previewLoadFailed,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _load,
                child: Text(l10n.retryAction),
              ),
            ],
          ),
        ),
      );
    }

    final decodeTarget = ImagePreviewLimits.decodeTarget(
      pixelSize.width,
      pixelSize.height,
    );

    return GestureDetector(
      onTap: widget.onTapCanvas,
      onDoubleTapDown: (details) => _doubleTapPosition = details.localPosition,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _transformController,
        minScale: 1.0,
        maxScale: 5.0,
        child: Center(
          child: Image.file(
            file,
            fit: BoxFit.contain,
            cacheWidth: decodeTarget.cacheWidth,
            cacheHeight: decodeTarget.cacheHeight,
            errorBuilder: (_, _, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.imageOff,
                  size: 40,
                  color: Color(0xB8FFFFFF),
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.previewLoadFailed,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VaultPdfPreviewPage extends StatelessWidget {
  const _VaultPdfPreviewPage({
    required this.title,
    required this.file,
  });

  final String title;
  final File file;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: PdfViewer.file(file.path),
    );
  }
}

class _VaultVideoPreviewPage extends StatefulWidget {
  const _VaultVideoPreviewPage({
    required this.title,
    required this.file,
  });

  final String title;
  final File file;

  @override
  State<_VaultVideoPreviewPage> createState() => _VaultVideoPreviewPageState();
}

class _VaultVideoPreviewPageState extends State<_VaultVideoPreviewPage> {
  late final Player _player;
  late final VideoController _controller;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _controller = VideoController(_player);
    _player.open(Media(widget.file.path));
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: Center(
        child: MaterialVideoControlsTheme(
          // Keep seek gestures and long-press 2x speed-up available in both
          // the inline player and fullscreen, matching the main video preview.
          normal: kDefaultMaterialVideoControlsThemeData.copyWith(
            seekGesture: true,
            seekOnDoubleTap: true,
            speedUpOnLongPress: true,
            horizontalGestureSensitivity: 4000,
          ),
          fullscreen:
              kDefaultMaterialVideoControlsThemeDataFullscreen.copyWith(
                seekGesture: true,
                seekOnDoubleTap: true,
                speedUpOnLongPress: true,
                horizontalGestureSensitivity: 4000,
              ),
          child: Video(controller: _controller),
        ),
      ),
    );
  }
}

class _VaultAudioPreviewPage extends StatefulWidget {
  const _VaultAudioPreviewPage({
    required this.title,
    required this.file,
  });

  final String title;
  final File file;

  @override
  State<_VaultAudioPreviewPage> createState() => _VaultAudioPreviewPageState();
}

class _VaultAudioPreviewPageState extends State<_VaultAudioPreviewPage> {
  final ja.AudioPlayer _player = ja.AudioPlayer();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await _player.setFilePath(widget.file.path);
      if (mounted) {
        setState(() => _ready = true);
        _player.play();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: tokens.brandSoft,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Icon(LucideIcons.music, size: 36, color: tokens.brand),
              ),
              const SizedBox(height: 18),
              Text(
                widget.title,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 22),
              if (!_ready)
                const CircularProgressIndicator(strokeWidth: 2.2)
              else
                StreamBuilder<ja.PlayerState>(
                  stream: _player.playerStateStream,
                  builder: (ctx, snapshot) {
                    final playing = snapshot.data?.playing == true;
                    return FilledButton.icon(
                      onPressed: () =>
                          playing ? _player.pause() : _player.play(),
                      icon: Icon(
                        playing ? LucideIcons.pause : LucideIcons.play,
                        size: 18,
                      ),
                      label: Text(
                        playing
                            ? AppLocalizations.of(context).transfersActionPause
                            : AppLocalizations.of(context).transfersActionResume,
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
