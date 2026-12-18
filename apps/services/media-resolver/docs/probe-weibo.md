# 微博 App 探测记录

环境：Android 手机上的 Ubuntu（aarch64），仅 IPv4；接口用移动端 Chrome UA。2026-12-16 实测。

## 链接与短链

微博 App 分享文案示例：

```text
【视频】https://video.weibo.com/show?fid=1034:5373110698836036 分享视频 复制此链接，打开微博查看
https://weibo.com/5386924056/5376765628257103
```

- `video.weibo.com/show?fid=1034:...` 302 到 `h5.video.weibo.com/show/1034:...`；同结构支持 `weibo.com/tv/show/1034:...`、`m.weibo.cn/s/video/index?object_id=...`
- `weibo.com/<uid>/<mid>` 支持数字 mid 和字母 mblogid（如 `Rwd1wyE35`）；`m.weibo.cn/status/<id>` / `detail/<id>` 同样支持
- `weibo.com/detail/<id>`、`weibo.com/u/<uid>?layerid=<id>`、`weibo.com/?layerid=<id>` 可取状态 ID
- `t.cn` 短链 302 展开，逐跳只允许微博域名（`weibo.com` / `m.weibo.cn` / `video.weibo.com` / `h5.video.weibo.com` / `t.cn`）
- 不解析个人主页、话题页、文章页（`ttarticle`）、直播

## 接口

### 状态 / 图文

`GET https://m.weibo.cn/statuses/show?id=<mid 或 mblogid>`

请求头：

```http
User-Agent: <移动端 Chrome UA>
Accept: application/json, text/plain, */*
Referer: https://m.weibo.cn/
X-Requested-With: XMLHttpRequest
```

不需要账号 Cookie。返回 `{ "ok": 1, "data": { ... } }`；`data.pics[]` 为图片，`data.page_info.type === "video"` 为视频。`data.retweeted_status` 是转发原微博，顶层没有媒体时回退读取。私密 / 仅粉丝可见 / 已删除 / 受限时返回 `{ "ok": 0, "errno": "20112", "msg": "暂无查看权限" }`，解析器报 `RESOLVE_FAILED`，不绕过权限。

### 视频组件

`POST https://h5.video.weibo.com/api/component?page=%2Fshow%2F<oid>`

请求头：

```http
PAGE-REFERER: /show/1034:...
Referer: https://h5.video.weibo.com/show/1034:...
Origin: https://h5.video.weibo.com
Content-Type: application/x-www-form-urlencoded
User-Agent: <移动端 Chrome UA>
```

请求体：`data={"Component_Play_Playinfo":{"oid":"1034:..."}}`

不需要账号 Cookie。返回 `code: "100000"` 与 `data.Component_Play_Playinfo`：`title`、`author` / `nickname`、`real_date`（秒）、`cover_image`（协议相对地址）、`duration_time`（秒）、`video_orientation`、`urls`（`高清 720P` / `标清 480P` 等标签 → 协议相对 CDN 地址）、`stream_url` 兜底。`urls` 的 URL 查询串带 `template=720x1280.24.0`，实际分辨率从这里取；标签 `480P` 对应的 `template` 是 `540x960`，短边为 540。

## 媒体与画质

### 视频

- 样本：`15.301s`，720P `720×1280`、MP4 H.264 + AAC，`1,859,803` 字节；另有 `540×960` 档
- 视频 CDN（`f.video.weibocdn.com`）要求 `Referer: https://weibo.com/`（或 `m.weibo.cn`），不带会 403；支持 Range，返回 `206` / `video/mp4`
- CDN 的 `Access-Control-Allow-Origin` 只回显 `https://weibo.com`，不返回 `*`；浏览器跨域 fetch 不可用
- 官方 CDN MP4 右上角已烧录「微博视频号 @作者」水印（下载后 ffmpeg 抽帧确认是画面像素，不是播放器叠加层）；公开接口只返回这条水印流，没有发现干净源。按项目规则不做裁剪 / 像素处理；其他视频是否带烧录水印取决于平台输出
- 额外音频项走 `ffmpeg -vn -c:a copy` 无损抽轨
- 解析器列出 `urls` / `stream_url` 所有不同分辨率（按 `template=宽x高` 解析并去重）；`maxHeight` 只决定默认档位，全部高于上限时选最低可用档，上限高于最高档时设 `qualityFallback`

### 图文

- `data.pics[]`：`url` 是 `orj360` 缩略图，`large.url` 是 `mw2000` 最大可用原图，`large.geo.width` / `height` 为字符串尺寸（如 `1179×2006`、`2000×2667`、`2000×3000`），`original.size` 有时给出字节数
- 样本 4 张图，最大尺寸原图无微博额外叠加水印（图片内容本身自带文字 / 水印除外）
- `large.url` 为主地址，`url` 缩略图作为 `fallbackSources` / `backupUrls`
- 图片 CDN（`wx*.sinaimg.cn`）同样要求 `Referer`，支持 Range / `206`，不返回 `ACAO: *`
- 纯文字、直播、无 `pics` / 无视频地址返回 `NO_MEDIA`

## 域名白名单

- 页面 / 短链：`weibo.com`、`www.weibo.com`、`m.weibo.cn`、`video.weibo.com`、`h5.video.weibo.com`、`t.cn`
- 媒体：`*.sinaimg.cn`（`wx*`、`tva*` 等）、`*.weibocdn.com`（`f.video`、`f1.video` 等）
- 拒绝裸域名 `sinaimg.cn` / `weibocdn.com`、`sinaimg.cn.evil.com`、`evilweibocdn.com`、`f.video.weibocdn.com.evil.com` 等

## 计划 / 下载

- 不需要账号 Cookie、平台凭据或第三方兜底
- `/api/plan` 给每个资源带 `headers: { referer: "https://weibo.com/", user-agent: "..." }`；客户端直连 CDN 下载，服务端不转发媒体字节
- 计划 / 直链模式都会做 Range 探测补精确 `size`；`/api/direct` 发现非 `ACAO: *` 时只填 `openUrl` 并标 `REFERER_REQUIRED`（视频音频项标 `AUDIO_REQUIRES_FFMPEG`）
- 签名直链约 1 小时过期（`Expires`），过期后重新解析

## 复现样本（2026-12-16）

```text
https://video.weibo.com/show?fid=1034:5373110698836036  # 视频：720×1280，15.301s，1,859,803 字节
https://weibo.com/5386924056/5376765628257103          # 图文：4 张，最大 2000×3000
```
