# Flutter 客户端

用 Flutter 交付 Android、iOS 与 Web，Android 为主战场。解析逻辑用 Dart 实现（语义对齐服务端 TypeScript 适配器），Android / iOS 共用同一份本地解析器。

## 现状

**Android 优先，Phase 4 基本完成**：本地 Dart 五平台解析器（抖音 / 快手 / B 站 / 百度 / 微博）（不依赖 WebView / 本地 JS 引擎）、`MediaPlan`、下载项选择与体积显示、分块下载 / 断点续传、任务队列（暂停 / 恢复 / 重启恢复）、通知与前台服务、ffmpeg 合流 / 抽轨、下载目录设置、解析设置（画质 / 模板 / Cookie / 第三方）、解析与下载历史、书签 / 回收站 / HTML 导入导出 / 搜索 / 拖拽排序、JSON 工具、4 套内置主题与 `.tooltheme` / 主题色预设、可插拔 UI 动画与自定义预设、账号与书签 / Cookie 同步、固定签名 APK。图片支持长按 / 封面点按放大预览，封面弹窗可直接下载。

待做：真机回归、删除账号与级联清理；iOS / Web 在 Phase 6 / 7。完整能力见 `docs/plan.md`、`docs/architecture.md`、`docs/capabilities.md`。旧 Web 已冻结、解析服务仍在线，二者都不在本工程里开发；仓库结构与边界见根 `AGENTS.md`。语言与平台能力选择见 [`AGENTS.md`](AGENTS.md)。

## 关键约束

- **不用 WebView / 本地 JS 运行时**。Android / iOS 解析走 `lib/capabilities/parse/src/` 的 Dart 实现；Web 因平台接口无 CORS，计划走同源 `/api/direct`，不加载本地解析器。Web 解析在 Phase 7 才接入，当前是「不支持」桩。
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

用手机浏览器打开 `http://127.0.0.1:5199` 预览。APK 由 CI 构建。
