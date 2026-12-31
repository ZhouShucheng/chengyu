# YouTube 音乐

返回 [`../README.md`](../README.md)；登录与账号库公共约定见 [`../accounts.md`](../accounts.md)。

## 内置 YouTube 音乐推荐与账号库

来源 id 为 `youtube`，显示「YouTube」，不需要服务地址或 Token。匿名即可读取公开搜索、相关推荐与公开播放列表并播放公开音频流；只支持粘贴浏览器 Cookie 登录（必须含 `SAPISID`，凭据只存保险库 `platform_login:youtube`，与解析页的平台 Cookie 互不影响）。

- **内容模型**：一个视频（`videoId`）对应一首歌，不按时长过滤，Shorts 也计入；标题取视频标题、歌手取频道名、封面取视频缩略图并升级 HTTPS，来源显示「YouTube」。不提供歌词（`supportsLyrics: false`），不接入第三方歌词源。
- **推荐池**：匿名请求主题搜索（榜单主题 + 新歌主题）与相关推荐，按 2:1:1 去重混合，复用 `MusicFeedPool` 10 分钟缓存、轮换起点与「换一批」；发现列表过滤直播 / 首播条目。登录后优先读取账号喜欢视频与歌单作为种子拉相关推荐，失败或为空时回退匿名池，不混入账号数据到匿名请求。匿名 `visitorData` 与轮换计数保存在
  `<support>/youtube-anonymous.json`：首次为空时从 YouTube 首页 HTML 获取并持久化，每次接口响应的 `responseContext.visitorData` 也会同步更新，播放遇到机器人校验后按节流刷新一次；接口返回 400 时从 YouTube 首页刷新公开 API Key / 客户端版本重试一次。
- **播放**：登录态先用当前 Cookie 请求 YouTube 首页读取会话 `VISITOR_DATA`、完整客户端上下文、客户端版本、`SESSION_INDEX` / `DELEGATED_SESSION_ID` 与 `STS`，播放请求带 Cookie、`SAPISIDHASH`、`X-Goog-AuthUser` /
  `X-Goog-PageId` 与 `X-Youtube-Bootstrap-Logged-In`；客户端链为 `WEB_CREATOR`（独立 1.x 版本 + Safari UA）→ `WEB_EMBEDDED_PLAYER` → `WEB_SAFARI` → `TVHTML5` → 匿名 `VISIONOS` →
  `IOS_PRODUCER`（儿童视频兜底）→ `ANDROID_VR`，近期失败的阶段 10 分钟内自动排后。`WEB_EMBEDDED_PLAYER` 先用 Cookie + Safari UA 请求 `embed/<videoId>?html5=1`，解析该 embed 页的专属 `visitorData`、embedded 客户端上下文、
  `encryptedHostFlags` 与播放器 JS 地址，播放请求的 `X-Goog-Visitor-Id` / context 使用 embed `visitorData` 并带 `encryptedHostFlags` 与 `thirdParty.embedUrl`；embed 页失败时才用首页会话兜底。`WEB_SAFARI` 返回 HLS
  时解析主清单的 `TYPE=AUDIO` 子清单（取最高码率视频关联的音频组），同时兼容 `streamingData.formats` 中的 HLS 清单地址。`TVHTML5` 用 Cookie + Samsung/Tizen UA 请求 `/tv` 读取 TV 会话上下文 / `visitorData` / 版本与 TV 播放器 JS 地址，只下载
  player JS 并用正则提取 `signatureTimestamp`（不执行 JS），带 Cookie + `SAPISIDHASH` + `signatureTimestamp` 请求 `player`，只接受直链或 HLS，跳过 DRM / SABR / cipher 格式。只接受直链 `audio/mp4` / `audio/webm` 或
  `manifest.googlevideo.com` 的 HLS 音频子清单；优先 AAC 最高码率、其次 Opus，过期时间取 URL `expire` 或 HLS 路径 `/expire/<秒>/`，缺失时 2 小时。`WEB` 客户端当前只返回 SABR 流、不再作为播放尝试；登录态会话缓存按完整 Cookie 摘要区分，重新粘贴 Cookie
  后刷新会话并清掉旧冷却。返回前对直链做 Range 0-1023 探测（状态 200/206、音频内容且响应体非空才接受；403 / 404 / 410 记为拒绝并继续下一个格式 / 客户端），跳过带 `drm` / `licenseInfos` 的格式与 SABR / cipher；HLS 先校验主清单与音频子清单（`#EXTM3U`、媒体清单含
  `#EXTINF`、拒绝 `SAMPLE-AES` 等 DRM 加密，允许未加密 / `AES-128`），再对音频子清单内的初始化片段与首个媒体分片做非空字节 Range 探测（分片 403 立即淘汰该客户端阶段）；所有候选失败时区分“音频地址无法访问”/“音频暂时不可用”/“音频受保护”/“当前未返回可播放音频”。所有 Dart 请求（推荐 /
  播放解析 / 预检 / 封面 / 下载 / 解析 / 同步 / 缓存 / 裁剪）按 Android 系统代理决定路由（`capabilities/network/`，系统返回代理才走代理，否则直连）；在线音频经 `RemoteAudioLoopbackProxy`（仅绑定 `127.0.0.1` 随机端口）流式转发，直链透传 Range、HLS
  清单内分片重写回本机网关，统一由 `SystemHttpClients` 携带完整请求头请求上游，并把上游 HTTP / 超时 / 网络 / 格式 / 受保护错误直接写回播放失败（仅 `127.0.0.1` 放行明文，不落盘、不写下载历史）。播放器通过 `errorStream` / 打开超时（20 秒）把失败上报播放会话，
  首次打开失败与播放中异步失败都会刷新地址（通过 `MusicFeedPlaybackFeedback` 把失效地址反馈给音源跳过）重试一次，仍失败按网络 / 超时 / HTTP / 格式 / 受保护显示可读提示而不是停在 0:00 / 0:00。不绕过会员 / 年龄 / 地区 / 直播 / 首播限制，不调用 ffmpeg、不写下载历史。
  机器人校验（YouTube `LOGIN_REQUIRED` 且原因为“请登录，以便我们确认你不是聊天机器人”）在所有 Cookie-capable 客户端都失败后按节流刷新匿名 `visitorData` 并短时冷却；登录态若 Cookie 客户端返回非机器人错误则优先抛出该错误，不再一概提示重新粘贴 Cookie。
