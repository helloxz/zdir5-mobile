import 'dart:io';
import 'dart:ui' as ui;

/// Safety limits and header-only probing for the native image viewer.
///
/// Mirrors Zdir5's server-side thumbnail guard (`MaxThumbnailSourceBytes`,
/// `MaxThumbnailPixels`, `MaxThumbnailDimension`) so oversized images are
/// rejected before download or full-resolution bitmap decoding.
abstract final class ImagePreviewLimits {
  /// Maximum source file size eligible for in-app image preview (20 MiB).
  static const int maxSourceBytes = 20 * 1024 * 1024;

  /// Maximum decoded pixel count eligible for in-app preview (32 MP).
  static const int maxPixels = 32000000;

  /// Maximum width or height in pixels eligible for in-app preview.
  static const int maxDimension = 12000;

  /// Longest side of the in-memory bitmap produced for preview (4K).
  ///
  /// Larger images are decoded at this reduced size so a single slide never
  /// allocates a full-resolution bitmap in memory.
  static const int maxDecodeDimension = 4096;

  /// Whether a known source file size exceeds [maxSourceBytes].
  ///
  /// Non-positive sizes indicate unknown metadata and pass this check; the
  /// download-time byte cap still guards against oversized payloads.
  static bool exceedsSourceSize(int size) => size > maxSourceBytes;

  /// Whether probed pixel dimensions exceed [maxDimension] or [maxPixels].
  static bool exceedsDimensions(int width, int height) {
    if (width <= 0 || height <= 0) return true;
    if (width > maxDimension || height > maxDimension) return true;
    return width * height > maxPixels;
  }

  /// Reads only the image header through the platform codec to obtain pixel
  /// dimensions without decoding the full bitmap.
  ///
  /// Returns `null` when the file cannot be parsed or its format is not
  /// supported by the platform decoder; callers must not fall back to blind
  /// full-image decoding in that case.
  static Future<ImagePixelSize?> probeDimensions(File file) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      return ImagePixelSize(
        width: descriptor.width,
        height: descriptor.height,
      );
    } catch (_) {
      return null;
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  /// Computes `cacheWidth`/`cacheHeight` for `Image.file` so the decoded
  /// bitmap's longest side stays within [maxDecodeDimension].
  ///
  /// Supplying only one dimension preserves the original aspect ratio. Both
  /// values are `null` when no downsampling is needed.
  static ({int? cacheWidth, int? cacheHeight}) decodeTarget(
    int width,
    int height,
  ) {
    if (width <= 0 || height <= 0) {
      return (cacheWidth: null, cacheHeight: null);
    }
    if (width <= maxDecodeDimension && height <= maxDecodeDimension) {
      return (cacheWidth: null, cacheHeight: null);
    }
    if (width >= height) {
      return (cacheWidth: maxDecodeDimension, cacheHeight: null);
    }
    return (cacheWidth: null, cacheHeight: maxDecodeDimension);
  }
}

/// Pixel dimensions probed from an image file header.
class ImagePixelSize {
  const ImagePixelSize({required this.width, required this.height});

  final int width;
  final int height;
}

/// Why an image entry was rejected from in-app preview.
sealed class ImagePreviewBlockReason {
  const ImagePreviewBlockReason();
}

/// The source file exceeds [ImagePreviewLimits.maxSourceBytes].
final class ImageSourceTooLarge extends ImagePreviewBlockReason {
  const ImageSourceTooLarge();
}

/// Probed pixel dimensions exceed the preview pixel budget.
final class ImageDimensionsTooLarge extends ImagePreviewBlockReason {
  const ImageDimensionsTooLarge({required this.width, required this.height});

  final int width;
  final int height;
}
