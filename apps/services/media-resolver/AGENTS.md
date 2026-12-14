# media-resolver

抖音、快手、B 站视频 / 图文解析与下载服务。旧 Web 用 `POST /api/direct` 取浏览器可用直链（Flutter Web 计划 Phase 7 接入）；Flutter Android / iOS 用 `POST /api/plan` 取 `MediaPlan`（也可选云端兜底），本地完成解析与下载；`POST /api/resolve` 用于本机 / 旧 App 的完整下载、合流和抽音频。

## 结构

```text
server.ts            启动入口：建目录、读 Token、起队列、监听 8787
src/                 与平台无关的核心：配置、凭据、错误、任务队列、HTTP 路由、分块下载、解析缓存、直链探测（direct.ts）、命名映射（naming.ts）、宿主接口（host.ts / host-node.ts）
src/parse-entry.ts   可移植解析入口；esbuild 打成 IIFE 后由 Flutter 的 QuickJS / JSC 运行
src/parsers.ts       纯解析器注册表（不含下载）
src/db.ts            账号数据库（libsql / Turso），只在 AUTH_ENABLED 时加载
src/auth/            注册、登录、账号资料 / 修改密码、scrypt 密码、会话 Cookie / Bearer
src/sync/            书签与平台 Cookie 同步、AES-256-GCM 加密
douyin/              抖音适配器（短链、分享页、播放地址、实况动图、下载、直链）
kuaishou/            快手适配器（短链、INIT_STATE、图集、实况动图、下载、直链）
bilibili/            B 站适配器（短链、视频、动态图文、DASH 合流、下载、html5 直链）
docs/                接口契约、探测记录
test/                单元测试（固定样本，不访问真实平台）
```

新增平台时在 `apps/services/media-resolver/<platform>/` 下写解析器与下载器，并在 `src/parsers.ts`（解析）和 `src/adapters.ts`（下载）注册；不改 `src/` 里的队列和路由。

## 直链模式

`POST /api/direct` 只解析、不建任务、不落盘。`options.direct` 为 true 时：

- 三个平台都跳过 Cookie、第三方兜底和实况动图探测，强制匿名；
- 每个条目填 `direct.openUrl`（新标签 / 播放器）与可选的 `direct.fetchUrl`（`ACAO: *`）、`size`；
- 拿不到地址时填 `reason`（`REFERER_REQUIRED` / `AUDIO_REQUIRES_FFMPEG` 等）；
- 文件名由 `src/direct.ts` 用与完整模式相同的模板渲染。

平台细节：

- 抖音：`play` 接口的 302 没有 CORS，`douyin/direct.ts` 在服务端跟到最终 CDN；最终地址拒绝任何 Referer，前端必须用 `no-referrer`。媒体白名单包含 `bdcgslb.com`。云端机房 IP 探测 CDN 可能失败：只要已经跟到 CDN，仍把 CDN 地址作为 `fetchUrl` 交给设备直接下载；连第一跳都失败时只给播放地址，由设备跟随跳转（Web 另有同源边缘函数代跟 302）。
- 快手：CDN 地址可直接打开和 fetch；图片节点 `p6 / p17 / p24` 可能没有 CORS，`kuaishou/direct.ts` 会改用 `p3 / p2 / p1`。
- B 站：`bilibili/direct.ts` 用 `fnval=1&platform=html5&high_quality=1` 取匿名 720P，节点轮换且只有部分带 CORS，最多重试 4 次；1080P DASH 不返回，只给 `notices`。

`ALLOW_SERVER_DOWNLOAD=0` 时 `/api/resolve` 和 `/api/jobs/*` 全部返回 `403 SERVER_DOWNLOAD_DISABLED`，用于云上直链部署；默认开启，`/api/config` 暴露 `serverDownload`。直链模式绝不由服务器转发媒体字节。

## 计划模式（`/api/plan`）

`POST /api/plan` 返回 Flutter / 旧 Web 共用的 `MediaPlan`，请求体与 `/api/direct` 相同。`ResolveOptions.plan` 为 true 时：

