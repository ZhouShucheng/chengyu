# media-resolver 接口

Base URL：本机 `http://127.0.0.1:8787`（只监听本机）；云端 `https://chengyu-resolver.onrender.com`，Flutter Web 经 Cloudflare Pages 项目 `chengyu` 的 Worker 同源代理访问。

本机部署除公开路由外都需要：

```http
Authorization: Bearer <token>
```

Token 首次启动生成到 `apps/services/data/token.txt`，权限 `600`。

公开路由：`GET /health`、`GET /api/config`、`POST /api/auth/register`、`POST /api/auth/login`，以及带任务级 `token` 的 `/api/jobs/:id/file` / `/api/jobs/:id/cover`。

云端 `AUTH_ENABLED=1` 时，其余 `/api/*` 接受会话 Cookie（Web）或 Bearer 会话（App）；迁移期仍接受机器 Token。`/api/credentials`、`/api/third-party`、`/api/resolve` 与 `/api/jobs/*` 属于本机服务管理接口，只接受机器 Token，账号会话会被拒绝（`403`）。账号与同步接口见 [`docs/accounts-sync.md`](../../../../docs/accounts-sync.md)。

## GET /health

无需 Token，用于前端判断服务是否启动。

```json
{
  "ok": true,
  "version": "0.1.0",
  "platforms": ["douyin", "kuaishou", "bilibili", "baidu", "weibo"],
  "uptimeSeconds": 26
}
```

## GET /api/config

```json
{
  "platforms": ["douyin", "kuaishou", "bilibili", "baidu", "weibo"],
  "maxFileMb": 512,
  "jobTtlMinutes": 60,
  "serverDownload": true,
  "appMode": false,
  "appDownloadUrl": "",
  "version": "0.1.0"
}
```

`appMode` 在解析服务里固定为 false；Flutter Android / iOS 在设备本地解析，不调用这里。`appDownloadUrl` 是历史旧 Web「下载完整版 App」按钮的兼容字段。

`serverDownload` 为 `false` 时，`/api/resolve` 和 `/api/jobs/*` 全部返回 `403 SERVER_DOWNLOAD_DISABLED`，部署只提供直链解析；由 `ALLOW_SERVER_DOWNLOAD=0` 控制。

## GET /api/credentials

需要机器 Bearer Token（账号会话不可访问）。只返回配置状态，不返回 Cookie 明文。

```json
{
  "credentials": [
    { "platform": "douyin", "configured": true, "updatedAt": 1796242781624, "source": "file" },
    { "platform": "kuaishou", "configured": false, "updatedAt": null, "source": null },
    { "platform": "bilibili", "configured": false, "updatedAt": null, "source": null }
  ]
}
```

`source` 为 `file` 或 `env`。

## PUT /api/credentials

保存平台凭据，成功返回 `204`。`platform` 只能是 `douyin`、`kuaishou` 或 `bilibili`。

```json
{ "platform": "douyin", "cookie": "ttwid=...; UIFID=..." }
```

Cookie 写入 `data/state/credentials.json`（权限 600），也可用 `DOUYIN_COOKIE` / `KUAISHOU_COOKIE` 环境变量覆盖。凭据只用于读取该用户可见的公开作品的实况动图。

## DELETE /api/credentials/:platform

删除某平台凭据，成功返回 `204`。

## GET /api/third-party

需要机器 Bearer Token（账号会话不可访问）。只返回第三方兜底配置状态，不返回 API 密钥明文。

```json
{
  "thirdParty": {
    "configured": true,
    "enabled": false,
    "ack": true,
    "host": "api.example.com",
    "updatedAt": 1796242781624,
    "source": "file"
  }
}
```

## PUT /api/third-party

保存第三方兜底配置，成功返回 `204`。`apiKey` / `baseUrl` 留空表示保持原值。

```json
{ "baseUrl": "https://api.example.com/parse", "apiKey": "secret", "enabled": true, "ack": true }
```

启用（`enabled=true`）时必须同时 `ack=true`，表示已知晓原始分享链接会发送给该第三方服务。地址只允许 HTTPS；本地调试允许 `http://127.0.0.1` / `localhost`。

## DELETE /api/third-party

删除第三方兜底配置，成功返回 `204`。

## POST /api/direct

只解析、不建任务、不落盘，用于「浏览器直连平台 CDN」的 Web 模式。请求体与 `/api/resolve` 相同：`text` 必填，可选 `maxHeight`（`480` / `720` / `1080` / `2160`）和 `fileNameTemplate`。返回平台实际可用的全部视频档位与音频项（`maxHeight` 只用于 `qualityFallback`，不裁剪候选）。

直链模式强制匿名：忽略服务端 Cookie、第三方兜底和实况动图探测，不写临时文件，也不进入队列。

响应 `200`：

