# 快手探测记录

环境：Android 手机上的 Ubuntu（aarch64），网络仅 IPv4 可用。探测日期 2026-12-02。

## 结论

快手可以做成**纯 HTTP 解析**：不需要账号 Cookie、不需要浏览器、不需要 yt-dlp。

```text
分享文案 → 提取 URL → 短链 302 展开 → photoId
         → https://v.m.chenzhongtech.com/fw/photo/<id>
         → window.INIT_STATE → 视频 / 图集 / 单图
```

## 逐项验证

### 1. 分享页请求头

```text
GET https://v.m.chenzhongtech.com/fw/photo/<photoId>
User-Agent: <mobile UA>
Accept: */*
Referer: https://www.kuaishou.com/
```

- 不需要 Cookie，匿名即可拿到完整 SSR 数据。
- **`Accept` 必须是 `*/*`**。实测带 `Accept: text/html,application/xhtml+xml` 时页面仍返回 200，但 `window.INIT_STATE` 是空对象 `{}`，拿不到作品。这是本次探测最关键的坑。
- `m.gifshow.com` 与 `v.m.chenzhongtech.com` 返回同样的数据，服务端两个都试。

### 2. 短链与长链

```text
https://v.kuaishou.com/K4SNZGEI
  → 302 Location: https://v.m.chenzhongtech.com/fw/photo/3xq8t5ribufar4i?...&photoId=3xq8t5ribufar4i...

https://www.kuaishou.com/short-video/3x2rv2wcjtsk9km
  → 302 Location: https://m.gifshow.com/fw/photo/3x2rv2wcjtsk9km
```

- 作品 ID 有两类：网页 ID（`3x` 开头，约 15 位小写字母数字）和数字 ID（如 `5237123545043874669`）。
- 从路径 `/short-video/<id>`、`/fw/photo/<id>`、`/photo/<user>/<id>`、`/fw/long-video/<id>` 或查询参数 `photoId` 都能取到。
- `www.kuaishou.com/f/<code>` 这类链接可能直接跳回首页，不保证可用；解析不到 ID 时报 `INVALID_URL`。
- 短链每一跳都校验域名，最多 6 跳。

### 3. `window.INIT_STATE`

页面里的格式：

```js
window.INIT_STATE = {"tusjoh.0sftu0{...":{"result":1,...},"...":{"result":1,"photo":{...}}}
```

- **顶层 key 被逐字符混淆**（看起来像每个字符偏移了 1），但值里的字段仍是明文 JSON。
- 不按顶层 key 取值，而是递归查找带 `photoId` + `photoType` 的节点，平台小改版时更稳。
- 作品不存在 / 已删除时页面仍返回 200，但 `INIT_STATE = {}` 或找不到 photo 节点，统一报 `RESOLVE_FAILED`。

### 4. 视频

`photo` 节点里有两组地址：

- `manifest.adaptationSet[].representation[]`：按分辨率/码率给出多档，`videoCodec` 可能是 `avc` 或 `hevc`，`qualityType` 形如 `720p`。
- `mainMvUrls[]`：默认播放地址，作为兜底。

选择策略：解析器列出 manifest 全部可用档位（分辨率 / 编码 / 大小）；默认档位按高度优先、同分辨率优先 `avc` 再比 `fileSize`，全部高于设置上限时选最低可用档；没有 manifest 时退回 `mainMvUrls[0]` / `photoUrl`。

实测作品 `3xq8t5ribufar4i` 只有 720p，avc 文件 2.7 MB，下载后是正常 mp4。

### 5. 图集 / 单图

图集（`photoType` 为 `VERTICAL_ATLAS` / `HORIZONTAL_ATLAS`）：

```json
{
  "photoType": "VERTICAL_ATLAS",
  "ext_params": {
    "atlas": {
      "list": ["/ufile/atlas/xxx_0.webp", "/ufile/atlas/xxx_1.webp"],
      "cdnList": [{ "cdn": "p23.a.yximgs.com" }, { "cdn": "p2.a.yximgs.com" }],
      "size": [{ "w": 1080, "h": 1440 }]
    }
  }
}
```

- 图片是相对路径，需要拼 CDN host。
- 使用 `atlas.list` 的原图，不用 App 内长按保存的压缩图。
- 单图（`photoType=SINGLE_PICTURE`）使用 `coverUrls[0].url`。

