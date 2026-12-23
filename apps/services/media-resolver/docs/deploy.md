# 云端部署说明

解析服务默认只绑定 `127.0.0.1`。云端部署需要用户明确同意把 `HOST` 改成 `0.0.0.0`，并且必须通过反向代理提供 TLS；不要在未鉴权时监听公网。

## 直链模式环境变量

```bash
HOST=0.0.0.0                 # 仅云端且已确认鉴权 / TLS 时使用
PORT=8787
ALLOW_SERVER_DOWNLOAD=0      # 关闭 /api/resolve 和 /api/jobs/*，服务器零媒体流量
ALLOWED_ORIGINS=https://web.example.com
RATE_LIMIT_PER_MINUTE=60     # 每 IP 每分钟请求数，0 表示关闭
DATA_DIR=/srv/chengyu/data
DIRECT_TIMEOUT_MS=45000
```

`ALLOW_SERVER_DOWNLOAD=0` 时仍可用：

- `POST /api/direct`：Web 直链
- `POST /api/plan`：Flutter 客户端共用的 `MediaPlan`
- `/health`、`/api/config`

被关闭：

- `POST /api/resolve`
- `/api/jobs/*`（包括文件下载）

## Token

首次启动会在 `$DATA_DIR/token.txt` 生成 Token（权限 600）。所有 `/api/*` 都需要 `Authorization: Bearer <token>`；`/health` 不需要。不要把 Token 提交到 git 或写进前端仓库。

Flutter Android / iOS 默认在设备本地解析，不调用这个服务；Flutter Web 走 Cloudflare Pages 同源 `/api/direct`，由 Worker 代理访问。

## CORS

只放行实际使用的 Web 域名：

```bash
ALLOWED_ORIGINS=https://web.example.com,https://www.example.com
```

不要填 `*`。

## 免费方案对比

当前服务是长期运行的 Node / Fastify 进程，不是 Serverless 函数。只开直链模式时不需要 ffmpeg，512 MB 内存足够。

| 方案                        | 免费额度                                           | 是否常驻                             | 门槛 / 注意                                                     |
| --------------------------- | -------------------------------------------------- | ------------------------------------ | --------------------------------------------------------------- |
| Render Free                 | 512 MB / 0.1 CPU，750 实例小时/月，5 GB 出带宽     | 15 分钟无请求后休眠，约 1 分钟冷启动 | 不需要信用卡；最适合先跑通                                      |
| Koyeb Free                  | 1 个 Web Service，512 MB / 0.1 vCPU，100 GB 出带宽 | 1 小时无请求后缩到 0                 | 需要信用卡验证；无月小时上限                                    |
| Oracle Cloud Always Free    | 2 ARM OCPU / 12 GB，10 TB 出带宽，200 GB 存储      | 是                                   | 需要信用卡；Arm 容量可能不足；长期闲置可能被回收                |
| Cloudflare Tunnel           | 免费 HTTPS 隧道                                    | 取决于本机进程                       | 服务仍跑在本机 / 手机，环境被回收就断；只适合临时演示           |
| Cloudflare Workers / Vercel | 免费额度                                           | 按请求运行，非长驻进程               | Fastify 需要改写成 Serverless，B 站解析耗时也可能超时，暂不推荐 |

推荐顺序：

1. **先用 Render Free**：不绑卡、从 GitHub 直接部署，接受冷启动。
2. 愿意绑卡且想要更长常驻，用 **Koyeb Free**。
3. 想要一直在线、以后还想跑 ffmpeg，用 **Oracle Cloud Always Free** 自建小 VM。
4. Cloudflare Tunnel 只用于临时演示，不作为长期方案。

云端已具备：`RESOLVER_TOKEN` 固定 Token、客户端 120 秒冷启动超时、`BILIBILI_COOKIE` 环境变量。

## YouTube 音乐音频解析（可选）

YouTube 对音乐类内容要求 `poToken` / 签名，纯 Dart 客户端拿不到可播放地址。开启后由服务端
用 yt-dlp 换出地址，**客户端直连 CDN 取字节，服务端不转发媒体流量**（每次解析只有几 KB JSON）。

Dockerfile 已安装 `yt-dlp[default,deno]`：`default` 提供 EJS 签名求解脚本，`deno` 提供运行它
所需的 JS 运行时（**没有运行时时 YouTube 只返回 storyboard，一条音频格式都不会给**）。对应环境变量：

