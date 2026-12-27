/// Thrown by preview download repositories when the streamed payload exceeds
/// the caller-supplied byte cap, preventing oversized files from being cached.
class PreviewDownloadTooLargeException implements Exception {
  const PreviewDownloadTooLargeException(this.maxBytes);

  /// Maximum number of bytes the caller allowed to be downloaded.
  final int maxBytes;

  @override
  String toString() =>
      'PreviewDownloadTooLargeException(maxBytes: $maxBytes)';
}
