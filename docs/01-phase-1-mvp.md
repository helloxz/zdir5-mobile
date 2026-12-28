# Zdir5 手机客户端 — 第一期开发方案（MVP 核心版）

> 本文档为 Zdir5 移动端（Flutter）第一期开发的范围、架构、接口映射与里程碑基线。  
> 后端与 Web 参考代码位于仓库内的 `zdir5/` 目录（只读参考，当前基线版本 `v5.0.6`），线上 API 文档：<https://www.zdir.pro/zh/api/>。

---

## 1. 项目基线与范围界定

### 1.1 基本信息
- **应用名称**：`Zdir5`
- **包名 / Bundle ID**：`pro.zdir.mobile`
- **代码位置**：仓库根目录（`zdir5/` 保留在 `.gitignore` 中仅作参考，并在 `analysis_options.yaml` 排除）
- **目标平台**：iOS & Android（同时适配手机和平板）
- **渲染方式**：**100% Flutter 原生渲染，不使用 WebView**
- **语言与主题**：中文（简体）/ 英文双语；亮色 / 暗色 / 跟随系统（采用 **Cloud Air 现代原生视觉规范**，全 App 支持暗色模式）
- **网络策略**：允许内网/局域网 HTTP 明文访问（Android `network_security_config`、iOS `Info.plist` 合规配置）；HTTPS 保持严格证书校验，不做全局忽略证书逻辑

### 1.2 第一期明确边界
- **做**：多服务器管理、账号密码登录（含图形验证码 & 2FA）、按角色与存储能力隔离的文件浏览/搜索/管理、原生多媒体与文本/PDF 预览、文本在线编辑、分片上传与持久化下载队列、管理员分享与回收站、普通用户个人账号与 WebDAV 管理、设置与缓存管理。
- **不做（显式排除）**：
  - Office 文档（`.docx`/`.xlsx`/`.pptx`）在线渲染预览（仅展示详情、支持下载与系统打开/分享）
  - 免登录访客浏览公开站点或分享页
  - API Token 登录界面（底层认证接口保留扩展口，一期不开放入口）
  - 保险库 Vault、离线下载、公开入口管理、存储管理、系统状态（归入第二期）
  - 跨云传输、隧道、用户管理、日志、站点设置、在线更新等低频后台运维功能（不纳入移动端）
  - App Store / Google Play 正式上架打包与合规清单（归入第二期）

---

## 2. 技术栈与分层架构

### 2.1 核心选型
| 层次 | 推荐方案 | 说明 |
| --- | --- | --- |
| 框架 | Flutter（Stable） | 跨平台原生渲染，支持手机/平板响应式 |
| 状态管理 | `flutter_riverpod` | 细粒度订阅、依赖注入清晰、便于解耦与测试 |
| 路由 | `go_router` | 声明式路由、角色与登录态守卫、平板壳路由支持 |
| 网络层 | `dio` + `cookie_jar` / `dio_cookie_manager` | 拦截器统一处理 Cookie、CSRF、请求超时、流式进度与错误信封 |
| 持久化（三层） | `drift` (SQLite) + `flutter_secure_storage` + `shared_preferences` | 结构化队列/多站点入库，敏感凭据走系统加密存储，偏好走 KV |
| 国际化 | `flutter_localizations` + ARB (`l10n`) | 对齐 `zdir5/web/src/i18n/locales/` 的错误 key 与文案 |
| 媒体与预览 | `photo_view` / `extended_image`、`media_kit`、`just_audio` + `audio_service`、`pdfrx`、`flutter_markdown_plus` + 代码高亮 | 零 WebView 原生覆盖图片、视频、后台音频、PDF、Markdown 与源码 |
| 本地系统交互 | `file_picker`、`image_picker`、`open_filex`、`share_plus`、`path_provider` | 选文件/相册、系统打开、系统分享 |

