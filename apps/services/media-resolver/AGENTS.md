# media-resolver

抖音、快手、B 站、百度、微博视频 / 图文解析与下载服务。Flutter Web 用 `POST /api/direct` 取浏览器可用直链；Flutter Android / iOS 用 `POST /api/plan` 取 `MediaPlan`（也可选云端兜底），本地完成解析与下载；`POST /api/resolve` 用于本机 / 旧 App 的完整下载、合流和抽音频。

## 结构

```text
server.ts            启动入口：建目录、读 Token、起队列、监听 8787
src/                 与平台无关的核心：配置、凭据、错误、任务队列、HTTP 路由、分块下载、解析缓存、直链探测（direct.ts）、命名映射（naming.ts）、宿主接口（host.ts / host-node.ts）、YouTube 音频解析（youtube-audio.ts）
src/parse-entry.ts   解析入口（可打包为 JS bundle 供测试 / 其他 JS 宿主；Flutter 客户端已改用 Dart 解析器，不再加载）
src/parsers.ts       纯解析器注册表（不含下载）
src/db.ts            账号数据库（libsql / Turso），只在 AUTH_ENABLED 时加载
src/auth/            注册、登录、账号资料 / 修改密码、scrypt 密码、会话 Cookie / Bearer
src/sync/            书签与平台 Cookie 同步、AES-256-GCM 加密
douyin/              抖音适配器（短链、分享页、播放地址、实况动图、下载、直链）
kuaishou/            快手适配器（短链、INIT_STATE、图集、实况动图、下载、直链）
bilibili/            B 站适配器（短链、视频、动态图文、DASH 合流、下载、html5 直链）
baidu/               百度适配器（短链、视频 / 动态图文 / 百家号图文、jsonData 解析、下载、直链）
weibo/               微博适配器（组件接口、状态接口、视频 / 图文原图、下载、直链）
docs/                接口契约、探测记录
test/                单元测试（固定样本，不访问真实平台）
```

新增平台时在 `apps/services/media-resolver/<platform>/` 下写解析器与下载器，并在 `src/parsers.ts`（解析）和 `src/adapters.ts`（下载）注册；不改 `src/` 里的队列和路由。

## 直链模式

`POST /api/direct` 只解析、不建任务、不落盘。`options.direct` 为 true 时：

- 各平台都跳过 Cookie、第三方兜底和实况动图探测，强制匿名；
- 每个条目填 `direct.openUrl`（新标签 / 播放器）与可选的 `direct.fetchUrl`（`ACAO: *`）、`size`；
- 拿不到地址时填 `reason`（`REFERER_REQUIRED` / `AUDIO_REQUIRES_FFMPEG` 等）；
- 文件名由 `src/direct.ts` 用与完整模式相同的模板渲染。

平台细节：

- 抖音：`play` 接口的 302 没有 CORS，`douyin/direct.ts` 在服务端跟到最终 CDN；最终地址拒绝任何 Referer，前端必须用 `no-referrer`。媒体白名单包含 `bdcgslb.com` / `zjcdn.com`，下载器逐跳校验跳转域名。云端机房 IP 探测 CDN 可能失败：只要已经跟到 CDN，仍把 CDN 地址作为 `fetchUrl` 交给设备直接下载；连第一跳都失败时只给播放地址，由设备跟随跳转（Web 另有同源边缘函数代跟 302）。
- 快手：CDN 地址可直接打开和 fetch；图片节点 `p6 / p17 / p24` 可能没有 CORS，`kuaishou/direct.ts` 会改用 `p3 / p2 / p1`。
- B 站：`bilibili/direct.ts` 用 `fnval=1&platform=html5&high_quality=1` 枚举匿名渐进式 `720P / 480P / 360P` 实际可用档位，节点轮换且只有部分带 CORS，最多重试 4 次；1080P 及以上 DASH 需要完整版合流，直链模式只给 `notices`。
- 百度：媒体直链无需 Referer，视频与 `pics*.baidu.com` 图片带 `ACAO: *`；动态 / 图文原图在 `*.bdstatic.com` 无 CORS，直链模式改用带 CORS 的缩略图地址，计划 / 下载模式保留无水印原图并用原图作备用。
- 微博：视频与图片 CDN 都要求 `Referer: https://weibo.com/` 且不返回 `ACAO: *`；`weibo/direct.ts` 探测时携带 `referer` + UA，计划模式补精确大小，直链模式只给 `openUrl` 并标 `REFERER_REQUIRED`。

