# Zdir5 手机客户端 — 第二期开发方案（进阶能力与上架准备）

> 本文档定义第一期 MVP 完成并稳定运行后的第二期迭代范围。  
> 第二期完全复用第一期的网络、三层存储、权限控制与响应式底座，聚焦移动端高频进阶能力与正式上架准备。

---

## 1. 迭代目标与范围边界

### 1.1 本期目标
1. 补齐管理员高频使用的 Pro 进阶能力：**离线下载（aria2-next）**、**加密保险库（Vault）**。
2. 补齐移动端原生体验增强：**生物识别应用锁与隐私遮罩**、**系统“分享到 Zdir5”接收外部文件上传**、**后台传输保活增强**。
3. 完成 **App Store 与 Google Play 正式上架合规准备**。

### 1.2 明确延期 / Backlog（移动端低优先级，按需补齐）
以下两项手机端使用频次低，不阻塞第二期交付与上架：
- **系统状态监控（`GET /api/v1/system/status`）**：偏桌面运维监控，暂延期。
- **API Token 登录模式**：第一期已预留 `AuthStrategy` 扩展口，暂延期。

### 1.3 明确不做的范围（无第三期）
以下低频运维或强桌面操作功能不纳入移动端，继续在 Web 端使用：
- 公开入口管理
- 存储管理（新增/编辑/测试存储与 115 扫码授权）
- 跨云传输（rclone 定时同步任务与日志）
- Cloudflare 隧道管理
- 多用户后台管理
- 审计日志查看
- 站点全局设置与在线更新
- Office 文档在线渲染与免登录访客站点浏览

### 1.4 第二期导航架构与分阶路线
- **手机端（底部 5 Tab 悬浮胶囊，管理员）**：`文件` · `传输`（顶部分段：`本地传输` | `离线下载`）· `保险库`（独立直达）· `管理`（聚合：`分享`、`回收站`）· `设置`。
- **平板竖屏（`NavigationRail`）**：与手机保持一致的 5 项顶级导航。
- **平板横屏（分组侧栏）**：直接展开「常用空间」（文件 / 本地传输 / 离线下载 / 加密保险库）与「管理与分发」（分享 / 回收站），底部固定「设置」。
- **普通用户（严格隔离）**：维持 `文件` · `传输（仅本地）` · `账号` 3 项不变，不调用 `/api/v1/entitlements` 或任何管理员接口。
- **分阶实施顺序**：
  1. **阶段 1**：新导航壳重构 + Pro 权益中性提示组件 + 离线下载管理（P2-2）
  2. **阶段 2**：加密保险库 Vault + 生物识别应用锁与后台隐私遮罩（P2-1）
  3. **阶段 3**：系统分享接收（Share To Zdir5） + 后台传输保活增强（P2-5，不含 API Token 登录）
  4. **阶段 4**：App Store & Google Play 上架合规检查与正式签名构建

---

## 2. 功能模块详细规划

### P2-1：加密保险库（Vault）与生物识别安全
- **可见权限**：仅管理员（`role == 'admin'`），受 Pro 权益约束（非 Pro 或降级时只读/按后端 `read_only` 字段控制）。
- **核心接口**（均走管理员 Cookie + CSRF 通道，解锁后服务端维护独立 `vault` Cookie）：
  - 状态与密钥：`GET /api/v1/vault/status`、`POST /vault/init`、`POST /vault/unlock`、`POST /vault/lock`、`POST /vault/password`
  - 文件操作：`GET /vault/entries`、`GET /vault/search`、`POST /vault/directories`、`POST /vault/entries/move|copy|batch|batch-delete`、`DELETE /vault/entries`
  - 预览与传输：`GET /vault/content`、`GET /vault/text`、`POST /vault/upload`（≤5 MiB）、分片上传 `/vault/uploads`（>5 MiB）
- **移动端安全增强**：
  - 支持 **Face ID / Touch ID / 指纹** 本地应用锁（使用 `local_auth`），可选保护整个 App 或仅保护保险库入口，并支持生物识别快捷解锁保险库。
  - ~~App 进入后台时叠加模糊隐私遮罩~~（明确暂不做）。
  - 保险库预览与临时下载文件使用独立缓存目录，锁定保险库或退出登录时**立即清除**本地临时解密缓存。
  - 前端同步服务端 `remaining_seconds` 倒计时，闲置超时后自动回到锁定态。

### P2-2：离线下载管理（aria2-next）
- **可见权限**：仅管理员，受 Pro 权益约束。
- **核心接口**：
  - 引擎状态与控制：`GET /api/v1/downloads/engine`、`POST /downloads/engine/start`、`POST /downloads/engine/stop`
  - 任务管理：`GET /api/v1/downloads/tasks`、`POST /downloads/tasks`（支持 HTTP/HTTPS、磁力链接 Magnet、上传 `.torrent` 种子文件，支持选择本地存储与保存目录：存储根目录 `/` 或一级目录；旧版服务端不支持根目录时提示升级）、`POST /downloads/tasks/{gid}/pause|resume|retry`、`DELETE /downloads/tasks/{gid}`
