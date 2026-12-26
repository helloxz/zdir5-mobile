/// Lifecycle status reported for an administrator share record.
enum ShareStatus {
  active('active'),
  expired('expired'),
  targetMissing('target_missing');

  const ShareStatus(this.wireValue);

  final String wireValue;

  static ShareStatus fromRaw(String? raw) {
    return switch (raw) {
      'expired' => ShareStatus.expired,
      'target_missing' => ShareStatus.targetMissing,
      _ => ShareStatus.active,
    };
  }
}

/// Server-side status filter accepted by `GET /api/v1/shares`.
enum ShareStatusFilter {
  all('all'),
  unexpired('unexpired'),
  expired('expired');

  const ShareStatusFilter(this.wireValue);

  final String wireValue;
}

/// Share record returned by `/api/v1/shares`.
class ShareItem {
  const ShareItem({
    required this.id,
    required this.token,
    required this.url,
    required this.storageId,
    required this.storageName,
    required this.targetPath,
    required this.targetName,
    required this.isDir,
    required this.name,
    required this.description,
    required this.hasPassword,
    required this.password,
    required this.expiresAt,
    required this.status,
    required this.valid,
    required this.creatorRole,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String token;
  final String url;
  final int storageId;
  final String storageName;
  final String targetPath;
  final String targetName;
  final bool isDir;
  final String name;
  final String description;
  final bool hasPassword;
  final String password;
  final DateTime? expiresAt;
  final ShareStatus status;
  final bool valid;
  final String creatorRole;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Resolves the share link into a complete clickable URL against [serverBaseUrl].
  String fullUrl(String serverBaseUrl) {
    final trimmedUrl = url.trim();
    if (trimmedUrl.startsWith('http://') || trimmedUrl.startsWith('https://')) {
      return trimmedUrl;
    }
    var base = serverBaseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final path = trimmedUrl.isNotEmpty
        ? (trimmedUrl.startsWith('/') ? trimmedUrl : '/$trimmedUrl')
        : '/s/${Uri.encodeComponent(token)}';
    return '$base$path';
  }

  /// Display title prioritizing user-supplied remark, falling back to target name.
  String get displayTitle => name.trim().isNotEmpty ? name.trim() : targetName;

  factory ShareItem.fromJson(Map<String, dynamic> json) {
    final expiresRaw = json['expires_at'] as String?;
    return ShareItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      token: json['token'] as String? ?? '',
      url: json['url'] as String? ?? '',
      storageId: (json['storage_id'] as num?)?.toInt() ?? 0,
      storageName: json['storage_name'] as String? ?? '',
      targetPath: json['target_path'] as String? ?? '',
      targetName: json['target_name'] as String? ?? '',
      isDir: json['is_dir'] == true,
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      hasPassword: json['has_password'] == true,
      password: json['password'] as String? ?? '',
      expiresAt: expiresRaw != null ? DateTime.tryParse(expiresRaw) : null,
      status: ShareStatus.fromRaw(json['status'] as String?),
      valid: json['valid'] == true,
      creatorRole: json['creator_role'] as String? ?? 'admin',
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// Paginated response envelope from `GET /api/v1/shares`.
class ShareListResult {
  const ShareListResult({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
    required this.allTotal,
    required this.expiredTotal,
  });

  final List<ShareItem> items;
  final int total;
  final int page;
  final int pageSize;
  final int allTotal;
  final int expiredTotal;

  bool get hasMore => page * pageSize < total;

  factory ShareListResult.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return ShareListResult(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(ShareItem.fromJson)
          .toList(growable: false),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      pageSize: (json['page_size'] as num?)?.toInt() ?? 30,
      allTotal: (json['all_total'] as num?)?.toInt() ?? 0,
      expiredTotal: (json['expired_total'] as num?)?.toInt() ?? 0,
    );
  }
}