### 2.2 代码目录结构（Feature-First 分层）
```text
lib/
├── main.dart
├── app.dart                         # MaterialApp.router, Theme, L10n, ProviderScope
├── core/
│   ├── auth/                        # AuthStrategy abstraction (SessionCookieStrategy; reserved ApiTokenStrategy)
│   ├── config/                      # Breakpoints, constants, upload thresholds (5 MiB)
│   ├── database/                    # Drift database, tables, DAOs, migrations
│   ├── errors/                      # ApiException, error-key mapper
│   ├── l10n/                        # ARB files & backend error-key translation helper
│   ├── network/                     # Dio factory, CSRF/Cookie interceptors, multi-server client manager
│   ├── router/                      # GoRouter setup, auth & role guards
│   ├── storage/                     # SecureStorage & Preferences wrappers
│   └── theme/                       # Cloud Air light/dark ColorScheme & ThemeExtension, FileTypeIcon mapping
├── shared/
│   ├── models/                      # Common DTOs (ApiEnvelope, StorageInfo, Capabilities, FileEntry)
│   ├── widgets/                     # AdaptiveShell, FileTypeBadge, EmptyState, Skeleton, ConfirmDialog
│   └── utils/                       # Byte/date formatters, path helpers, MIME/preview classifiers
└── features/
    ├── servers/                     # Multi-server profile CRUD & switching
    ├── auth/                        # Login (captcha + 2FA), session refresh, logout, change password
    ├── files/                       # File list/grid, search, breadcrumb, sort, batch ops, archive, file-links
    ├── preview/                     # Native image, video, audio, PDF, code/markdown preview & text editor
    ├── transfers/                   # Persistent upload (single/chunked/S3 direct) & download queue manager
    ├── shares/                      # Admin share link list/create/edit/delete
    ├── trash/                       # Admin trash list/restore/purge/empty
    ├── account/                     # Regular user account & WebDAV settings
    └── settings/                    # Language, theme, cache stats/clear, about
```

---

## 3. 本地三层持久化设计

1. **`flutter_secure_storage`（iOS Keychain / Android Keystore）**
   - 按 `serverId` 隔离存储 `zdir_session` Cookie 与 `csrf_token`（预留 `api_token` 字段）。
   - 绝不将凭据明文写入 SQLite 或日志。
2. **`shared_preferences`**
   - `locale_mode`（`system` / `zh` / `en`）
   - `theme_mode`（`system` / `light` / `dark`）
   - `active_server_id`
   - `file_view_mode`（`list` / `grid`）、默认排序字段与顺序
3. **`drift`（SQLite 本地数据库）**
   - `servers`：多站点配置（`id`, `name`, `base_url`, `username`, `role`, `bound_storage_id`, `last_connected_at`, `created_at`）。
   - `transfer_tasks`：上传与下载持久化队列（`id`, `server_id`, `direction`[`upload`/`download`], `storage_id`, `remote_path`, `local_path`, `file_name`, `total_bytes`, `transferred_bytes`, `upload_mode`[`single`/`chunked`/`direct`], `remote_upload_id`, `chunk_size`, `uploaded_parts_json`, `status`, `error_key`, `overwrite`, `created_at`, `updated_at`）。
   - `recent_items` / `search_histories`：最近预览记录、搜索历史（按 `server_id` 隔离，自动上限裁剪）。

---

## 4. 鉴权机制与角色权限控制

### 4.1 认证与会话（Cookie + CSRF）
- **登录流程**：
  1. `GET /api/v1/auth/session`：探测站点连通性与初始化状态（未初始化给出明确提示）。
  2. `GET /api/v1/auth/captcha`：拉取一次性 Base64 PNG 图形验证码。
  3. `POST /api/v1/auth/login`：提交用户名、密码与验证码；若返回 `requires_2fa = true`，进入二步验证页调用 `POST /api/v1/auth/login/2fa`（支持 TOTP 动态码与恢复码）。
  4. 登录成功后持久化 `zdir_session` Cookie 并缓存 `csrf_token`；后续所有非 `GET/HEAD/OPTIONS` 请求自动附加 `X-CSRF-Token` 请求头。
- **会话过期处理**：默认会话有效期 7 天；任意接口返回 `401 (auth.unauthenticated)` 时清理内存会话态并引导回登录页（保留站点地址与用户名，减少重填成本）。
- **扩展口预留**：网络层通过抽象接口 `AuthStrategy` 注入鉴权头/Cookie，未来启用 API Token 时仅需新增 `BearerTokenAuthStrategy` 实现，无需改动业务接口代码。

### 4.2 三维权限与能力控制（角色 × 存储能力 × Pro 权益）
界面菜单、操作按钮与路由守卫必须同时遵循以下规则：