```json
{
  "result": {
    "platform": "douyin",
    "kind": "video",
    "title": "示例视频",
    "author": "示例作者",
    "cover": "https://...",
    "durationMs": 12000,
    "publishedAt": 1796242781624,
    "qualityFallback": false,
    "archiveBase": null,
    "notices": [],
    "items": [
      {
        "index": 0,
        "kind": "video",
        "label": "1080p",
        "fileName": "抖音_示例作者_示例视频_20261204.mp4",
        "size": 3518401,
        "url": "https://aweme.snssdk.com/aweme/v1/play/?...",
        "fetchUrl": "https://v9-cold1.douyinvod.com/...mp4"
      },
      {
        "index": 1,
        "kind": "video",
        "label": "720p",
        "fileName": "抖音_示例作者_示例视频_20261204.mp4",
        "url": "https://aweme.snssdk.com/aweme/v1/play/?...ratio=720p..."
      },
      {
        "index": 2,
        "kind": "video",
        "label": "540p",
        "fileName": "抖音_示例作者_示例视频_20261204.mp4",
        "url": "https://aweme.snssdk.com/aweme/v1/play/?...ratio=540p..."
      },
      {
        "index": 3,
        "kind": "audio",
        "label": "音频（AAC_抽轨）",
        "fileName": "抖音_示例作者_示例视频_20261204_音频.m4a",
        "reason": "AUDIO_REQUIRES_FFMPEG"
      }
    ]
  }
}
```

条目字段：

- `url`：新标签打开 / 浏览器播放器地址；不保证触发保存。
- `fetchUrl`：响应带 `Access-Control-Allow-Origin: *` 的地址，前端可 `fetch` 成 Blob 再用 `a[download]` 保存；跨域直链的 `download` 属性本身无效。
- `size`：服务端用 Range 探测到的总字节数。
- `width` / `height` / `codec` / `bitrate`：可选，平台返回或解析器估算的分辨率、编码（如 `avc` / `hevc` / `aac` / `flac`）与码率（bps），用于客户端选择器展示与默认档位排序。
- `reason`：没有地址时的原因：`NO_CORS`、`REFERER_REQUIRED`、`MERGE_REQUIRED`、`LOGIN_REQUIRED`、`AUDIO_REQUIRES_FFMPEG`、`MOTION_REQUIRES_COOKIE`。
- `notices`：给前端的整条提示，例如 B 站 1080P 需要完整版软件。

平台差异：

- **抖音**：`source` 只是视频 URI，服务端探测 `1080p / 720p / 540p` 三个 ratio 并把 `play` 接口的 302 跟到最终 CDN，全部候选都列出；最终地址带 CORS 但拒绝任何 Referer，前端 fetch 必须用 `referrerPolicy: 'no-referrer'`，新标签打开 `url` 时也要带 `rel="noreferrer"`。探测失败的档位仍给播放地址，由设备跟随跳转。
- **快手**：列出 manifest 全部可用档位（分辨率 / 编码 / 大小），CDN 地址可直接打开，也能跨域 fetch；音频是独立的 `.m4a`。
- **B 站**：直链模式枚举匿名渐进式的实际可用档位（`qn=64/32/16`，通常为 720P / 480P / 360P），调用 `playurl` 时带 `fnval=1&platform=html5&high_quality=1`，返回的地址不校验 Referer。CDN 节点会轮换，只有部分节点带 CORS，服务端会重试几次；拿不到 CORS 时只给 `url`。1080P 及以上是 DASH，`/api/direct` 不返回，结果里用 `notices` 提示完整版软件。
- **微博**：视频与图片 CDN 都校验 `Referer: https://weibo.com/`，不返回 `ACAO: *`；直链模式只返回 `url` 并标 `REFERER_REQUIRED`，由完整版 App 携带请求头本地下载（不代理媒体）。
- **图片**：所有平台都返回原图 `url`；`fetchUrl` 仅在该节点允许跨域时出现。快手图片会自动尝试 `p3 / p2 / p1` 等带 CORS 的节点。

直链通常几十分钟内过期，过期后重新调用即可。前端不要对超过 64 MB 的文件走 Blob 保存，改为新标签打开，避免手机内存被撑爆。

部署开关：

```bash
# 云上 Web：只解析，不代理媒体
ALLOW_SERVER_DOWNLOAD=0
```

关闭后 `/api/resolve`、`/api/jobs/*`（包括文件下载）返回 `403 SERVER_DOWNLOAD_DISABLED`，`/api/config` 的 `serverDownload` 为 `false`。

## POST /api/plan

给 Flutter Android / iOS 与 Web 客户端共用的媒体下载计划。请求体与 `/api/direct` 相同：`text` 必填，可选 `maxHeight` 和 `fileNameTemplate`。

与 `/api/direct` 的区别：

