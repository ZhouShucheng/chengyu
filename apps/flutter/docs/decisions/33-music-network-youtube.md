# ADR · 音乐网络、播放失败处理、YouTube 播放与签名服务

返回 [`../decisions.md`](../decisions.md) 索引。

## ADR-0119 修复 YouTube 播放客户端链、visitorData 与账号歌单入口

**背景**：YouTube 上线后真机反馈匿名 / 登录均无法播放，登录后账号歌单不同步。排查发现：播放只使用 `ANDROID_VR 1.60.19` 且从未保存或携带 `visitorData`，容易被 YouTube 机器人校验拦截；登录后仍用同一个不认网页 Cookie 的客户端，所以登录态不改善播放；账号歌单请求使用错误的
`FEplaylists`（返回 401），实际 `/feed/playlists` 使用 `FEplaylist_aggregation`。

**决定**：

- `YoutubeClient` 支持可切换的客户端配置（`YoutubeClientProfile`）：网页、`VISIONOS`、`IOS_PRODUCER`、`ANDROID_VR`；首页刷新解析 `VISITOR_DATA`，任意接口响应里的 `responseContext.visitorData` 同步写回
  `youtube-anonymous.json`，所有请求携带 `visitorData` 与 `X-Goog-Visitor-Id`。
- 播放改为多客户端回退链：登录时先试 `WEB`（Cookie + `SAPISIDHASH`，只接受直链音频），再试 `VISIONOS`、`IOS_PRODUCER`、`ANDROID_VR`；匿名直接 `VISIONOS` → `IOS_PRODUCER` → `ANDROID_VR`。直播 / 会员 / 年龄 / 地区 / 版权 /
  首播错误立即终止，机器人校验或无直链则继续尝试下一个客户端；播放头使用获胜客户端的 UA + Referer。已实测 `VISIONOS` / `IOS_PRODUCER` 返回直链音频，`googlevideo` Range 请求返回 `206 audio/mp4`。
- 账号歌单改用 `browse` `FEplaylist_aggregation`，保留 continuation 分页；播放列表解析兼容 `lockupViewModel`、`playlistRenderer`、`gridPlaylistRenderer`，并在缺少顶层 `playlistId` 时从 `browseEndpoint` 兜底提取。
- 新增固定样本测试覆盖客户端回退、网页直链格式失败继续回退、登录态全部失败提示、visitorData 首页获取 / 响应更新 / 持久化与 `FEplaylist_aggregation` 请求。

**后果**：播放不再依赖单一 `ANDROID_VR` 客户端，匿名可用性提升；登录 Cookie 仍只用于账号接口与 `WEB` 播放尝试，不绕过 PO Token / 会员 / 年龄 / 地区限制。账号歌单接口需在真机用真实 Cookie 回归；若 YouTube 调整客户端配置或风控策略，需要更新 `sources/youtube/`
的客户端配置与固定样本。
---

## ADR-0120 修复 YouTube 登录态播放会话、SABR-only 回退与机器人校验处理

**背景**：YouTube 上线推荐与歌单后真机仍播放失败：账号收藏 / 歌单已同步但点击播放显示“要求验证当前网络”。排查确认：当前 YouTube `WEB` 客户端播放响应即使 `OK` 也主要只有 SABR（`serverAbrStreamingUrl`），没有直链 `audio/*`；我们的解析器只接受直链，因此登录态 `WEB` 尝试必然失败；
随后回退的 `VISIONOS` / `IOS_PRODUCER` / `ANDROID_VR` 不带 Cookie，且在当前网络/会话上被 YouTube 以 `LOGIN_REQUIRED`“请登录，以便我们确认你不是聊天机器人”拦截，最终错误被统一翻译成网络提示。另外登录态 `WEB` 使用的仍是匿名 `visitorData`，网页上下文 / UA
不完整，Cookie 白名单缺少 `__Secure-1PSIDTS` / `__Secure-3PSIDTS` 等较新会话 Cookie。

**决定**：

- `YoutubeClient` 增加用 Cookie 读取 YouTube 首页 `ytcfg` 的 `fetchWebSession` / `parseYoutubeWebSession`：提取会话 `VISITOR_DATA`、完整 `INNERTUBE_CONTEXT.client`、客户端版本、`STS`、`SESSION_INDEX` 与
  `DELEGATED_SESSION_ID`；登录态播放请求携带当前会话 `visitorData`、Cookie、`SAPISIDHASH`、`X-Goog-AuthUser` / `X-Goog-PageId` 与 `X-Youtube-Bootstrap-Logged-In`；Cookie 白名单补充 `__Secure-1PSIDTS` /
  `__Secure-3PSIDTS` / `OSID` / `CONSENT` / `SOCS` / `YSC`。
