import 'package:flutter/widgets.dart';

/// Translates Zdir5 backend i18n message keys (`msg` in `/api/v1/*` envelopes)
/// into localized Chinese or English user-facing error messages.
abstract final class BackendErrorMapper {
  static const Map<String, String> _zhMessages = {
    'common.internal_error': '服务器内部错误，请稍后重试。',
    'http.unsupported_media_type': '不支持的请求数据格式。',
    'http.invalid_json': '请求格式无效。',
    'http.request_too_large': '请求体积过大。',
    'http.not_found': '请求的接口或资源不存在。',
    'http.method_not_allowed': '请求方法不被允许。',
    'system.not_initialized': '该 Zdir5 实例尚未初始化，请先在网页端完成管理员初始化。',
    'auth.unauthenticated': '登录状态已失效，请重新登录。',
    'auth.csrf_failed': '安全校验（CSRF）失败，请重试或重新登录。',
    'auth.invalid_credentials': '用户名或密码错误。',
    'auth.captcha_invalid': '图形验证码错误或已过期，请重新输入。',
    'auth.rate_limited': '操作过于频繁或失败次数过多，请稍后再试。',
    'auth.scope_forbidden': '当前账号没有执行该操作的权限。',
    'auth.resource_forbidden': '无权访问目标存储或路径。',
    'auth.current_password_incorrect': '当前密码不正确。',
    'auth.totp_invalid': '二步验证码或恢复码无效，请检查后重试。',
    'auth.totp_challenge_invalid': '二步验证会话已过期，请返回重新登录。',
    'auth.totp_unavailable': '当前服务器未开启或不支持二步验证。',
    'validation.credentials_required': '请输入用户名和密码。',
    'validation.credentials_format': '用户名或密码格式不符合要求。',
    'validation.captcha_required': '请输入图形验证码。',
    'validation.totp_code_required': '请输入二步验证码或恢复码。',
    'validation.totp_code_format': '请输入 6 位动态码或有效的恢复码。',
    'validation.totp_challenge_required': '验证会话参数缺失，请重新登录。',
    'entitlement.pro_required': '该功能需要服务器具备有效的 Zdir Pro 授权。',
    'user.disabled': '该账号已被管理员禁用。',
    'user.home_unavailable': '你的专属目录当前不可用，请联系管理员检查。',
    'user.webdav_password_required': '开启 WebDAV 时必须设置独立的 WebDAV 密码。',
    'share.not_found': '分享不存在或已被删除。',
    'share.expired': '该分享链接已过期。',
    'share.target_invalid': '分享的目标文件或目录已不存在。',
    'share.storage_unsupported': '当前存储类型不支持创建分享（仅支持本地存储与 S3）。',
    'share.password_required': '请输入访问密码以查看此分享。',
    'share.password_invalid': '分享访问密码不正确。',
    'trash.not_found': '回收站记录不存在或已处理。',
    'trash.disk_missing': '磁盘上的回收站文件已不存在，已清理失效记录。',
    'trash.restore_conflict': '目标路径已存在同名文件或目录，请改名后还原。',
    'trash.storage_unavailable': '所属本地存储当前不可用，无法操作该回收站条目。',
    'validation.password_length': '密码长度需为 8–128 个字符。',
    'validation.webdav_password': 'WebDAV 密码需为 8–128 个有效字符且不能包含控制字符。',
    'validation.share_name': '分享备注不能超过 120 个字符。',
    'validation.share_description': '分享描述不能超过 5000 个字符。',
    'validation.share_password': '分享密码不能超过 64 个字符。',
    'validation.share_expires_at': '有效期格式无效或已过期。',
    'files.not_found': '文件或目录不存在。',
    'files.too_large': '文件大小超过服务器限制。',
    'files.already_exists': '目标位置已存在同名文件或目录。',
    'files.permission_denied': '没有操作该文件或目录的权限。',
    'files.search_unsupported': '当前存储不支持在线搜索。',
    'files.invalid_path': '文件路径无效。',
    'files.conflict': '目标位置已存在冲突文件或目录。',
    'files.copy_unsupported': '当前存储不支持服务端复制。',
    'files.operation_unsupported': '当前存储不支持该操作。',
    'files.recursive_required': '删除目录需要确认递归删除。',
    'files.invalid_move': '无法移动到自身或子目录中。',
    'files.archive_invalid': '压缩包损坏或格式无效。',
    'files.archive_unsupported': '暂不支持解压该压缩包格式。',
    'files.archive_encrypted': '暂不支持解压带密码的加密压缩包。',
    'files.archive_too_large': '归档体积或条目数量超过服务端安全限额。',
    'files.archive_busy': '当前已有归档任务正在执行，请稍后再试。',
    'files.archive_in_progress': '归档任务正在处理中。',
    'files.archive_task_not_found': '归档任务不存在或已过期。',
    'files.preview_too_large': '文件超过 100 KiB 在线预览上限。',
    'files.preview_unsupported': '该文件不支持在线预览。',
    'files.edit_conflict': '文件已被其他端修改，保存发生冲突。',
    'files.edit_too_large': '文本内容超过 100 KiB 保存上限。',
    'files.edit_unsupported': '该文件不是受支持的 UTF-8 文本，无法在线编辑。',
    'files.edit_precondition_required': '缺少版本校验信息（ETag），请重新打开文件后保存。',
    'upload.session_not_found': '分片上传会话不存在或已失效，请重新发起上传。',
    'upload.session_expired': '上传会话已过期，请重新上传。',
    'upload.session_cancelled': '上传会话已被取消。',
    'upload.session_completed': '该上传会话已完成。',
    'upload.incomplete': '文件分片尚未全部上传完成，请重试。',
    'files.direct_upload_failed': '对象存储直传失败，请检查存储配置与网络连接。',
    'files.download_too_large': '文件体积超过服务端下载限制。',
    'validation.public_unpublish_required': '移动已公开目录需要确认取消公开状态。',
    'validation.filename_invalid': '文件名包含非法字符或格式不正确。',
    'validation.archive_name': '压缩包名称格式无效。',
    'validation.search_query': '请输入有效的搜索关键词。',
    'storage.not_found': '目标存储不存在或已移除。',
    'storage.unavailable': '当前存储暂时不可用，请稍后重试。',
    'storage.115_reauth_required': '115 网盘授权已失效，请在网页端重新扫码授权。',
    'storage.remote_rate_limited': '远端存储请求过于频繁，请稍后再试。',
    'storage.remote_upstream_error': '远端存储接口返回异常，请稍后重试。',
    'ui.errors.network': '网络连接失败，请检查网络或服务器地址。',
    'ui.errors.timeout': '连接服务器超时，请检查地址与网络状态。',
    'ui.errors.tls': 'HTTPS 证书校验失败，请确认服务器证书有效。',
    'ui.errors.invalid_response': '服务器返回了无效响应，请确认这是 Zdir5 服务地址。',
    'ui.errors.unknown': '发生未知错误，请稍后重试。',
  };