- 不建任务、不落盘、不由服务端转发媒体字节。
- 允许使用已配置的平台凭据：B 站有 `SESSDATA` 时返回 DASH 视频和音频，抖音 / 快手可以做实况探测。
- 地址和请求头直接给原生客户端；`headers` 里是该资源下载时必须附加的请求头。
- `ALLOW_SERVER_DOWNLOAD=0` 时仍可用。

响应 `200`：

```json
{
  "plan": {
    "planVersion": 1,
    "platform": "bilibili",
    "kind": "video",
    "title": "示例视频",
    "author": "示例作者",
    "cover": "https://i0.hdslb.com/...jpg",
    "coverFileName": "B站_示例作者_示例视频_20261206_封面.jpg",
    "format": "dash",
    "requiresMerge": true,
    "authRequired": false,
    "archiveBase": null,
    "notices": [],
    "assets": [
      {
        "index": 0,
        "role": "video",
        "label": "1920×1080",
        "fileName": "B站_示例作者_示例视频_20261206_1920×1080.mp4",
        "url": "https://.../video.m4s",
        "backupUrls": ["https://.../video.m4s"],
        "headers": {
          "referer": "https://www.bilibili.com/",
          "user-agent": "Mozilla/5.0 ... Chrome/131.0.0.0 Safari/537.36"
        },
        "hasAudio": false
      },
      {
        "index": 1,
        "role": "audio",
        "label": "音频（AAC）",
        "fileName": "B站_示例作者_示例视频_20261206_1920×1080_音频.m4a",
        "url": "https://.../audio.m4s",
        "headers": {
          "referer": "https://www.bilibili.com/",
          "user-agent": "Mozilla/5.0 ... Chrome/131.0.0.0 Safari/537.36"
        }
      }
    ]
  }
}
```

`format`：

- `progressive`：单文件视频，通常自带音轨。
- `dash`：视频和音频分开，`requiresMerge` 为 `true`；客户端合流后再保存。
- `image`：图文，`archiveBase` 可用于 ZIP 命名。
- `live`：实况动图，`assets` 里每个动图是一段视频，后面跟一个抽轨音频项。

`coverFileName`：封面文件名，与视频 / 音频使用同一套模板；图文为 `<archiveBase>_封面.<ext>`。客户端直接使用，不自己拼命名。

`assets[]` 约定：

- `role`：`video` / `audio` / `image`。
- `url`：可直接下载的地址；需要从视频抽轨的音频为 `null`。
- `fetchUrl`：只对浏览器有意义，允许跨域 `fetch` 的地址。
- `backupUrls` / `segmentUrls`：备用地址和需要拼接的分段。
- `headers`：下载时必须附加的请求头。B 站需要 `referer` + 桌面 `user-agent`（缺 UA 会 403）；快手需要 `referer` + UA；微博需要 `referer: https://weibo.com/` + UA；抖音、百度必须不带 `referer`。
- `width` / `height` / `codec` / `bitrate`：可选，视频档位与音频格式的分辨率、编码和码率（bps），供结果卡「视频画质 / 音频格式」选择器展示与默认排序；旧任务缺失时按标签兼容。
- `hasAudio`：视频自带音轨，原生客户端可以直接抽出音频。
- `extractFromIndex`：音频项来自这个视频项，不单独下载（旧客户端可抽轨；新客户端按卡片所选视频档位 / 视频未勾选时的画质选择器当前档位动态选择源视频）。
- `unavailableReason`：拿不到地址时的原因，含义与 `/api/direct` 的 `reason` 相同。
- 抖音在云端探测 CDN 失败时仍会返回播放地址（`url`），但可能没有 `fetchUrl`；浏览器可直接打开，原生客户端跟随 302 下载。

完整字段与校验规则见 [`packages/contract/schema/media-plan.schema.json`](../../../../packages/contract/schema/media-plan.schema.json)。客户端统一用 `packages/media-core` 的 `HttpResolver` 调用，不直接拼接口参数。

## POST /api/youtube/audio

给客户端补上「YouTube 音乐内容需要 `poToken` / 签名」这一步：服务端用外部解析器（yt-dlp）
换出可播放的音频地址，**只返回地址与请求头，不转发媒体字节**，音频由设备直连 `googlevideo` CDN。

请求（需要 `Authorization: Bearer <token>`）：

```json
{ "videoId": "jBNw6ojz_Ps" }
```

响应：

```json
{
  "video": {
    "id": "jBNw6ojz_Ps",
    "title": "示例曲目",
    "durationSec": 2208,
    "formatId": "251-1",
    "protocol": "https"
  },
  "stream": {
    "url": "https://rr4---sn-xxx.googlevideo.com/videoplayback?...",
    "kind": "file",
    "headers": { "User-Agent": "...", "Referer": "https://www.youtube.com/" },
    "expiresAt": "2026-12-24T08:00:00.000Z"
  }
}
```

