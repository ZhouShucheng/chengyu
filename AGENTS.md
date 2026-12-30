# AGENTS.md

面向接手这个单仓（monorepo）的 AI agent。本文只写跨目录约定和入口；各子目录的硬约束、命令与实现细节写在对应 `AGENTS.md` / `docs/` 里，改某目录前先读该目录规则。

## 目录与规则入口

| 目录            | 作用                                                                | 先读                                                                                                                       |
| --------------- | ------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `apps/flutter`  | 现役客户端：Flutter 3.50.3，Android 优先，随后 iOS / Web            | [`apps/flutter/AGENTS.md`](apps/flutter/AGENTS.md)、[`apps/flutter/README.md`](apps/flutter/README.md)                     |
| `apps/services` | 解析服务集合；当前 `media-resolver`（Node / TypeScript，端口 8787） | [`apps/services/AGENTS.md`](apps/services/AGENTS.md)、[`media-resolver/AGENTS.md`](apps/services/media-resolver/AGENTS.md) |
| `packages`      | 共享契约与类型：`contract` / `media-core`                           | [`packages/AGENTS.md`](packages/AGENTS.md)                                                                                 |
| `docs`          | 文档索引、长期路线图、账号与同步等跨目录专题                        | [`docs/README.md`](docs/README.md)                                                                                         |

- 总览与快速开始见 [`README.md`](README.md)；Flutter 阶段计划见 [`apps/flutter/docs/plan.md`](apps/flutter/docs/plan.md)。
- 旧 Android 客户端已移除，备份在 `backup/2026-12-11` 分支和用户备份目录；旧 Vue Web 已移除，备份在 `backup/2026-12-18-pre-vue-removal` 分支。

## 跨目录规则

- **客户端边界**：新功能一律做在 `apps/flutter`（Android / iOS / Web 都在这里）；旧 Vue Web 已移除，不恢复第二套 Vue 页面。
- **语言与平台能力（Flutter）**：**代码优先用 Dart 写，尽量用一套共享 Dart 代码覆盖 Android / iOS / Web 的通用能力；确实无法用 Dart 实现时才用其他语言**（Android Kotlin / Java，iOS Swift / ObjC）。平台 API / 系统集成 / 原生 SDK / 性能敏感边界通过成熟插件或 `lib/capabilities/` 抽象接入；不要为「纯 Dart」重复造平台能力，也不要把原生代码散落到页面。详细决策见 [`apps/flutter/AGENTS.md`](apps/flutter/AGENTS.md)。
- **客户端禁止 WebView / 本地 JS 引擎**：Flutter Android / iOS 解析走设备本地 Dart 解析器（`lib/capabilities/parse/src/`）；Flutter Web 走同源 `/api/direct`，不加载本地解析器。解析语义与服务端 TypeScript 适配器保持一致，平台改版时两侧同步修改并跑固定样本。
- **媒体字节不中转**：服务端 / 云端只返回 JSON / `MediaPlan` / 直链，媒体由设备直连平台 CDN；仅本机 / 云端 Node 的完整下载模式（`/api/resolve`）会在服务端落盘。
- **接口契约同步**：改 `MediaPlan` / 接口必须一起改 `packages/contract` schema、`packages/media-core/src/types.ts`、服务端 `src/plan.ts`、`apps/services/media-resolver/docs/api.md`、Dart `lib/core/media/plan.dart`；影响 `/api/direct` 时再同步 `apps/flutter/lib/capabilities/parse/direct_plan.dart`。
- **服务目录**：每个服务一个目录 `apps/services/<name>/`，端口从 [`apps/services/docs/ports.md`](apps/services/docs/ports.md) 领取；平台解析代码放在服务目录下以平台命名的子目录里（`douyin/`、`kuaishou/`、`bilibili/`），加平台不改其他平台目录。
- **主题与 UI 组件**：组件化 + 令牌化 + 插槽；具体强制规则见 [`apps/flutter/docs/theme-rules.md`](apps/flutter/docs/theme-rules.md)。
- **每轮完成即推送并构建 APK**：远程仓库为 GitHub `ZhouShucheng/chengyu`，不要新建仓库。每轮对话完成修改或新功能后的固定收尾流程（无需用户再次提醒）：本地验证通过 → 本地提交 → 只 push 开发分支 `feat/flutter-rewrite`（不要自动 push `main`，`main` 的推送由用户自行决定）→ 等 CI 质量门、ffmpeg / split APK 构建通过 → 只将最新 `chengyu-flutter-arm64.apk` 复制到 `/storage/emulated/0/Download/OpenCode/`，保留旧版回退 APK，不附加其他 ABI 或额外版本文件。
- **文档维护**：文档在任务收尾统一更新一次，记录当前状态，不写变更日志；纯讨论 / 调研不改文档。文档按目录分层：根文档只留入口与跨目录约定，子目录规范写进对应 `AGENTS.md`，细节写进对应 `docs/`，不要在父级重复。

## 环境

- 运行在 Android 手机上的 Ubuntu（aarch64），无显示器；Node 24，pnpm 10，Flutter 3.50.3。
- 内存 / CPU 有限：任务并发固定为 1，不要并行跑多个下载、ffmpeg 或 Chromium；用完关掉临时服务。
- 服务按需启动：OpenCode Mobile 的 Ubuntu 被系统回收后进程会停止，不做开机自启。
- 本机网络有 IPv6 黑洞，安装依赖或访问平台卡住时在仓库根执行：

```bash
NODE_OPTIONS="--dns-result-order=ipv4first --no-network-family-autoselection" \
  pnpm install --network-concurrency=1
```

## 常用命令与完成标准

- 仓库根（解析服务 / 共享包）：`pnpm format:check`、`pnpm lint`、`pnpm typecheck`、`pnpm test`；启动与开发命令见 [`apps/services/AGENTS.md`](apps/services/AGENTS.md) 与 [`README.md`](README.md)。
- Flutter：命令、依赖审批、APK 交付与完成标准全部见 [`apps/flutter/AGENTS.md`](apps/flutter/AGENTS.md)，在 `apps/flutter` 下执行。
- 改根级 TS / 服务 / 共享包：跑 `pnpm format:check && pnpm lint && pnpm typecheck && pnpm test`。改 UI 追加 golden 与真机验证。

## CI

- `.github/workflows/flutter.yml`：Flutter quality / Web 构建、ffmpeg 构建、split APK。
- `.github/workflows/ci.yml`：TypeScript / 解析服务 / 共享包的质量门。
- `.github/workflows/deploy-web.yml`：Flutter Web 发布（format / analyze / test / build 后，首次自动创建并部署到 Cloudflare Pages 项目 `chengyu`）。
