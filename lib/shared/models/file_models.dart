/// Supported server-side sorting fields for `GET /storages/{id}/entries`.
enum FileSortField {
  name('name'),
  size('size'),
  modified('modified');

  const FileSortField(this.wireValue);

  final String wireValue;

  static FileSortField fromStorage(String? raw) {
    return switch (raw) {
      'name' => FileSortField.name,
      'size' => FileSortField.size,
      _ => FileSortField.modified,
    };
  }
}

/// Supported server-side sort directions.
enum SortOrder {
  asc('asc'),
  desc('desc');

  const SortOrder(this.wireValue);

  final String wireValue;

  SortOrder get toggled => this == asc ? desc : asc;

  static SortOrder fromStorage(String? raw) =>
      raw == 'asc' ? SortOrder.asc : SortOrder.desc;
}

/// Supported square thumbnail size tiers exposed by Zdir5's `/thumbnail` API.
///
/// Mirrors the server-side whitelist (`128`, `256`, `384`). Sending a larger
/// tier remains backwards-compatible with older Zdir5 servers, which ignore
/// unknown query parameters and return the default `128` thumbnail.
enum ThumbnailSize {
  /// Compact 128×128 thumbnail (server default when `size` is omitted).
  small(128),

  /// Medium 256×256 thumbnail suitable for compact detail badges.
  medium(256),

  /// Large 384×384 thumbnail suitable for full-bleed grid preview cards.
  large(384);

  const ThumbnailSize(this.pixels);

  /// Square edge length in pixels sent as the `size` query parameter.
  final int pixels;
}

/// File or directory entry returned by Zdir5 listing and search APIs.
class FileEntry {
  const FileEntry({
    required this.name,
    required this.path,
    required this.isDir,
    required this.size,
    required this.modifiedAt,
    required this.modifiedAtRaw,
  });

  final String name;
  final String path;
  final bool isDir;
  final int size;
  final DateTime modifiedAt;

  /// Exact timestamp string from the server, used as thumbnail cache version key.
  final String modifiedAtRaw;

  static const Set<String> _thumbnailExtensions = {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'bmp',
    'avif',
    'heic',
  };

  static const List<String> _extractableArchiveSuffixes = [
    '.tar.gz',
    '.tar.bz2',
    '.tgz',
    '.tbz2',
    '.zip',
    '.tar',
  ];

  static const List<String> _archiveSuffixes = [
    '.tar.gz',
    '.tar.bz2',
    '.tar.xz',
    '.tgz',
    '.tbz2',
    '.txz',
    '.zip',
    '.rar',
    '.7z',
    '.tar',
    '.gz',
    '.bz2',
    '.xz',
  ];

  /// Lowercase file extension without leading dot, or empty string.
  String get extension {
    if (isDir) return '';
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  /// Whether Zdir5 can generate a grid thumbnail for this entry.
  bool get supportsThumbnail =>
      !isDir && _thumbnailExtensions.contains(extension);

  /// Whether this file matches an archive format supported by Zdir5 extract.
  bool get isExtractableArchive {
    if (isDir) return false;
    final lower = name.toLowerCase();
    for (final suffix in _extractableArchiveSuffixes) {
      if (lower.endsWith(suffix) && lower.length > suffix.length) {
        return true;
      }
    }
    return false;
  }

  /// Whether this file is already a compressed archive and should not offer
  /// single-item re-compression.
  bool get isArchive {
    if (isDir) return false;
    final lower = name.toLowerCase();
    for (final suffix in _archiveSuffixes) {
      if (lower.endsWith(suffix) && lower.length > suffix.length) {
        return true;
      }
    }
    return false;
  }

  /// Relative parent directory path, or empty string for root entries.
  String get parentPath {
    final normalized = path.startsWith('/') ? path.substring(1) : path;
    final slash = normalized.lastIndexOf('/');
    if (slash <= 0) return '';
    return normalized.substring(0, slash);
  }

  factory FileEntry.fromJson(Map<String, dynamic> json) {
    final rawTime = json['modified_at'] as String? ?? '';
    return FileEntry(
      name: json['name'] as String? ?? '',
      path: json['path'] as String? ?? '',
      isDir: json['is_dir'] == true,
      size: (json['size'] as num?)?.toInt() ?? 0,
      modifiedAt: DateTime.tryParse(rawTime)?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      modifiedAtRaw: rawTime,
    );
  }
}

/// Paginated directory listing payload from `GET /storages/{id}/entries`.
class FileEntryList {
  const FileEntryList({
    required this.entries,
    required this.total,
    this.nextCursor,
  });

  final List<FileEntry> entries;
  final int total;
  final String? nextCursor;

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  factory FileEntryList.fromJson(Map<String, dynamic> json) {
    final rawEntries = json['entries'] as List<dynamic>? ?? const [];
    final cursorRaw = json['next_cursor'] as String?;
    return FileEntryList(
      entries: rawEntries
          .whereType<Map<String, dynamic>>()
          .map(FileEntry.fromJson)
          .toList(growable: false),
      total: (json['total'] as num?)?.toInt() ?? rawEntries.length,
      nextCursor: (cursorRaw != null && cursorRaw.isNotEmpty) ? cursorRaw : null,
    );
  }
}

/// Recursive search payload from `GET /storages/{id}/search`.
class FileSearchResult {
  const FileSearchResult({
    required this.entries,
    required this.truncated,
    required this.incomplete,
  });

  final List<FileEntry> entries;
  final bool truncated;
  final bool incomplete;

  factory FileSearchResult.fromJson(Map<String, dynamic> json) {
    final rawEntries = json['entries'] as List<dynamic>? ?? const [];
    return FileSearchResult(
      entries: rawEntries
          .whereType<Map<String, dynamic>>()
          .map(FileEntry.fromJson)
          .toList(growable: false),
      truncated: json['truncated'] == true,
      incomplete: json['incomplete'] == true,
    );
  }
}

/// Administrator-only publication and share count indicator for an entry path.
class EntryStatusBadge {
  const EntryStatusBadge({
    this.isPublic = false,
    this.publicHasPassword = false,
    this.shareCount = 0,
  });

  final bool isPublic;
  final bool publicHasPassword;
  final int shareCount;

  bool get hasStatus => isPublic || shareCount > 0;

  EntryStatusBadge copyWith({
    bool? isPublic,
    bool? publicHasPassword,
    int? shareCount,
  }) {
    return EntryStatusBadge(
      isPublic: isPublic ?? this.isPublic,
      publicHasPassword: publicHasPassword ?? this.publicHasPassword,
      shareCount: shareCount ?? this.shareCount,
    );
  }
}
