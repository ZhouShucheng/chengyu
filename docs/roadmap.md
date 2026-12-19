# 当前架构与长期方向

> 阶段任务与验收在 [`apps/flutter/docs/plan.md`](../apps/flutter/docs/plan.md)。本文只记整体架构、已上线能力和剩余方向，不重复 Flutter 的内部计划。

## 1. 当前架构

| 入口            | 解析在哪                       | 下载 / 合流            | 状态                   |
| --------------- | ------------------------------ | ---------------------- | ---------------------- |
| Flutter Android | 设备本地 Dart 解析器           | Dart 分块下载 + ffmpeg | 现役，Phase 4 基本完成 |
| Flutter iOS     | 设备本地 Dart 解析器           | 计划 AVFoundation      | Phase 6，未开始        |
| Flutter Web     | 同源 `/api/direct`             | 浏览器保存 / 新标签    | 核心已实现，待真机验收 |
| 本机 / 云端服务 | `apps/services/media-resolver` | Node 分块下载 + ffmpeg | 在线                   |

- 服务端 / 云端使用 TypeScript 解析适配器；Flutter Android / iOS 使用同语义的 Dart 解析器，两侧用固定样本保持一致，**不用 WebView / 本地 JS 运行时**。
- Android 不再有 WebView、本地 HTTP 静态服务或 Node 运行时；旧实现已移除。
- 服务器只返回 JSON / 直链，不代理媒体字节。
- 解析服务同时支撑：Flutter Web 的 `/api/direct`、Flutter 的 `/api/plan`（可选）、历史旧 App 的 `/api/resolve`。
- 契约 `MediaPlan` 是统一下载计划；新增字段（如 `coverFileName`）必须同步 schema、TypeScript 类型、服务端、Dart 模型。

## 2. 已完成

### 解析服务

- 抖音 / 快手 / B 站 / 百度 / 微博视频、图文、实况解析；直链、计划、完整下载、DASH 合流、抽轨、封面。
- 分块下载、Range / 断点、429 / 5xx 退避、域名白名单、解析缓存、任务事件流。
- 账号与同步后端：邀请码注册、scrypt 密码、会话 Cookie / Bearer、书签同步、平台 Cookie 加密同步、删除账号与级联清理。
- 云端部署：Render + Turso；`ALLOW_SERVER_DOWNLOAD=0` 时只保留直链与计划。

### Flutter

- Phase 0 / 2 / 3 已完成，Phase 4 基本完成：本地 Dart 五平台解析器（抖音 / 快手 / B 站 / 百度 / 微博）、选择下载项（全部视频画质 / 音频格式选择器只改下载类型，视频与音频下载项各自勾选；默认勾选带音轨的视频，音频默认不勾选；设置仅决定默认选中，卡片改选优先；图片整组全选与封面预览）、任务（暂停 / 恢复 / 落盘）、通知与前台服务、解析 / 下载历史、下载目录设置、保存到系统下载、ffmpeg 合流 / 抽轨、>2 项 ZIP、解析设置、书签 / 回收站 / JSON、4 套内置主题（含默认日夜）、`.tooltheme`、主题尺寸 / 圆角 / 动效（含背景星点）/ 图标与资源（均含 SVG）、可插拔 UI 动画与自定义预设、账号与书签 / Cookie 同步、删除账号与级联清理、固定签名 APK。
- Web（Phase 7）核心已实现并完成本地 Playwright Chromium 冒烟：同源 `/api/direct` 解析、浏览器虚拟文件层（OPFS / IndexedDB / 内存回退）、`BrowserDownloader` 直接保存 / 新标签打开、同源 Cookie 账号同步、自定义 PWA Service Worker（首次安装预缓存入口 / `main.dart.js` / CanvasKit / 字体）与 Cloudflare Pages 发布工作流（项目 `chengyu`，<https://chengyu-9of.pages.dev>）。
- 详见 `apps/flutter/docs/plan.md`。

### 已移除的旧实现

- 旧 Android 客户端已移除，源码备份在 `backup/2026-12-11`。
- 旧 Vue Web（`apps/web`）与 `packages/core` 已移除，源码备份在 `backup/2026-12-18-pre-vue-removal`；原 Pages 项目已退役，新站点为独立 origin，不继承旧站数据。

## 3. 剩余方向

1. **Flutter 真机回归**：五个平台、通知 / 前台服务、任务恢复、B 站 DASH、音频合流、下载目录、书签导入导出、主题切换与日夜默认、账号同步。
2. **Flutter Phase 5**：旧数据迁移、parity、覆盖安装验收、发布。
3. **Flutter Phase 6**：iOS（同语义 Dart 解析器 + AVFoundation）。
4. **Web 真机验收**：在 Android Chrome / iOS Safari 真机验收 PWA。解析后端与 Flutter 客户端保留在同一仓库的不同目录下（`apps/flutter` 与 `apps/services/media-resolver`），按目录、构建与部署隔离统一管理。

## 4. 长期原则

- 服务端与 Flutter 客户端各维护一份解析器（TypeScript / Dart），语义和固定样本对齐；平台改版需同步两侧。
- 不用 WebView；客户端解析全部用 Dart 完成。
- 媒体不中转；只消费平台 CDN 直链。
- 本机优先：解析、下载、历史、凭据默认留在设备。
- 云端只作为可选兜底；原始分享链接离开设备前必须让用户明确同意。
- 契约优先：字段变更三端一起改，新增可选字段不破坏旧客户端。
- Flutter 是唯一前端；旧 Vue Web 不再维护，Pages 发布项目为 `chengyu`。
- 单仓统一管理：客户端与解析后端分目录维护，不互相引用源码，只通过 HTTP JSON 与 `MediaPlan` 契约对齐；CI 与部署按路径隔离。

## 5. 相关文档

- Flutter 计划：[`apps/flutter/docs/plan.md`](../apps/flutter/docs/plan.md)
- Flutter 架构：[`apps/flutter/docs/architecture.md`](../apps/flutter/docs/architecture.md)
- 服务接口：[`apps/services/media-resolver/docs/api.md`](../apps/services/media-resolver/docs/api.md)
- 账号与同步：[`accounts-sync.md`](accounts-sync.md)
- 文档索引：[`README.md`](README.md)