```bash
YTDLP_PATH=/usr/local/bin/yt-dlp          # 镜像内已设好，一般不用改
YOUTUBE_COOKIE=...                        # 与客户端粘贴的完整 Cookie 相同（含 SAPISID）
YOUTUBE_EXTRACT_TIMEOUT_MS=45000
YOUTUBE_SELFTEST_KEY=<随机短串>            # 只用于部署自检，可随时删除
YTDLP_PLAYER_CLIENT=                      # 可选，例如 web_safari,web
YTDLP_POT_BASE_URL=                       # 可选，自建 poToken provider 的地址
YTDLP_COOKIES_FILE=                       # 可选，直接给 Netscape Cookie 文件路径
```

- `YOUTUBE_COOKIE` 只写进 `$DATA_DIR/state/ytdlp-cookies.txt`（权限 600），不打印到日志。
- 没有 Cookie 时，音乐类视频会返回 `YOUTUBE_GATED`；公开视频仍可解析。
- 部署后先跑自检（浏览器直接打开，不占主 Token）：

```text
https://<服务名>.onrender.com/api/youtube/selftest?key=<YOUTUBE_SELFTEST_KEY>
```

看 `results[].probe.status`：`206` + 非零 `bytes` 表示地址在服务器侧可读；
`YOUTUBE_GATED` 表示还需要 Cookie 或换出口。

- 自检只做 512 字节 Range 探测，不会拉完整音频，几乎不产生出站流量。
- 仍返回 `YOUTUBE_GATED` 表示该出口 IP 被 YouTube 标记（常见于共享机房 IP），
  `poToken` 不能绕过 IP 级登录限制；可选自建 provider 后通过 `YTDLP_POT_BASE_URL` 接入，
  或把服务换到干净出口。

## Render Free 部署步骤

仓库根已有 `render.yaml` 和 `apps/services/media-resolver/Dockerfile`。

1. Render Dashboard → **New** → **Blueprint**，选择仓库 `ZhouShucheng/chengyu`；或 **New → Web Service → Docker**。
   - Dockerfile：`apps/services/media-resolver/Dockerfile`
   - Docker context：仓库根
   - Plan：Free
   - Health check：`/health`
2. 在环境变量里填：
   - `RESOLVER_TOKEN`：自己生成，例如 `openssl rand -base64 32`
   - `ALLOWED_ORIGINS`：Web 的 HTTPS 域名
   - `DIRECT_PROBE_ORIGIN`：Web 的 HTTPS 域名，用于直链 CORS 探测
   - `BILIBILI_COOKIE`：可选，B 站 1080P 需要含 `SESSDATA`
3. 首次部署完成后访问 `https://<服务名>.onrender.com/health`。
4. Render Free 15 分钟无请求会休眠，下次请求约 1 分钟冷启动；客户端已把默认超时放到 120 秒。
5. 在另一台公网 IP 的机器上跑 `verify-bilibili.mjs` 复测 B 站签名地址。
6. Web 不需要改解析地址：线上通过 Pages 同源代理访问；Android 内置模式也不改。只有脚本或外部客户端直接调 `https://<服务名>.onrender.com`，Token 用 `RESOLVER_TOKEN`。

注意：Render 免费实例的磁盘是临时的，`credentials.json` 会丢；B 站 Cookie 用 `BILIBILI_COOKIE` 环境变量，不要依赖文件。

## 单仓构建与部署隔离

仓库采用单仓结构：Flutter 客户端在 `apps/flutter`，解析后端在 `apps/services/media-resolver`，共享契约与 TS 类型在 `packages/contract` / `packages/media-core`。不拆分后端仓库，前后端通过目录、构建与部署隔离：

- `apps/services/media-resolver/Dockerfile` 只拷贝后端与共享包，根 `.dockerignore` 排除 `apps/flutter`。
- 根 `render.yaml` 与线上 `chengyu-resolver` 服务保留 `buildFilter.paths`（`apps/services/media-resolver/**`、`packages/contract/**`、`packages/media-core/**`、`package.json`、`pnpm-lock.yaml`、`pnpm-workspace.yaml`、`render.yaml`）；Render 自身的自动部署关闭。
- 根 `.github/workflows/ci.yml` 只监听后端、共享包与根构建文件，在 `main` 上质量门通过后使用仓库 secret `RENDER_API_KEY` 调用 Render API 触发后端部署；Flutter 或文档提交不会触发后端部署。Web 部署工作流只监听 `apps/flutter/**`。

## Cloudflare Pages 代理