- 播放客户端链调整：登录态先试 Cookie-capable 的 `WEB_EMBEDDED_PLAYER`（Safari UA + `thirdParty.embedUrl`，允许嵌入视频返回直链）与 `WEB_SAFARI`（返回 `hlsManifestUrl` 时解析 `#EXT-X-MEDIA:TYPE=AUDIO` 与
  `#EXT-X-STREAM-INF`，选择最高码率视频关联的音频子清单），再回退匿名 `VISIONOS` → `IOS_PRODUCER` → `ANDROID_VR`；`WEB` 不再作为播放尝试（当前只返回 SABR）。所有播放请求带 `playbackContext`（含 `signatureTimestamp`）、
  `contentCheckOk`、`racyCheckOk`。
- 新增 `youtube_hls.dart` 纯 Dart HLS 主清单解析（拒绝非 `googlevideo` 地址；路径 `/expire/<秒>/` 参与过期时间）；在线缓存跳过 `.m3u8` / `hls_playlist` 地址，避免把清单当音频缓存。
- 机器人校验在所有客户端失败后：匿名状态按 10 分钟节流刷新 `visitorData`，登录态与匿名均设置短时（2 分钟）播放冷却，错误改为“YouTube 要求登录验证，请重新粘贴当前浏览器的完整 Cookie，或切换网络后重试”。
- 新增固定样本测试覆盖登录首页会话读取 / 缓存、会话 `visitorData` 与完整上下文 / 请求头、`WEB_EMBEDDED` 直链、`WEB_SAFARI` HLS 音频子清单与路径过期、HLS 解析边界、冷却不重复请求；更新 Cookie 白名单测试。

**后果**：登录态播放不再依赖只返回 SABR 的 `WEB`，Cookie 会话与 `visitorData` 保持一致，允许嵌入或具备可信 HLS 的视频可在不使用 WebView / 本地 JS 引擎的前提下播放；若网络出口被 YouTube 整体 botgate（所有客户端均返回机器人校验），仍需更换网络 / 重新粘贴当前浏览器完整 Cookie
才能恢复，项目不引入 WebView、本地 JS 引擎或自动 PO Token 绕过。账号歌单接口仍需真机用真实 Cookie 回归。
---

## ADR-0121 修正 YouTube embed 页会话参数、补充 TVHTML5 Cookie 回退与会话缓存键

**背景**：ADR-0120 后真机登录态仍提示“要求登录验证”，但账号资料 / 收藏 / 歌单正常且浏览器可正常播放。排查发现当前 `WEB_EMBEDDED_PLAYER` 直接复用了首页登录会话的 `visitorData`，没有请求视频 embed 页，也没有携带该页签发的 `encryptedHostFlags` 与 embedded
客户端上下文；参数不匹配时 YouTube 返回“此视频不能观看 / Error 152-18”，不会给直链。同时缺少带 Cookie 的 TVHTML5 备用路径；登录态会话缓存与冷却只按 `SAPISID` 区分，重新粘贴同一浏览器 Cookie 时可能不刷新旧会话；错误汇总又只要匿名回退出现机器人校验就覆盖为登录验证提示。

**决定**：

- `YoutubeClient` 增加 `fetchEmbedSession`（Cookie + Safari UA 请求 `embed/<videoId>?html5=1`，解析 embed 专属 `VISITOR_DATA`、embedded 客户端上下文、`encryptedHostFlags` 与 `playerJsUrl`）与
  `fetchTvSession`（Cookie + Samsung/Tizen UA 请求 `/tv`，解析 TVHTML5 会话）；新增 `fetchSignatureTimestamp` / `parseYoutubeSignatureTimestamp`，只下载播放器 JS 并正则提取 `signatureTimestamp`，不执行 JS。
- 登录态播放链：`WEB_EMBEDDED_PLAYER`（embed 页 visitor / 上下文 / `encryptedHostFlags` + `thirdParty.embedUrl`，embed 页失败回退首页会话）→ `WEB_SAFARI`（HLS 音频子清单，并兼容 `streamingData.formats` 中的 HLS 清单）→
  `TVHTML5`（`/tv` 会话 + player JS STS + Cookie + `SAPISIDHASH` + `X-Youtube-Bootstrap-Logged-In`，只接受直链 / HLS，跳过 DRM / SABR / cipher）→ 匿名 `VISIONOS` / `IOS_PRODUCER` / `ANDROID_VR`。