  static const Map<String, String> _enMessages = {
    'common.internal_error': 'Internal server error. Please try again later.',
    'http.unsupported_media_type': 'Unsupported request content type.',
    'http.invalid_json': 'Invalid request format.',
    'http.request_too_large': 'Request payload is too large.',
    'http.not_found': 'The requested endpoint or resource was not found.',
    'http.method_not_allowed': 'Request method is not allowed.',
    'system.not_initialized': 'This Zdir5 server is not initialized yet. Please complete admin setup on the web UI first.',
    'auth.unauthenticated': 'Your session has expired. Please sign in again.',
    'auth.csrf_failed': 'Security check (CSRF) failed. Please retry or sign in again.',
    'auth.invalid_credentials': 'Invalid username or password.',
    'auth.captcha_invalid': 'Verification code is invalid or expired. Please try again.',
    'auth.rate_limited': 'Too many attempts. Please wait and try again later.',
    'auth.scope_forbidden': 'Your account does not have permission for this action.',
    'auth.resource_forbidden': 'Access to the requested storage or path is forbidden.',
    'auth.current_password_incorrect': 'Current password is incorrect.',
    'auth.totp_invalid': 'Invalid 2FA code or recovery code.',
    'auth.totp_challenge_invalid': 'Two-factor verification challenge expired. Please sign in again.',
    'auth.totp_unavailable': 'Two-factor authentication is unavailable on this server.',
    'validation.credentials_required': 'Username and password are required.',
    'validation.credentials_format': 'Username or password format is invalid.',
    'validation.captcha_required': 'Please enter the verification code.',
    'validation.totp_code_required': 'Please enter your verification or recovery code.',
    'validation.totp_code_format': 'Please enter a valid 6-digit code or recovery code.',
    'validation.totp_challenge_required': 'Missing verification session. Please sign in again.',
    'entitlement.pro_required': 'This feature requires an active Zdir Pro license on the server.',
    'user.disabled': 'This account has been disabled by an administrator.',
    'user.home_unavailable': 'Your home directory is currently unavailable. Please contact an administrator.',
    'user.webdav_password_required': 'A dedicated WebDAV password is required when WebDAV is enabled.',
    'share.not_found': 'Share not found or has been deleted.',
    'share.expired': 'This share link has expired.',
    'share.target_invalid': 'The shared file or folder no longer exists.',
    'share.storage_unsupported': 'This storage type does not support sharing (local and S3 only).',
    'share.password_required': 'Enter the password to access this share.',
    'share.password_invalid': 'Incorrect share access password.',
    'trash.not_found': 'Trash item not found or already processed.',
    'trash.disk_missing': 'The file on disk is already missing; the stale record was removed.',
    'trash.restore_conflict': 'An item already exists at the destination path; restore with a new name instead.',
    'trash.storage_unavailable': 'The local storage is currently unavailable.',
    'validation.password_length': 'Password must be between 8 and 128 characters.',
    'validation.webdav_password': 'WebDAV password must be between 8 and 128 valid characters.',
    'validation.share_name': 'Share remark must be 120 characters or fewer.',
    'validation.share_description': 'Share description must be 5000 characters or fewer.',
    'validation.share_password': 'Share password must be 64 characters or fewer.',
    'validation.share_expires_at': 'Expiration date is invalid or already in the past.',
    'files.not_found': 'The file or directory was not found.',
    'files.too_large': 'File exceeds the server upload limit.',
    'files.already_exists': 'A file or folder with the same name already exists.',
    'files.permission_denied': 'Permission denied for this file or directory.',
    'files.search_unsupported': 'Search is not supported on this storage.',
    'files.invalid_path': 'Invalid file path.',
    'files.conflict': 'A conflicting file or folder already exists at the destination.',
    'files.copy_unsupported': 'Server-side copy is not supported on this storage.',
    'files.operation_unsupported': 'This operation is not supported on the current storage.',
    'files.recursive_required': 'Recursive confirmation is required to delete directories.',
    'files.invalid_move': 'Cannot move a folder into itself or one of its subdirectories.',
    'files.archive_invalid': 'Archive file is invalid or corrupted.',
    'files.archive_unsupported': 'This archive format is not supported for extraction.',
    'files.archive_encrypted': 'Password-protected archives are not supported.',
    'files.archive_too_large': 'Archive exceeds server size or entry count limits.',
    'files.archive_busy': 'Another archive task is already running. Please wait.',
    'files.archive_in_progress': 'Archive task is still running.',
    'files.archive_task_not_found': 'Archive task not found or expired.',
    'files.preview_too_large': 'File exceeds the 100 KiB inline preview limit.',
    'files.preview_unsupported': 'Online preview is not supported for this file.',
    'files.edit_conflict': 'File was modified elsewhere since you opened it.',
    'files.edit_too_large': 'Text content exceeds the 100 KiB edit limit.',
    'files.edit_unsupported': 'This file is not an editable UTF-8 text file.',
    'files.edit_precondition_required': 'Missing ETag precondition. Please reload and save again.',
    'upload.session_not_found': 'Upload session was not found or has expired. Please retry.',
    'upload.session_expired': 'Upload session has expired. Please retry.',
    'upload.session_cancelled': 'Upload session was cancelled.',
    'upload.session_completed': 'Upload session has already completed.',
    'upload.incomplete': 'Some file chunks are missing. Please retry the upload.',
    'files.direct_upload_failed': 'Direct upload to object storage failed. Please check your connection and storage settings.',
    'files.download_too_large': 'File exceeds the server download size limit.',
    'validation.public_unpublish_required': 'Confirmation required to unpublish directory before moving.',
    'validation.filename_invalid': 'Filename is invalid or contains unsupported characters.',
    'validation.archive_name': 'Invalid archive filename.',
    'validation.search_query': 'Please enter a valid search keyword.',
    'storage.not_found': 'Storage not found or has been removed.',
    'storage.unavailable': 'Storage is temporarily unavailable.',
    'storage.115_reauth_required': '115 storage authorization expired. Please re-authorize on the web UI.',
    'storage.remote_rate_limited': 'Remote storage rate limit reached. Please retry later.',
    'storage.remote_upstream_error': 'Remote storage returned an upstream error.',
    'ui.errors.network': 'Network connection failed. Please check your network and server URL.',
    'ui.errors.timeout': 'Connection timed out. Please verify the server is reachable.',
    'ui.errors.tls': 'HTTPS certificate verification failed. Please ensure the server uses a valid certificate.',
    'ui.errors.invalid_response': 'Invalid response from server. Please confirm this is a Zdir5 instance.',
    'ui.errors.unknown': 'Something went wrong. Please try again.',
  };