`ALLOW_SERVER_DOWNLOAD=0` 时 `/api/resolve` 和 `/api/jobs/*` 全部返回 `403 SERVER_DOWNLOAD_DISABLED`，用于云上直链部署；默认开启，`/api/config` 暴露 `serverDownload`。直链模式绝不由服务器转发媒体字节。

## 计划模式（`/api/plan`）

`POST /api/plan` 返回 Flutter 客户端的 `MediaPlan`，请求体与 `/api/direct` 相同。`ResolveOptions.plan` 为 true 时：

- 不建任务、不落盘、不由服务端转发媒体字节；`ALLOW_SERVER_DOWNLOAD=0` 时仍可用。
- 允许读取平台凭据：B 站有 `SESSDATA` 时返回 DASH 视频 + 音频；抖音 / 快手可以做实况探测。
- 抖音 / 快手 / 百度 / 微博复用直链探测补 `url` 和大小；B 站给 `referer` + 桌面 UA，快手给 `referer` + UA，微博给 `referer: https://weibo.com/` + UA，抖音 / 百度保持无 Referer。
- 输出 `assets[]`、`requiresMerge`、`headers`；抽轨音频的 `url` 为 `null`，用 `extractFromIndex` 指向视频项。
- `src/plan.ts` 负责映射；schema 在 `packages/contract`，客户端统一用 `packages/media-core` 的 `HttpResolver`。

下载只做字节流复制：不转码、不二次有损压缩；文件扩展名只按内容类型命名，不改变内容。平台源本身可能是压缩/转码版本。

`src/http-download.ts` 负责所有平台共用的下载：先 `Range: bytes=0-0` 探测，支持 Range 且文件大于 `DOWNLOAD_CHUNK_MIN_MB` 时按 4 路（可配）分块并发写 `.part`，检查点落 `.part.json`；分段失败从已写 offset 继续，429 / 5xx 退避重试；不支持 Range 或小文件自动回退单流。取消任务会清理 `.part`，服务启动时清理临时目录，因此不保证跨服务重启续传。各平台只提供带域名白名单的 `request` 回调和内容类型校验。

同分辨率选档优先级：AVC > HEVC > AV1 > VP9 > VP8（`src/codec.ts`）。快手 manifest 和 B 站 DASH 生效；抖音播放接口不暴露可选编码。

`src/resolve-cache.ts` 提供内存短时缓存（默认 5 分钟、最多 50 条），键包含平台、规范化链接、`maxHeight`、平台凭据版本和第三方配置版本。命中返回深拷贝；下载失败（`DOWNLOAD_FAILED` / `URL_EXPIRED` / `RATE_LIMITED` / `FFMPEG_FAILED`）时主动删除对应缓存。缓存不落盘，不记录完整链接。

解析代码通过 `MediaHost` 访问网络、哈希、状态与凭据；Node 宿主在 `src/host-node.ts`。Flutter Android / iOS 在 `apps/flutter/lib/capabilities/parse/src/` 用 Dart 维护同语义解析器（`ParseHost` + `ParseTransport`），固定样本与错误码两边对齐，平台改版需同步修改。`pnpm build:parse` 仍可产出 ESM 与 IIFE bundle 供 JS 宿主测试。

任务事件：`GET /api/jobs/:id/events` 返回 NDJSON，连接后立即推当前 `job`，进度变化时继续推，终态推最后一条并关闭；每 15 秒心跳。`GET /api/jobs/:id` 保留，作为前端事件流断开后的低频轮询兜底。