- 登录态会话缓存键改为完整 Cookie 摘要，重新粘贴 Cookie 后刷新首页 / embed / TV 会话并清除旧播放冷却；embed 页会话按视频缓存、player JS STS 按 URL 缓存。
- 错误处理改为：只有全部 Cookie-capable 客户端都返回机器人校验时才提示重新粘贴 Cookie / 切换网络；若 Cookie 客户端返回非机器人错误（如未拿到直链 / 视频不可嵌入），优先抛该错误，避免误导。
- 新增固定样本测试覆盖 embed 页 visitor + `encryptedHostFlags` + STS、TV `/tv` 会话 + player JS STS 直链回退、重新粘贴 Cookie 清除冷却，以及原有 HLS / 登录态测试。

**后果**：登录态播放优先走参数完整的 embed 播放器，并在不允许嵌入或 SABR 实验中回退 TVHTML5；仍不引入 WebView、本地 JS 引擎或自动 PO Token 绕过。若网络出口被 YouTube 整体 botgate（所有 Cookie-capable 客户端都返回机器人校验），仍需更换网络或重新获取当前浏览器完整 Cookie；
账号与播放接口需真机用真实 Cookie 回归。
---

## ADR-0122 播放地址预检、DRM 过滤与播放器异步失败重试

**背景**：ADR-0121 后真机不再提示登录验证，但出现两种新现象：有时“播放失败，请稍后重试”，有时封面正常但始终不出声且进度停在 0:00 / 0:00。排查发现 `resolvePlayback` 拿到首个带 `url` 的格式就直接返回，未检查媒体地址是否真的可访问，也未检查 YouTube 可能返回的 `drm` /
`licenseInfos` 或加密 HLS；例如 `TVHTML5` 在部分账号实验中只返回 DRM 格式时，会截断后面的匿名可用直链。另一方面 `_AudioPlaybackController.play()` 以 `unawaited(_player.play())` 调用且未监听 `just_audio` 的 `errorStream`，
ExoPlayer 异步失败被吞掉，播放会话停在未知时长的加载完成态。

**决定**：

- YouTube 候选提取拆成直链与 HLS：跳过带 `drm` / `licenseInfos` 的格式、SABR / cipher 与无效 URL；直链按 AAC 优先 / 码率排序。
- 返回前用与播放器一致的 UA / Referer 对直链发 `Range: bytes=0-1023` 探测，只接受 200/206 且音频内容类型；403 / 404 / 410 / 其它状态继续下一个格式或下一个客户端，不把坏地址交给播放器。
- HLS 校验主清单与音频子清单：必须是 `#EXTM3U`，媒体清单需含 `#EXTINF`；允许未加密 / `AES-128`，拒绝 `SAMPLE-AES` 等 DRM 加密。`TVHTML5` 只返回 DRM 格式时回退后续客户端。
- 所有候选失败时区分并返回明确中文错误：`YouTube 音频地址无法访问，请切换网络后重试`、`YouTube 音频地址暂时不可用，请稍后重试`、`该视频的音频受保护，暂不支持播放`、`YouTube 当前未返回可播放的音频，请稍后重试`，保留原机器人校验提示。
- 登录态 embed / TV 会话缺少 `SESSION_INDEX`、`DELEGATED_SESSION_ID` 或 `STS` 时从首页登录会话补齐，但播放器自身 JS 地址提取的 STS 优先于首页 STS。
- 播放能力层新增 `MediaPlaybackFailure` 与 `MediaPlaybackController.failure`；`_AudioPlaybackController` 监听 `just_audio.errorStream` 并捕获 `play()` 异步异常，`setAudioSource` 增加 20 秒超时。
- 播放会话收到异步失败后刷新地址（通过可选接口 `MusicFeedPlaybackFeedback.reportPlaybackFailure` 把失效地址反馈给音源，音源在 10 分钟内跳过该地址）并重开一次，仍失败则清空加载态、释放控制器并显示“音频加载失败，请稍后重试”，不再停在 0:00 / 0:00；手动重试同样强制刷新并继续跳过已失效地址。

**后果**：只有实际可访问、非 DRM 的音频地址会进入播放器，TV DRM / 坏直链 / 加密 HLS 不再截断可用回退；播放器异步失败会触发一次刷新重试并给出明确错误。仍不引入 WebView、本地 JS 引擎、ffmpeg 或新依赖；若网络出口整体拒绝所有媒体地址或 YouTube 要求 PO Token，则会显示“音频地址无法访问 /
暂时不可用”，不会伪装成登录失效。
---

## ADR-0123 所有 Dart 网络请求按 Android 系统代理路由，细化播放失败诊断

