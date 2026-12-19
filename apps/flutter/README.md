# Flutter 客户端

用 Flutter 交付 Android、iOS 与 Web，Android 为主战场。解析逻辑用 Dart 实现（语义对齐服务端 TypeScript 适配器），Android / iOS 共用同一份本地解析器。

## 现状

**Android 优先，Phase 4 基本完成，Phase 7 Web 核心已实现**：本地 Dart 五平台解析器（抖音 / 快手 / B 站 / 百度 / 微博）（不依赖 WebView / 本地 JS 引擎）、`MediaPlan`、全部视频画质 / 音频格式选择与体积显示（视频 / 音频下载项各自勾选，选择器只改下载类型；默认勾选视频并保证带音轨，音频默认不勾选；图片保留整组全选）、分块下载 / 断点续传、任务队列（暂停 / 恢复 / 重启恢复）、通知与前台服务、ffmpeg 合流 / 抽轨、只下载其中一段（视频 / 音频片段：Dart 本机 Range 代理按需读取 + ffmpeg 无损复制，服务器不支持 Range 时回退完整下载后裁剪；Web 隐藏入口）、下载目录设置、解析设置（默认画质 / 模板 / Cookie / 第三方）、解析与下载历史、书签 / 回收站 / HTML 导入导出 / 搜索 / 拖拽排序、JSON 工具、4 套内置主题与 `.tooltheme` / 主题色预设、可插拔 UI 动画与自定义预设、账号与书签 / Cookie 同步、删除账号与级联清理、固定签名 APK。图片支持长按 / 封面点按放大预览，封面弹窗可直接下载。

Web 端复用同一套 Flutter 页面与能力接口：解析调同源 `/api/direct`；设置、书签、JSON、主题资源与历史存浏览器虚拟文件层（OPFS → IndexedDB → 会话内存）；下载由 `BrowserDownloader` 直接保存或新标签打开；账号用同源 HttpOnly Cookie；PWA 使用自定义 `sw.js` / `flutter_bootstrap.js`，构建用 `--no-web-resources-cdn` 将 CanvasKit 放本地以支持离线。

待做：真机回归；iOS 在 Phase 6；Web 真机（Android Chrome / iOS Safari）验收。本地 Playwright Chromium 冒烟已覆盖离线重载、存储回退、同源解析 / 下载与 Cookie 登录恢复。旧 Vue Web 已移除，解析服务仍在线并保留在同一仓库的 `apps/services/media-resolver`，与 Flutter 客户端按目录、依赖与部署隔离；仓库结构与边界见根 `AGENTS.md`。完整能力见 `docs/plan.md`、`docs/architecture.md`、`docs/capabilities.md`。语言与平台能力选择见 [`AGENTS.md`](AGENTS.md)。

## 关键约束

- **不用 WebView / 本地 JS 运行时**。Android / iOS 解析走 `lib/capabilities/parse/src/` 的 Dart 实现；Web 因平台接口无 CORS 走同源 `/api/direct`，不加载本地解析器。
- **代码优先用 Dart**。尽量用一套 Dart 代码实现各端通用能力；只有平台 API / 系统集成 / 原生 SDK / 性能敏感边界才用原生语言（Android Kotlin / Java，iOS Swift / ObjC），经 `lib/capabilities/` 抽象接入；详见 `AGENTS.md`。
- **依赖按体积决策**。预估增量 ≤ 2 MB 直接用，> 2 MB 先问；见 `AGENTS.md`。
- **平台差异只住 `lib/capabilities/`**。
- 主题包提供色板、尺寸 / 圆角、动效、图标与受控资源（字体 / 背景 / 预览 / 图标位图），不执行任意样式（见 `docs/theming.md`）。

## 开始阅读

1. `docs/plan.md` —— 阶段、验收标准、风险
2. `docs/architecture.md` —— 分层与解析链路
3. `docs/capabilities.md` —— 三端能力差异与降级
4. `docs/decisions.md` —— 关键决策

## 本机开发

这台机器没有显示器，也不跑 Gradle：

```bash
flutter run -d web-server --web-port 5199
```

用手机浏览器打开 `http://127.0.0.1:5199` 预览界面；解析需要同源 `/api/*` 代理（线上由 Cloudflare Pages 项目 `chengyu` 的 `web/_worker.js` 提供，后端地址从 Pages 环境变量 `RESOLVER_BASE_URL` 读取）。APK 由 CI 构建。