- `kind`：`file` 直链，`hls` 音频 HLS 清单（客户端先解析子清单再播放）。
- `headers`：解析器给出的必要请求头，客户端播放 / 下载时必须原样带上。
- 错误：`EXTRACTOR_UNAVAILABLE`（未安装解析器）、`YOUTUBE_GATED`（YouTube 要求登录验证，
  需要在服务端配置 `YOUTUBE_COOKIE` 或换出口）、`EXTRACTOR_FAILED`、`TIMEOUT`。
- 解析器固定串行执行，避免小实例被并发任务拖垮；单次超时由 `YOUTUBE_EXTRACT_TIMEOUT_MS` 控制。

## POST /api/youtube/nsig

补上客户端算不了的那一步：YouTube 现在同时用**未解 `n` 挑战**与
**`signatureCipher`（`s` 解密）**卡播放；没解开的 `googlevideo` 地址返回 `403`，
解开之后客户端可以直连播放。**纯计算**：不访问播放接口、不接收 Cookie、
不转发媒体字节，因此机房 IP 也能用。

请求（需要 `Authorization: Bearer <token>`）：

```json
{
  "jsUrl": "https://www.youtube.com/s/player/e03ac44d/player_es6_tcl.vflset/zh_CN/base.js",
  "urls": ["https://rr1---sn-xxx.googlevideo.com/videoplayback?id=...&n=raw-challenge"],
  "ciphers": [
    {
      "url": "https://rr1---sn-xxx.googlevideo.com/videoplayback?id=...&n=raw-challenge",
      "s": "raw-signature",
      "sp": "signature"
    }
  ]
}
```

响应：

```json
{
  "urls": ["https://rr1---sn-xxx.googlevideo.com/videoplayback?id=...&n=solved-value"],
  "ciphers": [
    "https://rr1---sn-xxx.googlevideo.com/videoplayback?id=...&n=solved-value&signature=signed-value"
  ],
  "solved": 2,
  "cached": 0
}
```

- `urls` 与 `ciphers` 至少给一组，各最多 8 条；`url` 只接受 `*.googlevideo.com`，
  `jsUrl` 必须是 `youtube.com/s/player/...js`；`sp` 缺省 `signature`。
- `ciphers` 返回的是**已经拼好 `sp` 解并顺带解掉 `n`** 的完整地址；`urls` 返回只差 `n` 的地址。
- `solved` 是本次新算的挑战数，`cached` 是命中缓存的条数；缺解的条目原样返回。
- 播放器脚本与解按 `jsUrl` 缓存 6 小时；首次会缓存 EJS 预处理脚本，之后的挑战直接复用（实测 307 MB / 1.28 秒 → 94 MB / 0.29 秒）。求解器**固定串行**（原始脚本一次 EJS 子进程峰值约 300 MB，512 MB 实例不能并发），排队超过 4 个返回可重试的 `NSIG_FAILED`；单次超时 `NSIG_TIMEOUT_MS`，子进程堆上限 256 MB。
- 错误：`NSIG_UNAVAILABLE`（镜像未带求解脚本）、`NSIG_FAILED`（求解失败，通常在 YouTube 改版后需要更新 `yt-dlp-ejs`）、`BAD_REQUEST`（地址不合法或没有挑战）。

## GET /api/youtube/selftest

部署自检，不占用主 Token：只接受 `YOUTUBE_SELFTEST_KEY` 设的短密钥，未配置时返回 404。

```text
/api/youtube/selftest?key=<YOUTUBE_SELFTEST_KEY>&video=<可选，指定单个视频>
```

不带 `video` 时跑两个固定样本（一首官方音乐视频、一首公开可用视频），并在**服务器端**对返回的
音频地址做一次 512 字节 Range 探测，用来判断「地址在服务器侧是否真的可读」。响应不含完整地址：

```json
{
  "extractor": { "available": true, "cookies": "cookies=yes size=2048" },
  "results": [
    {
      "videoId": "jBNw6ojz_Ps",
      "ok": true,
      "kind": "file",
      "host": "rr4---sn-xxx.googlevideo.com",
      "expiresAt": "2026-12-24T08:00:00.000Z",
      "probe": { "status": 206, "bytes": 512, "contentType": "audio/webm" }
    }
  ]
}
```

## POST /api/resolve

请求：

```json
{ "text": "3.14 复制打开抖音，看看【...】 https://v.douyin.com/xxxx/ 复制此链接" }
```

也可以直接传快手 / 百度 / 微博分享文案：

```json
{ "text": "陪伴是最长情的告白 https://v.kuaishou.com/xxxxx 复制此链接，打开【快手App】直接观看！" }
```

```json
{
  "text": "【标题】https://mr.baidu.com/r/27QXKgCdnMc?f=cp&u=... 复制此条消息，打开「百度APP」后直接查看"
}
```