1. **角色维度（`admin` vs `user`）**
   - **管理员（`role == 'admin'`）**：
     - 导航菜单：`文件`、`传输`、`分享`、`回收站`、`设置`。
     - 可切换全部已启用存储；文件列表展示「公开」「N 个分享」状态标记；可调用 `/api/v1/entitlements` 获取 Pro 权益态。
   - **普通用户（`role == 'user'`）**：
     - 导航菜单仅展示：`文件`、`传输`、`账号与设置`。
     - **隐藏**存储切换器，锁定在会话返回的 `storage_id` 与虚拟根目录内。
     - **隐藏**分享入口、回收站入口、文件列表的状态列及公开/分享操作菜单。
     - **不请求** `/api/v1/entitlements`。
     - 在「账号与设置」中展示个人 WebDAV 配置（`/api/v1/account/webdav`：开关、地址/用户名/密码复制、重新生成/自定义密码）与修改登录密码。
     - 删除确认弹窗明确提示：删除后需联系管理员从回收站恢复或永久删除。
     - 若服务端 Pro 降级导致普通用户会话受限，清晰提示原因并保证 `/api/v1/auth/logout` 可正常登出。
2. **存储能力维度（`storage.capabilities`）**
   - 按后端返回字段动态启停 UI：`upload` / `chunked_upload` / `direct_upload`、`mkdir`、`rename` / `directory_rename`、`move` / `directory_move`、`copy` / `directory_copy`、`delete`、`search`、`archive_extract` / `archive_compress`、`share`、`trash`、`max_upload_bytes`、`max_download_bytes`。
3. **Pro 权益维度（仅管理员）**
   - 通过 `GET /api/v1/entitlements` 获取 `pro` 状态；未激活 Pro 的管理员访问 Pro 功能（如分享创建）时给出友好提示，并严格以后端返回错误码兜底。

---

## 5. 视觉规范（Cloud Air 现代原生风）与响应式布局

### 5.1 视觉定位与核心 Token
采用跳出桌面后台框架的 **Cloud Air 现代原生风格**（类似 iOS Files / 现代旗舰云盘的轻盈通透质感）：以柔和的表面层级色差与轻漫射阴影取代生硬边框，提供充裕的呼吸留白与舒适的触控热区，同时延续 Zdir5 的文件类型图标语义色（对齐 `zdir5/docs/design/README.md` 图标映射）。

| 语义 Token | 亮色值（Light） | 暗色值（Dark · 护眼深碳灰） | 用途 |
| --- | --- | --- | --- |
| `canvas` | `#F2F4F8` | `#0D1015` | 页面画布底色 |
| `surface` | `#FFFFFF` | `#171B22` | 卡片、分组列表容器、搜索框、弹窗底色 |
| `surfaceVariant` | `#E9EEF5` | `#212733` | 次级按钮底、进度条轨道、标签底色 |
| `sidebar` | `#F7F9FC` | `#12161D` | 平板同色轻盈侧栏底色 |
| `ink` | `#12151E` | `#F3F5F8` | 主标题、文件名、核心文案 |
| `inkSecondary` | `#636B7E` | `#9AA2B1` | 大小、修改时间、说明文字 |
| `inkTertiary` | `#959EB0` | `#636B7A` | 占位符、辅助图标 |
| `brand` | `#3B6EF6` | `#638CFF` | 主按钮、选中态、上传进度、强调图标 |
| `brandSoft` | `#EBF1FF` | `rgba(99, 140, 255, 0.16)` | 文件夹图标底、选中胶囊底、徽标底 |
| `hairline` | `rgba(18, 21, 30, 0.06)` | `rgba(255, 255, 255, 0.07)` | 极轻分割线（仅用于分组内部） |
| `success` / `danger` | `#0F8A5F` / `#DC2626` | `#34D399` / `#F87171` | 公开状态、完成态 / 危险操作与错误态 |

- **圆角与层级**：主卡片/分组容器 `18px`，网格卡片/弹窗按钮 `14–16px`，底部弹窗顶部圆角 `24px`，搜索栏/存储切换与底部导航为全圆角胶囊（`999px`）；亮色采用极轻漫射阴影区分层级，暗色依靠表面明度差与极细微光边区分层级；**克制使用半透明模糊**（仅限悬浮胶囊导航栏与锁屏隐私遮罩，禁止高饱和炫彩渐变）。
- **核心交互形态**：
  - 顶部采用现代大标题 + 轻盈搜索胶囊；管理员支持横向可滑动的**存储切换胶囊条**（普通用户隐藏）。
  - 手机端底部采用**悬浮半透明胶囊导航栏**（Floating Pill Nav），文件操作收进大圆角 `BottomSheet`。