**背景**：ADR-0122 后真机播放 YouTube 仍出现无进度条时长并显示“音频加载失败，请稍后重试”。排查发现存在两层不一致：所有非媒体 Dart 请求（推荐列表、`player` 取流、Range 预检、封面、下载、解析、同步、缓存、裁剪代理）使用 `dart:io HttpClient`，其默认
`findProxyFromEnvironment` 在 Android 无 `http_proxy` 环境变量时等价于直连，会绕过 Android 系统 HTTP 代理；播放侧 `just_audio` 的 `useProxyForRequestHeaders: false` 只是关闭 just_audio 自己的 `127.0.0.1` 明文头代理，
并不是强制直连，ExoPlayer 的 `HttpURLConnection` 按 Android 系统网络 / 系统代理 / VPN 发送。结果预检与播放器可能走不同路径，且播放器打开失败与异步失败都被统一兜底为同一提示；首次解析地址后打开失败还会被当作已重试而不再刷新地址。

**决定**：

- 新增 `lib/capabilities/network/system_proxy.dart` 与 Android `NetworkProxyChannel`（`chengyu/network_proxy`，Manifest 增加 `ACCESS_NETWORK_STATE`）：优先读取当前活动网络 `LinkProperties.httpProxy`，
  否则调用系统 `ProxySelector.getDefault().select(uri)`，按 Android 的决定返回 `DIRECT` 或 `PROXY host:port`；支持代理排除列表与 IPv6 地址格式化，不在应用内写死直连或某个代理。
- `SystemHttpClients` / `createSystemHttpClient` 先异步解析目标 URI 的系统规则，再按规则创建 / 复用独立 `HttpClient` 并设置 `findProxy`；规则变化后切换新客户端。所有 `HttpClient` 调用点（`music_feed_http_io`、
  `parse_transport_io`、`probe_io`、`download_io`、`sync_io`、`range_proxy_io`、`music_artwork_image_io`、`music_cache_storage_io`）统一接入；非 Android IO 平台沿用环境代理，Web 由浏览器决定。
- 媒体播放继续使用 `AudioPlayer(useProxyForRequestHeaders: false)` 仅关闭本机明文 loopback 请求头代理，请求由 ExoPlayer / AVPlayer 按 Android 系统网络 / 系统代理 / VPN 发送，不增加应用内代理开关；Dart 预检与播放器统一使用系统决定的网络路径。
- `MediaPlaybackFailure` 增加失败类别（网络 / 超时 / HTTP / 格式 / 受保护 / 未知），按 ExoPlayer 错误码与错误信息归类；`openRemoteAudio` 与 `errorStream` / `play()` 异步异常都转换为该失败信息，播放会话按类别显示可读错误。
- 拆开“首次解析地址”与“失败后重试”：首次解析后打开失败仍刷新一次地址并重试；播放中异步失败同样刷新地址重试一次，仍失败才释放控制器并显示错误（失败地址继续通过 `MusicFeedPlaybackFeedback` 在 10 分钟内跳过）。

**后果**：Android 系统代理（Wi-Fi / 系统 HTTP 代理）与 VPN 对所有 Dart 请求和媒体播放保持一致；应用内不再出现“预检直连通过但播放器走系统路径失败”的分裂；失败时能区分网络 / 超时 / HTTP / 格式 / 受保护原因。仍不引入 WebView、本地 JS 引擎、ffmpeg 或新依赖；若系统代理 /
网络本身拒绝媒体地址，预检会直接显示对应的 YouTube 错误或播放器网络错误，便于继续定位。
---

## ADR-0124 在线音频经本机回环网关统一网络与错误，YouTube 补齐 WEB_CREATOR 并预检 HLS 真实分片

**背景**：ADR-0123 后真机 YouTube 推荐流仍显示“音频加载失败，请稍后重试”，且切歌时几乎没有音频下载流量。核对网络与代码发现：当前代理 / VPN 出口下匿名客户端均返回机器人校验，登录态实际走到 `WEB_SAFARI` 的 HLS 分支；YouTube 对 `googlevideo.com` 媒体分片启用 `poToken` 限制时，
两级 `manifest.googlevideo.com` 的 `.m3u8` 清单仍返回 200，但真实音频分片返回 403，而 `_resolveHlsPlayback` 只校验了清单文本未探测分片，导致该分支假阳性通过且每次刷新出新的签名地址绕过单 URL 黑名单；`_probeMediaUrl` 也接受 0 字节 200（SABR 空响应），
媒体头缺少 `Origin`。同时 `just_audio` Android 原生端把 `ExoPlaybackException` 只传 `exoError.type` 与 `"Source error"`，真实的 403 / 网络 / 超时全部被压成 `(0) Source error`，Dart 侧只能兜底同一句提示；Dart 预检走
`SystemHttpClients` 而 ExoPlayer 走 Java `HttpURLConnection`，两者网络栈与错误可见性不一致。

**决定**：

