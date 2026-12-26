import 'file_models.dart';

/// Text preview payload returned by `GET /api/v1/storages/{storageID}/text`.
class TextPreviewPayload {
  const TextPreviewPayload({
    required this.content,
    required this.etag,
  });

  final String content;

  /// Quoted SHA-256 content ETag required for optimistic concurrency on save.
  final String etag;
}

/// Save outcome returned by `PUT /api/v1/storages/{storageID}/text`.
class TextSaveResult {
  const TextSaveResult({
    required this.entry,
    required this.etag,
  });

  final FileEntry entry;
  final String etag;
}

/// Resolved media source for native video/audio playback.
class ResolvedMediaSource {
  const ResolvedMediaSource({
    required this.url,
    this.headers = const {},
  });

  final String url;
  final Map<String, String> headers;
}