### 5.2 响应式断点
- **手机（`< 600dp`）**：悬浮胶囊底部导航栏 + 单栏分组卡片列表 / 2 列圆角网格，操作收进底部 `BottomSheet`。
- **平板竖屏 / 折叠屏（`600dp – 899dp`）**：左侧紧凑同色 `NavigationRail` + 内容区（网格 3–4 列）。
- **平板横屏（`≥ 900dp`）**：左侧轻盈同色展开侧栏（`#F7F9FC` / `#12161D`）+ **Master-Detail 双栏布局**（中间文件列表/网格，右侧即时展示文件详情卡片与原生预览入口）。

---

## 6. 第一期功能模块与接口映射

### M1：工程底座、主题国际化与登录认证
- Flutter 工程初始化（`pro.zdir.mobile`、`Zdir5`）、HTTP 网络配置（Android/iOS）、`analysis_options.yaml` 排除 `zdir5/**`。
- Cloud Air 亮/暗主题、中英文 ARB 国际化及服务端 `msg` key 映射表。
- Drift 数据库初始化、多服务器列表管理（新增/编辑/切换/删除）。
- 登录页（服务器选择、账号密码、图形验证码刷新、2FA 验证、错误与限流提示）。

### M2：自适应外壳与文件浏览核心
- 手机 / 平板自适应导航框架与角色路由守卫。
- 存储列表与切换（`GET /api/v1/storages`，普通用户自动锁定）。
- 目录列表（`GET /api/v1/storages/{id}/entries`）：游标分页加载、列表/网格切换、名称/大小/修改时间排序、面包屑导航、下拉刷新、骨架屏。
- 缩略图加载（`GET /api/v1/storages/{id}/thumbnail`）与本地磁盘缓存。
- 目录递归搜索（`GET /api/v1/storages/{id}/search`，按 `capabilities.search` 显隐）。

### M3：文件管理与批量操作
- 单项操作：新建目录（`POST /directories`）、新建空白文件（`POST /files`）、重命名与移动（`POST /entries/move`）、复制（`POST /entries/copy`）、删除（`DELETE /entries`，目录递归二次确认）。
- 多选模式（长按进入 / 顶栏多选开关）：批量复制/移动（`POST /entries/batch`）、批量删除（`POST /entries/batch-delete`）、失败项结果汇总提示。
- 压缩与解压（仅 `capabilities.archive_*` 为 true）：`POST /archives/extract`、`POST /archives/compress`、`POST /archives/compress-batch` + 轮询 `GET /archive-tasks/{taskID}`。
- 24 小时临时直链：`POST /api/v1/storages/{id}/file-links`，支持一键复制或系统分享。

### M4：原生文件预览与文本在线编辑
- **图片**：全屏查看、双击/双指缩放、同目录左右滑动切换、保存至系统相册。
- **视频**：调用 `POST /file-links` 换取临时直链，交由原生播放器（`media_kit`）流式播放（支持进度拖动、倍速、全屏旋转、常见封装格式）。
- **音频**：临时直链流式播放，支持后台播放、锁屏控制与同目录音频列表切换。
- **PDF**：原生渲染（`pdfrx`），支持缩放与页码跳转。
- **文本 / 代码 / Markdown**：`GET /api/v1/storages/{id}/text`（遵循 100 KiB 预览上限），支持代码语法高亮、行号、Markdown 原生渲染与一键复制。
- **文本编辑**：`PUT /api/v1/storages/{id}/text`（携带 ETag），支持未保存离开确认、字节超限提示、409 保存冲突时提供“重新加载”或“强制覆盖”。
- **不支持在线预览的文件（含 Office、压缩包、安装包等）**：居中展示文件类型图标、元信息、下载按钮与下载后“用其他应用打开 / 分享”。