- 登录态播放阶段新增优先项 `WEB_CREATOR`（客户端名 `WEB_CREATOR`、客户端号 `62`、独立 `1.x` 客户端版本 `youtubeWebCreatorClientVersion` + Safari UA，携带 Cookie / `SAPISIDHASH` / 会话 `visitorData`），随后
  `WEB_EMBEDDED_PLAYER` → `WEB_SAFARI` → `TVHTML5` → 匿名 `VISIONOS` → `IOS_PRODUCER` → `ANDROID_VR`；`SAPISIDHASH` 同时生成 `SAPISID1PHASH` / `SAPISID3PHASH` 并兼容 `__Secure-3PAPISID`；仅
  `WEB_CREATOR` 返回通用“该视频需要登录后观看”不记入账号级错误；`UNPLAYABLE` 的机器人校验同样映射为验证错误，内嵌限制映射为可继续回退的提示而非终止性错误。
- 所有播放 / 媒体请求头补齐 `Origin: https://www.youtube.com`。`_probeMediaUrl` 要求 200/206 且响应体非空、内容类型为音频 / `video/mp2t` / `video/mp4` / 八位字节 / HLS，拒绝 SABR 0 字节与 HTML / JSON / UMP 错误页；
  `youtube_hls.dart` 增加 `parseYoutubeHlsProbeTargets` 提取 `#EXT-X-MAP` 初始化片段与首个媒体分片（支持 `#EXT-X-BYTERANGE` 并限制在 `googlevideo.com`），`_resolveHlsPlayback` 对每个目标做 Range 探测，首分片 403
  立即淘汰该客户端阶段。近期失败阶段按账号凭据在 10 分钟内排到阶段列表末尾，避免切歌重复先试不可用路径。
- 新增 `lib/capabilities/playback/remote_audio_proxy_io.dart` 的 `RemoteAudioLoopbackProxy`：随 `openRemoteAudio` 启动、随控制器关闭销毁，仅绑定 `127.0.0.1` 随机端口，纯流式转发不落盘；直链透传 `Range` / `If-Range`
  与响应头，HLS 清单把 `#EXT-X-MEDIA` / `#EXT-X-MAP` / 变体 / 分片地址重写回本机网关并拒绝受保护 Key；所有上游请求统一经 `SystemHttpClients`（遵循 Android 系统代理 / VPN 决定，保留 `User-Agent` / `Referer` / `Origin` 等请求头并手动处理最多
  5 次重定向，跨域重定向剥离 Cookie / Authorization），直接用 Dart 捕获 403 / 空响应 / HTML / DRM / 连接失败 / 超时并写入精确 `MediaPlaybackFailure`。
- `IoPlaybackEngine.openRemoteAudio` 改为播放本机回环网关地址（仍关闭 `just_audio` 自带请求头代理），初始化或 `errorStream` / `play()` 异步失败优先取网关记录的精确失败；Android 新增 `network_security_config.xml` 仅对 `127.0.0.1` /
  `localhost` 放行明文 HTTP，`MainActivity.onCreate` 安装 `LoopbackProxySelector` 仅让本机回环绕过系统代理、其它外部地址仍委托原系统 `ProxySelector`；iOS `Info.plist` 开启 `NSAllowsLocalNetworking`。
  `MediaPlaybackFailure` 将 `ExoPlaybackException.TYPE_RENDERER (1)` 归类为格式失败，`music_online_cache_controller` 将 `hls_variant` 一并视为 HLS 不按单文件缓存。
- 新增 / 扩展测试：`test/media/remote_audio_proxy_test.dart`（直链系统代理与 Range 头透传、上游 403 / 0 字节 / HTML 分类、HLS 两级清单改写与分片 Range 拉取、DRM 拒绝、连接失败 / 超时）、
  `test/media/music_feed/youtube_source_test.dart`（`WEB_CREATOR` 优先与请求头、SABR 空响应跳过、HLS 首分片 403 回退与失败阶段排后、内嵌限制继续回退）、`youtube_hls_test.dart`（初始化片段 / 首分片预检目标）、
  `playback_failure_test.dart`（TYPE_RENDERER 归类）。

**后果**：预检通过的地址与播放器实际拉取使用同一套 Dart 网络 / 系统代理路径和请求头，HLS 分片 403 或 SABR 空响应不会被误判可播放，坏客户端阶段自动降权，播放失败可准确区分网络 / 超时 / HTTP / 格式 / 受保护原因并显示对应中文提示。仍然不引入 WebView、本地 JS 引擎、ffmpeg、签名器或新依赖；
若当前网络出口对所有客户端都要求 `poToken` 或登录验证，仍会明确提示地址不可访问或需要登录，不会伪装成成功播放。
---

## ADR-0125 YouTube 播放诊断与失败时转入浏览器的兜底

