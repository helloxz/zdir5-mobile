import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/errors/preview_download_too_large_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/utils/formatters.dart';
import '../domain/image_preview_limits.dart';
import 'widgets/image_preview_blocked_view.dart';

/// Full-screen native image gallery supporting pinch-to-zoom, double-tap zoom,
/// horizontal swiping across sibling images, and disk-streamed caching.
class ImageGalleryPage extends ConsumerStatefulWidget {
  const ImageGalleryPage({
    super.key,
    required this.server,
    required this.storageId,
    required this.images,
    required this.initialIndex,
  });

  final Server server;
  final int storageId;
  final List<FileEntry> images;
  final int initialIndex;

  @override
  ConsumerState<ImageGalleryPage> createState() => _ImageGalleryPageState();
}

class _ImageGalleryPageState extends ConsumerState<ImageGalleryPage> {
  late final PageController _pageController;
  late int _currentIndex;
  bool _chromeVisible = true;
  final Map<int, File> _downloadedFiles = {};
  final Map<int, Future<File?>> _preloadFutures = {};
  final Map<int, ImagePreviewBlockReason> _blockedImages = {};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.images.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
    _preloadAround(_currentIndex);
  }

  /// Starts silent background downloads for the adjacent slides so swiping to
  /// them is near-instant. Preloaded files land in the shared preview cache;
  /// files known to exceed the preview byte limit are skipped entirely, and
  /// failures are swallowed and retried on demand when the slide is opened.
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
      final repository = ref.read(previewRepositoryProvider);
      final future = repository
          .downloadToTempFile(
            server: widget.server,
            storageId: widget.storageId,
            entry: entry,
            maxBytes: ImagePreviewLimits.maxSourceBytes,
          )
          .then<File?>((file) {
            if (mounted && _downloadedFiles[neighbor]?.path != file.path) {
              setState(() => _downloadedFiles[neighbor] = file);
            }
            return file;
          }, onError: (_) => null)
          .whenComplete(() {
            _preloadFutures.remove(neighbor);
          });
      _preloadFutures[neighbor] = future;
    }
  }

  /// Caches the over-limit verdict for [index] so revisiting the slide neither
  /// downloads again nor exposes share/open actions for a removed cache file.
  void _recordBlocked(int index, ImagePreviewBlockReason reason) {
    if (!mounted) return;
    setState(() {
      _blockedImages[index] = reason;
      _downloadedFiles.remove(index);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _shareCurrent() async {
    final file = _downloadedFiles[_currentIndex];
    if (file == null) return;
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)]),
    );
  }

  /// Opens the current cached image in another app via the system `ACTION_VIEW`
  /// intent. When the platform cannot hand off the file (no handler installed,
  /// permission/plugin errors), shows a snackbar with a one-tap fallback to the
  /// system share sheet instead of failing silently.
  Future<void> _openExternalCurrent() async {
    final file = _downloadedFiles[_currentIndex];
    if (file == null) return;
    OpenResult? result;
    try {
      result = await OpenFilex.open(
        file.path,
        type: _imageMimeType(file.path),
      );
    } catch (_) {
      result = null;
    }
    if (!mounted || result?.type == ResultType.done) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.previewOpenExternalFailed),
        action: SnackBarAction(
          label: l10n.previewShareFile,
          onPressed: () {
            if (mounted) _shareCurrent();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final current = widget.images[_currentIndex];
    final hasLocalFile = _downloadedFiles.containsKey(_currentIndex);

    return Scaffold(
      backgroundColor: const Color(0xFF090B10),
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.images.length,
            onPageChanged: (idx) {
              setState(() => _currentIndex = idx);
              _preloadAround(idx);
            },
            itemBuilder: (context, index) {
              return _ZoomableImageSlide(
                server: widget.server,
                storageId: widget.storageId,
                entry: widget.images[index],
                initialFile: _downloadedFiles[index],
                preloadFuture: _preloadFutures[index],
                initialBlocked: _blockedImages[index],
                onTapCanvas: () =>
                    setState(() => _chromeVisible = !_chromeVisible),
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
                      if (hasLocalFile) ...[
                        IconButton(
                          tooltip: l10n.previewOpenExternal,
                          onPressed: _openExternalCurrent,
                          icon: const Icon(
                            LucideIcons.externalLink,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.previewShareFile,
                          onPressed: _shareCurrent,
                          icon: const Icon(
                            LucideIcons.share2,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Maps a cached image file path to an explicit MIME type for external
/// `ACTION_VIEW` hand-offs, returning `null` to let the platform infer it for
/// uncommon extensions.
String? _imageMimeType(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0 || dot == path.length - 1) return null;
  final ext = path.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'bmp' => 'image/bmp',
    'heic' || 'heif' => 'image/heic',
    'avif' => 'image/avif',
    'tif' || 'tiff' => 'image/tiff',
    'svg' => 'image/svg+xml',
    _ => null,
  };
}

class _ZoomableImageSlide extends ConsumerStatefulWidget {
  const _ZoomableImageSlide({
    required this.server,
    required this.storageId,
    required this.entry,
    required this.onTapCanvas,
    required this.onFileReady,
    required this.onFileBlocked,
    this.initialFile,
    this.preloadFuture,
    this.initialBlocked,
  });

  final Server server;
  final int storageId;
  final FileEntry entry;
  final File? initialFile;
  final Future<File?>? preloadFuture;
  final ImagePreviewBlockReason? initialBlocked;
  final VoidCallback onTapCanvas;
  final ValueChanged<File> onFileReady;
  final ValueChanged<ImagePreviewBlockReason> onFileBlocked;

  @override
  ConsumerState<_ZoomableImageSlide> createState() =>
      _ZoomableImageSlideState();
}

/// Renders a single zoomable image slide without pinning off-screen pages in
/// memory, so Flutter's [ImageCache] can evict downsampled bitmaps as the
/// user swipes through large photo folders.
class _ZoomableImageSlideState extends ConsumerState<_ZoomableImageSlide> {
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
  Offset _doubleTapPosition = Offset.zero;

  @override
  void initState() {
    super.initState();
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
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel();
    }
    _transformController.dispose();
    super.dispose();
  }

  /// Probes only the image header to enforce pixel limits before decoding, then
  /// either marks the slide ready (with a bounded decode target) or blocks it.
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
      await _deleteCachedFileQuietly(file);
      return;
    }

    setState(() {
      _file = file;
      _pixelSize = size;
      _blocked = null;
      _errorKey = null;
      _loading = false;
    });
    widget.onFileReady(file);
  }

  Future<void> _deleteCachedFileQuietly(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup; oversized files never reach the image decoder.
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
      // Reuse an in-flight adjacent preload first so fast swipes never start a
      // duplicate download of the same cache file.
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

      final file = await ref.read(previewRepositoryProvider).downloadToTempFile(
            server: widget.server,
            storageId: widget.storageId,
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
                  style: const TextStyle(color: Color(0xB8FFFFFF), fontSize: 12),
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