  /// Translates [key] according to [locale], optionally appending a retry wait
  /// duration when the server returned a `429 Retry-After` header.
  static String translate(
    String key,
    Locale locale, {
    int? retryAfterSeconds,
  }) {
    final isZh = locale.languageCode.toLowerCase().startsWith('zh');
    final table = isZh ? _zhMessages : _enMessages;
    final base = table[key] ?? table['ui.errors.unknown']!;

    if (key == 'auth.rate_limited' &&
        retryAfterSeconds != null &&
        retryAfterSeconds > 0) {
      final durationText = _formatDuration(retryAfterSeconds, isZh);
      return isZh
          ? '尝试次数过多，请在 $durationText 后重试。'
          : 'Too many attempts. Please try again in $durationText.';
    }

    return base;
  }

  static String _formatDuration(int seconds, bool isZh) {
    if (seconds >= 3600) {
      final hours = (seconds / 3600).ceil();
      return isZh ? '$hours 小时' : '$hours hour${hours > 1 ? 's' : ''}';
    }
    if (seconds >= 60) {
      final mins = (seconds / 60).ceil();
      return isZh ? '$mins 分钟' : '$mins minute${mins > 1 ? 's' : ''}';
    }
    return isZh ? '$seconds 秒' : '$seconds second${seconds > 1 ? 's' : ''}';
  }
}