**背景**：ADR-0124 已让失败原因可读，但真机仍停在「音频地址无法访问」。用同一台设备做对照实验后确认，问题不在客户端实现：`yt-dlp`（同类软件的核心）在同一网络下对同一首歌报 `Sign in to confirm you're not a bot`，而公开可用的视频能正常取流；本项目 Dart 探测结果与之一致。也就是说，YouTube
对「音乐类内容 + 该网络出口 + 匿名身份」单独设了登录 / 反机器人门槛，登录态拿到的 HLS 清单还能读，但真实音频分片被 403 拒绝（分片需要 `poToken`，而生成它必须执行 YouTube 的反机器人 JS）。继续盲改客户端线路只会反复让你装包重试。

**决定**：

- 新增 `lib/capabilities/music_feed/sources/youtube/youtube_diagnostics.dart`：定义诊断目标、线路记录与纯文本格式化。固定用一首官方音乐视频（`jBNw6ojz_Ps`）与一首公开可用视频（`dQw4w9WgXcQ`）作对照，便于区分「内容限制」与「网络 / 登录问题」。
- `YoutubeMusicFeedSource.diagnosePlayback()` 用当前凭据把每条线路各跑一次（`WEB_CREATOR` → `WEB_EMBEDDED` → `WEB_SAFARI` → `TVHTML5` → `VISIONOS` → `IOS_PRODUCER` → `ANDROID_VR`），记录 `player` 是否
  2xx、可播放状态与原因、音频直链 / 仅签名 / 受保护格式数量、HLS 主清单与音频子清单状态、初始化片段与首个音频分片的 HTTP 状态与字节数。某条线路拿到非空媒体字节即停止后续线路，避免诊断本身过慢。线路身份组装抽成 `_attemptForStage`，播放与诊断共用，避免两套逻辑漂移；`_requestPlayerRoot`
  让诊断能读取未抛异常的原始响应。
- 隐私：诊断只写线路名、状态码、字节数、格式数量与媒体**域名**，并只标记地址里是否存在 `pot` / `n`；不写 Cookie、`Authorization`、签名参数值或完整地址，日志可以直接分享。
- 设置 →「平台登录管理」→ 音乐分类的 YouTube 卡片新增「播放诊断」，结果写入应用目录后交给下载目录（`saveToDownloads`），页面显示保存位置。
- Android `AppChannel` 新增 `openUrl`（`ACTION_VIEW`，仅接受 http / https），`SystemNavigation` 增加 `openExternalUrl`；仿汽水播放页对 YouTube 曲目在播放失败卡片上提供「在浏览器打开」，不再只给一个反复失败的重试。

**后果**：下次真机失败可以拿到「哪条线路、哪个分片、什么状态码」的确切记录：若登录态某条线路的直链探测是 206 且字节非空，只需调整线路优先级即可真正修好；若全部线路都是 403 且地址里没有 `pot`，则确认客户端无解，只能走服务端 `poToken` 解析桥或自建 yt-dlp 音源。仍然不引入 WebView、本地 JS 引擎、ffmpeg
或新依赖。
---

## ADR-0126 用「签名服务」解开 YouTube 音频 403，客户端保持纯 Dart

**背景**：ADR-0125 拿到诊断后发现真实瓶颈只有一处：客户端（含登录态 `WEB_CREATOR`）拿到的音频直链带**未解的 `n` 挑战**，探测一律 `403 text/plain`；HLS 那条路的真实分片同样 403。服务端方案原本想整段解析，但实测确认 Render 这类机房 IP 会被 YouTube 整体拒绝（同一份 Cookie
在本机 `LOGGED_IN:true`、在 Render `loggedIn:false`），整段解析必然失败。反过来验证：把同一个地址的 `n` 解掉之后，**同一份地址从手机直连就能拿到 206 + 真实音频字节**，不需要 `poToken`、不需要把 Cookie 放服务器、也不需要干净出口。

**决定**：

- 服务端新增 `src/youtube-nsig.ts` 与 `POST /api/youtube/nsig`：接收客户端已拿到的 `jsUrl`（播放器脚本）与带未解 `n` 的媒体地址，执行 YouTube 播放器 JS（`yt-dlp-ejs` 的 `lib` + `core` 驱动）算出真正的 `n`，返回替换后的地址。
  **纯计算**：不访问播放接口、不接收 Cookie、不转发媒体字节；只允许 `www.youtube.com/s/player/...` 的脚本与 `*.googlevideo.com` 的地址，避免变成任意 URL 代理。播放器脚本与解按 `jsUrl` 缓存 30 分钟。
