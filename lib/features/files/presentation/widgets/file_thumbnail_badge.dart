import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/providers/app_providers.dart';
import '../../../../core/theme/cloud_air_tokens.dart';
import '../../../../core/theme/file_type_style.dart';
import '../../../../shared/models/file_models.dart';

/// Displays either a semantic Zdir5 file-type icon badge or a lazily loaded,
/// disk-cached image thumbnail downsampled to display dimensions.
///
/// When [fillContainer] is `true` (used by grid preview canvases), loaded image
/// thumbnails expand to fill the available bounds with [BoxFit.cover], while
/// folders and non-image entries render a centered icon badge on a soft canvas.
class FileThumbnailBadge extends ConsumerStatefulWidget {
  const FileThumbnailBadge({
    super.key,
    required this.entry,
    required this.server,
    required this.storageId,
    this.size = 42,
    this.iconSize = 20,
    this.radius = 14,
    this.loadThumbnail = false,
    this.fillContainer = false,
    this.thumbnailSize = ThumbnailSize.large,
  });

  final FileEntry entry;
  final Server? server;
  final int? storageId;
  final double size;
  final double iconSize;
  final double radius;

  /// Set `true` in grid or detail views to fetch image thumbnails on demand.
  final bool loadThumbnail;

  /// Set `true` to fill the parent preview container instead of a fixed square.
  final bool fillContainer;

  /// Server thumbnail size tier requested when [loadThumbnail] is `true`.
  ///
  /// Defaults to [ThumbnailSize.large] (`384×384`) so grid cards remain sharp
  /// on high-DPI displays and detail views reuse the same cached asset.
  final ThumbnailSize thumbnailSize;

  @override
  ConsumerState<FileThumbnailBadge> createState() => _FileThumbnailBadgeState();
}

class _FileThumbnailBadgeState extends ConsumerState<FileThumbnailBadge> {
  Uint8List? _bytes;
  String? _loadedKey;

  @override
  void initState() {
    super.initState();
    _syncThumbnail();
  }

  @override
  void didUpdateWidget(covariant FileThumbnailBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loadThumbnail != widget.loadThumbnail ||
        oldWidget.thumbnailSize != widget.thumbnailSize ||
        oldWidget.server?.id != widget.server?.id ||
        oldWidget.storageId != widget.storageId ||
        oldWidget.entry.path != widget.entry.path ||
        oldWidget.entry.size != widget.entry.size ||
        oldWidget.entry.modifiedAtRaw != widget.entry.modifiedAtRaw) {
      _syncThumbnail();
    }
  }

  void _syncThumbnail() {
    final server = widget.server;
    final storageId = widget.storageId;
    if (!widget.loadThumbnail ||
        !widget.entry.supportsThumbnail ||
        server == null ||
        storageId == null) {
      _bytes = null;
      _loadedKey = null;
      return;
    }

    final cache = ref.read(thumbnailCacheServiceProvider);
    final key =
        '${server.id}|$storageId|${widget.entry.path}|${widget.entry.size}|${widget.entry.modifiedAtRaw}|${widget.thumbnailSize.pixels}';
    if (_loadedKey == key) return;
    _loadedKey = key;

    final memHit = cache.peekMemory(
      serverId: server.id,
      storageId: storageId,
      entry: widget.entry,
      thumbnailSize: widget.thumbnailSize,
    );
    if (memHit != null) {
      _bytes = memHit;
      return;
    }

    _bytes = null;
    cache
        .getOrFetch(
          server: server,
          storageId: storageId,
          entry: widget.entry,
          thumbnailSize: widget.thumbnailSize,
        )
        .then((fetched) {
      if (!mounted || _loadedKey != key) return;
      if (fetched != null) {
        setState(() => _bytes = fetched);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final style = FileTypeStyleResolver.resolve(
      fileName: widget.entry.name,
      isDir: widget.entry.isDir,
      brightness: brightness,
    );

    final bytes = _bytes;
    if (widget.fillContainer) {
      final tokens = context.cloudAir;
      final isDark = brightness == Brightness.dark;
      final canvasColor =
          tokens.surfaceVariant.withValues(alpha: isDark ? 0.52 : 0.45);

      return LayoutBuilder(
        builder: (context, constraints) {
          if (bytes != null) {
            final dpr = MediaQuery.devicePixelRatioOf(context);
            final displayW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : widget.size;
            final targetPx =
                (displayW * dpr).round().clamp(128, widget.thumbnailSize.pixels);
            return ColoredBox(
              color: canvasColor,
              child: Image.memory(
                bytes,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                cacheWidth: targetPx,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _CenteredPreviewIcon(
                  canvasColor: canvasColor,
                  style: style,
                  size: widget.size,
                  iconSize: widget.iconSize,
                  radius: widget.radius,
                ),
              ),
            );
          }

          return _CenteredPreviewIcon(
            canvasColor: canvasColor,
            style: style,
            size: widget.size,
            iconSize: widget.iconSize,
            radius: widget.radius,
          );
        },
      );
    }

    if (bytes != null) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final maxDecodePx =
          widget.thumbnailSize.pixels < 256 ? widget.thumbnailSize.pixels : 256;
      final targetPx = (widget.size * dpr).round().clamp(64, maxDecodePx);
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Image.memory(
            bytes,
            fit: BoxFit.cover,
            cacheWidth: targetPx,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _IconBadge(
              style: style,
              size: widget.size,
              iconSize: widget.iconSize,
              radius: widget.radius,
            ),
          ),
        ),
      );
    }

    return _IconBadge(
      style: style,
      size: widget.size,
      iconSize: widget.iconSize,
      radius: widget.radius,
    );
  }
}

class _CenteredPreviewIcon extends StatelessWidget {
  const _CenteredPreviewIcon({
    required this.canvasColor,
    required this.style,
    required this.size,
    required this.iconSize,
    required this.radius,
  });

  final Color canvasColor;
  final FileTypeStyle style;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: canvasColor,
      alignment: Alignment.center,
      child: _IconBadge(
        style: style,
        size: size,
        iconSize: iconSize,
        radius: radius,
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({
    required this.style,
    required this.size,
    required this.iconSize,
    required this.radius,
  });

  final FileTypeStyle style;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Icon(
        style.icon,
        size: iconSize,
        color: style.foreground,
      ),
    );
  }
}