```json
{
  "text": "【视频】https://video.weibo.com/show?fid=1034:5373110698836036 分享视频 复制此链接，打开微博查看"
}
```

`text` 可以是完整分享文案、长链接、短链、分享页链接；服务端自己提取第一个受支持的平台 URL。抖音支持 `iesdouyin` 分享页，快手支持 `v.kuaishou.com`、`www.kuaishou.com/short-video/...`、`chenzhongtech.com/fw/photo/...` 等；B 站支持 `b23.tv`、`bili2233.cn`、`/video/BV...`、`/video/av...`、`t.bilibili.com/<id>`、`/opus/<id>`；百度支持 `mr.baidu.com/r/...`、`ml.mbd.baidu.com/r/...` 短链，`mbd.baidu.com/newspage/data/videoshare` / `videolanding`、`dtlandingshare`、`landingshare`，以及 `baijiahao.baidu.com/s?id=...`；微博支持 `t.cn/...` 短链，`video.weibo.com/show?fid=...`、`h5.video.weibo.com/show/...`、`weibo.com/tv/show/...`、`weibo.com/<uid>/<mid 或 mblogid>`、`m.weibo.cn/status|detail/<id>`、`weibo.com/?layerid=...`。

可选 `maxHeight` 决定**默认画质档位**，取值 `480` / `720` / `1080` / `2160`；不传表示选平台最高档。`/api/direct` 与 `/api/plan` 在所有情况下都返回全部视频档位与音频流；`/api/resolve` 只下载按该规则选出的一个默认视频档位与一条默认音频。

```json
{ "text": "https://v.douyin.com/xxxx/", "maxHeight": 720 }
```

- 默认视频选档（`src/jobs.ts` 的 `selectForJob`，客户端 Dart `defaultVideoIndex` 同规则）：选不超过上限的最高档；同分辨率优先 AVC > HEVC > AV1 > VP9 > VP8，再比码率 / 大小；全部档位高于上限时选最低可用档，不再返回 `QUALITY_NOT_AVAILABLE`
- 平台候选不再按上限丢弃：抖音列出 `1080p / 720p / 540p` 探测结果；快手列出 manifest 全部 representation；B 站带 `SESSDATA` 用 `fnval=16&qn=120` DASH 列出全部视频流与全部音频流（`dash.audio` + `dash.dolby.audio` + `dash.flac.audio`），匿名渐进式枚举 `qn=64/32/16` 全部档位；百度列出全部 `clarityArr` 与 `play_url`；微博按 `template=宽x高` 列出全部不同分辨率并去重
- 默认音频选最佳格式（可直链优先，其次码率 / 大小），且视频自动同时保存这份音频；B 站 DASH 用所选音轨合流并另存音频文件
- 上限高于平台最高档时选最高档，并在结果里带 `qualityFallback` / `qualityNotice`：

  ```json
  { "code": "HIGHER_CAP_FALLBACK", "maxHeight": 2160 }
  ```

- 只影响主视频与默认选择；封面、图片和实况动图不降档。改画质后需要重新解析（`/api/plan` 客户端可在结果卡改选，无需重新解析）
- 解析结果在内存里短时缓存（默认 5 分钟、最多 50 条），同一链接、同一画质上限、同一凭据和第三方配置下会复用；下载失败会主动清除缓存，重新解析即可拿到新签名直链。缓存不落盘、不记录完整链接

可选 `fileNameTemplate` 自定义最终文件名，三个键分别对应视频、图片、实况：

```json
{
  "text": "https://v.douyin.com/xxxx/",
  "fileNameTemplate": {
    "video": "{platform}_{author}_{title}_{pubdate}_{resolution}",
    "images": "{platform}_{author}_{title}_{pubdate}_{resolution}_{index}",
    "live": "{platform}_{author}_{title}_{pubdate}_{resolution}_live{index}"
  }
}
```

支持字段：`{title}` `{author}` `{platform}` `{kind}` `{index}` `{label}` `{resolution}` `{date}` `{time}` `{pubdate}` `{pubtime}`。`{date}` / `{time}` 是本次解析完成时间，`{pubdate}` / `{pubtime}` 是作品发布时间；作品没有发布时间时对应字段为空，多余分隔符会自动折叠。未知字段返回 `400 INVALID_TEMPLATE`。

文件名主体最多 200 字节（含扩展名）；标题过长时优先截断标题，并为扩展名、`_封面`、`_音频` 预留空间，保留日期、分辨率、序号等后缀；同一计划内重名自动追加 `_2`、`_3`。封面基础名固定为 `{platform}_{author}_{title}_{pubdate}`，再加 `_封面`；音频跟随对应视频模板主体加 `_音频`。

响应 `202`：