Flutter Web 的 `/api/*` 与 `/health` 由 `apps/flutter/web/_worker.js` 同源转发到解析服务。Worker 从 Cloudflare Pages 项目环境变量 `RESOLVER_BASE_URL` 读取后端地址，production / preview 都需要配置（例如 `https://chengyu-resolver.onrender.com`）；未配置或地址无效时返回 500 `RESOLVER_NOT_CONFIGURED`，前端代码与 Worker 里不写死后端域名。

## 反向代理

- 必须 HTTPS（PWA Service Worker 和浏览器安全策略要求）。
- 只反代 `/api/*` 和 `/health`，不要开放 `DATA_DIR`。
- 限制请求体大小、连接数和超时。
- 日志不要打印完整分享链接、Cookie、Token。

## 限流

`RATE_LIMIT_PER_MINUTE` 是按请求 IP 的内存固定窗口计数；默认 0（关闭），云端建议 30–60。超过返回 `429 RATE_LIMITED`。多实例部署时需要在代理层做统一限流。

## B 站 1080P 跨 IP 验证

结论：**签名地址不绑定解析服务器 IP**。跨公网 IP 探测 1920×1080 DASH 视频 / 音频均返回 206，可以直接云上解析、设备下载。

需要复测时，在**另一台公网 IP 的机器**上执行：

```bash
RESOLVER_BASE=https://resolver.example.com \
RESOLVER_TOKEN=xxx \
node apps/services/media-resolver/scripts/verify-bilibili.mjs \
  --url 'https://www.bilibili.com/video/BVxxxxxxxx'
```

脚本会调用 `/api/plan`，再逐条 Range 探测返回的 CDN 地址。全部「可下载」即为正常；出现 403 说明平台改了策略，再考虑 B 站改客户端本地请求。

> 在与解析服务同一台机器上运行脚本只能验证同 IP 可用，不能排除 IP 绑定。

## 当前状态

- 仓库：GitHub `ZhouShucheng/chengyu`，`main`。
- 本机：`127.0.0.1:8787`，B 站 1080P DASH 视频 / 音频 206。
- Render Free 服务名 `chengyu-resolver`：`https://chengyu-resolver.onrender.com`，`/health` 200，`ALLOW_SERVER_DOWNLOAD=0`。
- B 站：匿名请求先取 `/x/frontend/finger/spi` 的 `buvid3` / `buvid4` 指纹（缓存 6 小时），412 时刷新重试；带 `SESSDATA` 的 Cookie 原样发送，不混匿名指纹。云端可返回 1920×1080 DASH；Cookie 过期后回落到匿名 480p。
- 抖音：云端探测 CDN 可能失败，但会返回播放地址；手机跟随 302 后 206。
- 快手：视频 / 音频直链从手机探测均 206。
- 公网 Web：`https://chengyu-9of.pages.dev`（Cloudflare Pages 项目 `chengyu`，首次部署由 Actions 自动创建）。Render 的 `ALLOWED_ORIGINS` 与 `DIRECT_PROBE_ORIGIN` 均为该域名，CORS 预检返回 `access-control-allow-origin`；改环境变量后需要触发一次部署才会生效。

## 账号与同步（`AUTH_ENABLED`）

未开启时行为与本机模式一致；开启需要外部 Turso 数据库：

```text
AUTH_ENABLED=1
TURSO_DATABASE_URL=libsql://...
TURSO_AUTH_TOKEN=...
INVITE_CODES=邀请码1,邀请码2
SYNC_ENCRYPTION_KEY=<openssl rand -base64 32>
TRUST_PROXY=1
LOGIN_RATE_LIMIT_PER_MINUTE=10
```

- 启动时幂等建表（`users` / `sessions` / `invites` / `user_data`），并把邀请码补进库。
- Web 走 Pages Worker 同源代理，会话是 `chengyu_sid` Cookie；App 用 `client: "app"` 登录拿 Bearer。
- 改环境变量后仍要手动触发一次部署才会生效。
- 当前状态：Render 已开启 `AUTH_ENABLED`，数据库为 Turso（Singapore）；邀请码与 `SYNC_ENCRYPTION_KEY` 只放在 Render 环境变量。
- 线上已验证：邀请码注册、Cookie 会话、`/api/auth/me`、书签 PUT / GET 与 409、App Bearer 下的 Cookie 加密存取与删除。
- 只把实际 Web 域名加进 `ALLOWED_ORIGINS`；旧 App 的 `18787` 已移除，不要再加。

