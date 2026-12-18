# 抖音探测记录

环境：Android 手机上的 Ubuntu（aarch64），网络仅 IPv4 可用，`www.iesdouyin.com` 在这条链路上 TLS 连接失败。探测日期 2026-12-02，yt-dlp 2026.11.23。

## 结论

抖音可以做成**纯 HTTP**：不需要账号 Cookie，不需要浏览器，不需要 yt-dlp。

```text
分享文案 → 提取 URL → 短链 302 展开 → 作品 ID
         → ttwid（匿名访问标识）→ m.douyin.com 分享页 SSR
         → video.play_addr.uri → aweme/v1/play → 干净 mp4
         → images[].url_list → 干净图片
```

## 逐项验证

### 1. yt-dlp 不可用（已放弃）

```text
ERROR: [Douyin] 6961737553342991651: Fresh cookies (not necessarily logged in) are needed
```

源码位置 `yt_dlp/extractor/tiktok.py` 的 `DouyinIE`：它请求 `aweme/v1/web/aweme/detail/`，需要 `s_v_web_id` 验证 Cookie。用真实浏览器打开视频页也拿不到该 Cookie，只有 `ttwid` / `__ac_signature` / `gfkadpd` 等；补 `s_v_web_id` 属于伪造验证参数，不做。

结论：抖音走自己的解析链路；B 站后来也用官方 API，`yt-dlp` 目前不使用。

### 2. 短链展开

```bash
curl -A "<mobile UA>" "https://v.douyin.com/J4IQiholWbo/"
# 302 Location: https://www.iesdouyin.com/share/video/7624728488368732900/?...
```

- 普通 302，`Location` 里直接带作品 ID，不需要 JS、不需要 Cookie。
- `www.iesdouyin.com` 在当前网络 TLS 失败（`ECONNRESET`），所以服务端统一改写成 `https://m.douyin.com/share/{video|note|slides}/<id>`。
- 每跳都校验域名，只允许抖音域名，最多 6 跳。

### 3. 匿名访问标识 `ttwid`

分享页在没有 `ttwid` 时返回 200，但 `_ROUTER_DATA` 里的 `item_list` 为空。带上 `ttwid` 后正常。

获取方式（字节自家站点在用的注册接口，不是账号登录）：

```bash
POST https://ttwid.bytedance.com/ttwid/union/register/
Content-Type: application/json
{"region":"cn","aid":1768,"needFid":false,"service":"www.ixigua.com","migrate_info":{"ticket":"","source":"node"},"cbUrlProtocol":"https","union":true}
# → {"redirect_url":"https://www.ixigua.com/ttwid/union/register/callback/?..."}
# 请求 redirect_url，200 响应 Set-Cookie: ttwid=...
```

- 该 `ttwid` 对 `m.douyin.com` 分享页直接有效，实测拿到完整作品数据。
- Cookie 里其余字段（`__ac_nonce` / `__ac_signature` 等）不是必要条件；用删除法验证过，只有 `ttwid` 是必须的。
- 服务端缓存在 `data/state/ttwid.json`，TTL 7 天；分享页解析不到内容时刷新一次再试。

### 4. 视频：干净源与清晰度

分享页 `_ROUTER_DATA.loaderData.['video_(id)/page'].videoInfoRes.item_list[0].video.play_addr.uri` 拿到播放 ID，再构造：

```text
https://aweme.snssdk.com/aweme/v1/play/?video_id=<uri>&ratio=1080p&line=0
```

实测（作品 `7624728488368732900`，1920×1080，176 秒）：

| ratio | 大小    | 结果                     |
| ----- | ------- | ------------------------ |
| 1080p | 26.8 MB | 1920×1080，h264 + aac    |
| 720p  | 15.5 MB | 可用                     |
| 540p  | 20.0 MB | 可用，体积反而比 720p 大 |

- 抽帧检查：画面没有抖音号 / @作者 / 抖音 logo 水印。
- 老作品（`6961737553342991651`，竖屏）1080p 为 1080×1920，同样无水印。
- `playwm` 与 `play` 现在返回**完全相同的字节**（md5 一致），所以「把 playwm 换成 play」这个老技巧在当前接口上无效；直接用 `play` 即可。
- 播放接口对 `HEAD` / `Range: bytes=0-0` 返回 `text/plain` 小段错误文本，只有完整 `GET` 才返回 `video/mp4`。所以不能先探测大小，只能按 1080p → 720p → 540p 依次 GET，按 `Content-Type` 判断成功。

