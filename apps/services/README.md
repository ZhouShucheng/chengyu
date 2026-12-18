# media-resolver 服务

本仓的 `apps/services/` 是解析服务集合，当前只有 `media-resolver`：抖音 / 快手 / B 站 / 百度 / 微博视频与图文解析、直链、下载，供 Flutter 客户端、旧 Web 和云端调用。服务端使用 Node 运行 TypeScript 解析器；Flutter Android / iOS 使用 `apps/flutter/lib/capabilities/parse/src/` 的同语义 Dart 解析器（固定样本对齐）；**不使用 WebView**。本机运行时只监听 `127.0.0.1`；云端部署时仍只返回 JSON / 直链，不代理媒体字节。

`/api/direct` 只解析并返回浏览器可用的直链，`/api/plan` 返回 Flutter / 旧 Web 共用的 `MediaPlan`，`/api/resolve` 建任务完成下载、合流和抽音频；`ALLOW_SERVER_DOWNLOAD=0` 可关闭完整下载，只保留直链和计划。

## 服务

| 服务             | 目录                           | 端口 | 说明                                                                                 |
| ---------------- | ------------------------------ | ---- | ------------------------------------------------------------------------------------ |
| `media-resolver` | `apps/services/media-resolver` | 8787 | 抖音 / 快手 / B 站 / 百度 / 微博视频与图文解析、直链、下载，供 Flutter / 旧 Web 调用 |

## 快速开始

在仓库根执行：

```bash
pnpm install
pnpm start:api
```

启动后会打印 Token，并写入 `apps/services/data/token.txt`。旧 Web 的「视频直链 → 设置」里填入地址 `http://127.0.0.1:8787` 和这个 Token；Flutter Android / iOS 在设备本地跑 Dart 解析器，不调用这个服务；Flutter Web 通过同源 `/api/direct` 代理访问这个服务（线上由 Cloudflare Pages Worker 转发）。

常用命令（在仓库根）：

```bash
pnpm dev:api        # 开发模式，自动重启
pnpm start:api      # 前台运行 media-resolver
pnpm test           # 单元测试
pnpm typecheck      # TypeScript 检查
pnpm lint           # ESLint
pnpm format         # Prettier 写入
pnpm format:check   # Prettier 只检查
```

## 目录

```text
apps/services/
├── media-resolver/        抖音 / 快手 / B 站 / 百度 / 微博解析、直链与下载服务
│   ├── src/               与平台无关的核心：配置、任务队列、HTTP 路由、直链探测
│   ├── douyin/            抖音适配器：短链、分享页、播放地址、下载、直链
│   ├── kuaishou/          快手适配器：短链、INIT_STATE、图集、下载、直链
│   ├── bilibili/          B 站适配器：视频、动态图文、DASH 合流、html5 直链
│   ├── baidu/             百度适配器：jsonData、视频 / 动态图文 / 百家号图文、下载、直链
│   ├── weibo/             微博适配器：组件接口 / 状态接口、视频 / 图文原图、下载、直链
│   ├── docs/              接口契约、平台探测记录
│   └── test/              单元测试（固定样本，不访问真实平台）
├── docs/                  端口分配、服务索引
├── data/                  Token、临时文件、ttwid 状态（不进 git）
└── .tools/                yt-dlp 等二进制（不进 git）
```

## 依赖

- Node >= 22.18（直接运行 TypeScript）
- `ffmpeg` / `ffprobe`：`apt-get install ffmpeg`；B 站 DASH 合流、抖音 / B 站抽轨、封面抽帧都会用到
- `yt-dlp`：装在 `apps/services/.tools/venv`；当前各平台都走官方 HTTP 接口，未使用

## 说明

- 抖音使用官方匿名访问标识 `ttwid` 和移动分享页 SSR 数据，不需要账号 Cookie 或浏览器。
- 快手使用移动分享页的 `window.INIT_STATE`，仍不需要 Cookie 或浏览器；请求分享页必须带 `Accept: */*`。
- 视频只下载平台提供的无水印源；抖音图文使用 `url_list`，不使用带 `~tplv-dy-water-v2` 的 `download_url_list`；快手图集使用 `ext_params.atlas.list`。
- 下载只做字节流复制：不转码、不二次有损压缩；平台下发的源本身可能已经是压缩/转码版本。
- 实况动图的静态原图匿名可取；真实动轨需要用户主动提供本人 Cookie，服务端才调官方详情接口，拿不到时只保留静态图并给出提示。
- 可选第三方解析 API 默认关闭；用户显式配置并确认隐私风险后，才在本地动图失败时作为最后兜底。
- 不绕过登录、付费或 DRM；只处理公开可访问内容，仅个人使用。
- B 站：匿名视频最高 720p；保存含 `SESSDATA` 的 Cookie 后取 1080p DASH，用 `ffmpeg -c copy` 无损合流。动态支持图文、视频分享和转发；纯文字 / 专栏返回无媒体。
- 平台改版导致失效时，先看 `apps/services/media-resolver/docs/probe-douyin.md` 或 `probe-kuaishou.md` 的排查顺序。

开发约定见 [`AGENTS.md`](AGENTS.md)。
