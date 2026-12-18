# 视频直链（抖音 / 快手 / B 站）

> **冻结的旧 Web**：`apps/web` 只接受发版级修复，新功能在 `apps/flutter`。本文描述的是旧 Vue 实现，只作维护参考。

## 定位

- Web 只做**直链下载**：粘贴分享文案，服务端解析平台 CDN 地址，文件由浏览器直接下载，服务器不代理媒体字节。
- 完整下载、任务队列、1080P 合流、实况动图、抽音频、下载历史、Cookie、第三方兜底和文件名模板都属于 App 客户端（由 `apps/flutter` 交付）。Web 的「下载完整版」按钮只做导流。
- 解析服务：`apps/services/media-resolver`。Web 默认**同源**访问：线上由 Cloudflare Worker 转发 `/api/*` 到 Render，开发时 Vite 代理到 `http://127.0.0.1:8787`。

## 使用前

1. 启动服务：

   ```bash
   cd /root/projects/chengyu
   pnpm start:api
   ```

   启动时会打印 Token，并写入 `apps/services/data/token.txt`。

2. 打开「视频直链」，点状态条右侧的「设置」，填服务地址和 Token，保存。Token 只填值本身；误带 `Bearer` 前缀或 `RESOLVER_TOKEN：` 字样时会自动去掉。
3. 状态条显示「解析服务已连接」即就绪。判断依据是带鉴权的 `/api/config`，不是公开的 `/health`；Token 缺失或不匹配会显示「Token 不正确或未填写」。服务没启动时页面给出启动命令。

设置里只有服务地址、Token 和画质上限。Token 只保存在本机浏览器 localStorage（键 `toolbox:resolver`），不会上传。画质只影响主视频，改后需要重新解析；B 站匿名最高 720p。

## 公网部署

- 线上地址：<https://my-toolbox-dm8.pages.dev>，Cloudflare Pages 项目 `my-toolbox`；`public/_worker.js` 把 `/api/*` 和 `/health` 同源转发到 Render，静态资源走 `env.ASSETS`。
- 默认走同源代理，不再需要 `VITE_RESOLVER_BASE_URL`；只有把 Web 指到别的解析服务时才用：

  ```bash
  VITE_RESOLVER_BASE_URL=https://<other-resolver> pnpm build:web
  ```

- 自动化：`.github/workflows/deploy-web.yml` 在 push 到 `main` 且改动 `apps/web` / `packages` 时，安装依赖、`pnpm build:web`、再部署到 Pages。仓库 Secrets 里存 `CLOUDFLARE_API_TOKEN` 和 `CLOUDFLARE_ACCOUNT_ID`，不写进代码。
- 手动兜底（本地构建后上传）：

  ```bash
  cd apps/web
  wrangler pages deploy ./dist --project-name my-toolbox --branch main
  ```

- Render 侧需要把 `ALLOWED_ORIGINS` 和 `DIRECT_PROBE_ORIGIN` 设为 `https://my-toolbox-dm8.pages.dev`，否则浏览器跨源请求和直链探测都会被拦。
- 云端 B 站解析需要有效 `BILIBILI_COOKIE`；匿名只有 480p，Web 直链走 html5 接口最高 720p，1080P 合流只在 App 里。
- 账号：`authEnabled` 为真时右上角出现登录 / 注册；书签和 Cookie 的同步属于账号功能（书签 Web 端，Cookie 仅 App）。
- 页面离线可用：Service Worker 安装时按构建清单 `manifest.json` 预缓存首页和所有懒加载分块。

## 交互流程

- 输入框接受完整分享文案、短链和长链；服务端自己提取第一个受支持的平台 URL。
  - 抖音：`v.douyin.com` 短链、`douyin.com/video/...` 长链、图文 `note` 链接。
  - 快手：`v.kuaishou.com` 短链、`www.kuaishou.com/short-video/...` 长链、图集链接。
  - B 站：`b23.tv` / `bili2233.cn` 短链、长链和动态链接。