### 5. 图文：用 `url_list`，不要用 `download_url_list`

作品 `7643104807914401929`（3 图）的每张图有两组地址：

- `url_list`：`~tplv-dy-aweme-images:q75.webp`，**无水印**，实测下载后画面没有抖音水印。
- `download_url_list`：`~tplv-dy-water-v2`，**带水印**，禁止使用。

### 6. 失败形态

- 作品已删除（`6950251282489675042`）：分享页 200，`item_list` 为空；刷新 `ttwid` 重试仍为空 → `RESOLVE_FAILED`。
- 作品 ID 不存在：同上。
- 分享页 404：直接当作不可解析。

失败路径会尝试 `video` / `note` / `slides` 三种页面各一次，再刷新一次 `ttwid` 重试，最坏约 20 秒；正常视频首次请求即命中。

### 7. 实况动图（LivePhoto）

用户给的实况作品 `7655163834785981115` 实测：

- 分享页 `_ROUTER_DATA` 里 `images[0].url_list` 是静态原图，URL 模板可能是 `~tplv-dy-lqen-new:...` 或 `~tplv-dy-aweme-images`。
- **不能用 URL 模板识别实况**：普通图文也会用 `tplv-dy-lqen-new`（实测作品 `7658667090135934050` 就是普通图文，4 张图全是该模板）。
- 可靠依据是 Web 详情接口的 `aweme_detail.images[].video` / `live_photo_type` / `clip_type`：实况作品有这些字段，普通图文没有。未配置凭据时无法确认，按普通图文处理，不提示实况。
- 动图轨 `images[].video.duration` 通常只有 2–3 秒（实测 `7631075389154945125` 为 2200ms，文件 `data_size` 411254 与下载字节一致，不是截断）；分享页 `music.duration` 可能长达 68 秒，那是背景音乐，不是视频时长。音频直接从动图视频无损抽轨。
- `video.play_addr.uri` 虽然存在，但指向 `sf26-sign.douyinstatic.com/tos-cn-ve-2774/...`，实测是 `audio/mp4`（68 秒 aac 音轨），**不是动图视频**；下载它只会得到背景音乐。
- 真实动轨只在 PC Web 详情接口 `www.douyin.com/aweme/v1/web/aweme/detail/` 的 `aweme_detail.images[].video.play_addr` 里。匿名请求返回 `403 Blocked by ArgusSecurityPlugin Uifid Not Found`。
- 要拿到它，需用户提供自己的 Cookie（含 UIFID），服务端带 `uifid` 请求头并计算 `x-secsdk-web-signature`。
- 签名明文按官方 SDK 规则：`{uifid}_{秒级 timestamp}_{固定盐值}_{规范化 query + &uifid=... + &timestamp=...}`，取 32 位小写 MD5；query 值按 `encodeURIComponent` 但保留 `!*'()`。如平台新增 `a_bogus` 校验需按实测补齐。
- 凭据缺失 / 失效 / 风控时保留静态图，`result.live.reason` 给出原因，不伪造视频。
- 可选第三方兜底默认关闭；用户显式配置后才在本地失败时把原分享链接发给第三方，返回视频仍做域名白名单校验。

## 已知限制

- 只按匿名可访问范围解析；需要登录、付费、DRM 的内容一律失败，不绕过。
- `ratio` 不是严格的画质档位，部分作品缺失某档时该档探测失败；直链 / 计划模式仍列出 `1080p / 720p / 540p` 全部候选，默认档位按实际可用档与设置上限选择（全部高于上限时选最低可用档）。
- 平台改版可能改 `_ROUTER_DATA` 结构或播放接口；失效时优先检查：分享页是否还有 `_ROUTER_DATA`、`item_list` 路径是否变化、`aweme/v1/play` 是否新增签名参数。
- `m.douyin.com` 的网络延迟约 2–3 秒，解析总耗时通常在 3–6 秒。

## 复现用链接

```text
https://v.douyin.com/J4IQiholWbo/                 # 短链，视频
https://www.douyin.com/video/7624728488368732900  # 长链，视频
https://www.douyin.com/note/7643104807914401929   # 图文
https://www.douyin.com/video/6950251282489675042  # 已删除，验证失败路径
```
