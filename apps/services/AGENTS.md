# AGENTS.md

面向接手本仓库的 AI agent。这是**解析服务集合**（单仓的 `apps/services/`），当前有抖音 / 快手 / B 站媒体解析（`media-resolver`）。现役客户端是 `apps/flutter`（Android / iOS / Web，Phase 2），旧 Web `apps/web` 已冻结、只做直链。

## 维护规则

- 每个服务一个目录：`apps/services/<name>/`；端口从 `apps/services/docs/ports.md` 领取，不重复占用。
- 平台相关的解析代码放在服务目录下、以平台命名的子目录里，例如 `apps/services/media-resolver/douyin/`。加平台不改其他平台目录。
- 文档只在任务收尾更新一次；记录当前状态，不写变更日志。
- 提交前在仓库根跑：`pnpm format:check`、`pnpm lint`、`pnpm typecheck`、`pnpm test`。
- 远程仓库为 GitHub `ZhouShucheng/my-toolbox`；只在用户明确要求时 push。
- 解析与下载分离：适配器只做解析，网络、哈希、小状态读写通过 `src/host.ts` 的 `MediaHost` 注入；不要在新代码里直接 `import 'node:*'`。下载、合流、临时文件留在宿主侧（Node 或 Flutter 能力层）。Flutter 客户端在 `apps/flutter/lib/capabilities/parse/src/` 有同语义 Dart 解析器，两边用固定样本对齐；**不使用 WebView**。

## 关键规则

- 服务只绑定 `127.0.0.1`；除非用户明确要求并同意加鉴权 / TLS，不监听局域网或公网。云端直链部署见 `apps/services/media-resolver/docs/deploy.md`，需 `ALLOW_SERVER_DOWNLOAD=0`、Token、CORS 白名单和 `RATE_LIMIT_PER_MINUTE`。
- `apps/services/data/` 存 Token、临时文件、会话状态和用户主动提供的平台凭据，`apps/services/.tools/` 存二进制；两者都不进 git。
- 日志不打印完整分享链接、Cookie 值、Token。
- 下载只做字节流复制：不转码、不二次有损压缩；平台源本身可能是压缩/转码版本。
- 任何外部请求都必须走域名白名单；短链跳转逐跳校验，不允许任意 URL 代理。
- 平台接口只做「拿平台公开给匿名访问的数据」，不绕过登录、付费或 DRM；去水印只使用平台提供的干净源，不做像素处理。
- 实况动图需要用户主动提供本人平台 Cookie 时才调用需签名的官方详情接口；凭据只用于读取该用户可见的公开作品，不进日志、不回传前端。
- 第三方解析 API 只能由用户显式配置并确认隐私风险后作为最后兜底；默认关闭，原始分享链接会离开本机，不能静默启用。
- 账号与同步只在云端 `AUTH_ENABLED=1` 时启用；本机 / App 本地模式保持无登录，数据库只在开启时懒加载。平台 Cookie 同步只对 App scope 开放，服务端加密存储。
- 测试与真实平台解耦：单元测试用固定 HTML / JSON 样本；真实链接验证单独手工做，不写进常规测试。

## 常用命令

在仓库根执行：

```bash
pnpm install        # 安装依赖
pnpm dev:api        # 开发模式（自动重启）
pnpm start:api      # 前台运行 media-resolver
pnpm test           # 前端 + 服务端单元测试
pnpm typecheck      # 两端类型检查
pnpm lint           # 两端 ESLint
pnpm format         # Prettier 写入
pnpm format:check   # Prettier 只检查
```

只跑服务端：

```bash
pnpm -C apps/services/media-resolver test
pnpm -C apps/services/media-resolver typecheck
pnpm -C apps/services/media-resolver lint
```

本机网络有 IPv6 黑洞，安装依赖或访问平台卡住时用：

```bash
NODE_OPTIONS="--dns-result-order=ipv4first --no-network-family-autoselection" \
  pnpm install --network-concurrency=1
```

## 环境

- 运行在 Android 手机上的 Ubuntu（aarch64），无显示器；Node 24，pnpm 10。
- `ffmpeg` 已通过 apt 安装；`yt-dlp` 装在 `apps/services/.tools/venv`，当前三个平台都走官方 HTTP 接口，未使用。
- 内存有限：任务并发固定为 1，不要并行跑多个下载或 ffmpeg。
- 服务按需启动：OpenCode Mobile 的 Ubuntu 被系统回收后进程会停止，不做开机自启。

## 服务清单

| 服务           | 目录                           | 端口 | 说明                                                                         |
| -------------- | ------------------------------ | ---- | ---------------------------------------------------------------------------- |
| media-resolver | `apps/services/media-resolver` | 8787 | 抖音 / 快手 / B 站视频与图文解析、直链、计划、下载，供 Flutter / 旧 Web 调用 |

## 前端对接

- 客户端目录：`apps/flutter`（现役）；旧 Web：`apps/web`（冻结）。
- 接口契约在 `apps/services/media-resolver/docs/api.md`；影响 `/api/direct` 的改动才同步 `apps/web/docs/media.md`。
- 客户端只拿到任务状态和下载链接，不接触平台 Cookie 或临时文件路径。