- **播放**：`resolvePlayback` 请求公开 `player` 接口（`ANDROID_VR` 客户端上下文，带浏览器 UA 与 `visitorData`），优先 `audio/mp4`（AAC）最高码率音轨，其次 `audio/webm`（Opus）及其它音频，只接受直链 `url`，不处理 `signatureCipher`；
  播放请求头带客户端 `User-Agent`、`Referer` 与 `Origin`，过期时间取 URL `expire`（缺失时 2 小时）。登录后播放请求携带账号 Cookie 与 `SAPISIDHASH`，失败回退匿名公开流；不绕过会员 / 年龄 / 地区 / 直播 / 首播限制，机器人登录验证提示粘贴 Cookie 后重试，没有「试听」片段，
  不调用 ffmpeg、不写下载历史。
- **推荐歌单**：使用 YouTube 公开播放列表搜索（`params=EgIQAw%3D%3D`），按主题轮换换一批，支持关键词搜索与 continuation 翻页；歌单详情使用 `browse` 的 `VL<playlistId>` 与 continuation 分页，首屏最多 100 首并可加载更多；歌单只读，不提供收藏 / 关注。
- **榜单**：内置 12 个主题榜单目录（音乐热门 MV / 华语流行 / 欧美流行 / 日韩流行 / 说唱 / 电子 / 摇滚 / 民谣 / 现场 / 新歌 / 经典 / 纯音乐），由公开搜索与相关推荐结果生成并缓存，界面不标榜官方实时榜；目录卡片使用主题占位封面，详情头部取第一首曲目封面，首屏 100 首可加载更多。
- **登录**：`capabilities/platform_login/providers/youtube/youtube_login_provider.dart` 只支持粘贴浏览器 Cookie（登录管理直接显示「粘贴 Cookie 登录」，不显示扫码）；解析时只保留认证相关最小 Cookie 集（必须含 `SAPISID`，并保留 `SID` /
  `HSID` / `SSID` / `APISID` / `__Secure-3PSID` 等），保存前请求 `account/account_menu` 校验并读取频道 ID / 昵称 / 头像；凭据只存 `platform_login:youtube`，不打印、不回显，失效时提示重新粘贴。
- **账号库**：`youtube_account.dart` 使用 Cookie + `SAPISIDHASH` 请求头读取 `account/account_menu`（资料）、`browse` `FEplaylist_aggregation`（账号播放列表）、`browse` `VLLL`（喜欢视频）与 `browse`
  `VL<playlistId>`（歌单曲目，continuation 分页）；写操作使用 `like/like` / `like/removelike`（喜欢 / 取消喜欢）、`playlist/create`（新建歌单，默认私享）、`browse/edit_playlist`（`ACTION_ADD_VIDEO` /
  `ACTION_REMOVE_VIDEO` 加歌 / 移除）。写操作失败不自动重放，登录失效不自动换凭据重放。
- **控制器与界面**：`features/music/session/youtube_account_library_controller.dart` 只在会话内存缓存喜欢视频与歌单、登录变化自动加载 / 退出清空、刷新去重、加载更多、手动重试、喜欢乐观更新失败回滚、新建歌单、加歌 / 移除与计数校正；统一音乐页「我的」tab 平台歌单区「YouTube」提供「收藏
  / 歌单」二级切换（收藏 = 喜欢视频，歌单 = 全部播放列表，支持新建歌单与查看 / 移除曲目），播放页红心同步喜欢视频、更多面板「加歌单」列出「喜欢视频」、全部播放列表并支持新建；`+` 在 YouTube tab 新建歌单；账号库数据不写 `music-taste.json`。
- **边界**：只读取平台公开匿名数据与用户本人登录后的喜欢视频 / 播放列表信息；不映射稍后再看、订阅、评论；不下载视频 / 音频到下载目录；不绕过会员 / 年龄 / 地区 / 付费内容；Web 端按现有规则隐藏音乐模块与登录。
