# 百度 App 探测记录

环境：Android 手机上的 Ubuntu（aarch64），仅 IPv4；UA 用移动端 Chrome。

## 链接与短链

百度 App 分享文案形如：

```text
【标题】https://mr.baidu.com/r/<id>?f=cp&u=<hex> ￥1.vcd://¥^...^% 复制此条消息，打开「百度APP」后直接查看
```

- `mr.baidu.com/r/<id>`、`ml.mbd.baidu.com/r/<id>`、`m.baidu.com/...` 是短链，302 到 `mbd.baidu.com/newspage/data/...`
- 分享文案后面带百度 App 自定义 scheme，不是 URL；提取第一个 `https://...` 即可
- 最终页面类型：
  - `mbd.baidu.com/newspage/data/videoshare?nid=sv_...`：视频（`videolanding` 结构相同）
  - `mbd.baidu.com/newspage/data/dtlandingshare?nid=dt_...`：动态图文
  - `mbd.baidu.com/newspage/data/landingshare?...` / `baijiahao.baidu.com/s?id=...`：资讯 / 百家号图文
- 跳转逐跳校验，只允许 `mr.baidu.com` / `ml.mbd.baidu.com` / `mbd.baidu.com` / `m.baidu.com` / `baijiahao.baidu.com`

## 页面数据

页面 HTML 内嵌 `window.jsonData = {...}`（视频 / 动态）或 `global.jsonData={...}`（资讯 / 百家号），是合法 JSON。按 `{}` 配对提取后 `JSON.parse`，不需要执行页面 JS。

### 视频

`data.videoInfo` 包含：

- `title`、`duration`（秒）、`posterImage`、`width` / `height`
- `play_url`：默认档 MP4
- `clarityArr[]`：`url`、`videoSize`（MiB，保留 1 位小数）、`vodVideoHW`（`1920$$1080` 这类横向写法）、`key` / `name`；解析器列出全部清晰度与 `play_url`，客户端选择器可改选
- `data.author.name`、`data.author.publish_time`（秒）
- `data.videoWidth` / `data.videoHeight`：竖屏视频据此把 `vodVideoHW` 交换成实际 `1080×1920` / `720×1280`
- 视频 CDN 支持 Range，返回 `video/mp4` 与 `Access-Control-Allow-Origin: *`；无需 Referer，无浏览器 UA 也能下载
- 实际体积以直链探测 `Content-Range` 为准（示例 1080p：`0.9 MiB` 估算 → 实际 920,020 字节）
- 成片为 H.264 + AAC 单 MP4；额外音频项走无损抽轨
- 需要登录 / 付费的短剧、专栏不解析；无 `videoInfo` / 清晰度地址时报 `NO_MEDIA`

### 动态图文

`data.content.dt` 包含：

- `title[]`：`{type: 'text', content}`，可能是长文案；标题取拼接后的文本
- `image_items[]`：`image_url`（`pics*.baidu.com`，带 CORS，约 1080 宽）、`hd_image_url` / `original.url`（`*.bdstatic.com` 原图，URL 带 `x-bce-process=...` 水印 / 缩放参数）、`original.width` / `height` / `size`、`w_h_rate`
- 去掉百度的 `x-bce-process` query 后可直接拿到干净原图；原图域名无 CORS，保留 `image_url` 作为下载备用地址
- 直链模式改用带 CORS 的 `image_url`，保证浏览器可 fetch

### 资讯 / 百家号图文

`data.pageInfo`：

- `common.title`、`head.attention.name` / `head.resourcename`、`head.updatetime`（毫秒）
- `content.imglist` 可能是数组，也可能是对象（key 为下标）；每项含 `url`（`pics*.baidu.com`，带 CORS）、`width` / `height`、`original.url` / `width` / `size`
- `original.url` 去掉 `x-bce-process` / `watermark` query 后为原图；缺少 `original.height` 时按 `imglist[].width/height` 比例推导展示尺寸
- 无 `imglist` 或为空时报 `NO_MEDIA`

## 媒体域名白名单

- 页面 / 短链：`mr.baidu.com`、`ml.mbd.baidu.com`、`mbd.baidu.com`、`m.baidu.com`、`baijiahao.baidu.com`
- 媒体：`*.bdstatic.com`（`vd*`、`pic.rmb`、`b0`）、`pics*` / `f*` / `gimg*` `.baidu.com`
- 拒绝 `bdstatic.com.evil.com`、`evilbdstatic.com`、`pan.baidu.com` 等

## 下载与直链

- 百度视频 / 图片直链都不需要 Referer；`/api/plan` 和本地客户端下载不附带平台请求头
- 图片在 plan / 下载模式使用无水印原图，`backupUrls` 保存带 CORS 的缩略图地址，主地址失败可回退
- 直链模式图片改用 CORS 地址；视频与图片探测 `Content-Range` 后填精确 `size`
- 不需要 Cookie，不涉及第三方兜底或实况动图

## 复现样本（2026-12-16）

```text
https://mr.baidu.com/r/27QXKgCdnMc?f=cp&u=1ffc77545fc5ea51  # 视频
https://mr.baidu.com/r/27QYlPbI7zW?f=cp&u=bbe7e0358ac2510d  # 视频
https://mr.baidu.com/r/27QXR9NnKlW?f=cp&u=5f77a06dfda8f024  # 动态图文
https://mr.baidu.com/r/27QXYfMcpi0?f=cp&u=74a5788bfa28a0f0  # 动态图文
https://ml.mbd.baidu.com/r/27eoF2X0rkc?f=cp&u=9b21d544d1bea30a  # 百家号图文
```