错误统一带 `action` / `retryable` / `hint`（`src/errors.ts`）；前端据此显示「去设置 / 配置 Cookie / 改画质 / 改文件名模板 / 重新解析」等按钮。新增细分错误码：`URL_EXPIRED`、`RATE_LIMITED`、`FFMPEG_FAILED`、`DISK_FULL`。

音频作为 `kind: 'audio'` 条目提供（每平台至少一条音频条目，B 站 DASH 返回 `dash.audio` / `dash.dolby.audio` / `dash.flac.audio` 全部音轨），文件名 `<标题>_音频.m4a`。客户端结果卡中视频与音频是独立下载项，勾选视频时 DASH 会自动临时合入音轨，仅勾选音频下载项才另存独立音频文件。平台直给的标签为 `音频（AAC）`，无损抽轨的标签为 `音频（AAC_抽轨）`；直链下载失败降级到抽轨时标签也跟着改为抽轨。平台直给的音频流（快手 `soundTrack.audioUrls`、B 站 DASH）按字节复制；抖音、B 站渐进式、百度和微博没有独立音频地址，用 `ffmpeg -vn -c:a copy` 从同任务已下载的视频无损抽轨，不重新编码。没有本地视频时才临时下载一次源视频，用完删除。无音轨或抽轨失败只影响音频行，不影响已下载的视频。

实况动图也带音频：每个 motion item 后面追加一个抽轨音频项；快手实况没有动图轨时，仍用 `soundTrack` / `ext_params.single.music` 的音频作为直链音频项。实况结果的 `durationMs` 取动图片段时长之和，不是背景音乐时长（抖音动图片段本身通常只有 2–3 秒，`music.duration` 可能是几十秒）。

视频 / 实况结果提供封面下载，候选顺序：

- 抖音：`origin`（用户 Cookie + Web 详情接口，只取分辨率和长宽比合适的原图）→ `frame`（ffmpeg 从已下载视频抽帧）→ `thumb`（平台缩略图）
- 快手：`origin`（分享页原图）→ `origin`（带 Cookie 的 GraphQL 新签名地址）→ `frame`
- 微博：`origin`（封面接口地址）→ `frame`（视频封面为页面封面图 `cover_image` / `page_pic`，带 Referer）

任一候选成功即停止；全部失败只标记封面失败，不影响主媒体任务。纯图文不提供封面下载。所有 URL 候选先过平台媒体白名单；ffmpeg 抽帧在主媒体下载完成后串行执行，限时 30 秒。

媒体标签与文件名：视频标签用 `ffprobe` 读取实际分辨率（如 `720×922`），不再使用请求的 ratio；视频文件名也改用实测分辨率；文件名用清洗后的作品标题开头（话题保留文字，如 `#辣妹穿搭` → `辣妹穿搭`），封面加 `_封面` 后缀。

画质与音频档位：`/api/direct` 与 `/api/plan` 返回平台实际可用的全部视频档位与音频流，每个候选带 `width` / `height` / `codec` / `bitrate`（可选）；`maxHeight` 只影响默认选择与 `qualityFallback`，不在解析阶段过滤掉更高档位，也不因全部档位高于上限报错。`POST /api/resolve` 的任务默认选档由 `src/jobs.ts` 的 `selectForJob` 处理：按画面短边选不超过 `maxHeight` 的最高档（同分辨率 AVC > HEVC > AV1 > VP9 > VP8，再比码率 / 大小）；全部高于上限时选最低可用档；上限高于平台最高档时返回最高档并设 `qualityNotice`（`HIGHER_CAP_FALLBACK`）。抖音按 `1080p / 720p / 540p` 逐个探测，快手列出 manifest 全部 representation，B 站 DASH 用 `qn=120` 列全部流、匿名渐进式枚举 `qn=64/32/16`。