- 客户端 `YoutubeMusicFeedSource` 增加 `youtubeSignUrl` / `youtubeSignToken`：候选直链里带 `n` 的先批量（≤8 条）交给签名服务换地址，再按原逻辑探测与播放；服务不可用时 2 分钟熔断并沿用原有失败提示，不阻塞其它音源。
- 设置项：地址写设置文件，Token 只进本机保险库；入口在「平台登录管理 → 音乐 → YouTube」卡片的「YouTube 签名服务」。
- 服务端 Dockerfile 由 `yt-dlp[default,deno]` 提供 EJS 求解脚本并导出到 `/opt/ejs`（`EJS_SOLVER_DIR`）；`/api/youtube/audio`（整段解析）保留为备用能力，但不再依赖它做应用内播放。

**后果**：应用内播放不再依赖机房出口，播放链路回到「设备直连 CDN」，服务端只承担一次几毫秒的纯计算，媒体流量为零、Cookie 不出本机。代价是签名算法随 YouTube 播放器改版会失效（更新 `yt-dlp-ejs` 即可），以及设置里需要填一次服务地址与 Token。
---

## ADR-0127 YouTube 会话 STS 与签名服务覆盖 `signatureCipher`

**背景**：ADR-0126 的签名服务上线后仍然不能播放。用同一份 Cookie 在设备上复现后确认：YouTube 首页 HTML 已经 2.4 MB，而客户端传输层给普通请求的响应体上限是 2 MiB，`fetchWebSession` 直接抛 `BAD_RESPONSE` 后静默返回 `null`，于是登录态播放请求没有带
`signatureTimestamp`；对同一个视频，带 `STS` 返回 `OK` + 4 条直链，不带则返回 `UNPLAYABLE / 需要重新加载页面。` —— 与诊断日志完全一致。另一个独立问题：YouTube 现在对多数视频只给 `signatureCipher`（`s` 需要执行播放器 JS 解密），抽样 9 首里 8 首如此，
客户端此前直接丢弃这类格式；同时 `PLAYER_JS_URL` 是 `/s/player/...` 相对路径，签名服务白名单只认绝对地址。

**决定**：

- 客户端页面请求（首页 / embed / tv / 配置刷新）单独放宽到 8 MB（`youtubeHtmlMaxBytes`），JSON 接口仍保持 2 MiB 默认上限；HLS 清单读取也用同一上限。
- `parseYoutubeWebSession` 把相对 `PLAYER_JS_URL` 补成绝对地址，STS 提取与签名服务都拿到合法 URL。
- 会话被判「需要重新加载页面」（STS 过期）时丢掉缓存会话、重取一次并重试同一线路。
- 签名服务扩展为同时解 `s` 与 `n`：客户端把 `signatureCipher` 也当候选，`POST /api/youtube/nsig` 接收 `ciphers[{url,s,sp}]`，一次 EJS 运行算完两类挑战，返回拼好 `sp` 与 `n` 的完整地址；换不出来的候选**跳过探测**，避免把「没配置签名服务」误报成「网络问题」，
  缺配置时抛出 `SIGN_REQUIRED` 并给「去设置」入口跳到平台登录管理。
- 诊断补「签名服务」状态行与每条线路的 `STS` 有无，并把「可播放」判定改成必须真实媒体字节 200/206（HLS 主清单 200 不算），避免诊断提前收尾掩盖后续线路。

**后果**：登录态 `WEB_CREATOR` 重新成为主线路，直链与 `signatureCipher` 都能换出可播放地址，公开视频也不再依赖匿名兜底线路；代价是签名服务必须把 `s` 也一起解（失败时客户端仍然安全跳过）。YouTube 再次改版时只需更新镜像里的 `yt-dlp-ejs`，客户端不必重装。
---

## ADR-0128 在线音频与缓存改走有界分段，绕开 googlevideo 整段流限速

**背景**：ADR-0127 之后能播了，但很慢：手机实测下载只有 6~16 KB/s、断断续续，而同一网络 Cloudflare 测速 2544 KB/s，YouTube App 播放正常。对照测试（同一首歌、同一个已解签名的地址）发现瓶颈是**请求形态**：

| 请求                                          | 实测          |
| --------------------------------------------- | ------------- |
| 不带长度上界的整段流（当时的播放 / 缓存行为） | 6~16 KB/s     |
| `Range: bytes=0-3MB`                          | 983~1477 KB/s |
| `Range: bytes=0-8MB`                          | 1905 KB/s     |
| `Range: bytes=0-12MB` / `16MB`                | 掉回 8~9 KB/s |
| 顺序 5×4MB 分段                               | 1991 KB/s     |
| 2 路并行 4MB                                  | 5543 KB/s     |