### M5：持久化传输中心（上传 & 下载）
- **上传策略自动路由**（单队列并发默认 2 个，支持暂停/继续/重试/取消、重名覆盖确认）：
  1. 若存储开启 `capabilities.direct_upload`（S3 直传）且未超 `direct_upload_max_bytes`：`POST /direct-uploads` → 跨源直传 `PUT`（**严禁携带 Zdir Cookie/CSRF**）→ `POST /direct-uploads/{uploadID}/complete`（取消调 `DELETE`）。
  2. 文件 `≤ 5 MiB`：普通 multipart 上传 `POST /api/v1/storages/{id}/upload`。
  3. 文件 `> 5 MiB` 且支持 `chunked_upload`：分片上传 `POST /uploads` → 按 5 MiB 逐片 `PUT /uploads/{uploadID}/parts/{index}`（每完成一片更新 Drift `uploaded_parts_json` 实现断点续传）→ `POST /uploads/{uploadID}/complete`（取消调 `DELETE`）。
- **下载队列**：流式写入本地下载目录（不一次性读入内存），支持进度展示、断点/重试、下载后打开与分享、按已下载文件列表管理与清理。

### M6：角色专属模块与设置中心
- **管理员 — 分享管理**：`GET/POST /api/v1/shares`、`PATCH/DELETE /api/v1/shares/{id}`、`POST /shares/cleanup-expired`（支持设置访问密码、有效期、复制分享链接）。
- **管理员 — 回收站**：`GET /api/v1/trash`、`POST /trash/{id}/restore`、`DELETE /trash/{id}`、`POST /trash/batch-restore`、`POST /trash/batch-delete`、`POST /trash/empty`。
- **普通用户 — 账号与 WebDAV**：`GET/PATCH /api/v1/account/webdav` + 密码修改 `POST /api/v1/auth/password`。
- **通用设置**：修改密码、多站点切换与退出登录（`POST /api/v1/auth/logout`，退出前中止活跃传输并清理内存态）、主题与语言切换、缩略图与临时缓存统计及一键清理。
- **匿名使用统计**：默认开启，设置页「隐私」区块提供开关（管理员与普通用户均可见）；仅 Release 构建生效，`SharedPreferences` 保存 `pref_telemetry_enabled`（默认开启）、`pref_telemetry_install_id`（UUID v4，首次真正上报生成）、`pref_telemetry_last_attempt_day`（Asia/Shanghai 自然日）与 `pref_telemetry_last_status`，不新增数据库迁移；冷启动与回前台时按自然日检查，发送前先持久化当天标记，每天最多一个上报周期，向固定地址 `https://stats.node.mba/v1/collect` 上报 `product_id=zdir5-mobile`、`app_version`、`os`（`ios`/`android`）、`os_version`（清洗为纯版本号）、`arch`（规范化）、`install_id` 与 `client_ts`（UTC RFC3339），不包含账号、站点、服务器或文件信息；独立 Dio 客户端不带 Cookie/CSRF 且禁止重定向，连接/发送/接收各 10 秒超时，仅网络错误/超时/5xx/非法响应时等待 10 秒重试一次（重试前复查开关），400/404/413/429 不重试，失败静默不写日志；关闭开关后停止后续上报并取消等待中的重试。

---

## 7. 性能与质量验收基线

1. **列表性能**：统一使用 `SliverList.builder` / `SliverGrid.builder` + 后端游标分页，长目录滑动不卡顿；图片缩略图限制解码尺寸（降采样）与本地磁盘缓存上限。
2. **内存安全**：上传/下载全程采用文件流（`Stream<List<int>>`）读写，严禁将大文件整体读入 `Uint8List`；大文本高亮解析放到 `Isolate`。
3. **代码质量**：关键类、服务方法、复杂状态机与网络拦截器必须编写规范英文 Dartdoc 注释（`///`）；通过 `flutter analyze` 零 error，核心服务与权限逻辑具备单元测试。
4. **验收清单**：
   - iOS 与 Android 真机/模拟器均能稳定运行，局域网 HTTP 与公网 HTTPS 均可正常登录与传输。
   - 手机竖屏、平板竖屏与平板横屏双栏布局无溢出、无截断。
   - 管理员与普通用户登录切换后，菜单、存储、状态标示、操作按钮完全符合权限矩阵且无残留状态。
   - 亮/暗模式与中/英文实时切换正常，后端错误 key 全部可正确翻译。
