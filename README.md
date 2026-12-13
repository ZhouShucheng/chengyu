# my-toolbox

一个自用的单仓项目。现役客户端是 **`apps/flutter`**：一套 Dart 代码覆盖 Android / iOS / Web，Android 优先。解析复用 `apps/services/media-resolver` 的 TypeScript 适配器；安卓 / iOS 在设备本地用 `flutter_js` 跑 parse bundle。Flutter Web 计划走同源 `/api/direct`，Phase 7 才接入；当前 Web 只能预览 UI。

旧的 Vue Web PWA 仍在线上（<https://my-toolbox-dm8.pages.dev>），但已冻结，只做直链和 JSON / 书签，只接受发版级修复。旧 Android 客户端源码已移除，备份在 `backup/2026-12-11`。

长期阶段与验收见 [`apps/flutter/docs/plan.md`](apps/flutter/docs/plan.md)；仓库规则见 [`AGENTS.md`](AGENTS.md)。

## 当前状态

Flutter Phase 2 / 3 已完成，Phase 4 基本完成：

- 解析宿主与异步桥、错误模型、`MediaPlan`、分块下载器、解析信息与选择下载、任务队列（暂停 / 恢复 / 重启恢复）、通知与前台服务、解析历史、下载历史、保存到系统下载、ffmpeg 合流 / 抽轨、>2 项 ZIP、固定签名 APK
- 解析设置：画质上限、文件名模板、平台 Cookie（Keystore）、第三方兜底
- 书签树 / 回收站 / HTML 导入导出 / 搜索 / 拖拽排序 / 批量操作、JSON 工具
- 浅色 / 深色 / 像素深 / 浅 4 套内置主题（浅色、深色仿 DeepSeek，分别为默认日间 / 夜间主题）、`.tooltheme` 导入 / 导出 / 删除、账号与书签 / Cookie 同步
- 待做：真机回归、字体全局表、主题预览图、iOS、Web PWA

APK 由 CI 构建，复制到 `/storage/emulated/0/Download/OpenCode/my-toolbox-flutter-arm64.apk`。

## 包含什么

| 目录                           | 说明                                                                 |
| ------------------------------ | -------------------------------------------------------------------- |
| `apps/flutter`                 | 现役客户端：Android / iOS / Web（Phase 2）                           |
| `apps/web`                     | 冻结的旧 Web PWA：直链 + JSON / 书签，只接受发版级修复               |
| `apps/ios`                     | 归档占位；iOS 由 Flutter Phase 6 交付，不在这里开发                  |
| `apps/services/media-resolver` | 解析服务，端口 8787，提供直链、计划和完整下载接口                    |
| `packages/contract`            | `MediaPlan` JSON Schema 与契约测试                                   |
| `packages/media-core`          | TypeScript 契约类型、错误映射、格式化、解析客户端（Dart 侧语义参考） |
| `packages/toolbox-core`        | 书签树、回收站、JSON 校验 / 格式化纯函数（当前由旧 Web 使用）        |

媒体字节永远由设备直连平台 CDN；解析服务器只返回地址。云端可设 `ALLOW_SERVER_DOWNLOAD=0` 关闭完整下载，只保留直链和计划。Flutter Web 解析尚未接入（Phase 7）。

## 快速开始

```bash
pnpm install

# 终端 1：解析服务
pnpm start:api

# 终端 2：Flutter Web 预览
cd apps/flutter
flutter pub get
flutter run -d web-server --web-port 5199
```

手机浏览器打开 `http://127.0.0.1:5199` 只能预览界面；Flutter Web 的解析（同源 `/api/direct`）计划 Phase 7，当前解析会返回「不支持」。旧 Web 开发服务器用 `pnpm dev:web`（5173）。

首次启动服务会打印 Token，写入 `apps/services/data/token.txt`。

## 常用命令

```bash
# 仓库根：TypeScript / 服务 / 旧 Web
pnpm test           # 旧 Web + 服务端 + 共享包测试
pnpm typecheck      # 旧 Web + 服务端 + 共享包类型检查
pnpm lint           # 旧 Web + 服务端 ESLint
pnpm format:check   # Prettier 只检查
pnpm dev:api        # 解析服务开发模式
pnpm dev:web        # 旧 Web 开发服务器（5173）
pnpm build:web      # 只构建旧 Web
pnpm smoke:web      # 旧 Web 的 Playwright 冒烟（需先 build）

# Flutter（在 apps/flutter 下）
flutter analyze
flutter test
flutter build web
flutter test --update-goldens
flutter run -d web-server --web-port 5199
```

本机网络有 IPv6 黑洞，安装依赖卡住时用：

```bash
NODE_OPTIONS="--dns-result-order=ipv4first --no-network-family-autoselection" \
  pnpm install --network-concurrency=1
```

## 目录

```text
apps/
├── flutter/                  现役客户端：Dart / Android / iOS / Web
│   ├── lib/                  app / features / core / capabilities
│   ├── third_party/ffmpeg/   ffmpeg 构建与产物
│   └── docs/                 计划、架构、能力、主题、测试、决策
├── web/                      冻结的旧 Vue PWA
├── ios/                      归档占位
└── services/
    ├── media-resolver/       抖音 / 快手 / B 站解析服务
    ├── data/                 Token、临时文件、平台凭据（不进 git）
    ├── .tools/               yt-dlp 等二进制（不进 git）
    └── docs/                 端口分配、服务索引
packages/
├── contract/                 MediaPlan 契约
├── media-core/               TypeScript 共享核心（Dart 参考）
└── toolbox-core/             书签 / 回收站 / JSON 纯函数
docs/
├── README.md                 文档索引
├── roadmap.md                当前架构与长期方向
└── accounts-sync.md          账号与数据同步
```

## 说明

- 书签与 JSON 数据默认只在本机处理；旧 Web 登录账号后可自愿开启书签同步。
- Flutter Android / iOS 不调用解析服务：解析在设备本地完成，媒体由设备直连 CDN。Flutter Web 的 `/api/direct` 在 Phase 7 接入。
- 下载只做字节流复制，不转码、不二次有损压缩；平台源本身可能是压缩/转码版本。
- release 侧载包固定用仓库内 `android/app/debug.keystore` 签名；这把 key 只用于侧载，不用于应用商店。之前 CI 每次生成新 key 导致签名不同，现在后续版本可直接覆盖安装；第一次切到固定 key 仍需卸载一次旧包。
- 远程仓库为 GitHub `ZhouShucheng/my-toolbox`；只在用户明确要求时 push。

开发约定见 [`AGENTS.md`](AGENTS.md)。