```json
{
  "job": {
    "id": "job_a5c7655d22929d48",
    "status": "queued",
    "progress": 0,
    "createdAt": 1796242781624,
    "updatedAt": 1796242781624,
    "error": null,
    "result": null
  }
}
```

队列满返回 `429 BUSY`；平台不支持返回 `400 UNSUPPORTED_PLATFORM`。

## GET /api/jobs/:id/events

任务事件流。需要 `Authorization: Bearer <token>`，返回 `application/x-ndjson`，一行一个 JSON：

```text
{"job":{...}}
{"job":{...}}
```

- 连接建立后立即推送当前 `job` 快照。
- 状态、进度、媒体项变化时继续推送。
- 每 15 秒发一个空行作为心跳。
- 进入 `ready` / `failed` / `canceled` 后推送最后一条并关闭。
- 任务被删除时推送 `{"removed":true}` 并关闭。
- 任务不存在返回 `404`；Token 错误返回 `401`。

前端用 `fetch` + `ReadableStream` 读取即可；流断开时可重连一次，仍失败再降级到 `GET /api/jobs/:id` 低频轮询。

## GET /api/jobs/:id

低频轮询 / 事件流断开后的兜底。`status`：

| 状态          | 含义                   |
| ------------- | ---------------------- |
| `queued`      | 已创建，等待队列       |
| `resolving`   | 正在展开短链、读分享页 |
| `downloading` | 正在下载媒体           |
| `ready`       | 完成，可以下载         |
| `failed`      | 失败，看 `error`       |
| `canceled`    | 已取消 / 已删除        |

完成后的响应：

```json
{
  "job": {
    "id": "job_a5c7655d22929d48",
    "status": "ready",
    "progress": 100,
    "error": null,
    "result": {
      "platform": "douyin",
      "kind": "video",
      "title": "爱情公寓｜第三季｜第257集",
      "desc": "爱情公寓｜第三季｜第257集",
      "author": "韭菜不能平静",
      "cover": "https://p11-sign.douyinpic.com/...webp",
      "durationMs": 176100,
      "media": [
        {
          "index": 0,
          "kind": "video",
          "label": "1080p",
          "fileName": "爱情公寓｜第三季｜第257集_720×922.mp4",
          "size": 26801557,
          "state": "ready",
          "url": "/api/jobs/job_a5c7655d22929d48/file?index=0&token=MJ1A8quztPEgDAj-jL4qvQ"
        }
      ],
      "coverDownload": {
        "fileName": "douyin_7123456789012345678_cover.webp",
        "size": 48213,
        "state": "ready",
        "url": "/api/jobs/job_a5c7655d22929d48/cover?token=MJ1A8quztPEgDAj-jL4qvQ"
      }
    }
  }
}
```

- `platform` 为 `douyin`、`kuaishou`、`bilibili`、`baidu` 或 `weibo`；`kind` 为 `video` / `images` / `live`。实况作品拿到真实动轨时是 `live`，`media` 同时包含静态图项和视频项。B 站动态图文是 `images`，视频是 `video`。
- `publishedAt` 是作品发布时间（毫秒）；抖音、B 站、百度、微博通常有，快手取 `timestamp`，缺失时不返回。`qualityNotice` 见上面的画质兜底说明。
- 图文结果带 `archiveBase`：图片模板去掉序号后的基础名，前端用它命名 ZIP（全量 `<archiveBase>.zip`，选中 `<archiveBase>_选中.zip`）。
- 视频作品额外附带一项 `media[].kind === 'audio'`（文件名 `<视频模板主体>_音频.m4a`）；平台直给音频流时标签为「音频（AAC）」，从视频无损抽轨时为「音频（AAC_抽轨）」。图文动态没有音频项，音频失败不影响视频项。
- `live` 字段说明实况动图状态：
  ```json
  { "detected": true, "motionAvailable": true, "provider": "local" }
  ```
  拿不到动轨时 `motionAvailable` 为 `false`，并带 `reason`：`NO_CREDENTIAL` / `CREDENTIAL_INVALID` / `CAPTCHA_REQUIRED` / `MOTION_NOT_FOUND`；此时 `kind` 保持 `images`，静态图不受影响。
  `provider` 为 `local`（本地 Cookie）或 `third-party`（第三方兜底）；第三方返回的动图 label 为「实况动图（第三方）」。