也就是说 `googlevideo` 对超过约 8~10 MB 的整段请求限速，带上界的短分段是满速；这与出口 IP、`n` / `poToken` 都无关（匿名 `VISIONOS` / `IOS_PRODUCER` / `ANDROID_VR` 的直链同样被限速）。整段流下这首 35.7 MB 的 AAC 音轨需要约 16 KB/s 才能播，
正好卡在限速边缘，于是断断续续；在线缓存更是几乎永远下不完。

**决定**：

- 本机回环网关（`RemoteAudioLoopbackProxy`）不再把播放器的整段请求原样转给上游，而是**按有界区间续取**：首段 512 KB 便于起播，之后每段 4 MB（按总长度收尾），边到边写回播放器；从首段 `Content-Range` 得到总长度，据此回写本地 `Content-Range` / `Content-Length`，
  播放器拖动仍从新位置重新分段。上游不支持 `Range`（回 200 整段）或长度未知时保持原来的直通行为。
- 在线缓存 `MusicCacheStorageIo.downloadFile` 同样按 4 MB 有界分段顺序写盘。
- 断流时按剩余字节重试（最多 2 次）；403 等仍按原分类上报，交给会话刷新地址。
- 播放诊断的直链探测改成 512 KB 有界请求并记录耗时，输出「X 秒（Y KB/s）」，以后限速类问题一眼可辨。

**后果**：播放可用带宽从 6~16 KB/s 提升到 0.1~2 MB/s（实测经网关 137~2014 KB/s），起播后不再卡顿；35 MB 的在线缓存从「一小时都下不完」变成十几秒落盘，之后重播直接读本地文件。代价是首段要等上游头部与首批字节（起播仍有 1~4 秒，与之前同一量级），以及播放时代理会保留 4 MB 级的分段缓冲。YouTube
若再调整限速阈值，只需调小分段大小。
---

## ADR-0129 签名求解串行化与客户端重试，避免 512 MB 实例被 OOM 杀掉

**背景**：ADR-0128 之后播放速度正常，但偶发「YouTube 播放暂时无法完成签名计算」。查 Render 事件日志：

```
server_failed  reason: { oomKilled: { memoryLimit: "512Mi" } }
```

用线上同一份求解程序 + 真实 2.9 MB 播放器 JS 在本机量：**一次 EJS 子进程峰值 RSS 约 300 MB**（`--jitless` 只降到 283 MB，堆上限调到 128 MB 甚至直接崩），叠加服务进程后已经逼近 512 MB；只要两个求解叠在一起（播放重试与诊断 / 切歌前后各解析一次）就会 OOM，容器被杀 → 请求拿到 5xx
→ 客户端把签名服务熔断 2 分钟，于是连续几次都报这句话。

**决定**：

- 服务端加**串行闸门**（`src/serial-queue.ts`）：同一时刻只跑一个 EJS 子进程，其余排队；排队超过 4 个直接返回可重试的 `NSIG_FAILED`，避免请求在队列里等到客户端超时。拿到闸门后重新检查缓存，排队期间别人算完的直接复用。
- 播放器 JS 缓存 30 分钟 → **6 小时**、条目 6 → 2（键是 `jsUrl`，播放器改版地址会变，不会串）；求解结果写回缓存。
- **复用 EJS 预处理脚本**：原始播放器脚本第一次求解时顺带返回 `preprocessed_player`，之后同一 `jsUrl` 的挑战改用 `type: 'preprocessed'` 直接喂给它。实测同一份播放器：原始脚本 307 MB / 1.28 秒，复用预处理脚本 **94 MB / 0.29 秒**——内存降到三分之一、
  时延降到四分之一，第二个播放器起基本不再有 OOM 风险。
- 子进程不再回吐 `output_preprocessed`（父进程少解析 3 MB），并加 `--max-old-space-size=256` 兜底：真撑不住时它自己报错退出，而不是拖垮整个容器。
- 客户端把失败分成两类：`401/403` 是 Token 问题，冷却 10 分钟并提示「签名服务鉴权失败」；`5xx / 408 / 429 / 网络 / 超时` 自动**重试一次**，只冷却 20 秒。每批候选 8 → 4。
- 解析播放时后台预热 `GET /api/config`（10 分钟节流），把会休眠的免费实例提前叫醒。
- 修掉上一轮诊断的回归：直链探测要拉 512 KB 量吞吐，但响应体上限还是 64 KB，导致所有探测都被判 `BAD_RESPONSE`、日志结论不可信；上限改为 1 MB。

**后果**：单次求解仍在 ~300 MB，但不再叠加；512 MB 免费实例够用，播放不再因容器被杀而误报「无法完成签名计算」。代价是并发请求要排队（单次求解约 1~3 秒），以及鉴权错误与瞬时错误的提示 / 冷却策略不同。若再出现 OOM，下一步是常驻 worker（播放器只解析一次）或升级到 1 GB 实例。