文件名模板：`POST /api/resolve` 的 `fileNameTemplate` 由 `src/filename.ts` 校验和渲染，支持标题、作者、平台、类型、序号、清晰度标签、分辨率、下载日期时间、作品发布日期时间。最终改名在 `jobs.ts` 里等 `ffprobe` 测完分辨率后统一执行；标题过长优先截断标题并为扩展名 / `_封面` / `_音频` 预留空间，保留日期、分辨率、序号等后缀，文件名主体最多 200 字节；同一计划内以及最终改名时重名都自动加 `_2`、`_3`。封面基础名固定为 `{platform}_{author}_{title}_{pubdate}` 再加 `_封面`，音频跟随视频模板主体加 `_音频`。`PUT /api/jobs/:id/file-names` 可对已完成任务立即重新命名，解析中的任务在完成时使用新模板。图文结果带 `archiveBase`（图片模板去掉序号），客户端用它命名同名下载文件夹（旧版为 ZIP 主体）。抖音 `create_time`、快手 `timestamp`、B 站 `pubdate` / `pub_ts`、微博 `created_at` / `real_date` 转为 `publishedAt`；快手缺失时发布时间字段为空。

## 平台实现要点（抖音）

- 不需要账号 Cookie，也不需要浏览器。首次请求前用字节官方 `ttwid` 注册接口拿一个匿名访问 ID，缓存在 `apps/services/data/state/ttwid.json`，失效时自动重取一次。
- 短链 `v.douyin.com/...` 用 302 `Location` 展开，逐跳校验域名。
- 分享页 `https://m.douyin.com/share/{video|note|slides}/<id>` 的 `_ROUTER_DATA` 里有完整作品数据；`video/note/slides` 三种都试。
- 视频下载用 `aweme.snssdk.com/aweme/v1/play/?video_id=<uri>&ratio=1080p|720p|540p`，从高到低尝试；返回 `video/mp4` 才算成功。直链 / 计划模式探测全部 3 个 ratio 并作为画质候选返回（探测失败时仍给播放地址由设备跟随跳转）。
- 图文只用 `images[].url_list`（无水印）。`download_url_list` 带 `~tplv-dy-water-v2`，是水印图，禁止使用。
- 实况动图：分享页只有静态图；真实动轨在 PC Web 详情接口 `aweme/v1/web/aweme/detail/`，匿名会被 Argus 拦截。用户配置 `DOUYIN_COOKIE`（需含 UIFID）后才能取，结果变成 `kind: live`。
- 实况识别只看 Web 详情的 `images[].video` / `live_photo_type` / `clip_type`；**不要用图片 URL 模板判断**，普通图文也会带 `tplv-dy-lqen-new`。未配置凭据或详情请求失败时按普通图文处理，不显示实况提示。
- 详情见 `docs/probe-douyin.md`。

## 平台实现要点（快手）

- 不需要 Cookie 或浏览器。分享页 `https://v.m.chenzhongtech.com/fw/photo/<id>`（备用 `m.gifshow.com`）里有 `window.INIT_STATE`。
- **请求分享页必须带 `Accept: */*`**；带 `text/html` 时页面返回 200 但 `INIT_STATE` 是空对象。
- `INIT_STATE` 顶层 key 被逐字符混淆，不按 key 取；递归查找带 `photoId` + `photoType` 的节点。
- 短链 `v.kuaishou.com/...` 302 展开，逐跳校验域名；长链 `/short-video/<id>`、`/fw/photo/<id>` 直接取 ID。
- 视频列出 `manifest.adaptationSet[].representation[]` 全部可用档位（分辨率 / 编码 / 大小，同分辨率优先 `avc`）；无 manifest 时用 `mainMvUrls[0]` / `photoUrl` 兜底。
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
- 匿名渐进式用 `fnval=1` 枚举 `qn=64/32/16` 全部实际可用档位（720p / 480p / 360p，单文件带音轨）；保存 `BILIBILI_COOKIE`（含 `SESSDATA`）后改用 `fnval=16&qn=120` DASH，列出 `dash.video` 全部分辨率 / 编码与全部音频（AAC / E-AC-3 / FLAC）；客户端选档后用 `ffmpeg -c copy` 无损合流（音频下载项勾选时另存一条独立音频文件），失败回退渐进式。4K / 高码率音轨需要账号本身有权限，否则平台回落到可用档。
- DASH 只做无损封装；分段 `durl` 用 `ffmpeg -f concat -c copy` 拼接。主地址不可达时按官方 `backup_url` 依次重试。
- 视频 CDN 必须带 `Referer: https://www.bilibili.com/`，只允许 `.bilivideo.com` / `.bilivideo.cn` / `.akamaized.net` / `.v.smtcdns.com` / `.edge.mountaintoys.cn`；图片只允许 `.hdslb.com`。B 站会在这些域名间轮换，`.bilivideo.com` 还可能 302 到 `.v.smtcdns.com`，白名单必须包含跳转目标。
- 动态：`x/polymer/web-dynamic/v1/detail`；DRAW / OPUS 取图片，AV 转视频解析，FORWARD 读 `item.orig`；WORD / ARTICLE / 直播分享返回 `NO_MEDIA`。
- 番剧、课程、充电专属、地区限制内容不绕过。
- 详情见 `docs/probe-bilibili.md`。

