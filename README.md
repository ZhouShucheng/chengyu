# 成屿（chengyu）

自用的单仓项目。现役客户端是 **`apps/flutter`**：一套 Dart 代码覆盖 Android / iOS / Web，Android 优先。解析逻辑在 Android / iOS 用 Flutter 内的 Dart 实现，语义与服务端 `apps/services/media-resolver` 的 TypeScript 适配器保持一致；设备本地解析与下载，媒体由设备直连平台 CDN。Flutter Web 复用同一套 Flutter 页面与主题，解析走同源 `/api/direct`，数据存浏览器虚拟文件层（OPFS / IndexedDB 并兼容旧 Web localStorage 键），下载由浏览器直接保存或新标签打开。

旧 Vue Web 与旧 Android 客户端源码已移除，分别备份在 `backup/2026-12-18-pre-vue-removal` 与 `backup/2026-12-11`。Cloudflare Pages 站点为 <https://chengyu-9of.pages.dev>（项目 `chengyu`），由 `.github/workflows/deploy-web.yml` 自动创建并部署 Flutter Web。

## 目录

| 目录                           | 说明                                                                          |
| ------------------------------ | ----------------------------------------------------------------------------- |
| `apps/flutter`                 | 现役客户端：Dart / Android / iOS / Web；当前能力与计划见其 `README` / `docs/` |
| `apps/ios`                     | 归档占位；iOS 由 Flutter Phase 6 交付，不在这里开发                           |
| `apps/services/media-resolver` | 解析服务（端口 8787）：TypeScript 解析、直链、计划与完整下载                  |
| `packages/contract`            | `MediaPlan` JSON Schema 与契约测试                                            |
| `packages/media-core`          | TypeScript 契约类型、错误映射、格式化、解析客户端（Dart 语义参考）            |
| `docs`                         | 文档索引、路线图、账号与同步等跨目录专题                                      |

## 快速开始

```bash
pnpm install

# 解析服务（默认 127.0.0.1:8787；首次启动会打印 Token 并写入 apps/services/data/token.txt）
pnpm start:api

# Flutter Web 界面预览（手机浏览器打开 http://127.0.0.1:5199）
cd apps/flutter
flutter pub get
flutter run -d web-server --web-port 5199
```

Flutter Web 解析走同源 `/api/direct`，本地 `flutter run -d web-server` 没有同源代理时只适合预览界面；线上由 Cloudflare Pages 项目 `chengyu` 的 Worker（`apps/flutter/web/_worker.js`）代理 `/api/*` 与 `/api/edge-redirect`。

## 文档入口

- 仓库规则与目录入口：[`AGENTS.md`](AGENTS.md)
- 全部文档索引：[`docs/README.md`](docs/README.md)
- Flutter：[`apps/flutter/AGENTS.md`](apps/flutter/AGENTS.md)、[`apps/flutter/README.md`](apps/flutter/README.md)、[`apps/flutter/docs/plan.md`](apps/flutter/docs/plan.md)
- 解析服务：[`apps/services/AGENTS.md`](apps/services/AGENTS.md)、[`apps/services/README.md`](apps/services/README.md)
- 当前架构与长期方向：[`docs/roadmap.md`](docs/roadmap.md)、账号与同步：[`docs/accounts-sync.md`](docs/accounts-sync.md)

## 说明

- 书签与 JSON 数据默认只在本机处理；账号同步由用户自愿开启。
- 下载只做字节流复制，不转码、不二次有损压缩；平台源本身可能是压缩 / 转码版本。
- release 侧载包固定用仓库内 `android/app/debug.keystore` 签名；APK 由 CI 构建，交付规则见 `apps/flutter/AGENTS.md`。
- 远程仓库为 GitHub `ZhouShucheng/chengyu`；只在用户明确要求时 push。