## 环境变量

| 变量                          | 默认                    | 说明                                                |
| ----------------------------- | ----------------------- | --------------------------------------------------- |
| `HOST`                        | `127.0.0.1`             | 本机默认；云端容器配 `0.0.0.0`（需鉴权 / TLS）      |
| `PORT`                        | `8787`                  |                                                     |
| `RESOLVER_TOKEN`              | 空                      | 固定 Bearer Token，优先于 `token.txt`；云端机器调用 |
| `AUTH_ENABLED`                | 关                      | `1` 开启账号；本机 / App 本地模式保持关闭           |
| `TURSO_DATABASE_URL`          | 空                      | `libsql://...` 或测试用 `file:`                     |
| `TURSO_AUTH_TOKEN`            | 空                      | Turso 访问令牌                                      |
| `INVITE_CODES`                | 空                      | 逗号分隔的注册邀请码                                |
| `SESSION_TTL_DAYS`            | `30`                    | 会话有效期                                          |
| `SESSION_COOKIE`              | `chengyu_sid`           | 会话 Cookie 名                                      |
| `COOKIE_SECURE`               | 开                      | `0` 时允许 http 调试                                |
| `SYNC_ENCRYPTION_KEY`         | 空                      | 32 字节 base64，Cookie 同步用的 AES-256-GCM 密钥    |
| `TRUST_PROXY`                 | 关                      | `1` 时信任 `CF-Connecting-IP` / `X-Forwarded-For`   |
| `LOGIN_RATE_LIMIT_PER_MINUTE` | `10`                    | 登录 / 注册每 IP 每分钟尝试次数                     |
| `DATA_DIR`                    | `apps/services/data/`   | 临时文件、Token、会话状态                           |
| `MAX_FILE_MB`                 | `512`                   | 单个文件上限                                        |
| `JOB_TTL_MINUTES`             | `60`                    | 完成后保留时长                                      |
| `MAX_QUEUE`                   | `20`                    | 排队上限，超过返回 `BUSY`                           |
| `DOWNLOAD_CONNECTIONS`        | `4`                     | 分块下载并发数，`1` 关闭分块                        |
| `DOWNLOAD_CHUNK_MIN_MB`       | `4`                     | 小于该大小直接单流                                  |
| `DOWNLOAD_RETRIES`            | `2`                     | 单段重试次数                                        |
| `RESOLVE_CACHE_TTL_SECONDS`   | `300`                   | 解析缓存 TTL，`0` 关闭                              |
| `RESOLVE_CACHE_MAX`           | `50`                    | 解析缓存最大条目数                                  |
| `RATE_LIMIT_PER_MINUTE`       | `0`                     | 每 IP 每分钟请求上限，`0` 关闭                      |
| `RESOLVE_TIMEOUT_MS`          | `25000`                 | 解析（非直链）超时                                  |
| `DIRECT_TIMEOUT_MS`           | `45000`                 | 直链解析超时                                        |
| `DOWNLOAD_TIMEOUT_MS`         | `600000`                | 单次媒体下载超时                                    |
| `DIRECT_PROBE_ORIGIN`         | `http://127.0.0.1:5199` | 探测 CORS 时发送的 Origin                           |
| `ALLOW_SERVER_DOWNLOAD`       | 开启                    | `0` 关闭完整下载，只留直链                          |
| `FFMPEG_PATH`                 | `ffmpeg`                | Node 宿主使用的 ffmpeg 路径                         |
| `FFPROBE_PATH`                | `ffprobe`               | 读取实际分辨率                                      |
| `APP_DOWNLOAD_URL`            | 空                      | 历史兼容字段（旧 Web 已移除）                       |
| `ALLOWED_ORIGINS`             | 5199 的本地地址         | CORS 白名单；只列实际 Web 域名                      |
| `DOUYIN_COOKIE`               | 空                      | 抖音实况动图凭据，覆盖文件                          |
| `KUAISHOU_COOKIE`             | 空                      | 快手实况动图凭据，覆盖文件                          |
| `BILIBILI_COOKIE`             | 空                      | B 站 1080p 凭据，覆盖文件                           |
| `THIRD_PARTY_API_URL`         | 空                      | 第三方兜底地址，启用时覆盖文件                      |
| `THIRD_PARTY_API_KEY`         | 空                      | 第三方兜底密钥，覆盖文件                            |
| `THIRD_PARTY_ENABLED`         | 空                      | `1` / `true` 启用第三方兜底                         |