## 平台实现要点（百度）

- 分享文案里的 `mr.baidu.com/r/...`、`ml.mbd.baidu.com/r/...` 短链 302 展开，逐跳只允许百度域名；最终页面是 `videoshare` / `videolanding`（视频）、`dtlandingshare`（动态图文）、`landingshare` / `baijiahao.baidu.com/s?id=...`（资讯 / 百家号图文）。
- 页面数据在 HTML 内嵌的 `window.jsonData` 或 `global.jsonData` 里，是合法 JSON；按 `{}` 配对提取，不执行页面 JS。页面用移动端 UA 请求，不需要 Cookie。
- 视频列出 `videoInfo.clarityArr[]`（`url`、`videoSize` MiB、`vodVideoHW`）全部清晰度与独立 `play_url`（按 URL 去重，不再按上限过滤）；竖屏用 `videoWidth < videoHeight` 把 `1920$$1080` 交换成 `1080×1920`。体积优先用直链探测 `Content-Range` 精确值，失败才用 `videoSize` 估算。MP4 自带 H.264 + AAC 音轨，额外音频项走抽轨。
- 动态图文取 `content.dt.image_items[]`，资讯图文取 `pageInfo.content.imglist`（可能是数组或下标对象）。`*.bdstatic.com` 的原图地址去掉 `x-bce-process` query 得到干净原图（无水印、原分辨率），保留带 CORS 的 `pics*.baidu.com` 地址作为 `fallbackSources` / `backupUrls`；缺少原图高度时按缩略图比例推导标签尺寸。
- 只用公开匿名数据；付费短剧 / 专栏、直播、无图片或无视频地址的作品返回 `NO_MEDIA`，不绕登录或付费墙。
- 详情见 `docs/probe-baidu.md`。

## 平台实现要点（微博）

