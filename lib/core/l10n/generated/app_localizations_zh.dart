// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Zdir5';

  @override
  String get navFiles => '文件';

  @override
  String get navTransfers => '传输';

  @override
  String get navShares => '分享';

  @override
  String get navTrash => '回收站';

  @override
  String get navSettings => '设置';

  @override
  String get navAccount => '账号';

  @override
  String get roleAdmin => '管理员';

  @override
  String get roleUser => '普通用户';

  @override
  String get loginTitle => '登录 Zdir5';

  @override
  String get loginSubtitle => '连接到你的私有 Zdir5 文件服务';

  @override
  String get serverSectionTitle => 'Zdir5 服务器';

  @override
  String get serverSelectPrompt => '添加或选择一个 Zdir5 服务器';

  @override
  String get serverManageAction => '管理';

  @override
  String get serverAddTitle => '添加服务器';

  @override
  String get serverEditTitle => '编辑服务器';

  @override
  String get serverNameLabel => '显示名称';

  @override
  String get serverNameHint => '例如：家里 NAS';

  @override
  String get serverUrlLabel => '服务器地址';

  @override
  String get serverUrlHint =>
      'https://files.example.com 或 http://192.168.1.10:8060';

  @override
  String get serverUrlHelper => '支持公网 HTTPS 与局域网 HTTP 地址';

  @override
  String get serverTestConnection => '测试连接';

  @override
  String get serverTesting => '正在测试...';

  @override
  String get serverTestSuccess => '服务器连接正常，已完成初始化';

  @override
  String get serverTestNotInitialized => '服务器可连通，但尚未在网页端完成管理员初始化';

  @override
  String get serverEmptyTitle => '还没有配置服务器';

  @override
  String get serverEmptySubtitle => '先添加你的 Zdir5 服务器地址即可开始使用';

  @override
  String get serverDeleteTitle => '移除服务器';

  @override
  String serverDeleteConfirm(String name) {
    return '确定移除「$name」并清除本机保存的登录会话吗？';
  }

  @override
  String get serverSwitchTitle => '切换服务器';

  @override
  String get usernameLabel => '用户名';

  @override
  String get usernameHint => '请输入用户名';

  @override
  String get passwordLabel => '密码';

  @override
  String get passwordHint => '请输入密码';

  @override
  String get captchaLabel => '图形验证码';

  @override
  String get captchaHint => '请输入 4 位验证码';

  @override
  String get captchaLoading => '加载中...';

  @override
  String get captchaRefreshTooltip => '点击刷新验证码';

  @override
  String get captchaLoadFailed => '点击重试';

  @override
  String get signInButton => '登录';

  @override
  String get signingIn => '登录中...';

  @override
  String get twoFactorTitle => '二步验证';

  @override
  String get twoFactorSubtitle => '请输入验证器应用中的 6 位动态码，或输入一次性恢复码。';

  @override
  String get twoFactorCodeLabel => '动态码或恢复码';

  @override
  String get twoFactorCodeHint => '123456';

  @override
  String get twoFactorVerifyButton => '验证并登录';

  @override
  String get twoFactorVerifying => '验证中...';

  @override
  String get twoFactorBackToLogin => '返回重新登录';

  @override
  String get validationRequired => '请填写此项';

  @override
  String get validationUrlEmpty => '请输入服务器地址';

  @override
  String get validationUrlInvalid => '请输入有效的服务器地址';

  @override
  String get validationUrlScheme => '仅支持 http:// 或 https:// 协议地址';

  @override
  String get validationSelectServer => '请先添加并选择一个服务器';

  @override
  String get settingsTitle => '设置';

  @override
  String get accountTitle => '个人账号与设置';

  @override
  String get settingsAppearance => '外观与语言';

  @override
  String get settingsTheme => '主题模式';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '亮色模式';

  @override
  String get themeDark => '暗色模式';

  @override
  String get settingsLanguage => '显示语言';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageZh => '简体中文';

  @override
  String get languageEn => 'English';

  @override
  String get settingsServers => '服务器连接';

  @override
  String get settingsPrivacy => '隐私';

  @override
  String get settingsTelemetryTitle => '匿名使用统计';

  @override
  String get settingsTelemetrySubtitle =>
      '启用后会上报应用版本、系统版本与随机安装标识，不包含账号、服务器或文件信息';

  @override
  String get settingsCurrentServer => '当前服务器';

  @override
  String get settingsSwitchServer => '切换';

  @override
  String get settingsAccountSection => '账号';

  @override
  String get settingsWebDavHint => '普通用户个人 WebDAV 配置将在 M6 阶段接入。';

  @override
  String get signOutButton => '退出登录';

  @override
  String get signOutConfirmTitle => '退出登录';

  @override
  String signOutConfirmMessage(String server) {
    return '确定退出「$server」？本机保存的该站点登录凭据将被清除。';
  }

  @override
  String get cancelAction => '取消';

  @override
  String get confirmAction => '确认';

  @override
  String get saveAction => '保存';

  @override
  String get deleteAction => '删除';

  @override
  String get retryAction => '重试';

  @override
  String milestonePlaceholderTitle(String feature) {
    return '$feature — 后续里程碑接入';
  }

  @override
  String milestoneFilesDesc(String username, String role) {
    return '已成功以 $username（$role）身份登录。文件浏览、多存储切换与原生预览将在 M2–M4 接入。';
  }

  @override
  String get milestoneTransfersDesc => '基于 Drift 本地数据库的分片上传与下载队列将在 M5 接入。';

  @override
  String get milestoneSharesDesc => '管理员分享链接创建与管理将在 M6 接入。';

  @override
  String get milestoneTrashDesc => '管理员回收站恢复与清理将在 M6 接入。';

  @override
  String get sessionRestoring => '正在验证会话...';

  @override
  String get sessionExpiredBanner => '登录状态已过期，请重新登录。';

  @override
  String get networkError => '网络连接失败，请检查网络或服务器地址。';

  @override
  String get unknownError => '请求失败，请稍后重试。';

  @override
  String get filesMySpace => '我的空间';

  @override
  String get filesRootLabel => '根目录';

  @override
  String get filesSearchHint => '搜索文件、文件夹或扩展名...';

  @override
  String filesItemCount(int count) {
    return '共 $count 项';
  }

  @override
  String get filesEmptyFolderTitle => '当前目录为空';

  @override
  String get filesEmptyFolderSubtitle => '这里还没有文件或子目录。';

  @override
  String get filesNoStorageTitle => '没有可用的存储空间';

  @override
  String get filesNoStorageSubtitle => '请检查服务器上的存储配置。';

  @override
  String get filesLoadFailed => '加载目录失败';

  @override
  String get filesSortTitle => '排序方式';

  @override
  String get filesSortName => '名称';

  @override
  String get filesSortSize => '大小';

  @override
  String get filesSortModified => '修改时间';

  @override
  String get filesSortAsc => '升序';

  @override
  String get filesSortDesc => '降序';

  @override
  String get filesViewListTooltip => '切换为列表视图';

  @override
  String get filesViewGridTooltip => '切换为网格视图';

  @override
  String get filesUpLevel => '返回上一级';

  @override
  String get filesStatusPublic => '公开';

  @override
  String filesStatusShares(int count) {
    return '$count 分享';
  }

  @override
  String get filesLoadingMore => '正在加载更多...';

  @override
  String get filesSearchTitle => '搜索';

  @override
  String filesSearchSubmitHint(String storage) {
    return '输入关键词在「$storage」中搜索';
  }

  @override
  String get filesSearchHistoryTitle => '最近搜索';

  @override
  String get filesSearchHistoryClear => '清空';

  @override
  String get filesSearchNoResults => '没有找到匹配的文件或目录';

  @override
  String get filesSearchNoResultsSubtitle => '换个关键词试试吧。';

  @override
  String get filesSearchTruncated => '命中结果较多，仅展示前排匹配项，可输入更精确关键词缩小范围。';

  @override
  String get filesSearchIncomplete => '部分目录因服务端扫描限额未完全遍历，结果可能不完整。';

  @override
  String filesSearchInFolder(String path) {
    return '位于 $path';
  }

  @override
  String get filesDetailHeader => '文件详情';

  @override
  String get filesDetailEmptyHint => '点击左侧文件或目录查看详情';

  @override
  String get filesDetailTypeFolder => '文件夹';

  @override
  String get filesDetailTypeFile => '文件';

  @override
  String get filesDetailSize => '大小';

  @override
  String get filesDetailModified => '修改时间';

  @override
  String get filesDetailPath => '路径';

  @override
  String get filesDetailStatus => '状态';

  @override
  String get filesDetailPrivate => '私有';

  @override
  String get filesDetailOpenFolder => '进入目录';

  @override
  String get filesDetailNextMilestoneHint => '原生预览与上传/下载队列将在 M4–M5 阶段接入。';

  @override
  String get filesCreateTitle => '新建';

  @override
  String get filesCreateFolder => '新建文件夹';

  @override
  String get filesCreateFolderSubtitle => '在当前目录下创建子文件夹';

  @override
  String get filesCreateFile => '新建空白文件';

  @override
  String get filesCreateFileSubtitle => '创建空白文本或代码文件';

  @override
  String get filesCreateFolderHint => '文件夹名称';

  @override
  String get filesCreateFileHint => '例如：notes.md';

  @override
  String get filesCreateAction => '创建';

  @override
  String filesCreatedSuccess(String name) {
    return '已创建「$name」';
  }

  @override
  String get filesOperationCreating => '正在创建...';

  @override
  String get filesOperationRenaming => '正在重命名...';

  @override
  String get filesOperationDeleting => '正在删除...';

  @override
  String get filesOperationPasting => '正在粘贴...';

  @override
  String get filesInvalidName => '名称不能包含 / 或 \\，也不能为 . 或 ..';

  @override
  String get filesActionRename => '重命名';

  @override
  String get filesActionCopy => '复制';

  @override
  String get filesActionMove => '移动';

  @override
  String get filesActionDelete => '删除';

  @override
  String get filesActionExtract => '解压到此处';

  @override
  String get filesActionCompress => '压缩为 ZIP';

  @override
  String get filesActionDirectLink => '临时直链';

  @override
  String get filesActionSelect => '多选';

  @override
  String get filesRenameTitle => '重命名';

  @override
  String filesRenamedSuccess(String name) {
    return '已重命名为「$name」';
  }

  @override
  String get filesDeleteTitle => '删除确认';

  @override
  String filesDeleteSingleConfirm(String name) {
    return '确定删除「$name」吗？';
  }

  @override
  String filesDeleteBatchConfirm(int count) {
    return '确定删除选中的 $count 个项目吗？';
  }

  @override
  String get filesDeleteTrashAdminNote => '删除后的项目将移入回收站。';

  @override
  String get filesDeleteTrashUserNote => '删除后如需恢复，请联系管理员从回收站处理。';

  @override
  String get filesDeletePermanentNote => '当前存储不支持回收站，删除后将无法恢复。';

  @override
  String get filesDeleteRecursiveNote => '所选文件夹及其内部全部文件也会一并删除。';

  @override
  String get filesDeletedSuccess => '删除成功';

  @override
  String filesSelectionCount(int count) {
    return '已选 $count 项';
  }

  @override
  String get filesSelectAll => '全选';

  @override
  String get filesDeselectAll => '取消全选';

  @override
  String filesClipboardCopied(int count) {
    return '已复制 $count 项 · 进入目标目录粘贴';
  }

  @override
  String filesClipboardMoving(int count) {
    return '已剪切 $count 项 · 进入目标目录粘贴';
  }

  @override
  String get filesPasteHere => '粘贴';

  @override
  String filesPasteSuccess(int count) {
    return '已完成 $count 个项目的粘贴';
  }

  @override
  String get filesUnpublishConfirmTitle => '确认取消公开？';

  @override
  String get filesUnpublishConfirmMessage =>
      '将已公开的一级目录移动到子目录会同步取消其主页公开状态，是否继续？';

  @override
  String filesBatchResultSummary(int succeeded, int failed) {
    return '成功 $succeeded 项，失败 $failed 项';
  }

  @override
  String get filesDirectLinkTitle => '临时直链';

  @override
  String filesDirectLinkExpires(String time) {
    return '有效期至 $time';
  }

  @override
  String get filesDirectLinkCopy => '复制直链';

  @override
  String get filesDirectLinkCopied => '已复制临时直链';

  @override
  String get filesCompressBatchTitle => '批量压缩为 ZIP';

  @override
  String get filesCompressBatchHint => '压缩包名称（如 backup.zip）';

  @override
  String filesArchiveExtracting(String name) {
    return '正在解压 $name...';
  }

  @override
  String filesArchiveCompressing(String name) {
    return '正在压缩为 $name...';
  }

  @override
  String filesArchiveCompleted(String target) {
    return '归档任务已完成：$target';
  }

  @override
  String get filesArchiveFailed => '归档任务失败';

  @override
  String filesArchiveProcessed(String size) {
    return '已处理 $size';
  }

  @override
  String get previewOpenAction => '预览';

  @override
  String get previewOpenExternal => '系统打开';

  @override
  String get previewShareFile => '系统分享';

  @override
  String get previewDownloading => '正在加载文件...';

  @override
  String get previewPreparingOpen => '正在准备打开...';

  @override
  String get previewPreparingShare => '正在准备分享...';

  @override
  String get previewLoadFailed => '无法预览该文件。';

  @override
  String get previewVideoUnsupportedCodec => '无法解码该视频，可能是编码不受支持。';

  @override
  String get previewVideoSlowLoading => '网络较慢，仍在缓冲...';

  @override
  String get previewVideoLoadTimeout => '视频加载超时，请检查网络后重试。';

  @override
  String get previewContinueWaiting => '继续等待';

  @override
  String get previewAudioUnavailable => '音频输出不可用或无法解码，已静音播放';

  @override
  String get previewAudioTitle => '音频播放';

  @override
  String get previewAudioPlaylist => '播放列表';

  @override
  String get previewAudioLoop => '单曲循环';

  @override
  String get previewPlaybackSpeed => '播放速度';

  @override
  String get previewVolume => '音量';

  @override
  String get previewMute => '静音';

  @override
  String get previewUnmute => '恢复声音';

  @override
  String get previewVolumeUnavailable => '当前设备音频输出不可用，无法调节音量';

  @override
  String get previewOpenExternalFailed => '当前设备无法用其他应用打开此图片';

  @override
  String get previewAudioLoopOn => '单曲循环：开';

  @override
  String get previewAudioLoopOff => '顺序播放';

  @override
  String get previewAudioLoopEnabled => '已开启单曲循环';

  @override
  String get previewAudioLoopDisabled => '已切换为顺序播放';

  @override
  String get previewMarkdownRendered => '渲染视图';

  @override
  String get previewMarkdownSource => '源码视图';

  @override
  String get previewCopyText => '复制全文';

  @override
  String get previewCopied => '已复制到剪贴板';

  @override
  String get previewEditAction => '编辑';

  @override
  String get previewEditSaved => '保存成功';

  @override
  String get previewTextTooLargeTitle => '文件超过 100 KiB 在线预览上限';

  @override
  String get previewTextTooLargeSubtitle => '该文本文件较大，请使用系统应用打开查看。';

  @override
  String get previewImageTooLargeBySizeTitle => '图片超过 20 MiB 预览上限';

  @override
  String previewImageTooLargeByDimensionsTitle(int width, int height) {
    return '图片尺寸过大（$width × $height）';
  }

  @override
  String get previewImageTooLargeSubtitle => '无法在应用内预览。可返回文件列表，用其他应用打开或分享。';

  @override
  String get vaultImageTooLargeSubtitle => '无法在应用内预览该保险库图片。';

  @override
  String get previewEditTooLargeWarning => '内容已超过 100 KiB 编辑上限，请精简后再保存。';

  @override
  String get previewConflictTitle => '文件保存冲突';

  @override
  String get previewConflictMessage =>
      '该文件在你打开后已被其他端修改。你可以重新加载服务器最新版本，或使用当前草稿强制覆盖。';

  @override
  String get previewConflictReload => '重新加载';

  @override
  String get previewConflictOverwrite => '强制覆盖';

  @override
  String get previewDiscardTitle => '放弃未保存的修改？';

  @override
  String get previewDiscardMessage => '你还有尚未保存的编辑内容，确定离开吗？';

  @override
  String get previewDiscardConfirm => '放弃修改';

  @override
  String get filesCreateUploadFiles => '上传文件';

  @override
  String get filesCreateUploadFilesSubtitle => '从设备中选择一个或多个文件上传';

  @override
  String get filesCreateUploadMedia => '上传照片与视频';

  @override
  String get filesCreateUploadMediaSubtitle => '从相册中选择图片或视频上传';

  @override
  String get filesActionDownload => '下载到本地';

  @override
  String get transfersTitle => '传输中心';

  @override
  String transfersActiveCount(int count) {
    return '进行中 $count';
  }

  @override
  String get transfersClearFinished => '清除已完成';

  @override
  String get transfersFilterAll => '全部';

  @override
  String get transfersFilterActive => '进行中';

  @override
  String get transfersFilterUploads => '上传';

  @override
  String get transfersFilterDownloads => '下载';

  @override
  String get transfersFilterCompleted => '已完成';

  @override
  String get transfersEmptyTitle => '暂无传输任务';

  @override
  String get transfersEmptySubtitle => '上传文件或下载到本地后，可在此查看实时进度与断点续传状态。';

  @override
  String get transfersEmptyFilterTitle => '当前分类下暂无任务';

  @override
  String get transfersModeSingle => '普通上传';

  @override
  String transfersModeChunked(int done, int total) {
    return '分片 $done/$total';
  }

  @override
  String get transfersModeDirect => 'S3 直传';

  @override
  String get transfersModeDownload => '下载';

  @override
  String get transfersStatusQueued => '等待中';

  @override
  String get transfersStatusRunning => '传输中';

  @override
  String get transfersStatusPaused => '已暂停';

  @override
  String get transfersStatusConflict => '同名冲突';

  @override
  String get transfersStatusCompleted => '已完成';

  @override
  String get transfersStatusFailed => '失败';

  @override
  String get transfersStatusCancelled => '已取消';

  @override
  String get transfersActionPause => '暂停';

  @override
  String get transfersActionResume => '继续';

  @override
  String get transfersActionRetry => '重试';

  @override
  String get transfersActionOverwrite => '覆盖';

  @override
  String get transfersActionCancel => '取消';

  @override
  String get transfersActionRemove => '移除';

  @override
  String get transfersActionOpen => '打开';

  @override
  String get transfersActionShare => '分享';

  @override
  String get filesOpenLocationAction => '打开所在位置';

  @override
  String get filesRevealStorageUnavailable => '存储不可用或已被移除，无法定位。';

  @override
  String get filesRevealDirectoryUnavailable => '无法打开所在目录，请稍后重试。';

  @override
  String filesRevealNotFound(String name) {
    return '已打开所在目录，但未找到「$name」，可能已被移动、删除或超出自动查找范围。';
  }

  @override
  String get transfersConflictHint => '目标目录已存在同名文件，是否覆盖原文件？';

  @override
  String transfersEnqueuedUploads(int count) {
    return '已添加 $count 个上传任务';
  }

  @override
  String transfersEnqueuedDownloads(int count) {
    return '已添加 $count 个下载任务';
  }

  @override
  String get transfersViewQueue => '查看';

  @override
  String get transfersRemoveDialogTitle => '移除传输记录';

  @override
  String transfersRemoveDialogMessage(String name) {
    return '从传输列表中移除「$name」？';
  }

  @override
  String get transfersRemoveDeleteLocal => '同时删除已下载的本地文件';

  @override
  String get transfersFileMissing => '本地下载文件已不存在。';

  @override
  String transfersTargetFolder(String path) {
    return '上传至 /$path';
  }

  @override
  String get transfersTargetRoot => '上传至根目录';

  @override
  String get transfersSavedLocally => '已保存到本地';

  @override
  String get sharesTitle => '分享管理';

  @override
  String sharesTotalSummary(int count) {
    return '共 $count 条分享';
  }

  @override
  String get sharesFilterAll => '全部';

  @override
  String get sharesFilterActive => '生效中';

  @override
  String get sharesFilterExpired => '已过期';

  @override
  String get sharesStatusActive => '生效中';

  @override
  String get sharesStatusExpired => '已过期';

  @override
  String get sharesStatusMissing => '目标已失效';

  @override
  String get sharesPasswordBadge => '密码保护';

  @override
  String get sharesCopyLink => '复制链接';

  @override
  String get sharesLinkCopied => '分享链接已复制到剪贴板';

  @override
  String get sharesCreateTitle => '创建分享';

  @override
  String get sharesEditTitle => '编辑分享';

  @override
  String get sharesCreateAction => '立即创建';

  @override
  String get sharesCreatedTitle => '分享链接已创建';

  @override
  String get sharesUpdatedSuccess => '分享已更新';

  @override
  String get sharesRemarkLabel => '分享备注（可选）';

  @override
  String get sharesRemarkHint => '例如：项目交付资料';

  @override
  String get sharesDescriptionLabel => '分享说明（可选）';

  @override
  String get sharesDescriptionHint => '支持填写 Markdown 备注';

  @override
  String get sharesPasswordProtect => '启用访问密码';

  @override
  String get sharesPasswordLabel => '访问密码';

  @override
  String get sharesPasswordHint => '请输入访问密码';

  @override
  String get sharesExpiryLabel => '有效期';

  @override
  String get sharesExpiryPermanent => '永久有效';

  @override
  String get sharesExpiry1Day => '1 天';

  @override
  String get sharesExpiry7Days => '7 天';

  @override
  String get sharesExpiry30Days => '30 天';

  @override
  String get sharesExpiryCustom => '自定义日期';

  @override
  String get sharesExpiryInvalid => '请选择晚于当前时间的有效期';

  @override
  String get sharesDeleteTitle => '删除分享';

  @override
  String sharesDeleteConfirm(String name) {
    return '确定删除分享「$name」？删除后原链接将立即失效。';
  }

  @override
  String get sharesDeletedSuccess => '分享已删除';

  @override
  String sharesCleanupAction(int count) {
    return '清理过期 ($count)';
  }

  @override
  String get sharesCleanupTitle => '清理已过期分享';

  @override
  String sharesCleanupConfirm(int count) {
    return '确定清理全部 $count 条已过期的分享记录吗？';
  }

  @override
  String sharesCleanupSuccess(int count) {
    return '已清理 $count 条过期分享';
  }

  @override
  String get sharesEmptyTitle => '暂无分享链接';

  @override
  String get sharesEmptySubtitle => '可在「文件」中打开任意文件或文件夹详情，点击「创建分享」。';

  @override
  String get sharesProNotice => '创建分享链接需要服务器端配置有效的 Zdir Pro 授权。';

  @override
  String get trashTitle => '回收站';

  @override
  String trashTotalCount(int count) {
    return '共 $count 项';
  }

  @override
  String get trashSelectAction => '选择';

  @override
  String trashAutoPurgeInDays(int days) {
    return '$days 天后自动清理';
  }

  @override
  String get trashAutoPurgeSoon => '即将自动清理';

  @override
  String get trashRestoreAction => '还原';

  @override
  String get trashPurgeAction => '彻底删除';

  @override
  String get trashEmptyAction => '清空回收站';

  @override
  String trashRestoredSuccess(String path) {
    return '已还原至 /$path';
  }

  @override
  String get trashConflictTitle => '还原路径冲突';

  @override
  String trashConflictMessage(String name) {
    return '原路径已存在同名项目「$name」，是否自动改名后还原？';
  }

  @override
  String get trashConflictRenameAction => '改名并还原';

  @override
  String get trashPurgeTitle => '彻底删除确认';

  @override
  String trashPurgeSingleConfirm(String name) {
    return '确定彻底删除「$name」吗？删除后无法恢复。';
  }

  @override
  String trashPurgeBatchConfirm(int count) {
    return '确定彻底删除选中的 $count 个项目吗？删除后无法恢复。';
  }

  @override
  String get trashPurgedSuccess => '已彻底删除';

  @override
  String get trashEmptyDialogTitle => '清空回收站';

  @override
  String trashEmptyDialogMessage(int count) {
    return '确定彻底清空回收站中的全部 $count 个项目吗？此操作无法撤销。';
  }

  @override
  String trashEmptiedSuccess(int count) {
    return '已清空回收站（共删除 $count 项）';
  }

  @override
  String trashDeletedBy(String actor, String time) {
    return '由 $actor 删除 · $time';
  }

  @override
  String get trashEmptyTitle => '回收站为空';

  @override
  String trashEmptySubtitle(int days) {
    return '本地存储中被删除的文件与目录会暂存于此，$days 天后自动清理。';
  }

  @override
  String get webdavTitle => '个人 WebDAV';

  @override
  String get webdavSubtitle => '使用独立密码通过 /dav 挂载并读写你的专属目录。';

  @override
  String get webdavEndpointLabel => 'WebDAV 服务器地址';

  @override
  String get webdavPasswordLabel => 'WebDAV 密码';

  @override
  String get webdavPasswordUnset => '尚未设置';

  @override
  String get webdavEnableLabel => '开启 WebDAV 访问';

  @override
  String get webdavEnableHelp => '开启后可通过 /dav 读写自身目录';

  @override
  String get webdavCustomPasswordLabel => '自定义 WebDAV 密码（可选）';

  @override
  String get webdavCustomPasswordHint => '8–128 位字符，留空表示保持当前密码';

  @override
  String get webdavRegenerateButton => '重新生成密码';

  @override
  String get webdavSavedSuccess => 'WebDAV 配置已保存';

  @override
  String get webdavRegeneratedSuccess => '已生成新的 WebDAV 密码';

  @override
  String get webdavCopiedEndpoint => '已复制 WebDAV 地址';

  @override
  String get webdavCopiedUsername => '已复制用户名';

  @override
  String get webdavCopiedPassword => '已复制 WebDAV 密码';

  @override
  String get settingsChangePasswordTitle => '修改登录密码';

  @override
  String get settingsChangePasswordSubtitle => '修改后当前设备保持登录，其他端会话将立即失效。';

  @override
  String get settingsCurrentPassword => '当前密码';

  @override
  String get settingsNewPassword => '新密码';

  @override
  String get settingsConfirmPassword => '确认新密码';

  @override
  String get settingsPasswordLengthRule => '密码长度需为 8–128 个字符';

  @override
  String get settingsPasswordMismatch => '两次输入的新密码不一致';

  @override
  String get settingsPasswordChanged => '密码修改成功';

  @override
  String get settingsLocalCache => '本地缓存';

  @override
  String get settingsClearingCache => '清理中...';

  @override
  String get settingsClearCacheTitle => '清理本地缓存';

  @override
  String get settingsClearCacheConfirm => '确定清理本地缩略图与临时预览缓存吗？不会删除传输中心已下载的文件。';

  @override
  String get settingsCacheCleared => '本地缓存已清理';

  @override
  String get filesSwitchStorageTitle => '切换存储';

  @override
  String get filesStorageTypeLocal => '本地存储';

  @override
  String get filesStorageTypeS3 => '对象存储 S3';

  @override
  String get filesStorageTypeWebdav => 'WebDAV';

  @override
  String get filesStorageTypeSftp => 'SFTP';

  @override
  String get filesStorageType115 => '115 网盘';

  @override
  String get filesMoreActionsTooltip => '更多操作';

  @override
  String get navOfflineDownloads => '离线下载';

  @override
  String get navVault => '保险库';

  @override
  String get navManage => '更多';

  @override
  String get navSystemStatus => '系统状态';

  @override
  String get navGroupPrimary => '常用空间';

  @override
  String get navGroupManage => '更多';

  @override
  String get proFeatureUnavailableMessage =>
      '当前 Zdir5 服务器未启用此功能，需要服务器具备对应授权后方可使用。';

  @override
  String get proFeatureRefreshStatus => '刷新授权状态';

  @override
  String get vaultProNoticeTitle => '加密保险库暂不可用';

  @override
  String get vaultComingSoonTitle => '加密保险库即将上线';

  @override
  String get vaultComingSoonSubtitle =>
      '将在第二期第 2 阶段提供端到端加密目录浏览、Face ID / 指纹锁与后台隐私遮罩。';

  @override
  String get manageHubSubtitle => '查看分享、回收站与服务器运行状态';

  @override
  String get manageSectionResources => '资源分发与清理';

  @override
  String get manageSectionServer => '服务器';

  @override
  String get manageSharesSubtitle => '管理分享链接、提取码与有效期';

  @override
  String get manageTrashSubtitle => '还原误删文件或清空释放磁盘空间';

  @override
  String get manageSystemStatusSubtitle => '查看 CPU、内存、磁盘与扩展服务状态';

  @override
  String manageCountItems(int count) {
    return '$count 项';
  }

  @override
  String get transfersLocalSegment => '本地传输';

  @override
  String get offlineProNoticeTitle => '离线下载暂不可用';

  @override
  String offlineActiveCount(int count) {
    return '$count 项离线下载进行中';
  }

  @override
  String get offlineEngineChecking => '正在检测引擎状态...';

  @override
  String offlineEngineRunningQuota(int count, int max) {
    return '运行中 · 任务 $count/$max';
  }

  @override
  String offlineEngineStoppedQuota(int count, int max) {
    return '已停止 · 任务 $count/$max';
  }

  @override
  String get offlineEngineNotInstalled => '服务器尚未安装 aria2-next 引擎';

  @override
  String get offlineEngineStartAction => '启动引擎';

  @override
  String get offlineEngineStopAction => '停止引擎';

  @override
  String get offlineEngineStarted => '离线下载引擎已启动';

  @override
  String get offlineEngineStopped => '离线下载引擎已停止';

  @override
  String get offlineNewTaskAction => '新建离线任务';

  @override
  String get offlinePasteAction => '粘贴';

  @override
  String get offlineFilterAll => '全部';

  @override
  String get offlineFilterActive => '进行中';

  @override
  String get offlineFilterCompleted => '已完成';

  @override
  String get offlineFilterFailed => '失败';

  @override
  String get offlineEmptyTitle => '暂无离线下载任务';

  @override
  String get offlineEmptySubtitle =>
      '支持 HTTP/HTTPS 直链、磁力链接（Magnet）与 .torrent 种子文件后台离线下载到服务器。';

  @override
  String get offlineFilterEmptyTitle => '当前筛选下没有离线任务';

  @override
  String get offlineStatusPending => '准备中';

  @override
  String get offlineStatusActive => '下载中';

  @override
  String get offlineStatusWaiting => '排队中';

  @override
  String get offlineStatusPaused => '已暂停';

  @override
  String get offlineStatusCompleted => '已完成';

  @override
  String get offlineStatusFailed => '失败';

  @override
  String get offlineStatusUnknown => '未知状态';

  @override
  String offlineSavedTarget(String path) {
    return '保存至 /$path';
  }

  @override
  String get offlineCopyLinkAction => '复制链接';

  @override
  String get offlineSourceCopied => '下载链接已复制';

  @override
  String get offlineDeleteTitle => '删除离线任务';

  @override
  String offlineDeleteConfirm(String name) {
    return '确定删除离线任务「$name」吗？';
  }

  @override
  String get offlineDeleteFilesOption => '同时删除已下载到服务器磁盘的文件';

  @override
  String get offlineTaskDeleted => '离线任务已删除';

  @override
  String get offlineTaskCreated => '离线下载任务已创建';

  @override
  String get offlineCreateTitle => '新建离线下载';

  @override
  String get offlineCreateConfirm => '开始下载';

  @override
  String get offlineSourceModeUri => '链接 / 磁力';

  @override
  String get offlineSourceModeTorrent => '种子文件';

  @override
  String get offlineSourceUrlLabel => '下载链接或磁力链';

  @override
  String get offlineSourceUrlHint => 'https://... 或 magnet:?xt=urn:btih:...';

  @override
  String get offlinePickTorrentAction => '选择 .torrent 种子文件';

  @override
  String get offlineTorrentLimitHint => '支持单个 .torrent 文件，最大 512 KiB';

  @override
  String get offlineTorrentTooLarge => '种子文件无效或超过 512 KiB 大小限制';

  @override
  String get offlineTorrentRequired => '请先选择一个 .torrent 种子文件';

  @override
  String get offlineSourceRequired => '请输入下载链接或磁力链接';

  @override
  String get offlineTargetStorageLabel => '本地存储';

  @override
  String get offlineNoLocalStorage => '当前没有可用的本地存储，离线下载仅支持保存到本地存储。';

  @override
  String get offlineNoLocalStorageShort => '暂无存储';

  @override
  String get offlineTargetDirLabel => '保存目录';

  @override
  String get offlineTargetRootOption => '根目录 /（整个存储）';

  @override
  String get offlineRootUnsupported => '当前服务端版本不支持保存到存储根目录，请升级 Zdir5 或选择一级目录。';

  @override
  String get offlineNoTargetDir => '保存目录无效，请选择本地存储的一级目录或根目录。';

  @override
  String get offlineNoTargetDirShort => '暂无目录';

  @override
  String get settingsBiometricLockTitle => '生物识别应用锁';

  @override
  String get biometricModeOff => '关闭';

  @override
  String get biometricModeVaultOnly => '仅保护保险库';

  @override
  String get biometricModeAppWide => '保护整个应用';

  @override
  String get biometricPromptApp => '验证身份以解锁 Zdir5';

  @override
  String get biometricPromptVault => '验证身份以访问加密保险库';

  @override
  String get biometricPromptSettings => '验证身份以更改应用锁设置';

  @override
  String get biometricAppLockedTitle => 'Zdir5 已锁定';

  @override
  String get biometricAppLockedSubtitle => '请使用 Face ID / 指纹或设备密码解锁以继续使用。';

  @override
  String get biometricUnlockButton => '验证并解锁';

  @override
  String get biometricUnavailableOrCancelled => '生物识别验证未通过或当前设备不支持';

  @override
  String get settingsBiometricUpdated => '生物识别锁设置已更新';

  @override
  String get biometricNativeTitle => '身份验证';

  @override
  String get biometricNativeHint => '验证身份';

  @override
  String get biometricNativeCancel => '取消';

  @override
  String get biometricNativeNotRecognized => '无法识别，请重试';

  @override
  String get biometricNativeSuccess => '验证成功';

  @override
  String get biometricNativeBiometricRequired => '需要生物识别';

  @override
  String get biometricNativeDeviceCredentialsRequired => '需要设备凭据';

  @override
  String get biometricNativeDeviceCredentialsSetupDescription => '请先设置设备锁屏密码';

  @override
  String get biometricNativeGoToSettings => '前往设置';

  @override
  String get biometricNativeGoToSettingsDescription =>
      '设备尚未设置生物识别，请前往“设置 > 安全”添加。';

  @override
  String get biometricNativeLockOut => '生物识别已停用，请锁定并重新解锁屏幕后再试。';

  @override
  String get biometricNativeIosGoToSettingsDescription =>
      '设备尚未设置生物识别，请先在手机上启用 Face ID 或 Touch ID。';

  @override
  String get biometricNativeFallbackTitle => '使用设备密码';

  @override
  String get biometricNativeOkButton => '好';

  @override
  String get vaultBiometricGateTitle => '加密保险库已受保护';

  @override
  String get vaultBiometricGateSubtitle => '请先通过生物识别验证以进入加密保险库。';

  @override
  String get vaultInitTitle => '初始化加密保险库';

  @override
  String get vaultInitSubtitle => '设置独立的保险库主密码（6–128 位）。密码遗失后文件将无法恢复，请妥善保管。';

  @override
  String get vaultInitAction => '初始化并解锁';

  @override
  String get vaultLockedTitle => '加密保险库已锁定';

  @override
  String get vaultLockedSubtitle => '输入保险库主密码解锁，无操作 30 分钟后将自动锁定并清理临时缓存。';

  @override
  String get vaultLockedReadOnlySubtitle => '当前服务器处于只读降级模式，解锁后可浏览与下载已有加密文件。';

  @override
  String get vaultPasswordLabel => '保险库主密码';

  @override
  String get vaultPasswordHint => '输入 6–128 位保险库密码';

  @override
  String get vaultPasswordLengthRule => '保险库密码长度需为 6–128 个字符';

  @override
  String get vaultUnlockAction => '解锁保险库';

  @override
  String get vaultBiometricUnlockAction => '使用 Face ID / 指纹解锁';

  @override
  String get vaultOrUsePassword => '或输入主密码';

  @override
  String get vaultEnableBiometricUnlock => '加密保存主密码以启用生物识别快捷解锁';

  @override
  String get vaultReadOnlyBanner => '只读模式：当前仅支持浏览、预览与下载已有加密文件。';

  @override
  String get vaultSearchHint => '搜索保险库内文件或目录...';

  @override
  String get vaultEmptyDirTitle => '当前目录为空';

  @override
  String get vaultEmptyDirSubtitle => '上传的文件会自动加密存储，锁定后本地临时解密缓存将立即清除。';

  @override
  String get vaultUploadEncryptedHint => '自动端到端加密上传（大文件 5 MiB 分片流式传输）';

  @override
  String vaultUploadSuccess(String name) {
    return '已加密上传「$name」';
  }

  @override
  String get vaultUploadQueueTitle => '上传队列';

  @override
  String get vaultUploadQueueEmpty => '暂无上传任务';

  @override
  String vaultUploadSummaryUploading(int current, int total) {
    return '正在加密上传 $current/$total';
  }

  @override
  String vaultUploadSummaryDone(int succeeded, int total) {
    return '已加密上传 $succeeded/$total';
  }

  @override
  String vaultUploadPendingCount(int count) {
    return '$count 项待处理';
  }

  @override
  String get vaultUploadViewQueue => '查看队列';

  @override
  String get vaultUploadStatusUploading => '上传中';

  @override
  String get vaultUploadActionSkip => '跳过';

  @override
  String get vaultUploadActionCancelAll => '全部取消';

  @override
  String get vaultPreparingPreview => '正在解密并准备预览...';

  @override
  String get vaultDeleteTitle => '永久删除加密文件';

  @override
  String vaultDeleteConfirm(String name) {
    return '确定永久删除「$name」吗？保险库文件不进入回收站，删除后无法恢复。';
  }

  @override
  String vaultDeleteBatchConfirm(int count) {
    return '确定永久删除选中的 $count 项吗？保险库文件不进入回收站，删除后无法恢复。';
  }

  @override
  String get vaultChangePasswordTitle => '修改保险库主密码';

  @override
  String get vaultChangePasswordSubtitle => '仅重新封装主密钥，无需重加密已有文件，其他会话将失效。';

  @override
  String get vaultPasswordChangedSuccess => '保险库主密码已修改';

  @override
  String get vaultClearBiometricTitle => '关闭生物识别快捷解锁';

  @override
  String get vaultClearBiometricSubtitle => '从本机安全存储移除已保存的保险库主密码';

  @override
  String get vaultBiometricCleared => '已清除本机保存的保险库主密码';

  @override
  String get vaultLockNowAction => '立即锁定';

  @override
  String get vaultLockNowSubtitle => '销毁解锁会话并立即清除本地临时解密缓存';

  @override
  String get vaultLockedSuccess => '保险库已锁定并清理本地缓存';

  @override
  String get systemStatusAutoRefreshOn => '每 5 秒自动刷新';

  @override
  String get systemStatusAutoRefreshPaused => '已暂停自动刷新';

  @override
  String systemStatusUpdatedAt(String time) {
    return '更新于 $time';
  }

  @override
  String get systemStatusOverviewSection => '服务与主机';

  @override
  String get systemStatusZdirVersion => 'Zdir 版本';

  @override
  String get systemStatusUptime => '已运行';

  @override
  String get systemStatusOs => '操作系统';

  @override
  String systemStatusArchCores(String arch, int cores) {
    return '$arch · $cores 核';
  }

  @override
  String get systemStatusKernel => '内核版本';

  @override
  String get systemStatusCpuModel => '处理器';

  @override
  String get systemStatusResourcesSection => '实时资源';

  @override
  String get systemStatusCpu => 'CPU 使用率';

  @override
  String get systemStatusMemory => '内存占用';

  @override
  String get systemStatusLoad => '平均负载';

  @override
  String get systemStatusLoadHint => '1 / 5 / 15 分钟';

  @override
  String get systemStatusScopeHost => '宿主机';

  @override
  String get systemStatusScopeContainer => '容器限额';

  @override
  String systemStatusCpuLimitCores(String limit) {
    return '限额 $limit 核';
  }

  @override
  String systemStatusMemoryAvailable(String size) {
    return '可用 $size';
  }

  @override
  String get systemStatusDisksSection => '磁盘容量';

  @override
  String systemStatusDiskFree(String size) {
    return '剩余 $size';
  }

  @override
  String get systemStatusDisksEmpty => '暂无可用磁盘挂载信息';

  @override
  String get systemStatusProcessSection => '进程与扩展服务';

  @override
  String get systemStatusZdirProcess => 'Zdir 主进程';

  @override
  String systemStatusProcessMeta(String heap, int goroutines) {
    return '堆内存 $heap · $goroutines 协程';
  }

  @override
  String get systemStatusServiceDownloads => '离线下载 (aria2-next)';

  @override
  String get systemStatusServiceTransfers => '跨云传输 (rclone)';

  @override
  String get systemStatusServiceTunnel => '内网隧道 (cloudflared)';

  @override
  String get systemStatusStateRunning => '运行中';

  @override
  String get systemStatusStateIdle => '空闲';

  @override
  String get systemStatusStateStopped => '已停止';

  @override
  String get systemStatusStateNotInstalled => '未安装';

  @override
  String get systemStatusStateUnavailable => '不可用';

  @override
  String get systemStatusUnavailable => '当前环境暂不支持采集';

  @override
  String get shareInboxTitle => '发送到 Zdir5';

  @override
  String shareInboxFileSummary(int count, String size) {
    return '$count 个文件 · $size';
  }

  @override
  String get shareInboxTargetStorage => '文件管理';

  @override
  String get shareInboxTargetVault => '加密保险库';

  @override
  String get shareInboxStorageLabel => '目标存储';

  @override
  String get shareInboxFolderLabel => '保存目录';

  @override
  String get shareInboxRootFolder => '根目录 (/)';

  @override
  String get shareInboxNoEligibleStorage => '当前没有可用的本地或 S3 可上传存储。';

  @override
  String get shareInboxVaultUnavailable => '当前服务器未启用或尚未初始化加密保险库。';

  @override
  String get shareInboxVaultReadOnly => '保险库当前处于只读模式，无法上传新文件。';

  @override
  String get shareInboxVaultLockedHint => '保险库已锁定，解锁后即可加密上传';

  @override
  String get shareInboxUploadAction => '开始上传';

  @override
  String get shareInboxVaultUploadAction => '加密上传';

  @override
  String shareInboxQueuedSuccess(int count) {
    return '已加入传输队列（$count 个文件）';
  }

  @override
  String shareInboxVaultUploading(int current, int total) {
    return '正在加密上传 ($current/$total)...';
  }

  @override
  String shareInboxVaultUploadDone(int count) {
    return '已加密上传 $count 个文件到保险库';
  }

  @override
  String shareInboxVaultUploadPartial(int succeeded, int failed) {
    return '已加密上传 $succeeded 个，失败 $failed 个';
  }

  @override
  String get shareInboxSignInRequired => '请先登录 Zdir5 账号后再上传分享文件';

  @override
  String get settingsAboutSection => '关于';

  @override
  String get settingsCheckUpdateTitle => '检查更新';

  @override
  String get settingsCheckingUpdate => '检查中...';

  @override
  String get updateAvailableTitle => '发现新版本';

  @override
  String updateCurrentToLatest(String current, String latest) {
    return 'v$current → v$latest';
  }

  @override
  String get updateNoNotesFallback => '新版本已发布，前往浏览器下载最新安装包。';

  @override
  String get updateDownloadAction => '前往下载';

  @override
  String get updateLaterAction => '稍后再说';

  @override
  String get updateSkipVersionAction => '忽略此版本';

  @override
  String updateAlreadyLatest(String version) {
    return '当前已是最新版本 (v$version)';
  }

  @override
  String get updateCheckFailed => '检查更新失败，请稍后重试';

  @override
  String get updateOpenBrowserFailed => '无法打开浏览器，请手动访问下载页面';
}