- 不建任务、不落盘、不由服务端转发媒体字节；`ALLOW_SERVER_DOWNLOAD=0` 时仍可用。
- 允许读取平台凭据：B 站有 `SESSDATA` 时返回 DASH 视频 + 音频；抖音 / 快手可以做实况探测。
- 抖音 / 快手复用直链探测补 `url` 和大小；B 站视频 / 图片给 `referer` 请求头，抖音保持无 Referer。
- 输出 `assets[]`、`requiresMerge`、`headers`；抽轨音频的 `url` 为 `null`，用 `extractFromIndex` 指向视频项。
- `src/plan.ts` 负责映射；schema 在 `packages/contract`，客户端统一用 `packages/media-core` 的 `HttpResolver`。

下载只做字节流复制：不转码、不二次有损压缩；文件扩展名只按内容类型命名，不改变内容。平台源本身可能是压缩/转码版本。

`src/http-download.ts` 负责所有平台共用的下载：先 `Range: bytes=0-0` 探测，支持 Range 且文件大于 `DOWNLOAD_CHUNK_MIN_MB` 时按 4 路（可配）分块并发写 `.part`，检查点落 `.part.json`；分段失败从已写 offset 继续，429 / 5xx 退避重试；不支持 Range 或小文件自动回退单流。取消任务会清理 `.part`，服务启动时清理临时目录，因此不保证跨服务重启续传。各平台只提供带域名白名单的 `request` 回调和内容类型校验。

同分辨率选档优先级：AVC > HEVC > AV1 > VP9 > VP8（`src/codec.ts`）。快手 manifest 和 B 站 DASH 生效；抖音播放接口不暴露可选编码。

`src/resolve-cache.ts` 提供内存短时缓存（默认 5 分钟、最多 50 条），键包含平台、规范化链接、`maxHeight`、平台凭据版本和第三方配置版本。命中返回深拷贝；下载失败（`DOWNLOAD_FAILED` / `URL_EXPIRED` / `RATE_LIMITED` / `FFMPEG_FAILED`）时主动删除对应缓存。缓存不落盘，不记录完整链接。

解析代码通过 `MediaHost` 访问网络、哈希、状态与凭据；Node 宿主在 `src/host-node.ts`，Flutter 宿主在 `apps/flutter/lib/capabilities/parse/`（QuickJS 异步桥 + Dart HTTP）。`pnpm build:parse` 产出 ESM 与 IIFE 两份 bundle，并检查产物不含 `node:` / `require(` / `process.` / `Buffer.`；文件名生成也会在无 `Buffer` 的 VM 上下文里跑固定样本。

任务事件：`GET /api/jobs/:id/events` 返回 NDJSON，连接后立即推当前 `job`，进度变化时继续推，终态推最后一条并关闭；每 15 秒心跳。`GET /api/jobs/:id` 保留，作为前端事件流断开后的低频轮询兜底。

错误统一带 `action` / `retryable` / `hint`（`src/errors.ts`）；前端据此显示「去设置 / 配置 Cookie / 改画质 / 改文件名模板 / 重新解析」等按钮。新增细分错误码：`URL_EXPIRED`、`RATE_LIMITED`、`FFMPEG_FAILED`、`DISK_FULL`。

音频作为额外 `kind: 'audio'` 条目提供，文件名 `<标题>_音频.m4a`。平台直给的标签为 `音频（AAC）`，无损抽轨的标签为 `音频（AAC_抽轨）`；直链下载失败降级到抽轨时标签也跟着改为抽轨。平台直给的音频流（快手 `soundTrack.audioUrls`、B 站 DASH `dash.audio`）按字节复制；抖音和 B 站渐进式没有独立音频地址，用 `ffmpeg -vn -c:a copy` 从同任务已下载的视频无损抽轨，不重新编码。没有本地视频时才临时下载一次源视频，用完删除。无音轨或抽轨失败只影响音频行，不影响已下载的视频。