- 分享文案里的 `video.weibo.com/show?fid=...`、`h5.video.weibo.com/show/...`、`weibo.com/tv/show/...` 走视频组件接口；`weibo.com/<uid>/<mid 或 mblogid>`、`m.weibo.cn/status|detail/<id>`、`weibo.com/?layerid=...` 走状态接口；`t.cn` 短链 302 逐跳展开，只允许微博域名。
- 视频组件接口 `POST h5.video.weibo.com/api/component?page=/show/<oid>` 必须带 `PAGE-REFERER: /show/<oid>`、`Referer` 与表单 `data=Component_Play_Playinfo`；状态接口 `GET m.weibo.cn/statuses/show?id=...` 带 `X-Requested-With: XMLHttpRequest` 与 `Referer: https://m.weibo.cn/`。都不需要账号 Cookie；返回 `ok: 0 / errno 20112 暂无查看权限` 时不绕过。
- 视频列出 `urls` 与 `stream_url` 全部不同分辨率（按 URL `template=宽x高` 解析实际分辨率并去重）；协议相对地址补 `https:`。额外音频项走 `AUDIO_REQUIRES_FFMPEG` 抽轨。
- 官方视频 CDN MP4 可能已把「微博视频号 @作者」水印烧进画面（样本确认在像素里），公开接口没有干净源；按规则不做裁剪 / 像素去水印，直接下载官方源并保留原水印。
- 图文取 `pics[].large.url`（`mw2000` 最大可用原图），`pics[].url`（`orj360`）作 `fallbackSources`；尺寸取 `large.geo`，缺失回退 `original`。图文不额外叠加水印。
- 媒体白名单：`*.sinaimg.cn`、`*.weibocdn.com`；下载必须带 `Referer: https://weibo.com/`，否则 403。CDN 不返回 `ACAO: *`，浏览器只能打开页面，App 走 `/api/plan` 的 `headers` 本地直连下载。
- 转发微博顶层无媒体时回退读取 `retweeted_status`；纯文字、直播、文章、无媒体地址返回 `NO_MEDIA`。详情见 `docs/probe-weibo.md`。

## YouTube 音频解析（服务端兜底，可选）

YouTube 对音乐类内容要求 `poToken` / 签名，客户端拿不到可播放地址。`src/youtube-nsig.ts`
提供「纯计算」求解：客户端把带未解 `n` 或 `signatureCipher`（`s`）的媒体地址与播放器 JS
地址发到 `POST /api/youtube/nsig`，服务端执行播放器 JS 返回可播放地址（`ciphers` 会一并
拼好 `sp` 参数与 `n`）；不接收 Cookie、不访问播放接口、不转发媒体字节，因此被标记的机房
出口也能用，播放器脚本与解按 `jsUrl` 缓存 6 小时，并缓存 EJS 预处理脚本供后续
挑战复用（原始脚本一次约 300 MB / 1.3 秒，复用约 94 MB / 0.3 秒）。求解器固定串行
（`src/serial-queue.ts`），512 MB 实例并发会被 OOM 杀掉。`src/youtube-audio.ts`
调用外部 `yt-dlp`（Dockerfile 安装 `yt-dlp[default,deno]`：EJS 负责解 `n` 签名，deno 提供其 JS 运行时；缺运行时只返回 storyboard）换出音频地址，`POST /api/youtube/audio`
只返回 `stream.url` / `headers` / `kind` / `expiresAt`，**不转发媒体字节**（客户端直连 CDN）。
解析器固定串行执行，单次超时 `YOUTUBE_EXTRACT_TIMEOUT_MS`；`YOUTUBE_COOKIE` 转成
`$DATA_DIR/state/ytdlp-cookies.txt`（600），错误统一映射为 `EXTRACTOR_UNAVAILABLE` /
`YOUTUBE_GATED` / `EXTRACTOR_FAILED` / `TIMEOUT`。`GET /api/youtube/selftest?key=` 用
`YOUTUBE_SELFTEST_KEY` 单独鉴权，在服务器侧对结果做 512 字节 Range 探测，用于部署后确认
「地址在服务器侧可读」；未配置该密钥时返回 404。细节见 `docs/api.md` 与 `docs/deploy.md`。

## 平台凭据

- 三种 Node 侧提供方式：`apps/services/data/state/credentials.json`（600）、`DOUYIN_COOKIE` / `KUAISHOU_COOKIE` / `BILIBILI_COOKIE` 环境变量、`/api/credentials` 本机 API（需 Bearer Token）。Flutter 客户端在设置页输入凭据，Android 存 AndroidKeyStore 并注入本地 Dart 解析器；不使用这里的 `/api/credentials`。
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

完整环境变量表见 [`docs/deploy.md`](docs/deploy.md#环境变量)。

## 运行

```bash
pnpm install
pnpm dev      # 自动重启
pnpm start    # 前台运行
```

首次启动会在 `apps/services/data/token.txt` 生成 Token 并打印一次；Web 需要它才能调用 `/api/*`。