- `url` 只在 `ready` 后出现，是相对路径；前端拼上 Base URL 即可下载。
- `label` 是媒体实际分辨率（如 `720×922`），下载完成后用 `ffprobe` 读取；读不到时保留请求档位或回退为「图片 N」/「实况动图 N」。
- `coverDownload` 只在视频或实况结果里出现，用于单独下载封面：
  ```json
  {
    "fileName": "辣妹穿搭_封面.webp",
    "size": 48213,
    "state": "ready",
    "source": "origin",
    "width": 1080,
    "height": 1384,
    "url": "/api/jobs/job_xxx/cover?token=..."
  }
  ```
  - 纯图文（`kind: images` 且未识别到实况）为 `null`
  - `state` 为 `ready` / `failed`；封面下载失败不影响主媒体，任务仍为 `ready`，此时 `url` 为 `null`
  - `source` 是实际成功的来源：`origin`（平台原图）、`frame`（用 ffmpeg 从已下载视频抽帧）、`thumb`（平台缩略图）
  - `width` / `height` 是封面实测分辨率；读取失败时为 `null`
  - 文件名以作品标题开头：`辣妹穿搭_封面.webp`；标题为空时才回退到 `douyin_<id>_封面`
  - 候选顺序：
    - 抖音：`origin`（用户 Cookie + 详情接口，分辨率和长宽比要合适）→ `frame` → `thumb`
    - 快手：`origin`（分享页原图）→ `origin`（带 Cookie 的 GraphQL 新签名地址）→ `frame`
    - 微博：`origin`（视频封面接口地址）→ `frame`（带 Referer 下载）
  - 任一候选成功即停止；全部失败时任务仍为 `ready`，只有封面显示失败
  - 所有 URL 候选先过平台媒体白名单，不下载任意地址

## PUT /api/jobs/:id/file-names

重新应用文件名模板。`ready` 任务会立即重命名已下载的媒体和封面，返回更新后的 `job`；解析 / 下载中的任务只更新模板，完成时使用新模板。任务不存在返回 `404`。

```json
{
  "fileNameTemplate": {
    "video": "{platform}_{author}_{title}_{pubdate}_{resolution}",
    "images": "{platform}_{author}_{title}_{pubdate}_{resolution}_{index}",
    "live": "{platform}_{author}_{title}_{pubdate}_{resolution}_live{index}"
  }
}
```

成功返回 `200 { job }`，格式同 `GET /api/jobs/:id`。

## 下载策略

- 先发 `Range: bytes=0-0` 探测；支持 Range 且文件不小于 `DOWNLOAD_CHUNK_MIN_MB` 时按 4 路（可配）分块并发下载，边下边写 `.part` 和 `.part.json` 检查点。
- 服务器不支持 Range、文件较小或 `DOWNLOAD_CONNECTIONS=1` 时回退单流。
- 分段遇到 429 / 5xx 会按 `Retry-After` 和退避重试；单段从已写入位置继续，不会重下整段。
- 取消任务会清理 `.part` 和检查点；服务启动时仍会清理上次遗留的临时目录，因此不保证跨服务重启续传。
- 下载只做字节复制，不转码、不做二次有损压缩。

## GET /api/jobs/:id/file

参数：`index`（默认 0）、`token`（任务级下载 Token，见 `media[].url`），也接受主 Token 的 Bearer 头。

- 支持 `Range: bytes=0-`，返回 `206` 与 `Content-Range`，可直接给 `<video>` 或断点续传。
- `Content-Disposition` 同时给出 ASCII 兜底名和 `filename*=UTF-8''` 中文名。
- 文件内容是从 CDN 下载后原样保存的字节，服务不做转码、不做二次有损压缩；平台源本身可能已经是压缩/转码版本。
- B 站例外：DASH 视频/音频分离时用 `ffmpeg -c copy` 无损封装成 MP4；多段 `durl` 用 `-f concat -c copy` 拼接，都不重新编码。主地址不可达时按官方 `backup_url` 依次重试。
- 音频例外：快手 `soundTrack` 与 B 站 DASH 的音频流按字节复制；抖音、B 站渐进式、百度和微博用 `ffmpeg -vn -c:a copy` 无损抽轨，只换容器、不重新编码。
- 文件过期 / 任务删除后返回 `404`。

## GET /api/jobs/:id/cover

参数：`token`（任务级下载 Token，见 `coverDownload.url`），也接受主 Token 的 Bearer 头。

- 只有视频 / 实况结果有封面文件；纯图文返回 `404`。
- 封面下载失败时任务仍 `ready`，但该路由返回 `404`，前端不显示下载链接。
- 文件同样原样回传，支持 `Range`，`Content-Disposition` 带中文名。

## DELETE /api/jobs/:id

取消任务并删除临时文件，返回 `204`。前端在「重新解析」或离开结果页时可以调用。

## 账号与同步

`/api/auth/*`（register / login / logout / me / profile / password / account）与 `/api/sync/*`（bookmarks / credentials）的请求、加密、删除账号级联清理和 409 规则见 [`docs/accounts-sync.md`](../../../../docs/accounts-sync.md)。这里只列与媒体相关的接口。

## 错误码

错误响应同时带 `action`、`retryable`，部分错误带 `hint`，前端据此显示「下一步做什么」按钮：