实况动图也带音频：每个 motion item 后面追加一个抽轨音频项；快手实况没有动图轨时，仍用 `soundTrack` / `ext_params.single.music` 的音频作为直链音频项。实况结果的 `durationMs` 取动图片段时长之和，不是背景音乐时长（抖音动图片段本身通常只有 2–3 秒，`music.duration` 可能是几十秒）。

视频 / 实况结果提供封面下载，候选顺序：

- 抖音：`origin`（用户 Cookie + Web 详情接口，只取分辨率和长宽比合适的原图）→ `frame`（ffmpeg 从已下载视频抽帧）→ `thumb`（平台缩略图）
- 快手：`origin`（分享页原图）→ `origin`（带 Cookie 的 GraphQL 新签名地址）→ `frame`

任一候选成功即停止；全部失败只标记封面失败，不影响主媒体任务。纯图文不提供封面下载。所有 URL 候选先过平台媒体白名单；ffmpeg 抽帧在主媒体下载完成后串行执行，限时 30 秒。

媒体标签与文件名：视频标签用 `ffprobe` 读取实际分辨率（如 `720×922`），不再使用请求的 ratio；视频文件名也改用实测分辨率；文件名用清洗后的作品标题开头（话题保留文字，如 `#辣妹穿搭` → `辣妹穿搭`），封面加 `_封面` 后缀。

画质上限：`POST /api/resolve` 的 `maxHeight` 由 `src/quality.ts` 统一按画面短边筛选。所有可用档位都高于上限时报 `QUALITY_NOT_AVAILABLE`，不返回资源；上限高于平台最高档时返回最高档，并在结果的 `qualityNotice` 里给出提示。抖音按档位逐个探测并在失败时降档，快手 / B 站从一次性返回的档位列表里选最高。

文件名模板：`POST /api/resolve` 的 `fileNameTemplate` 由 `src/filename.ts` 校验和渲染，支持标题、作者、平台、类型、序号、清晰度标签、分辨率、下载日期时间、作品发布日期时间。最终改名在 `jobs.ts` 里等 `ffprobe` 测完分辨率后统一执行；标题过长优先截断标题，文件名主体最多 200 字节；重名自动加 `_2`。封面基础名固定为 `{platform}_{author}_{title}_{pubdate}` 再加 `_封面`，音频跟随视频模板主体加 `_音频`。`PUT /api/jobs/:id/file-names` 可对已完成任务立即重新命名，解析中的任务在完成时使用新模板。图文结果带 `archiveBase`（图片模板去掉序号），前端用它命名 ZIP。抖音 `create_time`、快手 `timestamp`、B 站 `pubdate` / `pub_ts` 转为 `publishedAt`；快手缺失时发布时间字段为空。

## 平台实现要点（抖音）

- 不需要账号 Cookie，也不需要浏览器。首次请求前用字节官方 `ttwid` 注册接口拿一个匿名访问 ID，缓存在 `apps/services/data/state/ttwid.json`，失效时自动重取一次。
- 短链 `v.douyin.com/...` 用 302 `Location` 展开，逐跳校验域名。
- 分享页 `https://m.douyin.com/share/{video|note|slides}/<id>` 的 `_ROUTER_DATA` 里有完整作品数据；`video/note/slides` 三种都试。
- 视频下载用 `aweme.snssdk.com/aweme/v1/play/?video_id=<uri>&ratio=1080p|720p|540p`，从高到低尝试；返回 `video/mp4` 才算成功。
- 图文只用 `images[].url_list`（无水印）。`download_url_list` 带 `~tplv-dy-water-v2`，是水印图，禁止使用。
- 实况动图：分享页只有静态图；真实动轨在 PC Web 详情接口 `aweme/v1/web/aweme/detail/`，匿名会被 Argus 拦截。用户配置 `DOUYIN_COOKIE`（需含 UIFID）后才能取，结果变成 `kind: live`。
- 实况识别只看 Web 详情的 `images[].video` / `live_photo_type` / `clip_type`；**不要用图片 URL 模板判断**，普通图文也会带 `tplv-dy-lqen-new`。未配置凭据或详情请求失败时按普通图文处理，不显示实况提示。
- 详情见 `docs/probe-douyin.md`。

## 平台实现要点（快手）