- **移动端交互优化**：
  - 页面活跃时按 3–5 秒静默轮询进行中任务进度，离开页面或切后台立即停止轮询以省电省流量。
  - 支持从剪贴板智能识别 `magnet:?` / 下载链接并一键填充新建任务。

### P2-3：公开入口管理
- **可见权限**：仅管理员（且仅支持 `capabilities.public == true` 的存储根目录一级目录）。
- **核心接口**：
  - `GET /api/v1/public-entries`、`POST /public-entries`（将目录公开到主页）、`PATCH /public-entries/{id}`（失效公开入口重新指向）、`PUT /public-entries/{id}/password`（设置/清除访问密码）、`DELETE /public-entries/{id}`（取消公开）。
- **交互入口**：
  - 文件管理页根目录长按/更多菜单快捷「公开到主页 / 设置密码 / 取消公开」。
  - 独立「公开入口」汇总列表页，集中查看全部公开目录状态、复制公开地址及修复失效入口。

### P2-4：存储管理与系统状态监控
- **可见权限**：仅管理员。
- **存储管理**：
  - 接口：`GET /api/v1/storages`、`POST /storages`、`PATCH /storages/{id}`、`DELETE /storages/{id}`、连通性测试（`/storages/test`、`/test-webdav`、`/test-sftp`）、115 扫码授权会话（`POST/GET/DELETE /api/v1/oneonefive/auth-sessions`）。
  - 展示响应式存储卡片网格（支持查看类型、默认标记、访问地址、设为默认、编辑配置、安全移除确认；新增存储受免费/Pro 数量配额约束）。
- **系统状态监控**：
  - 接口：`GET /api/v1/system/status`
  - 原生卡片展示版本与运行时长、系统/架构、CPU 使用率（区分宿主机/容器限额）、系统负载、系统内存、Zdir 进程内存、托管扩展服务状态（`aria2-next` / `rclone` / `cloudflared`）以及磁盘挂载点容量使用率。
  - 页面挂载期间每 5 秒后台静默刷新，离开页面立即销毁定时器并中止在途请求。

### P2-5：移动端系统深度集成与登录扩展
1. **系统分享接收（Share To Zdir5）**：
   - iOS `Share Extension` + Android `ACTION_SEND / ACTION_SEND_MULTIPLE` Intent 接入。
   - 用户在微信、相册或系统文件管理器中选择文件/图片分享到 `Zdir5`，可直接选择目标服务器与目录加入上传队列。
2. **后台传输保活增强**：
   - Android 接入前台服务通知栏显示实时上传/下载进度与取消操作；iOS 对大文件下载/单文件直传接入 `URLSession` 后台传输能力，切后台时尽量维持传输不中断。
3. **可选 API Token 登录方式**：
   - 激活第一期预留的 `BearerTokenAuthStrategy`，允许用户在添加站点时选择「API Token 模式」（免图形验证码、无需每 7 天重登），自动按 Token 权限只展示对应可用功能（文件/分享/离线下载）。

---

## 3. App Store & Google Play 上架合规准备

1. **付费与 Pro 授权合规（重点）**：
   - iOS 端（App Store Guideline 3.1.1）**禁止**在 App 内放置跳转外部网站购买 Pro 授权的按钮或引导付费链接；非 Pro 提示页采用中性文案（仅说明“当前 Zdir5 服务器未启用此功能 / 需服务器具备对应授权”），不引导外部支付。
2. **权限声明与隐私清单**：
   - iOS 配置 `PrivacyInfo.xcprivacy`（声明 `UserDefaults`、文件时间戳等 Required Reason API）与中英文双语权限用途说明（相册、本地网络、Face ID）。
   - Android 按目标 SDK（API 34+）规范声明最小必要权限（照片/视频细粒度读取、前台服务类型声明、通知权限）。
3. **测试与审核准备**：
   - 准备 App Store / Google Play 审核专用演示 Zdir5 实例与测试账号（普通用户 + 管理员）。
   - 配置正式签名证书、发布构建脚本（`.ipa` / `.aab`）与崩溃/错误日志脱敏机制（严禁上报 Cookie、密码、Token 与用户私有文件路径）。

---

## 4. 第二期验收标准

- 保险库解锁/浏览/预览/上传/锁屏自动锁定与本地缓存清理流程完整，切后台无明文画面泄露。
- 离线下载、公开入口、存储管理与系统状态页面均按管理员权限隔离，普通用户不可见且无法通过深链进入。
- 从系统相册或其他 App 分享文件到 `Zdir5` 可正常入队并完成上传。
- iOS 与 Android 均能产出符合商店规范的 Release 包并通过基础隐私与安全扫描。