```json
{
  "error": {
    "code": "URL_EXPIRED",
    "message": "下载链接已过期，请重新解析",
    "action": "retry",
    "retryable": true,
    "hint": "平台媒体链接已过期，重新解析即可获取新链接。"
  }
}
```

`action` 取值：`open-settings` / `open-cookie-settings` / `open-quality-settings` / `open-template-settings` / `retry` / `none`。`job.error` 使用同一结构。

| code                       | HTTP      | 含义                                           |
| -------------------------- | --------- | ---------------------------------------------- |
| `BAD_REQUEST`              | 400       | 参数不合法（空文本、超长、Range 非法）         |
| `UNSUPPORTED_PLATFORM`     | 400       | 链接里没有支持的平台地址，或暂不支持该平台     |
| `INVALID_URL`              | 400       | 有平台域名但提取不到作品 ID                    |
| `INVALID_TEMPLATE`         | 400       | 文件名模板为空、过长或含未知字段               |
| `UNAUTHORIZED`             | 401       | Token / 会话缺失或错误                         |
| `SERVER_DOWNLOAD_DISABLED` | 403       | 当前部署只提供直链解析                         |
| `EXTRACTOR_UNAVAILABLE`    | 503       | 服务端未安装 YouTube 解析器                    |
| `EXTRACTOR_FAILED`         | 502       | 解析器没有返回可用音频地址                     |
| `YOUTUBE_GATED`            | 502       | YouTube 要求登录验证（配置 Cookie / 换出口）   |
| `NSIG_UNAVAILABLE`         | 503       | 服务端未安装签名求解脚本                       |
| `NSIG_FAILED`              | 502       | 签名求解失败（YouTube 改版后需更新求解器）     |
| `AUTH_DISABLED`            | 403 / 503 | 部署未开启账号功能                             |
| `INVITE_INVALID`           | 403       | 邀请码无效、已用或当前不开放注册               |
| `NOT_FOUND`                | 404       | 任务 / 文件不存在或已过期                      |
| `NOT_READY`                | 409       | 文件还没下载完                                 |
| `EMAIL_TAKEN`              | 409       | 邮箱已注册                                     |
| `SYNC_CONFLICT`            | 409       | 书签同步版本落后，需选择覆盖方向               |
| `TOO_LARGE`                | 413       | 超过单文件上限                                 |
| `PAYLOAD_TOO_LARGE`        | 413       | 同步数据超过书签 1 MB / Cookie 64 KB           |
| `RESOLVE_FAILED`           | 422       | 作品不存在 / 已删除 / 平台暂时不可用           |
| `NO_MEDIA`                 | 422       | 解析成功但没有可下载媒体                       |
| `QUALITY_NOT_AVAILABLE`    | 422       | 旧版画质下限错误；现默认选最低可用档，不再返回 |
| `BUSY`                     | 429       | 队列满                                         |
| `SHORTLINK_FAILED`         | 502       | 短链没有跳转或跳到非平台域名                   |
| `DOWNLOAD_FAILED`          | 502       | 媒体下载失败（网络、CDN 或返回内容异常）       |
| `URL_EXPIRED`              | 422       | 媒体地址已过期或被 CDN 拒绝，需要重新解析      |
| `RATE_LIMITED`             | 429       | 平台限流                                       |
| `FFMPEG_FAILED`            | 502       | 合流 / 拼接 / 抽轨失败                         |
| `DISK_FULL`                | 507       | 写入时磁盘空间不足                             |
| `TTWID_FAILED`             | 502       | 获取匿名访问标识失败                           |
| `TIMEOUT`                  | 504       | 平台响应超时                                   |
| `CANCELED`                 | —         | 任务被取消（事件流 / 轮询状态里出现）          |
| `INTERNAL`                 | 500       | 服务内部错误                                   |

## 客户端建议

- 完整模式用 `POST /api/resolve` 拿到 `job.id`，优先订阅 `GET /api/jobs/:id/events`；流断开时降级到低频轮询 `GET /api/jobs/:id`。
- 直链模式用 `POST /api/direct`。有 `fetchUrl` 时用 `fetch(url, { referrerPolicy: 'no-referrer', credentials: 'omit' })` 读成 Blob 再保存；超过 64 MB 改用 `window.open(url)`，交给浏览器流式处理。
- 抖音的 `url` 新标签打开必须带 `rel="noreferrer"`，否则 CDN 会 403。
- `GET /api/config` 的 `serverDownload` 为 `false` 时隐藏完整下载入口，不要调用 `/api/resolve`。
- 下载不要先转 Blob：直接把 `media[].url` 放进 `<a download>` 或 `<video>`，让浏览器流式保存，避免手机内存被大文件撑爆。
- 页面关闭或切换链接时调用 `DELETE`，临时文件不会长期占用。
- 服务未启动时先请求 `/health`，失败就显示「请先启动解析服务」和启动命令。