- 不需要 Cookie 或浏览器。分享页 `https://v.m.chenzhongtech.com/fw/photo/<id>`（备用 `m.gifshow.com`）里有 `window.INIT_STATE`。
- **请求分享页必须带 `Accept: */*`**；带 `text/html` 时页面返回 200 但 `INIT_STATE` 是空对象。
- `INIT_STATE` 顶层 key 被逐字符混淆，不按 key 取；递归查找带 `photoId` + `photoType` 的节点。
- 短链 `v.kuaishou.com/...` 302 展开，逐跳校验域名；长链 `/short-video/<id>`、`/fw/photo/<id>` 直接取 ID。
- 视频从 `manifest.adaptationSet[].representation[]` 按分辨率选，同分辨率优先 `avc`；`mainMvUrls[0]` 兜底。
- 图集用 `ext_params.atlas.list[]` 拼 `cdnList` 里的 host；单图用 `coverUrls[0]`。
- 实况动图：分享页只有静态图；匿名 GraphQL / REST 都要求验证码。用户配置 `KUAISHOU_COOKIE` 后调 `visionVideoDetail`，从 `photo.photoUrl` / `manifest` 取动轨；部分作品（如 `SINGLE_PICTURE`）平台返回 `status=208005` 且无 photo，按 `MOTION_NOT_FOUND` 降级。
- GraphQL 查询必须使用网页实际字段，不要写 `mainMvUrls` / `atlas`，否则服务端返回 400 并被误判为凭据失效。
- 本机网络会重置部分 `*.a.yximgs.com` 节点；图片在 `p6 / p17 / p24 / p3` 之间重试，封面也换到可用节点。
- 详情见 `docs/probe-kuaishou.md`。

## 平台实现要点（B 站）

- 短链 `b23.tv` / `bili2233.cn` 302 展开，逐跳校验只允许 B 站域名。
- 所有 `api.bilibili.com` 请求都带桌面 `user-agent`、`Referer`、`Origin` 和匿名 `buvid3` / `buvid4`（`x/frontend/finger/spi`，缓存 6 小时）；HTTP 412 时刷新指纹重试一次。机房 IP 缺指纹会被风控。
- 带 `SESSDATA` 的 Cookie 原样发送，不混入匿名指纹：B 站把会话绑定在浏览器自己的 `buvid3` 上。
- 匿名最多 480p；1080P DASH 需要有效 `SESSDATA`。
- 视频：`x/web-interface/view` 取标题、封面、作者、分 P；链接带 `?p=` 时只解析该 P，默认第 1 P。
- 匿名 `fnval=1` 给渐进式 MP4，最高 720p、单文件带音轨；保存 `BILIBILI_COOKIE`（含 `SESSDATA`）后改用 `fnval=16` DASH，按 `maxHeight` 用 `qn=120` / `116` / `74` 请求并取符合上限的最高分辨率，再用 `ffmpeg -c copy` 合流，失败回退渐进式。4K 需要账号本身有权限，否则平台回落到可用档。
- DASH 只做无损封装；分段 `durl` 用 `ffmpeg -f concat -c copy` 拼接。主地址不可达时按官方 `backup_url` 依次重试。
- 视频 CDN 必须带 `Referer: https://www.bilibili.com/`，只允许 `.bilivideo.com` / `.bilivideo.cn` / `.akamaized.net` / `.v.smtcdns.com` / `.edge.mountaintoys.cn`；图片只允许 `.hdslb.com`。B 站会在这些域名间轮换，`.bilivideo.com` 还可能 302 到 `.v.smtcdns.com`，白名单必须包含跳转目标。
- 动态：`x/polymer/web-dynamic/v1/detail`；DRAW / OPUS 取图片，AV 转视频解析，FORWARD 读 `item.orig`；WORD / ARTICLE / 直播分享返回 `NO_MEDIA`。
- 番剧、课程、充电专属、地区限制内容不绕过。
- 详情见 `docs/probe-bilibili.md`。

## 平台凭据