- 输入面板右上角「粘贴」读取剪贴板；浏览器拒绝时提示长按输入框。
- 提交后调用 `POST /api/direct`，结果由 `DirectMediaPanel` 展示。
- 视频 / 音频：有 `fetchUrl` 且不超过 64 MB 时，浏览器用 `referrerPolicy: 'no-referrer'` 读成 Blob 后保存；更大的文件改为新标签打开。
- 图片：每张有「保存 / 打开」；可勾选后「下载选中」在浏览器里用 `fflate` 打包 ZIP。
- 抖音 CDN 拒绝任何 Referer，直链 `fetch` 必须 `no-referrer`，`<a>` 必须 `rel="noreferrer"`。
- B 站直链固定匿名 720P；CDN 节点是否允许跨域会变化，没有 CORS 时只提供「打开」。
- 直链通常几十分钟内过期，面板上有「重新解析」。
- 页面提供「下载安卓完整版」入口；`/api/config` 的 `appDownloadUrl` 为空时显示「即将提供」。

## 平台差异

- **抖音**：服务端把 `play` 接口的 302 跟到最终 CDN；最终地址带 CORS 且拒绝 Referer。云端机房访问不到播放接口时，页面会调用同源边缘函数 `/api/edge-redirect` 代跟 302，拿到 CDN 地址后仍由设备直接下载。
- **快手**：CDN 地址可直接打开和 fetch；图片节点 `p6 / p17 / p24` 可能没有 CORS，服务端会改用 `p3 / p2 / p1`。
- **B 站**：`fnval=1&platform=html5&high_quality=1` 取匿名 720P；节点轮换且只有部分带 CORS，服务端最多重试 4 次；1080P DASH 不返回，只给 `notices`。
- **图片**：返回原图地址；`fetchUrl` 仅在该节点允许跨域时出现。

## 下载按钮：保存文件 / 打开

- 「保存文件」：浏览器 `fetch` 读取字节，转 Blob 保存，可控制文件名；要求 CDN 带 `Access-Control-Allow-Origin`。
- 「打开」：直接导航到 CDN，由浏览器播放或下载；跨域时 `<a download>` 会被忽略，这是唯一可用的兜底，不是多余步骤。
- 抖音播放接口第一跳 302 没有 CORS，浏览器不能直接 fetch。`public/_worker.js`（Cloudflare Pages 高级模式）提供 `/api/edge-redirect`：只允许抖音播放域名，最多跟 5 跳，返回最终 CDN 地址与大小，**不代理媒体字节**。解析服务没给 `fetchUrl` 时，前端调用它换取可保存地址；本地开发没有这个函数，会回落到「打开」。
- 超过 64 MB 仍然改为打开，不放进内存。

## 隐私边界

- 链接只发送到本机或线上同源代理的解析服务，不接入第三方解析 API。线上解析请求会离开设备到达 Render，但媒体字节仍由设备直连 CDN。
- 文件由浏览器直连平台 CDN，解析服务不经过媒体字节。
- 书签和 JSON 数据仍然只在浏览器里处理。
- 去水印只使用平台返回的干净源，不做像素擦除。

## 接口契约

完整版在 `apps/services/media-resolver/docs/api.md`。Web 用到的是：

| 方法   | 路径            | 说明                                  |
| ------ | --------------- | ------------------------------------- |
| GET    | `/health`       | 判断服务是否启动，不需要 Token        |
| GET    | `/api/config`   | 平台、文件上限、`appDownloadUrl`      |
| POST   | `/api/direct`   | `{ text }` → `200 { result }` 直链    |
| POST   | `/api/plan`     | 共享 `MediaPlan`，供 App / iOS 客户端 |
| POST   | `/api/resolve`  | 完整下载任务，Web 不使用              |
| GET    | `/api/jobs/:id` | 任务状态，Web 不使用                  |
| DELETE | `/api/jobs/:id` | 删除任务，Web 不使用                  |

`/api/direct` 条目字段：

- `url`：新标签打开 / 浏览器播放器地址。
- `fetchUrl`：带 `Access-Control-Allow-Origin: *` 的地址，可 `fetch` 成 Blob 保存。
- `size`：服务端 Range 探测到的总字节数。
- `reason`：没有地址时的原因：`NO_CORS`、`REFERER_REQUIRED`、`MERGE_REQUIRED`、`LOGIN_REQUIRED`、`AUDIO_REQUIRES_FFMPEG`、`MOTION_REQUIRES_COOKIE`。
- `notices`：整条提示，例如 B 站 1080P 需要完整版 App。

## 测试

- `pnpm -C apps/web test`：JSON 与书签单元测试；媒体测试将随 `apps/flutter` 重建。
- `pnpm -C apps/web build && pnpm -C apps/web smoke`：Web 冒烟，视频直链使用本地 mock 服务，不访问真实平台。
- App 的完整媒体流程将在 `apps/flutter` 的集成测试里验证（见 `apps/flutter/docs/testing.md`）。
