# AGENTS.md — Zdir5 Mobile 开发协作指南

> 本文件面向所有后续开发与协作窗口，提供项目背景、架构约定与硬性红线。详细需求与接口规划见 `docs/`。

---

## 1. 项目概览

- **项目名称**：Zdir5 手机客户端（显示名 `Zdir5`，包名 / Bundle ID：`pro.zdir.mobile`）
- **项目目录**：Flutter 工程位于仓库根目录；`zdir5/` 是服务端（Go）与 Web 前端（Vue3）源码，**仅作只读参考**，已配置在 `.gitignore` 中，严禁修改 `zdir5/` 内任何文件。
- **规划文档**：
  - 第一期（MVP 核心）：`docs/01-phase-1-mvp.md`
  - 第二期（进阶与上架）：`docs/02-phase-2-advanced.md`
- **参考契约与视觉规范**：
  - 后端 OpenAPI：`zdir5/openapi/openapi.yaml`
  - 后端路由与权限：`zdir5/internal/httpapi/router.go`、`zdir5/internal/service/access.go`、`zdir5/internal/storage/storage.go`
  - 线上 API 文档：<https://www.zdir.pro/zh/api/>
  - 文件类型图标语义参考：`zdir5/docs/design/README.md`（移动端整体采用 **Cloud Air 现代原生风**，详细 Token 见 `docs/01-phase-1-mvp.md` 第 5 节）
  - 服务端错误文案参考：`zdir5/web/src/i18n/locales/zh-CN.json`、`en.json`

---

## 2. 硬性约束与红线

1. **100% 原生渲染，零 WebView**：禁止引入 WebView；Office 文档（`.docx`/`.xlsx`/`.pptx`）不做在线预览，仅提供详情、下载与系统打开/分享。
2. **双平台与平板兼容**：同时支持 iOS 与 Android；布局必须按断点适配手机（底部导航）、平板竖屏（`NavigationRail`）和平板横屏（侧栏 + Master-Detail 双栏）。
3. **双语与双主题（Cloud Air 视觉规范）**：全 App 支持简体中文 / 英文切换，以及亮色 / 暗色 / 跟随系统；采用 **Cloud Air 现代原生风**（品牌蓝 `#3B6EF6` / 暗色 `#638CFF`，大圆角 `16–18px` 分层卡片 + 轻漫射阴影、弱化硬边框、手机端悬浮胶囊底部导航栏、护眼深碳灰暗色画布 `#0D1015`、平板轻盈同色侧栏；文件类型图标色彩语义沿用 Zdir5 体系，拒绝廉价高饱和渐变）。
4. **网络与安全**：允许局域网/内网明文 HTTP 访问；HTTPS **严格校验系统证书**，禁止写全局忽略 SSL 证书错误的逻辑。严禁在日志、SQLite 或明文偏好中保存密码、Cookie、CSRF 或 Token。
5. **不做未规划范围**：一期不做免登录访客页、不做 API Token 登录 UI（仅保留认证抽象扩展口）；整体仅分一、二两期，不引入第三期低频后台运维功能。
6. **后续上架合规意识**：不在 iOS 界面中放置引导外部购买 Pro 授权的跳转链接。
7. **原生代码修改规范（`android/`、`ios/`）**：修改任何 Android/iOS 原生代码（如 `MainActivity`、`AppDelegate`、生命周期钩子、原生插件桥接）前，**必须先阅读对应父类、Flutter Embedding 或插件的实际源码**核实调用顺序与空安全前提，严禁凭方法签名（如 `@Nullable`）或外部搜索摘要推断；改动后除编译检查外，必须逐行核对生命周期与空指针边界，并明确要求在真机或模拟器完成启动验证。

---

## 3. 技术栈与存储分层

- **核心框架**：Flutter（Stable）+ `flutter_riverpod`（状态管理）+ `go_router`（路由与权限守卫）+ `dio` + `cookie_jar`（网络与会话）+ `flutter_localizations`（ARB 双语）
- **本地存储三层架构**：
  1. `flutter_secure_storage`：按 `serverId` 隔离存储 `zdir_session` Cookie、CSRF 等敏感凭据。
  2. `shared_preferences`：主题模式、语言、当前活跃站点 ID、列表/网格视图与排序偏好，以及匿名使用统计开关、随机安装 ID 与最近上报日期/状态（不含敏感凭据）。
  3. `drift`（SQLite）：多服务器配置（`servers`）、上传/下载断点续传队列（`transfer_tasks`）、最近浏览与搜索历史。

---

## 4. 后端契约与权限关键要点

- **响应信封**：`/api/v1/*` 统一返回 `{code, msg, data}`；`msg` 为 i18n key，客户端负责映射为中英文提示。
- **认证机制**：
  - 账号密码登录需先调 `GET /api/v1/auth/captcha` 获取一次性图形验证码；若登录返回 `requires_2fa = true`，再走 `POST /api/v1/auth/login/2fa`。
  - 会话通过 HttpOnly Cookie `zdir_session` 维持（默认 7 天）；所有写请求（非 `GET/HEAD/OPTIONS`）必须携带 `X-CSRF-Token`。
  - 认证层通过抽象接口 `AuthStrategy` 封装，保留未来扩展 Bearer API Token 的能力。
- **三维权限控制（必须严格落实）**：
  1. **角色（`admin` vs `user`）**：
     - 普通用户（`role == 'user'`）**只能**访问「文件」「传输」「账号与设置（含个人 WebDAV `/api/v1/account/webdav`）」，锁定专属 `storage_id` 与虚拟根目录，**隐藏**存储切换器、公开/分享状态列、分享管理、回收站与所有管理功能，且**不调用** `/api/v1/entitlements`。
     - 管理员（`role == 'admin'`）按分期开放全量入口，并加载 `/api/v1/entitlements` 判定 Pro 权益。
  2. **存储能力（`storage.capabilities`）**：上传/分片/直传、搜索、目录重命名/移动/复制、归档压缩解压、分享、回收站等按钮均按后端 `capabilities` 动态显隐。
  3. **上传路由规则**：S3 直传优先（跨源 `PUT` 严禁携带 Zdir Cookie/CSRF）；否则 `≤ 5 MiB` 走 `/upload`，`> 5 MiB` 走 5 MiB 分片 `/uploads` 并在 Drift 记录已传分片。
- **音视频直链**：私有文件音视频播放优先调用 `POST /api/v1/storages/{id}/file-links` 换取 24 小时临时直链，避免原生播放器 Cookie 兼容问题。

---

## 5. 代码结构、性能与注释规范

- **目录约定**：按 Feature-First 拆分 `lib/core/`、`lib/shared/`、`lib/features/`；UI 组件、状态 Notifier、Repository 与 API Client 清晰解耦，公共组件放 `shared/widgets/` 复用。
- **英文注释要求**：关键类、Repository/Service 公开方法、复杂状态机、网络拦截器、权限判断与分片传输逻辑**必须编写清晰的英文 Dartdoc 注释（`///`）**。
- **性能底线**：
  - 目录列表使用 `SliverList.builder` / `SliverGrid.builder` + 后端游标分页。
  - 图片缩略图启用磁盘缓存并按展示尺寸降采样。
  - 上传/下载全程流式处理，禁止将大文件整块读入内存；重计算/大文本解析放入 `Isolate`。
- **静态检查与分析配置**：
  - `analysis_options.yaml` 必须排除 `zdir5/**` 与生成文件（`*.g.dart`、`*.freezed.dart`）。
  - 每次功能提交前执行 `flutter analyze` 与相关 `flutter test`，确保零静态错误。