- 三种 Node 侧提供方式：`apps/services/data/state/credentials.json`（600）、`DOUYIN_COOKIE` / `KUAISHOU_COOKIE` / `BILIBILI_COOKIE` 环境变量、`/api/credentials` 本机 API（需 Bearer Token）。Flutter 客户端在设置页输入凭据，Android 存 AndroidKeyStore 并注入本地 parse bundle；不使用这里的 `/api/credentials`。
- `GET /api/credentials` 只返回配置状态，不返回 Cookie 明文；`PUT` / `DELETE` 写入或删除文件。
- 凭据只用于读取用户本人可见的公开作品；不要用于私密、付费或 DRM 内容，不写日志，不回传前端。
- 凭据缺失、失效或被风控时保留静态图，并在 `result.live` 里给出原因。

## 第三方兜底

- 默认关闭。用户配置 `baseUrl` + `apiKey`、勾选已知晓隐私风险后才启用；原始分享链接会发送给该服务。
- 仅本地实况动图失败时调用，顺序：匿名 → 本地 Cookie → 第三方。
- 请求 `POST baseUrl`，`Authorization: Bearer <key>`，body `{ url, platform }`；8 秒超时，不重试。
- 响应递归扫描常见视频字段；媒体 host 必须在平台 CDN 白名单或用户配置的 provider host 内。
- 失败只降级，不改变本地静态图结果；不实现自动过验证码。

## 环境变量

| 变量                          | 默认                    | 说明                                                |
| ----------------------------- | ----------------------- | --------------------------------------------------- |
| `HOST`                        | `127.0.0.1`             | 本机默认；云端容器按 `docs/deploy.md` 配 `0.0.0.0`  |
| `PORT`                        | `8787`                  |                                                     |
| `RESOLVER_TOKEN`              | 空                      | 固定 Bearer Token，优先于 `token.txt`；云端机器调用 |
| `AUTH_ENABLED`                | 关                      | `1` 开启账号；本机 / App 本地模式保持关闭           |
| `TURSO_DATABASE_URL`          | 空                      | `libsql://...` 或测试用 `file:`                     |
| `TURSO_AUTH_TOKEN`            | 空                      | Turso 访问令牌                                      |
| `INVITE_CODES`                | 空                      | 逗号分隔的注册邀请码                                |
| `SESSION_TTL_DAYS`            | `30`                    | 会话有效期                                          |
| `SESSION_COOKIE`              | `toolbox_sid`           | 会话 Cookie 名                                      |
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
| `DIRECT_PROBE_ORIGIN`         | `http://127.0.0.1:5173` | 探测 CORS 时发送的 Origin                           |
| `ALLOW_SERVER_DOWNLOAD`       | 开启                    | `0` 关闭完整下载，只留直链                          |
| `FFMPEG_PATH`                 | `ffmpeg`                | Node 宿主使用的 ffmpeg 路径                         |
| `FFPROBE_PATH`                | `ffprobe`               | 读取实际分辨率                                      |
| `APP_DOWNLOAD_URL`            | 空                      | Web「下载完整版 App」按钮链接                       |
| `ALLOWED_ORIGINS`             | 4173 / 5173 的本地地址  | CORS 白名单；只列实际 Web 域名                      |
| `DOUYIN_COOKIE`               | 空                      | 抖音实况动图凭据，覆盖文件                          |
| `KUAISHOU_COOKIE`             | 空                      | 快手实况动图凭据，覆盖文件                          |
| `BILIBILI_COOKIE`             | 空                      | B 站 1080p 凭据，覆盖文件                           |
| `THIRD_PARTY_API_URL`         | 空                      | 第三方兜底地址，启用时覆盖文件                      |
| `THIRD_PARTY_API_KEY`         | 空                      | 第三方兜底密钥，覆盖文件                            |
| `THIRD_PARTY_ENABLED`         | 空                      | `1` / `true` 启用第三方兜底                         |

## 运行

```bash
pnpm install
pnpm dev      # 自动重启
pnpm start    # 前台运行
```

首次启动会在 `apps/services/data/token.txt` 生成 Token 并打印一次；Web 需要它才能调用 `/api/*`。