### 6. CDN 与网络

本机网络对部分 `*.a.yximgs.com` 节点会直接 `Connection reset by peer`（实测 `p2`、`p4`、`p5`、`p21`、`p22`、`p23` 等），但同一路径换到 `p6`、`p17`、`p24` 等节点可以正常下载。

- 图片下载按 `p6 → p17 → p24 → p3` 的顺序重试，封面也统一换到这些可用节点。
- 路径在快手 CDN 之间是同一份对象，换 host 不影响内容。
- 视频的 `*.a.kwimgs.com` / `*.kwaicdn.com` 正常，不需要换节点。
- 媒体请求带 `Referer: https://www.kuaishou.com/`，并且只允许白名单内的域名。

### 7. 失败形态

- 作品 ID 不存在：分享页 200，`INIT_STATE={}` 或没有 photo 节点 → `RESOLVE_FAILED`。
- 作品已删除 / 私密 / 仅好友可见：同上，不绕过。
- 短链跳到非快手域名：`SHORTLINK_FAILED`。
- 直播间、用户主页、合集全集：不解析；主页链接会因为没有作品 ID 报 `INVALID_URL`。

### 8. 实况动图（live 动图）

用户给的实况作品 `3xzn52b4annvbpu` 实测：

- 分享页 `INIT_STATE` 里 `photoType=SINGLE_PICTURE`，`ext_params.single` 只有音乐，`sameFrame.allow=false`，没有任何视频地址；只能拿到静态原图。
- 匿名调 `www.kuaishou.com/graphql`（`visionVideoDetail`）返回 `result=400002`；调 `rest/wd/photo/info` 返回 `2001 antispam need captcha`。
- 配好 Cookie 后，普通视频（如 `3xq8t5ribufar4i`）GraphQL 返回 `status=1`，`photo.manifest` / `photo.photoUrl` 有视频地址，说明 Cookie 可用。
- 这条实况作品用正确查询仍返回 `status=208005`、`photo=null`；分享页也是 `mainMvUrls=[]`、`sameFrame.allow=false`，说明快手没有通过公开接口下发它的动图视频轨。代码把它归为 `MOTION_NOT_FOUND`，不是 `CREDENTIAL_INVALID`。
- 即使没有动图视频轨，分享页 `soundTrack.audioUrls` / `ext_params.single.music` 仍可能给出音频（实测本条是 10 秒 aac），代码会作为直链音频项提供下载。
- 早期查询里写了不存在的 `mainMvUrls` / `atlas` 字段，服务端返回 HTTP 400 `GRAPHQL_VALIDATION_FAILED`；必须使用网页实际字段：
  `photo { id duration caption coverUrl photoUrl manifest { adaptationSet { representation { url backupUrl height width qualityType codecs hidden } } } }`。
- 所以真实动轨需要用户提供已通过验证的浏览器 Cookie；若平台仍不下发（如本条），保留静态图，交由可选第三方兜底。
- 凭据缺失 / 失效 / 需验证码时保留静态图，`result.live.reason` 给出原因，不自动过验证码。
- 可选第三方兜底默认关闭；用户显式配置后才在本地失败时把原分享链接发给第三方，返回视频仍做域名白名单校验。

## 已知限制

- 只按匿名可访问范围解析；需要登录、付费或 DRM 的内容一律失败。
- 不支持直播、合集的全部剧集（网页只下发被分享的那一集）。
- 部分 CDN 节点在特定网络不可用；图片会换节点重试，视频地址失效时需要重新解析。
- 平台改版可能改 `INIT_STATE` 结构；失效时优先检查：分享页是否还有 `window.INIT_STATE`、`Accept` 是否仍为 `*/*`、photo 节点字段是否变化。

## 复现用链接

```text
https://v.kuaishou.com/K4SNZGEI                          # 短链，视频
https://www.kuaishou.com/short-video/3xq8t5ribufar4i     # 长链，视频
https://v.kuaishou.com/QfeTwW                            # 短链，图集
https://www.kuaishou.com/short-video/3x2rv2wcjtsk9km     # 长链，图集
https://www.kuaishou.com/short-video/3x0000000000000     # 不存在，验证失败路径
```
