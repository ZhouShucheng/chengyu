# 推荐音源

仿汽水音乐「音乐」tab 的推荐流默认使用**本地**（本地音乐库 + 已下载音频合并去重），首次安装默认本地；顶部居中「推荐源」按钮可切换为内置 **汽水公开推荐**、**QQ 音乐**、**网易云音乐**、**B 站**、**YouTube**（均无需部署服务器或配置）或 **自定义授权音源**（可选），切换后持久化并在下次打开软件时自动使用上次来源。汽水音乐默认匿名读取官方推荐流，可选扫码登录（车机 OAuth 凭据只存本机保险库）；播放解析仍走公开匿名接口，客户端不包含账号 Cookie、官方客户端签名器、VIP 整曲接口或音频解密逻辑。QQ 音乐匿名读取公开推荐池与歌词，并匿名播放免费歌曲完整流；会员 / 无权限歌曲匿名回退公开 60 秒试听片段并标记「试听」，账号库与账号权益内完整歌曲需要可选 QQ 扫码登录；账号写接口使用纯 Dart 的 QQ 网页请求签名与 ag-1 请求加密，不涉及音频解密。网易云音乐匿名推荐无需登录：每日推荐、推荐新歌与轮换榜单混合，免费歌曲完整播放，会员歌曲播放公开 30 秒试听片段并标记「试听」，公开 LRC 歌词；可选新版 PC 协议扫码登录或粘贴 Cookie 兜底登录（凭据只存本机保险库 `platform_login:netease`），登录后推荐每日接口优先使用账号 Cookie（失败回退匿名），播放请求可携带账号 Cookie 完整播放账号权益内歌曲（无权益回退匿名试听），并支持音乐首页第五个 tab「网易云音乐」的收藏 / 歌单、播放页收藏与加歌单同步；登录请求使用纯 Dart 的 eapi 加密、账号读写请求使用纯 Dart 的 weapi（AES-128-CBC + RSA）请求加密，均只用于对应请求，不用于音频解密。B 站匿名混合音乐区排行榜、音乐区最新视频与相关推荐作为推荐池，登录后优先尝试首页推荐中筛选出的音乐区视频（失败回退匿名池）；视频按一首歌处理，播放时请求公开 `playurl` 取最高可用 DASH 纯音频流（无 DASH 时回退渐进 MP4），不绕过会员 / 充电专属，不提供试听片段与歌词；可选 B 站官方网页扫码登录（支持粘贴完整 Cookie 兜底，凭据只存本机保险库 `platform_login:bilibili`，与解析页原有 B 站 Cookie 互不影响），登录后支持音乐首页第六个 tab「B 站」的收藏夹 / 歌单、播放页收藏与加收藏夹同步；推荐歌单使用公开视频合集，榜单内置音乐区总榜与 11 个音乐子分区榜。YouTube 匿名混合主题搜索 + 相关推荐 + 榜单曲目作为推荐池，登录后优先使用账号喜欢视频 / 歌单作为种子（失败回退匿名池）；视频按一首歌处理，播放时请求公开 `player` 接口提取最高可用音频（优先 AAC，回退 Opus；直链不可得时支持音频 HLS 子清单），直链与 HLS 首个真实音频分片先做非空字节 Range 探测验证可播放并跳过 DRM / 加密 HLS，失败客户端阶段 10 分钟内排后，播放器失败反馈后跳过失效地址重试，登录态使用当前 Cookie 会话的 `visitorData`、完整网页上下文与 Cookie-capable 客户端（`WEB_CREATOR` / `WEB_EMBEDDED_PLAYER` / `WEB_SAFARI` / `TVHTML5`），匿名回退 `VISIONOS` / `IOS_PRODUCER` / `ANDROID_VR`，不绕过会员 / 年龄 / 地区 / 直播限制，不提供试听片段与歌词；只支持粘贴包含 `SAPISID` 的浏览器 Cookie 登录（凭据只存本机保险库 `platform_login:youtube`），登录后支持音乐首页第七个 tab「YouTube」的喜欢视频 / 歌单、播放页收藏与加歌单同步；推荐歌单使用公开播放列表搜索并支持关键词搜索，榜单内置 12 个主题榜单。

- 本地推荐源实现：`lib/capabilities/music_feed/sources/local/`
- 内置汽水源实现：`lib/capabilities/music_feed/sources/soda/`
- 内置 QQ 音乐源实现：`lib/capabilities/music_feed/sources/qq/`
- 内置网易云音乐源实现：`lib/capabilities/music_feed/sources/netease/`
- 自定义授权源实现：`lib/capabilities/music_feed/sources/custom/`
- 共享网络 / 分页 / 校验：`lib/capabilities/music_feed/shared/` 与 `music_feed_http*.dart`
- 封面图片 provider：`lib/capabilities/music_artwork/`（IO 用 `headers.set` 覆盖默认 UA，Web 委托 `NetworkImage`）
- 音源注册表：`lib/capabilities/music_feed/music_feed_registry.dart`
- 控制器：`lib/features/music/session/music_recommendation_controller.dart`
- 公共平台登录：`lib/capabilities/platform_login/` 与 `lib/features/platform_login/`

## 目录与扩展约定

```text
lib/capabilities/music_feed/
  music_feed.dart
  music_feed_types.dart
  music_feed_source.dart          # MusicFeedSource 统一接口
  music_feed_registry.dart        # 内置音源注册表
  music_feed_http.dart            # 条件导出
  music_feed_http_io.dart         # dart:io HttpClient
  music_feed_http_stub.dart       # 不支持平台的桩
  shared/
    music_feed_lrc.dart          # 通用行级 LRC 歌词解析
    music_feed_pool.dart          # 候选池缓存、轮转游标、排除 id
    music_feed_validation.dart    # 地址 / 请求头 / 错误映射
  sources/                # 每个推荐源一个子目录：本地 / 汽水 / QQ / 网易云 / B 站 / YouTube / 自定义
    local/
      local_source.dart         # 本地音乐 + 已下载音频合并去重（数据由 AppShell 注入）
    soda/
      soda_source.dart
      soda_endpoints.dart
      soda_models.dart
      soda_identity.dart
      soda_car_protocol.dart
      soda_car_credential.dart  # 车机 OAuth 凭据模型（登录与账号库共用）
      soda_car_api.dart
      soda_car_account.dart     # 车机官方账号库（收藏 / 歌单读写）
      soda_lyrics.dart          # KRC / LRC 歌词解析
    custom/
      custom_contract_source.dart
    qq/
      qq_source.dart              # 公开推荐池 / 匿名与登录后 vkey 播放 / LRC 歌词
      qq_account.dart             # QQ 账号库读取与收藏 / 歌单写接口
      qq_protocol.dart            # musicu / musics 信封与错误映射
      qq_crypto.dart              # zzc 请求签名 + ag-1 AES-128-GCM
      qq_login_provider.dart      # 位于 capabilities/platform_login/providers/qq/
    netease/
      netease_source.dart         # 推荐池 / 播放与试听（登录态账号权益优先）/ LRC 歌词
      netease_endpoints.dart      # 接口地址、静态请求头、榜单与 CDN 白名单
      netease_models.dart         # 每日推荐 / 新歌 / 榜单曲目与账号歌单模型
      netease_protocol.dart       # GET JSON 与错误映射
      netease_lyrics.dart         # LRC 歌词解析
      netease_identity.dart       # 匿名轮换计数
      netease_credential.dart     # 登录凭据（MUSIC_U / __csrf / uid）
      netease_crypto.dart         # weapi / eapi 请求加密（仅账号与登录请求）
      netease_qr.dart             # 本地二维码 PNG 生成与新版扫码地址
      netease_account.dart        # 账号歌单 / 收藏读取与写接口
    bilibili/
      bilibili_source.dart        # 音乐区推荐池 / playurl 纯音频播放 / 公开合集 / 榜单
      bilibili_models.dart        # 视频 / 合集 / 收藏夹 / 账号资料解析
      bilibili_endpoints.dart     # 接口地址、静态请求头、内置榜单目录
      bilibili_identity.dart      # 匿名 buvid3 / buvid4 与轮换计数
      bilibili_credential.dart    # 音乐登录凭据（SESSDATA / bili_jct / mid）
      bilibili_account.dart       # 账号收藏夹 / 收藏夹曲目 / 收藏写接口
      bilibili_protocol.dart      # 请求头、HTTP / 业务错误与 JSON 解析
      bilibili_qr.dart            # 本地生成扫码登录二维码 PNG
    youtube/
      youtube_source.dart         # 主题搜索推荐池 / player 音频播放 / 公开播放列表 / 主题榜单
      youtube_models.dart         # 视频 / 播放列表 / 账号资料解析
      youtube_endpoints.dart      # 接口地址、静态请求头、12 个主题榜单定义
      youtube_identity.dart       # 匿名 visitorData 与轮换计数
      youtube_credential.dart     # 登录凭据（SAPISID 等最小 Cookie 集）
      youtube_hls.dart            # HLS 主清单音频子清单解析、DRM / 加密检查
      youtube_account.dart        # 喜欢视频 / 播放列表 / 点赞与歌单写接口
      youtube_protocol.dart       # InnerTube 请求上下文、SAPISIDHASH 与错误映射
```

新增平台时：

1. 在 `sources/<platform>/` 实现 `MusicFeedSource`，只把该平台的接口地址、静态请求头、JSON 解析与播放解析放在自己的文件里；
2. 在 `music_feed_registry.dart` 登记 `MusicFeedSourceInfo` 并加入 `create` 分支；
3. 在 `test/fixtures/music_feed/<platform>/` 与 `test/media/music_feed/<platform>_source_test.dart` 增加固定样本单测；
4. 不改播放器、推荐控制器与已有平台目录；新平台继续遵守匿名公开数据与试听片段边界，不接入 Cookie、签名器或解密逻辑。

`MusicFeedSource` 统一提供：

- `fetchRecommendations(MusicFeedQuery)`：按游标分页获取推荐歌曲元数据；
- `resolvePlayback(trackId)`：播放时解析 / 刷新播放地址，可标记 `preview`；
- `info`：音源 id、名称、说明、是否需要配置、是否支持歌词；
- `close()`：释放网络资源；
- 可选 `MusicFeedLyricsSource.fetchLyrics(trackId)`：平台公开歌词；平台没有歌词时返回 null。

推荐流按音源 id 记录歌曲（`RemoteMusicInfo.sourceId`），进度 key 为 `remote:<sourceId>:<id>`；`MusicFeedPool` 统一提供候选池缓存、轮转「换一批」、游标分页和 `excludeIds` / `recentTrackIds` 过滤，新平台只需把歌曲放进候选池。

## 本地推荐源（默认）

来源 id 为 `local`，名称「本地」，实现位于 `lib/capabilities/music_feed/sources/local/`：`local_source.dart`（`LocalMusicFeedSource`）负责读取目录与口味信号，`local_recommender.dart` 负责权重计算与加权随机排序；不发起网络请求，本地音乐库、下载历史与口味数据通过 `AppShell` 注入的回调提供，`music_feed` 不反向依赖 `features`。

- 合并本地音乐库已扫描歌曲（`MusicLibraryController.items`）与已下载音频（`MediaTaskStore` 历史），按 `progressKey` 去重；
- 按本地口味信号计算权重后做加权随机排列（无放回，当前播放列表内不重复）：基础 `1.0`；收藏 `+4.5`；每加入 1 个歌单 `+1.2`（最多 3 个）；播放次数 `log2(1 + 次数) × 1.0`（封顶 `+4.0`）；完播率 `+1.5 × 完播/播放`；跳过率 `-2.0 × 跳过/(播放+跳过)`；「少推荐」权重 `× 0.08`；最近播放 6 小时 / 24 小时 / 7 天内分别 `× 0.35 / 0.55 / 0.8`；从未播放 `+1.2`，超过 30 天未播 `+0.5`；最后乘 `0.6–1.4` 随机扰动，用指数竞赛（`-ln(U) / weight` 升序）生成顺序；首次取 9 首，之后每次补 6 首时按最新口味重新加权随机，排除当前播放列表内已有歌曲；曲库全部出现过后重新生成一轮继续循环（历史里允许保留同一首歌的旧位置），只有一首歌时循环该曲；每次打开软件、切换来源或重新选择本地源都会重新生成首批；
- 本地收藏、歌单与播放统计保存在 `<support>/music-taste.json`（`MusicTasteStore` / `MusicTasteController`）：收藏列表、本地歌单（id / 名称 / 曲目快照）、按 `progressKey` 记录的播放次数 / 完播次数 / 跳过次数 / 最近播放 / 最近跳过 / 少推荐；会话在本地或已下载曲目真正开始播放时计数一次（暂停继续不重复），自然播完记完播，播放不到 30% 手动切歌记跳过，远程曲目不记录；
- 仿汽水与经典播放器的「喜欢 / 收藏」对本地与已下载曲目真实切换（实心图标 + 强调色）；「加歌单」支持选择已有本地歌单或新建歌单并去重加入；「少推荐」可切换负反馈；在线歌曲仍保持占位提示；
- 首页「收藏」标签展示真实收藏列表并可播放 / 取消收藏；「我的」标签展示本地歌单，`+` 新建歌单，点击进入 `MusicPlaylistPage` 查看 / 播放 / 移除歌曲 / 删除歌单；
- 以仿汽水滑动窗口队列播放，保留进度与最近播放；不写会话快照（启动后按来源重新生成推荐）；
- 启动时不主动弹媒体权限：先用本地缓存与已下载音频，无权限 / 无歌曲时显示空态和「本地音乐」「已下载音乐」入口；
- 从本地音乐页授权 / 扫描后返回，若当前为本地源且队列为空会自动刷新本地推荐队列；
- 本地来源不显示在线「为你推荐」空态按钮。

## 内置汽水公开推荐

来源 id 为 `soda`，显示「汽水音乐」，不需要服务地址或 Token。默认先请求车机开放平台官方推荐流（匿名公开 `client_token`；登录后附加 `common_params.user_id`），失败时回退公开发现页电台 / 推荐歌单 / 热歌榜；全程不使用 Cookie 或 `x-helios` / `x-medusa` 签名头，也不请求 App 端整曲接口：

- 车机官方推荐流：`GET https://open.qishui.com/api/luna/v1/platform/client/token/get/` 获取公开 `client_token`（当前推荐源实例缓存；推荐接口返回 `err_no=28001008` 时刷新并重试一次）；`POST https://open.douyin.com/api/luna/v1/platform/feed/song-tab/`（`LunaOpenSDK/1.0.10`，车机公共参数含 19 位 `device_id` / `vehicle_id`、`access-token: client_token`，请求体 `played_media=[]` / `count=20` / `feed_preference`；登录后 `common_params.user_id`）解析 `data.items[].entity.media.track_entity` 的 `base_info` / `related_info` / `display_info`；本轮只读默认推荐流，不做熟悉 / 新鲜 / 场景选择器，也不混入账号歌单或喜欢；
- 发现页（兜底）：`POST https://beta-luna.douyin.com/luna/discover`（App 公开匿名 UA `Luna/19.1.0 Android`，请求体 `first_request=true`）解析 `blocks[].inner_block[].resources[]` 里的 `discover_radio` 电台与 `discover_playlist` 推荐歌单；
- 电台歌曲流（兜底）：`POST https://beta-luna.douyin.com/luna/feed/radio/tracks`（`radio_id` + `count` + `cursor`）拉取推荐歌曲 Feed，与发现页歌单歌曲按 2:1 去重混合；
- 推荐歌单（兜底）：`POST https://beta-luna.douyin.com/luna/playlist/detail`（`playlist_id` + `count=100`）取歌单歌曲；App 歌单接口失败时回退公开 PC `GET https://api.qishui.com/luna/pc/playlist/detail`；
- 轮换与匿名身份：本机 `<support>/soda-anonymous.json` 首次生成并持久化随机 `device_id` / `iid` / `fp`、19 位车机设备标识 `carDeviceId` 与轮换计数，后续复用；登录与车机推荐流共用同一 `carDeviceId`；每次重新加载推荐池递增计数用于车机请求计数与兜底电台 / 歌单轮换，实现「换一批推荐」；PC 接口复用同一份稳定设备参数；
- 兜底：车机推荐流失败时回退公开发现页（App 发现页失败再回退公开 PC `POST /luna/pc/discover/mix`，`block_type=discover_playlist_mix`，`sub_channel_id=0` 取歌单）；电台与歌单全部失败时回退公开热歌榜 `GET https://api.qishui.com/luna/pc/charts/7036274230471712007`；
- 缓存：服务端无部署，客户端内存缓存候选池 10 分钟；同一批内分页与「换一批」由 `MusicFeedPool` 的本地轮转游标完成；
- 推荐列表：只返回标题 / 作者 / 专辑 / 封面 / 时长 / 来源，不预取播放地址；`excludeIds` 与 `recentTrackIds` 会过滤掉已拿过和正在播放的歌；
- 播放地址解析：保持匿名公开接口，优先 `GET https://beta-luna.douyin.com/luna/h5/seo_track`，失败时回退公开 Web `GET https://api.qishui.com/luna/pc/track_v2`（`device_platform=web`），再请求返回的 `url_player_info` 获取 `PlayInfoList`，选择无需 `PlayAuth` 的最佳候选；不携带 Cookie 或登录凭据、不调用 App 整曲接口、不移植解密；直链带未解 `n` 或 `signatureCipher` 的 `s` 时先经「YouTube 签名服务」（`POST /api/youtube/nsig`）换成可播放地址，服务端只做纯计算、不接收 Cookie、不转发媒体字节；音频由 `just_audio` 播放本机 `127.0.0.1` 回环网关转发的 CDN 流（按系统代理 / VPN 与完整请求头流式透传、不落盘、不下载），音频字节不经过远端服务器；
- 歌词：复用同一匿名 `seo_track` 响应里的 `lyric.content`（KRC 逐字格式，兼容 `seo_track.lyric` 与普通 LRC 行），`soda_lyrics.dart` 解析为行级时间轴（起始时间 / 时长 / 去掉 `<...>` 逐字标签后的正文）；同一音源实例内缓存 `seo_track` 结果，让播放解析与歌词读取共享一次请求；没有正文返回 null，不携带 Cookie / 登录 / 签名，不请求新域名；第一版不做逐字动画、翻译、导出或第三方歌词源；
- 试听标记：公开接口只返回会员歌曲的试听片段时，`resolvePlayback` 返回 `preview: true`，歌名旁标签仅显示「试听」（不再拼接来源名），普通在线曲目歌名右侧不显示来源标签，信息弹窗也标记「试听」；
- 拒绝解密：候选流带非空 `PlayAuth` 时直接返回错误「该歌曲需要会员，暂不支持播放完整版本」，不做任何解密；若候选列表同时有需要解密的流和无需解密的公开流，只选择无需解密的流；
- 失败降级：车机推荐流失败时回退发现页；电台、歌单或热歌其中一条失败时使用仍可用的内容；全部失败时返回「汽水音乐暂时不可用，请稍后重试」并可继续重试，不会伪造歌曲。

限制：这些是平台公开接口，不是官方授权 API；平台改版、限流或网络环境变化时可能失效。VIP 歌曲只能播放公开试听片段，不提供完整版本；自动刷新只覆盖免费歌曲或平台公开允许的试听流。

## 平台登录管理（可选）

扫码登录与平台账号管理是公共能力，不绑定推荐源或音乐播放器：

- 能力层：`lib/capabilities/platform_login/` 定义通用的 `PlatformLoginProvider`（二维码创建 / 状态轮询 / 资料读取 / 凭据格式校验）、`PlatformQrLogin` / `PlatformQrStatus` / `PlatformAccountProfile`、二维码图片 data URL 解码与 `PlatformLoginRegistry`；具体平台实现在 `providers/<id>/`，当前已接入 `providers/soda/`（汽水音乐 / 抖音开放平台车机 OAuth，含纯 Dart P-256 ECDSA / PKCS#10 CSR / ticket-guard 签名工具 `soda_car_crypto.dart`）、`providers/qq/`（QQ 音乐 / QQ 扫码 + OAuth code 换音乐登录态）与 `providers/netease/`（网易云音乐 / 新版 PC 协议 eapi 扫码 + 本地二维码 PNG + 账号资料 + 粘贴 Cookie 兜底，不新增原生依赖）。
- 通用界面与控制器：`lib/features/platform_login/` 提供 `PlatformLoginController`、通用扫码弹窗（`qr_login_dialog.dart`）、设置页「平台登录管理」子页（`platform_login_page.dart`）与解析平台 Cookie 卡片（`platform_cookie_panel.dart`）。平台登录提供方带 `PlatformLoginCategory`（`parse` / `music`），登录管理页按它分 Tab 展示；可选的 `PlatformManualLoginProvider` 让支持手动凭据的平台在扫码弹窗里显示「粘贴 Cookie 登录」兜底入口（当前网易云与 B 站实现），输入经校验后写入同一保险库。
- 设置入口：设置 tab「平台登录管理」顶部提供「全部 / 解析 / 音乐」三个 Tab（默认「全部」）；「全部」显示全部登录账号与解析平台 Cookie，「解析」显示抖音 / 快手 / B 站平台 Cookie（以及后续解析类登录），「音乐」显示汽水音乐、QQ 音乐、网易云音乐与 B 站登录卡（以及后续音乐类登录）。账号卡显示昵称 / 账号 ID / 会员标记，可扫码登录、刷新资料、确认退出，已登录时「刷新资料」与「退出登录」固定同一行；Cookie 卡以密文输入保存 / 清除，已保存的值不回显，仍使用原保险库键与 `MediaSettingsStore` 读写，同步与备份不受影响。设置→解析页只保留默认画质、文件名模板与第三方解析兜底。
- 源相关第二入口：仿汽水「推荐源」面板顶部为「推荐源 / 登录可选」两个 tab（`PixelSegmented`，默认停在「推荐源」，切换 tab 不关闭面板）：「推荐源」tab 只列来源（本地 / 汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / 自定义授权音源，当前项标「（当前）」），「登录可选」tab 列汽水 / QQ 音乐 / 网易云音乐 / B 站账号行，行名与来源名一致、右侧显示「未登录」或已登录昵称，未登录点击扫码登录、已登录点击进入平台登录管理页；「在线推荐」设置页选中内置在线源时显示对应账号（可选）区块（扫码登录 / 账号管理 / 退出登录）。仿汽水「更多」面板圆形操作行新增「播放速度」「曲目信息」两个按钮（接在「加歌单」后面，倍速按钮显示当前倍速），底部只保留「关闭播放」；界面名称统一为「汽水音乐」，账号数据全平台通用同步，仅接口调用来自车机开放平台。
- 扫码与换票：`GET https://open.douyin.com/oauth/get_qrcode/`（`aid=1128` 与车机 `client_key` / `signature` / `app_identity` 等固定参数）返回 `data.token` 与 `data.qrcode` PNG，二维码内容为 `aweme://authorizedy?...` 深链，抖音 App 可直接扫码确认；`GET /oauth/check_qrcode/` 每 2 秒查询状态（`new` / `scanned` / `confirmed` / `expired` / `refused`），确认后带 `code` 调 `GET https://open.qishui.com/api/luna/v1/platform/access/code/get/` 取 `access_code` / `open_id`；用本机新生成的 P-256 密钥与 PKCS#10 CSR 调 `POST https://open-client.douyin.com/passport/open/get_access_ticket/` 换取 `bd-ticket-guard-server-data`（ticket / ts_sign / client_cert）；再以 ticket-guard 签名头调用 `POST https://open.douyin.com/api/luna/v1/platform/me/info/` 读取账号资料。**2 秒是查询扫码状态，不会刷新二维码**；二维码有效期约 5 分钟，可截图后切到抖音 App 扫码；切后台暂停轮询、回前台立即查询一次；过期显示「二维码已过期」与手动「刷新二维码」按钮，不自动刷新；关闭弹窗停止轮询并清理临时二维码状态。
- 安全存储与续期：车机登录凭据（`ticket` / 本机 P-256 私钥 `guardKey` / `guardCert` / `guardTsSign` / `accessCode` / `openId` / `userId` / `deviceId` / `expiresAt`）与最近账号资料以 JSON 存入 `CredentialVault` 的 `platform_login:soda`，不写 `media-settings.json`，并从平台解析 Cookie 映射中排除；不打印、不回显、不拼进 URL；临近过期（小于 1 小时）刷新资料时用 `access/code/refresh/` + 旧 `guardCert` 换票；登录失效或旧版不兼容凭据在初始化 / 刷新时清理并恢复未登录。保险库不支持的平台禁用登录并提示「当前平台不支持安全保存登录状态」。
- 登录态使用：`PlatformLoginController` 同时注入设置页、推荐源面板、在线推荐设置页、`MusicRecommendationController` 与各平台账号库控制器；汽水推荐源通过 `sodaCredential` 只在车机 `feed/song-tab` 请求的 `common_params.user_id` 中附带账号标识；车机官方账号库（音乐首页「汽水音乐」tab 与播放页收藏 / 歌单同步）使用同一登录凭据与 `common_params.user_id`，凭据共享模型在 `soda_car_credential.dart`，`refreshProfile(..., forceRefresh: true)` 可强制换票重试一次。播放地址解析始终走匿名公开 H5 SEO / Web `track_v2`，不带 Cookie / 登录凭据、不调用 App 整曲接口、不移植解密。网易云音乐通过 `neteaseCredential` / `neteaseCredentialProvider` 将登录凭据注入推荐源，账号库与播放解析共用 `platform_login:netease`；QQ 音乐通过 `qqCredential` / `qqCredentialProvider` 注入。退出登录移除保险库键、清空账号库内存缓存并恢复匿名推荐；登录后进入推荐流或点「换一批」时使用新登录态。

## 汽水音乐官方账号库（可选）

扫码登录后，音乐首页在现有「我的 / 收藏」右侧新增「汽水音乐」tab（后续「QQ 音乐」「网易云音乐」「B 站」为第四 / 第五 / 第六个 tab），专门展示与管理官方账号的收藏和歌单；不改动现有「我的 / 收藏」内容。界面统一显示「汽水音乐」，不再区分车机版（账号数据全平台通用同步，仅登录与账号接口调用来自车机开放平台）。未登录时显示登录空态与「登录汽水音乐」按钮（打开通用扫码弹窗）；登录后顶部为「收藏 / 歌单」二级切换（`PixelSegmented`）与刷新按钮；车机协议没有新建歌单接口，汽水 tab 不显示 `+`（其他 tab 仍新建本地歌单），官方新建歌单需在汽水音乐 App 创建后刷新。

- 能力层 `capabilities/music_feed/sources/soda/soda_car_account.dart`：`SodaCarAccountApi` 使用与登录相同的 ticket-guard 签名头与 `common_params.user_id` 请求 `https://open.douyin.com/api/luna/v1/platform/` 下的车机开放平台账号接口：`me/playlist/`（我的歌单，含系统「我喜欢的音乐」`base_info.type == 1`、用户自建歌单 `type` 为 `2 / 3 / 11` 与只读系统歌单，如 `type == 4` 的「抖音收藏的音乐」；未知类型按只读处理）、`me/collection/mixed/`（收藏的歌单，只读）、`playlist/detail/`（歌单曲目分页使用公开 `client_token` 读取，先请求 `open.qishui.com/api/luna/v1/platform/client/token/get/` 并在实例内缓存，携带车机公共参数与 `common_params.user_id`；喜欢歌单 `type: 1` 且首屏 `cursor` 为空字符串、普通歌单首屏 `cursor` 为 `'0'`，始终发送 `owner_id`；令牌过期错误码 `28001008` 等刷新一次并重试一次，仍失败映射为「汽水音乐暂时不可用」，不会误报登录失效或触发重新扫码）、`media/collect/` 与 `media/cancel/collect/`（收藏 / 取消收藏单曲）、`playlist/append/` 与 `playlist/delete/`（只用于 `base_info.type` 为 `2 / 3 / 11` 的用户自建歌单）；写操作允许平台成功时不返回 `data`。车机协议没有新建歌单端点，不调用 `playlist/create/`。账号 ticket-guard 接口登录失效错误码 `28001003 / 28001007 / 28001008 / 10007 / 28003048` 映射 `AUTH_EXPIRED`，`28035006` 映射 `UNSUPPORTED`；读取遇到 `AUTH_EXPIRED` 时强制刷新资料换票并重试一次，写操作（收藏 / 加歌单 / 移出歌单）不自动换票重放；公开 `client_token` 接口的鉴权失败只刷新客户端令牌，不会让账号退出或提示重新扫码。
- 曲目解析：`parseSodaCarTrack` 兼容推荐流 `entity.media.track_entity`、歌单详情 `media_entities` 与 App `track_wrapper.track` 结构，解析 `base_info` / `related_info` / `display_info` 与封面，并读取 `media_state.is_collected` 作为初始收藏状态（`SodaTrack.collected` → `MusicFeedItem.collected` → `RemoteMusicInfo.collected`）。
- 控制器 `features/music/session/soda_account_library_controller.dart`：`SodaAccountLibraryController` 只在会话内存缓存歌单、喜欢歌曲与歌单曲目分页，不写入 `music-taste.json`；登录状态变化时自动加载或清空缓存；支持刷新、加载更多、重试、收藏乐观更新失败回滚与自建歌单移除歌曲；区分可编辑自建歌单与只读系统歌单，写操作登录失效不自动换票重放。收藏列表会合并本次会话已成功收藏的歌曲，避免服务端列表延迟导致暂时看不到；加载 / 刷新请求去重，`ensureLoaded()` 等待进行中的刷新；加载失败后停留在错误态由用户点按重试，不在界面重建时自动重试。歌单歌曲数兼容 `track_count / track_cnt / count_tracks / media_count` 等列表嵌套字段，缺失时保持未知而不当成 0；列表缺少计数或返回 0 时通过 `playlist/detail/` 首屏 / 实际曲目数补齐并保留已验证计数，刷新不归零；详情加载回写计数与元数据，加歌 / 移出 / 收藏只在计数已知且确有变化时调整，计数未知时写成功后向详情校正，重复加歌不重复计数。`SodaAccountLibraryScope` 在 `main.dart` 包裹全应用，`AppShell` 创建并注入音乐首页、全屏播放页、更多面板与二级歌单页。
- 音乐首页 tab 内容：`widgets/soda_account_tab.dart` 的「收藏」列出官方「我喜欢的音乐」曲目（点击以当前列表为队列播放、下一首播放、取消收藏、加载更多、重试）；「歌单」列出「我喜欢的音乐」入口、「我创建的歌单」（为空时提示在汽水音乐 App 创建后刷新）、只读「系统歌单」（如「抖音收藏的音乐」）与只读「收藏的歌单」。点击歌单进入 `pages/soda_playlist_page.dart`（`SodaPlaylistPage`）查看 / 播放 / 加载更多；自建歌单可移除歌曲，喜欢歌单可取消收藏，系统歌单与收藏的歌单只读。两个页面都只在进入 / 切换二级 tab 时触发一次加载，失败后显示错误与手动重试按钮，不自动循环重试。
- 播放页同步：`widgets/soda_account_dialogs.dart` 提供未登录时先弹扫码登录的 `ensureSodaAccountLogin` / `runWithSodaAccount`。仿汽水播放页对汽水推荐曲目（`remote.sourceId == 'soda'`）点收藏 / 喜欢时同步官方收藏（未登录先扫码，成功后更新红心并提示，失败回滚并提示），初始红心取推荐流 `media_state.is_collected`；本地曲目仍走本地口味收藏，其他远程曲目保持占位。仿汽水「更多 → 加歌单」对汽水推荐曲目打开官方歌单面板，只列出「我喜欢的音乐」（走收藏接口）与自建歌单；系统歌单与收藏的歌单不能加入歌曲，也不提供新建歌单。
- 普通播放器播放官方收藏 / 歌单曲目时，`MusicRecommendationController.resolveLibraryPlayback` 用独立音源实例走匿名公开播放解析，不写本地进度 / 会话快照 / 下载历史（会记录最近播放并按规则缓存在线音频）；`AppShell` 将其设为普通会话的 `refreshRemoteTrack`。
- 限制：账号接口与车机推荐流同属未公开文档接口，平台改版需同步解析与固定样本测试；车机协议不支持新建歌单，官方新建歌单需在汽水音乐 App 创建后刷新；系统歌单只读，不能加入或移除歌曲。

## 内置 QQ 音乐公开推荐与账号库

来源 id 为 `qq`，显示「QQ 音乐」，不需要服务地址或 Token。推荐池匿名读取公开推荐歌单、推荐新歌与热歌榜，播放地址也无需登录：免费歌曲播放完整普通音频，会员 / 无权限歌曲回退公开 60 秒试听片段并标记「试听」；账号库与账号权益内完整歌曲需要可选 QQ 扫码登录；客户端不调用 VIP 整曲或加密音频接口。

- 推荐池：公开推荐歌单 `POST music.playlist.PlaylistSquare/GetRecommendFeed`（`From=0&Size=20`）→ 歌单详情 `music.srfDissInfo.aiDissInfo/uniform_get_Dissinfo`；推荐新歌 `POST newsong.NewSongServer/get_new_song_info`（类型按轮换计数在 5 最新 / 1 内地 / 2 欧美 / 6 港台 / 4 韩国 / 3 日本之间切换）；歌单与新歌按 2:1 去重混合，全部失败时回退热歌榜 `musicToplist.ToplistInfoServer/GetDetail`（`topId=26`）。登录后优先尝试 `music.radioProxy.MbTrackRadioSvr/get_radio_track`（单次 `num=5`，接口每次最多返回 5 首且无游标）：按当前需要的 9 / 6 首循环取多批，按 MID 去重并保留未消费余量，持续保持可补歌；首次拿不到足够新歌或失败时回退公开池，后续补歌失败保留当前队列并可重试；
- 匿名身份与轮换：`<support>/qq-anonymous.json` 持久化 10 位随机 `guid` 与轮换计数，每次重新加载推荐池递增计数用于轮换歌单 / 新歌类型；生成 / 读取时避开平台会拒绝的测试值（如 `1234567890`，匿名 vkey 会返回 code 1000）；候选池复用 `MusicFeedPool` 的 10 分钟缓存、游标分页、排除 id 与「换一批」；
- 播放地址：无需登录；匿名请求使用 `comm.uin=0`、`param.uin=0`、`loginflag=0` 且不带 Cookie，登录后附加 Cookie 与 `comm.uin/authst`（`loginflag=1`）；`POST music.vkey.GetVkey/UrlGetVkey`（`guid/songmid/songtype/uin/loginflag/platform=20/filename`），失败回退 `vkey.GetVkeyServer/CgiGetVkey`；按 `M500{mediaMid}{mediaMid}.mp3`、`C400...m4a` 依次尝试普通音频流，完整音频无地址时回退公开试听文件 `RS02{mediaMid}.mp3`（单个 `media_mid`）并标记 `preview: true`；`mediaMid` / `size_try` 缺失时先查 `music.trackInfo.UniformRuleCtrl/CgiGetTrackInfo`，`size_try == 0` 跳过试听；仍无地址时提示「该歌曲需要会员或暂无版权，暂不支持播放」；只播放平台普通音频 / 公开试听流，不请求加密格式，不解密音频；CDN 地址校验 HTTPS 与 QQ 域名白名单，播放请求头带桌面 UA 与 `Referer: https://y.qq.com/`；
- 歌词：优先 `POST music.musichallSong.PlayLyricInfo/GetPlayLyricInfo`（兼容 Base64 LRC），失败回退公开 `GET https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=...&format=json&nobase64=1`；`qq_lyrics.dart` 解析 `[mm:ss.xx]` 行级时间轴（支持一行多时间标签），同一音源实例内缓存；无歌词返回 null；仿汽水播放页的两行歌词与全屏歌词面板对 QQ 在线曲目同样生效；
- 登录：`capabilities/platform_login/providers/qq/qq_login_provider.dart` 实现 QQ 扫码登录：先 GET 官方 `xlogin` 页面建立会话并取 `pt_login_sig` 等 Cookie，再经官方 xui 代理通道 `xui.ptlogin2.qq.com/ssl/ptqrshow` 取 PNG + `qrsig`（直连 `ssl.ptlogin2.qq.com` 生成的二维码会被手机 QQ 拒绝），每 2 秒用 `xui.ptlogin2.qq.com/ssl/ptqrlogin`（带 `login_sig`、`pt_uistyle=40`、`js_ver=26111016` 与会话 Cookie）查询等待 / 已扫描 / 过期 / 取消；确认后使用回调 `check_sig` 地址（校验 HTTPS、主机与路径）→ 302 到 `graph.qq.com/oauth2.0/login_jump` 收集 `p_uin` / `p_skey` / `pt_oauth_token`（忽略空值与 `Max-Age=0` 的删除项，避免覆盖有效 `p_skey`）→ `graph.qq.com/oauth2.0/authorize` 取 code（随机 `state` 并校验；表单保留 `switch=` 空值）→ `QQConnectLogin.LoginServer/QQLogin` 换 `musicid` + `musickey`；凭据（`uin` / `musicKey` / `loginType` / 资料）只存保险库 `platform_login:qq`，不打印、不回显；二维码约 2 分钟有效、2 秒只查状态不自动刷新、过期手动刷新；`fetchProfile` 读取 `fcg_get_profile_homepage.fcg`，登录失效映射 `AUTH_EXPIRED` 并清理登录态；第一版只支持 QQ 扫码，微信扫码后续再评估；
- 账号库：`qq_account.dart` 的 `QqAccountApi` 使用登录 Cookie 读取 `fcg_user_created_diss`（自建歌单，缺失时合成「我喜欢的音乐」入口）、`fcg_get_profile_order_asset.fcg`（收藏歌单，隐私错误按空列表处理）、`music.srfDissInfo.DissInfo/CgiGetDiss`（`dirid=201` 我喜欢的音乐）、`uniform_get_Dissinfo`（普通歌单曲目，`song_begin/song_num` 分页）与 `SongFavRead/IsSongFanByMid`（收藏状态）；写操作中，红心 / 取消红心走 `u.y.qq.com/cgi-bin/musics.fcg` 的 `PlaylistDetailWrite/AddSonglist|DelSonglist`（`dirId=201`，zzc 签名 + ag-1 AES-128-GCM 请求加密；与普通接口共用同一官方域名，避免 `u6.y.qq.com` 在部分网络解析到不可用节点导致 TLS 握手失败），自建歌单加歌 / 移出歌单走登录态 `musicu.fcg` 的 `AddSonglist/DelSonglist`（`dirId/tid/dirName/v_songInfo`）；收藏歌单只读，不提供 App 内新建歌单（需在 QQ 音乐 App 创建后刷新）；写操作失败回滚且不自动重试；
- 账号库控制器与界面：`features/music/session/qq_account_library_controller.dart` 只在会话内存缓存，不写 `music-taste.json`，登录变化自动加载 / 退出清空，支持刷新去重、加载更多、手动重试、收藏乐观回滚与歌单数量校正；音乐首页在「我的 / 收藏 / 汽水音乐」后新增第四个 tab「QQ 音乐」（横向滚动，未登录登录空态；登录后收藏 / 歌单二级切换、刷新；收藏列表播放 / 下一首 / 取消收藏 / 加载更多 / 重试；歌单列表含「我喜欢的音乐」「我创建的歌单」「收藏的歌单」；歌单详情支持播放 / 自建歌单移除 / 喜欢歌单取消收藏）；仿汽水播放页收藏与更多面板加歌单对 QQ 曲目同步账号（未登录先扫码登录，加歌单只列「我喜欢的音乐」与自建歌单）；普通播放器播放 QQ 账号库曲目时用当前登录凭据解析播放地址（无权益回退公开试听），不写本地历史 / 会话快照；
- 边界：QQ 登录凭据仅用于登录后的播放地址、账号库与用户主动触发的账号写请求；匿名播放只请求公开 vkey / 公开试听片段且不携带 Cookie；`qq_crypto.dart` 的 zzc / ag-1 仅用于账号写请求，不用于音频解密；不调用 VIP 整曲、加密音频或第三方代理解析；Web 端按现有保险库能力禁用登录 / 账号库 / QQ 播放，匿名推荐与歌词仍可用。

## 内置网易云音乐推荐与账号库

来源 id 为 `netease`，显示「网易云音乐」，不需要服务地址或 Token。匿名可读取每日推荐、推荐新歌与轮换榜单，过滤无法匿名播放的付费专辑；播放地址走公开接口：未登录或账号无权益时免费歌曲完整播放、会员歌曲返回公开 30 秒试听片段并标记「试听」，公开 LRC 歌词。可选扫码登录：登录后播放请求携带本人账号 Cookie，账号权益内歌曲走官方普通播放接口完整播放，无权益 / 失效 / 无地址回退匿名静态参数试听；并同步账号收藏与歌单。不调用特殊 VIP 整曲接口，不做 DRM / 音频解密。

- 推荐池：每日推荐 `GET https://music.163.com/api/v3/discovery/recommend/songs`（`data.dailySongs`；登录后携带账号 Cookie 获取个性化每日推荐，失败或为空回退匿名请求）；推荐新歌 `GET https://music.163.com/api/personalized/newsong?limit=100`（`result[].song`）；榜单 `GET https://music.163.com/api/v6/playlist/detail?id=<榜单ID>&n=100`（`playlist.tracks`，按轮换计数在飙升榜 `19723756` / 新歌榜 `3779629` / 原创榜 `2884035` / 热歌榜 `3778678` 之间切换）。三类歌曲按 2 份每日推荐 : 1 份新歌 : 1 份榜单去重混合；过滤 `fee == 4` 等无公开地址的付费专辑，保留免费（`fee=0/8`）与可试听的会员歌曲（`fee=1`）；
- 匿名身份与轮换：`<support>/netease-anonymous.json` 只保存轮换计数，每次重新加载推荐池递增计数，用于切换榜单并按 `rotation × 9` 旋转推荐池起点，实现「换一批」；候选池复用 `MusicFeedPool` 的 10 分钟缓存、游标分页、排除 id；登录状态变化后下一次加载检测凭据变化重新生成候选池；单个子接口失败时使用剩余来源，全部失败提示「网易云音乐暂时不可用，请稍后重试」；
- 扫码登录：使用新版网易云 PC 客户端协议，`POST https://interfacepc.music.163.com/eapi/login/qrcode/unikey`（`type=5`，eapi 加密，带 `os=pc` / `appver` / `deviceId` / `requestId=0` / `osver` 头与 Cookie，`e_r=false` 取明文响应）获取 `unikey`，二维码内容为 `https://st.music.163.com/st/platform/scanlogin?codekey=<unikey>&chainId=v1_<deviceId>_pc_login_<ms>&hdw_device=pc&hdw_appid=pc&hitExp=1`，客户端用纯 Dart `qr` 依赖生成矩阵并用 `archive` zlib 编码为 PNG data URL（不请求第三方二维码服务）；轮询 `POST https://interfacepc.music.163.com/eapi/login/qrcode/client/login`（`key, type=5`）映射 `800` 过期 / `801` 等待 / `802` 已扫码 / `803` 成功；成功后从响应 `cookie` 与 `Set-Cookie` 提取 `MUSIC_U`、`__csrf`（缺失时补生成），并请求 `GET /api/nuser/account/get` 读取 `userId` / `nickname` / `vipType` 作为账号资料。旧版 `music.163.com` + `type=1` 接口已触发网易风控（扫码确认后返回 `8821`「请切换其他登录方式或升级新版本再试」或 `-462`），不再使用；风控码统一提示稍后重试 / 切换网络 / 使用粘贴 Cookie 登录并停止轮询。扫码被风控拦截时可在扫码弹窗点「粘贴 Cookie 登录」，粘贴浏览器登录 `music.163.com` 后的 `MUSIC_U` 或整段 Cookie（含可选 `__csrf`，缺失补生成），校验 `/api/nuser/account/get` 资料后保存同一保险库。凭据（`MUSIC_U` / `__csrf` / `uid` 等）只保存到保险库 `platform_login:netease`；扫码 Cookie 不走 `/login/refresh`，失效后重新扫码；
- 账号库：`netease_account.dart` 读取 `GET /api/user/playlist?uid=&limit=&offset=&includeVideo=true`（`specialType == 5` 识别「我喜欢的音乐」，`creator.userId == uid` 区分自建与收藏歌单），`GET /api/v6/playlist/detail?id=&n=100000&s=8` 获取完整 `trackIds` 顺序，再按每批 100 首调用 `GET /api/v3/song/detail?c=[{"id":...}]` 补歌曲详情并按页返回；`GET /api/song/like/get?uid=` 读取红心 id 集合补全初始收藏状态；写接口通过 `netease_crypto.dart` 的 weapi 请求加密（AES-128-CBC 两次 + RSA，仅用于账号读写请求，不用于音频解密）并附带现代 Web 身份（浏览器 UA、Cookie `os=web` / `__remember_me` / `_ntes_nuid` / `_ntes_nnid` / `WEVNSM` / `WNMCID` / `deviceId` / `ntes_kaola_ad` / `NMTID`，payload 含 `csrf_token` 与 `e_r=false`；`deviceId` 登录时写入凭据，旧凭据缺失时从 `MUSIC_U` 稳定派生 52 位十六进制标识）：`/weapi/song/like` 红心 / 取消（`alg=itembased, trackId, userid, like, time=3`）、`/weapi/v1/playlist/manipulate/tracks` 加 / 删歌（`op=add|del, pid, trackIds=JSON数组, imme=true`，返回 `512` 时按官方行为把 id 列表重复一遍重试一次，`502` 视为已存在）、`/weapi/playlist/create` 新建歌单（`name, privacy=0, type=NORMAL`）；`301/302` 登录失效、`405` 操作频繁、`-460/-462` 风控提示稍后再试或切换网络、`400/401` 歌曲不可操作按错误映射提示；写操作不自动重试；
- 播放地址：`GET https://music.163.com/api/song/enhance/player/url?id=<id>&ids=[<id>]&br=128000`；未登录只带桌面 UA、`Referer: https://music.163.com/` 与静态客户端参数 `Cookie: os=pc; appver=8.9.70`（非账号 Cookie），免费歌曲返回完整 128k MP3，会员歌曲返回公开 30 秒试听片段并带 `freeTrialInfo`，解析为 `preview: true`（同时兼容 `fee == 1` 且时长不超过 61 秒的试听响应）；登录后请求携带 `MUSIC_U` / `__csrf` 与静态参数，账号权益内完整播放，无地址 / 登录失效 / 无权益回退一次匿名静态参数请求；无地址或 `code == -110` 时提示「该歌曲需要会员或暂无版权，暂不支持播放」；媒体地址统一 `http` 升级为 `https` 并校验 `.music.126.net` 域名白名单，按响应 `expi` 设置 `expiresAt` 过期前自动刷新；
- 封面：专辑封面使用网易云 CDN 地址并统一升级为 HTTPS；CDN 拒绝 Dart 默认 `User-Agent`（403），因此在线推荐条目携带浏览器 UA 封面请求头（`MusicFeedItem.coverHeaders` → `MusicTrack.coverHeaders`），由 `capabilities/music_artwork/` 的图片 provider 用 `headers.set` 加载（Flutter 内置 `NetworkImage` 的 `add` 会因重复 `user-agent` 抛异常）；Web 端委托浏览器 `NetworkImage`；播放页、队列、迷你条与封面取色 / 氛围底共用同一 provider；
- 歌词：`GET https://music.163.com/api/song/lyric?id=<id>&lv=1&kv=1&tv=-1`，读取 `lrc.lyric` 并由共享 `shared/music_feed_lrc.dart` 解析为行级时间轴（与 QQ 共用 LRC 解析，支持一行多时间标签）；同一音源实例内缓存最近 24 首，无歌词返回 null，网络 / 格式错误抛 `MusicFeedException` 供播放页重试；
- 账号库控制器与界面：`features/music/session/netease_account_library_controller.dart` 只在会话内存缓存，不写 `music-taste.json`，登录变化自动加载 / 退出清空，支持刷新去重、加载更多、手动重试、收藏乐观回滚与歌单数量校正；音乐首页在「QQ 音乐」后新增第五个 tab「网易云音乐」（横向滚动，未登录登录空态；登录后收藏 / 歌单二级切换、刷新；收藏列表播放 / 下一首 / 取消收藏 / 加载更多 / 重试；歌单列表含「我喜欢的音乐」「我创建的歌单」「收藏的歌单」；歌单详情支持播放 / 自建歌单移除 / 喜欢歌单取消收藏；`+` 可新建网易云歌单）；仿汽水播放页收藏与更多面板加歌单对网易云曲目同步账号（未登录先扫码登录，加歌单列出「我喜欢的音乐」、自建歌单与新建歌单，收藏歌单只读）；普通播放器播放网易云账号库曲目时通过音源动态读取登录凭据解析播放地址（无权益回退公开试听），不写本地历史 / 会话快照；
- 界面与边界：仿汽水播放页歌词区与全屏歌词面板、歌名旁「试听」标签、曲目信息弹窗沿用现有通用逻辑；推荐源面板账号行、平台登录管理（全部 / 音乐）与在线推荐设置页均提供网易云音乐账号入口；登录请求 eapi 与账号写接口 weapi 仅用于登录 / 账号请求，不调用 VIP 整曲接口、不做音频解密；Web 端按现有保险库能力禁用登录 / 账号库，匿名推荐与歌词仍可用。

## 内置 B 站音乐推荐与账号库

来源 id 为 `bilibili`，显示「B 站」，不需要服务地址或 Token。匿名即可读取音乐区排行榜、最新视频与相关推荐并播放公开视频的纯音频流；可选 B 站官方网页扫码登录或粘贴完整 Cookie 兜底（凭据只存保险库 `platform_login:bilibili`，与解析页原有 B 站 Cookie 卡互不影响）。

- **内容模型**：一个视频（`bvid`）对应一首歌，多 P 视频只播放第一 P（`cid` 取视频详情 / 分 P 第一项），不按时长过滤，所有音乐区 / 合集 / 收藏夹视频原样保留；标题取视频标题、歌手取 UP 主、封面取视频封面并升级 HTTPS，来源显示「B 站」。不提供歌词（`supportsLyrics: false`），不接入第三方歌词源。
- **推荐池**：匿名请求音乐区排行榜 `GET /x/web-interface/ranking/v2?rid=3&type=all`、音乐区最新 `GET /x/web-interface/newlist?rid=3&type=0&pn=1&ps=30` 与相关推荐 `GET /x/web-interface/archive/related?bvid=`，按 2:1:1 去重混合，复用 `MusicFeedPool` 10 分钟缓存、轮换起点与「换一批」；登录后优先请求首页推荐 `GET /x/web-interface/index/top/feed/rcmd`，逐条用视频详情筛选音乐区 / 音乐子分区 `tid`，拿不到音乐视频或失败时回退匿名池，不混入账号收藏夹内容。匿名指纹 `buvid3` / `buvid4` 通过 `/x/frontend/finger/spi` 获取并保存在 `<support>/bilibili-anonymous.json`，遇到 412 刷新一次重试。
- **播放**：`resolvePlayback` 先取视频详情补 `cid`，再请求 `GET /x/player/playurl?bvid=&cid=&fnval=4048&fnver=0&qn=64&fourk=1`：优先 `dash.flac.audio`、`dash.dolby.audio`，其次按码率选择 `dash.audio` 最高档；没有 DASH 音频时回退 `durl` 渐进 MP4；播放请求头带浏览器 `User-Agent` 与 `Referer: https://www.bilibili.com/video/<bvid>`，地址过期时间取 URL `deadline`（缺失时 2 小时）。登录后播放请求携带账号 Cookie，失败回退匿名公开流；不绕过会员 / 充电专属 / 地区限制，没有「试听」片段，不调用 ffmpeg、不写下载历史。
- **推荐歌单**：B 站没有公开歌单目录，推荐歌单使用公开视频合集（`ugc_season`）：从音乐区排行榜 / 最新 / 相关视频中抽样读取视频详情，提取所属合集去重后作为歌单卡片（合集名 / UP 主 / 集数 / 简介 / 封面），详情走 `GET /x/polymer/web-space/seasons_archives_list` 按 30 条分页（首屏最多 100 首并可加载更多）；歌单 id 编码为 `<mid>:<season_id>`。B 站 tab 保留搜索框，但提交搜索直接轻提示「B 站暂不支持搜索歌单」，不发网络请求；换一批与查看更多在已发现的合集池中轮换 / 追加，池耗尽时重新按轮换计数发现新一批。
- **榜单**：内置 12 个榜单目录：音乐区总榜（`ranking/v2?rid=3`，约 97 首）置顶，后面是原创音乐 / 翻唱 / VOCALOID·UTAU / 演奏 / 音乐现场 / 音乐综合 / MV / 乐评盘点 / 电台 / AI 音乐 / 音乐教学 11 个子分区榜（`ranking/region?rid=&day=7`，每榜条数较少）；榜单目录不预取封面（卡片使用主题占位），详情头部使用该榜第一首曲目封面，名次与加载更多沿用现有榜单详情。
- **登录**：`capabilities/platform_login/providers/bilibili/bilibili_login_provider.dart` 使用官方网页二维码 `GET /x/passport-login/web/qrcode/generate`（客户端用现有 `qr` + `archive` 本地生成 PNG）与 `GET /x/passport-login/web/qrcode/poll`（2 秒轮询只查状态，约 3 分钟有效，过期手动刷新）；确认后从响应 `Set-Cookie` 与跳转 URL 查询参数提取 `SESSDATA`、`bili_jct`、`DedeUserID`、`DedeUserID__ckMd5`、`sid`，请求 `GET /x/web-interface/nav` 读取 UID / 昵称 / 头像 / 大会员状态；粘贴 Cookie 兜底必须同时包含 `SESSDATA` 与 `bili_jct`，否则拒绝并提示需要完整 Cookie。凭据只存 `platform_login:bilibili`，不打印、不回显。
- **账号库**：`bilibili_account.dart` 使用登录 Cookie 读取 `GET /x/v3/fav/folder/created/list-all?up_mid=`（收藏夹列表，默认收藏夹按标题「默认收藏夹」识别并排第一，否则用列表第一个）、`GET /x/v3/fav/resource/list?media_id=&pn=&ps=20&platform=web&order=mtime&type=0&tid=0&keyword=`（收藏夹曲目分页，按 20 条追加）、`GET /x/web-interface/archive/relation?bvid=`（收藏状态补查）；写操作使用 `POST /x/v3/fav/resource/deal`（`rid=aid`、`type=2`、`add_media_ids` / `del_media_ids`、`csrf=bili_jct`）、`POST /x/v3/fav/folder/add`（新建收藏夹，`title` / `privacy=0` / `csrf`）；`aid` 缺失时通过视频详情补查并缓存。写操作失败不自动重放，登录失效由读取刷新凭据或重新扫码处理。
- **控制器与界面**：`features/music/session/bilibili_account_library_controller.dart` 只在会话内存缓存收藏夹与曲目、登录变化自动加载 / 退出清空、刷新去重、加载更多、手动重试、收藏乐观更新失败回滚、新建收藏夹、移除曲目与计数校正；音乐首页第六个 tab「B 站」提供「收藏 / 歌单」二级切换（收藏 = 默认收藏夹曲目，歌单 = 全部收藏夹，支持新建收藏夹与查看 / 移除曲目），播放页红心同步默认收藏夹、更多面板「加歌单」列出收藏夹并支持新建；无收藏夹时首次收藏自动创建「默认收藏夹」。`+` 在 B 站 tab 新建收藏夹；收藏夹数据不写 `music-taste.json`。
- **边界**：只读取平台公开匿名数据与用户本人登录后的收藏夹 / 视频信息；不映射点赞、稍后再看、他人合集；不下载视频 / 音频到下载目录；不调用付费 / 充电专属 / DRM 绕过接口；Web 端按现有规则隐藏音乐模块与登录。

## 内置 YouTube 音乐推荐与账号库

来源 id 为 `youtube`，显示「YouTube」，不需要服务地址或 Token。匿名即可读取公开搜索、相关推荐与公开播放列表并播放公开音频流；只支持粘贴浏览器 Cookie 登录（必须含 `SAPISID`，凭据只存保险库 `platform_login:youtube`，与解析页的平台 Cookie 互不影响）。

- **内容模型**：一个视频（`videoId`）对应一首歌，不按时长过滤，Shorts 也计入；标题取视频标题、歌手取频道名、封面取视频缩略图并升级 HTTPS，来源显示「YouTube」。不提供歌词（`supportsLyrics: false`），不接入第三方歌词源。
- **推荐池**：匿名请求主题搜索（榜单主题 + 新歌主题）与相关推荐，按 2:1:1 去重混合，复用 `MusicFeedPool` 10 分钟缓存、轮换起点与「换一批」；发现列表过滤直播 / 首播条目。登录后优先读取账号喜欢视频与歌单作为种子拉相关推荐，失败或为空时回退匿名池，不混入账号数据到匿名请求。匿名 `visitorData` 与轮换计数保存在 `<support>/youtube-anonymous.json`：首次为空时从 YouTube 首页 HTML 获取并持久化，每次接口响应的 `responseContext.visitorData` 也会同步更新，播放遇到机器人校验后按节流刷新一次；接口返回 400 时从 YouTube 首页刷新公开 API Key / 客户端版本重试一次。
- **播放**：登录态先用当前 Cookie 请求 YouTube 首页读取会话 `VISITOR_DATA`、完整客户端上下文、客户端版本、`SESSION_INDEX` / `DELEGATED_SESSION_ID` 与 `STS`，播放请求带 Cookie、`SAPISIDHASH`、`X-Goog-AuthUser` / `X-Goog-PageId` 与 `X-Youtube-Bootstrap-Logged-In`；客户端链为 `WEB_CREATOR`（独立 1.x 版本 + Safari UA）→ `WEB_EMBEDDED_PLAYER` → `WEB_SAFARI` → `TVHTML5` → 匿名 `VISIONOS` → `IOS_PRODUCER`（儿童视频兜底）→ `ANDROID_VR`，近期失败的阶段 10 分钟内自动排后。`WEB_EMBEDDED_PLAYER` 先用 Cookie + Safari UA 请求 `embed/<videoId>?html5=1`，解析该 embed 页的专属 `visitorData`、embedded 客户端上下文、`encryptedHostFlags` 与播放器 JS 地址，播放请求的 `X-Goog-Visitor-Id` / context 使用 embed `visitorData` 并带 `encryptedHostFlags` 与 `thirdParty.embedUrl`；embed 页失败时才用首页会话兜底。`WEB_SAFARI` 返回 HLS 时解析主清单的 `TYPE=AUDIO` 子清单（取最高码率视频关联的音频组），同时兼容 `streamingData.formats` 中的 HLS 清单地址。`TVHTML5` 用 Cookie + Samsung/Tizen UA 请求 `/tv` 读取 TV 会话上下文 / `visitorData` / 版本与 TV 播放器 JS 地址，只下载 player JS 并用正则提取 `signatureTimestamp`（不执行 JS），带 Cookie + `SAPISIDHASH` + `signatureTimestamp` 请求 `player`，只接受直链或 HLS，跳过 DRM / SABR / cipher 格式。只接受直链 `audio/mp4` / `audio/webm` 或 `manifest.googlevideo.com` 的 HLS 音频子清单；优先 AAC 最高码率、其次 Opus，过期时间取 URL `expire` 或 HLS 路径 `/expire/<秒>/`，缺失时 2 小时。`WEB` 客户端当前只返回 SABR 流、不再作为播放尝试；登录态会话缓存按完整 Cookie 摘要区分，重新粘贴 Cookie 后刷新会话并清掉旧冷却。返回前对直链做 Range 0-1023 探测（状态 200/206、音频内容且响应体非空才接受；403 / 404 / 410 记为拒绝并继续下一个格式 / 客户端），跳过带 `drm` / `licenseInfos` 的格式与 SABR / cipher；HLS 先校验主清单与音频子清单（`#EXTM3U`、媒体清单含 `#EXTINF`、拒绝 `SAMPLE-AES` 等 DRM 加密，允许未加密 / `AES-128`），再对音频子清单内的初始化片段与首个媒体分片做非空字节 Range 探测（分片 403 立即淘汰该客户端阶段）；所有候选失败时区分“音频地址无法访问”/“音频暂时不可用”/“音频受保护”/“当前未返回可播放音频”。所有 Dart 请求（推荐 / 播放解析 / 预检 / 封面 / 下载 / 解析 / 同步 / 缓存 / 裁剪）按 Android 系统代理决定路由（`capabilities/network/`，系统返回代理才走代理，否则直连）；在线音频经 `RemoteAudioLoopbackProxy`（仅绑定 `127.0.0.1` 随机端口）流式转发，直链透传 Range、HLS 清单内分片重写回本机网关，统一由 `SystemHttpClients` 携带完整请求头请求上游，并把上游 HTTP / 超时 / 网络 / 格式 / 受保护错误直接写回播放失败（仅 `127.0.0.1` 放行明文，不落盘、不写下载历史）。播放器通过 `errorStream` / 打开超时（20 秒）把失败上报播放会话，首次打开失败与播放中异步失败都会刷新地址（通过 `MusicFeedPlaybackFeedback` 把失效地址反馈给音源跳过）重试一次，仍失败按网络 / 超时 / HTTP / 格式 / 受保护显示可读提示而不是停在 0:00 / 0:00。不绕过会员 / 年龄 / 地区 / 直播 / 首播限制，不调用 ffmpeg、不写下载历史。机器人校验（YouTube `LOGIN_REQUIRED` 且原因为“请登录，以便我们确认你不是聊天机器人”）在所有 Cookie-capable 客户端都失败后按节流刷新匿名 `visitorData` 并短时冷却；登录态若 Cookie 客户端返回非机器人错误则优先抛出该错误，不再一概提示重新粘贴 Cookie。
- **播放**：`resolvePlayback` 请求公开 `player` 接口（`ANDROID_VR` 客户端上下文，带浏览器 UA 与 `visitorData`），优先 `audio/mp4`（AAC）最高码率音轨，其次 `audio/webm`（Opus）及其它音频，只接受直链 `url`，不处理 `signatureCipher`；播放请求头带客户端 `User-Agent`、`Referer` 与 `Origin`，过期时间取 URL `expire`（缺失时 2 小时）。登录后播放请求携带账号 Cookie 与 `SAPISIDHASH`，失败回退匿名公开流；不绕过会员 / 年龄 / 地区 / 直播 / 首播限制，机器人登录验证提示粘贴 Cookie 后重试，没有「试听」片段，不调用 ffmpeg、不写下载历史。
- **推荐歌单**：使用 YouTube 公开播放列表搜索（`params=EgIQAw%3D%3D`），按主题轮换换一批，支持关键词搜索与 continuation 翻页；歌单详情使用 `browse` 的 `VL<playlistId>` 与 continuation 分页，首屏最多 100 首并可加载更多；歌单只读，不提供收藏 / 关注。
- **榜单**：内置 12 个主题榜单目录（音乐热门 MV / 华语流行 / 欧美流行 / 日韩流行 / 说唱 / 电子 / 摇滚 / 民谣 / 现场 / 新歌 / 经典 / 纯音乐），由公开搜索与相关推荐结果生成并缓存，界面不标榜官方实时榜；目录卡片使用主题占位封面，详情头部取第一首曲目封面，首屏 100 首可加载更多。
- **登录**：`capabilities/platform_login/providers/youtube/youtube_login_provider.dart` 只支持粘贴浏览器 Cookie（登录管理直接显示「粘贴 Cookie 登录」，不显示扫码）；解析时只保留认证相关最小 Cookie 集（必须含 `SAPISID`，并保留 `SID` / `HSID` / `SSID` / `APISID` / `__Secure-3PSID` 等），保存前请求 `account/account_menu` 校验并读取频道 ID / 昵称 / 头像；凭据只存 `platform_login:youtube`，不打印、不回显，失效时提示重新粘贴。
- **账号库**：`youtube_account.dart` 使用 Cookie + `SAPISIDHASH` 请求头读取 `account/account_menu`（资料）、`browse` `FEplaylist_aggregation`（账号播放列表）、`browse` `VLLL`（喜欢视频）与 `browse` `VL<playlistId>`（歌单曲目，continuation 分页）；写操作使用 `like/like` / `like/removelike`（喜欢 / 取消喜欢）、`playlist/create`（新建歌单，默认私享）、`browse/edit_playlist`（`ACTION_ADD_VIDEO` / `ACTION_REMOVE_VIDEO` 加歌 / 移除）。写操作失败不自动重放，登录失效不自动换凭据重放。
- **控制器与界面**：`features/music/session/youtube_account_library_controller.dart` 只在会话内存缓存喜欢视频与歌单、登录变化自动加载 / 退出清空、刷新去重、加载更多、手动重试、喜欢乐观更新失败回滚、新建歌单、加歌 / 移除与计数校正；音乐首页第七个 tab「YouTube」提供「收藏 / 歌单」二级切换（收藏 = 喜欢视频，歌单 = 全部播放列表，支持新建歌单与查看 / 移除曲目），播放页红心同步喜欢视频、更多面板「加歌单」列出「喜欢视频」、全部播放列表并支持新建；`+` 在 YouTube tab 新建歌单；账号库数据不写 `music-taste.json`。
- **边界**：只读取平台公开匿名数据与用户本人登录后的喜欢视频 / 播放列表信息；不映射稍后再看、订阅、评论；不下载视频 / 音频到下载目录；不绕过会员 / 年龄 / 地区 / 付费内容；Web 端按现有规则隐藏音乐模块与登录。

## 音乐首页推荐歌单

音乐首页「推荐歌单」磁贴进入独立页面，展示五个已接入平台各自的**公开匿名推荐歌单**（不读账号私有歌单；账号收藏 / 自建歌单仍在音乐首页「汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube」tab）。音乐首页「榜单」磁贴进入独立的榜单页面（见下节）。

- **页面**：顶部标题栏（返回 / 推荐歌单 / 换一批）、搜索行（`PixelTextField` + 「搜索」按钮，输入非空时显示清除 ×）与「汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube」五个平台 tab（`PixelChipTabs`：每项按内容宽度展开的独立标签，放不下时左右滑动，不再缩小文字硬塞进一屏）整体固定不随内容滚动，只有下方内容区独立滚动；键盘弹出只压缩内容区。每 tab 的推荐与搜索状态（关键词 / 结果 / 翻页位置 / 加载更多 / 错误）按会话在内存中独立保留，切 tab 恢复该 tab 上次视图且不自动请求，搜索框文本跟随当前 tab 关键词。搜索按钮与键盘回车触发搜索，不实时搜索；空 / 纯空格提示「请输入搜索关键词」不改动列表；清除 × 清空关键词并回到该 tab 推荐列表（推荐已加载页与 offset 保留）；新搜索整批替换搜索结果并回顶；搜索模式隐藏「换一批」。2 列封面网格（封面 / 标题两行 / 歌曲数，网易云有播放量时显示播放量），封面缺失显示主题占位块。所有封面（歌单卡片 `PixelThumb` 与曲目 `MusicArtwork`）都走 `headers.set` 写入请求头的封面 provider（`PixelImage` 不再用 `Image.network` 的 `headers.add`），避免网易云 CDN 因默认 Dart UA 或重复 UA 返回 403。右侧「换一批」只作用于推荐列表：按当前 offset 取下一批整批替换（没有更多时回 0），清空已追加页；三个平台都可能换不出新内容，此时轻提示「暂时没有更多歌单」并不改动列表。底部「查看更多」推荐与搜索共用：按平台接口返回一页去重追加（QQ 推荐 `From` 20 张 / 页、QQ 搜索按 `page_num` 20 张 / 页、网易云推荐与搜索 20 张 / 页、汽水搜索按 `cursor` 20 张 / 页；汽水推荐 `discover/mix` 无游标，每次约 8–10 张随机，去重后新增为 0 时自动重试一次，仍为 0 只轻提示「暂时没有更多歌单」并保留列表与按钮，不标记到底）；加载中按钮禁用，加载更多失败保留列表并底部显示错误与「重试」，`hasMore=false` 底部显示「没有更多歌单了」。加载失败显示错误态与「重试」，搜索错误保留关键词且不影响推荐状态；切换 tab 即时生效并持久化到 `<support>/music-playlists-tab.json`，下次进入回到上次平台。
- **歌单详情**：卡片点开进入 `RecommendedPlaylistPage`，头部为封面 / 标题 / 歌曲数 / 作者 / 描述（有才显示），提供「播放全部」；曲目列表复用 `MusicTrackTile`，点某首从该首开始播放整张歌单，曲目行「更多」只有「下一首播放」；首屏 100 首，平台还有更多时底部「加载更多」。歌单只读，不提供收藏 / 关注 / 下载到下载目录。
- **能力层**：`music_feed_playlists.dart` 定义可选接口 `MusicFeedPlaylistSource`（`fetchPlaylists` / `searchPlaylists` / `fetchPlaylistTracks`）与 `MusicFeedPlaylist` / `MusicFeedPlaylistPage` / `MusicFeedPlaylistTrackPage`；`MusicFeedPlaylistPage` 新增可选 `nextCursor` 供游标 / 页号翻页。汽水 / QQ / 网易云 / B 站 / YouTube 五个源各自实现，`MusicRecommendationController` 用独立音源实例（与推荐流、账号库播放解析分开）转发列表、搜索与详情请求；`session/music_playlists_controller.dart` 持有五个 tab 的推荐与搜索独立状态、加载 / 搜索 / 清除 / 查看更多 / 换一批 / 会话内缓存 / QQ 缺封面补抓（覆盖推荐与搜索结果）/ tab 记忆。
- **汽水**：PC 公开 `POST https://api.qishui.com/luna/pc/discover/mix`（`block_type=discover_playlist_mix`）解析 `inner_block[].resources[].entity.playlist`（标题 / 封面 `url_cover` / 简介 / `count_tracks`，`has_more` 决定能否换一批），失败回退 App `POST beta-luna.douyin.com/luna/discover` 的推荐歌单块（数量少）；歌单歌曲用 App `luna/playlist/detail`（`playlist_id` + `cursor` + `count`，`next_cursor` 翻页），失败回退 PC `luna/pc/playlist/detail`。歌单搜索 `GET https://api.qishui.com/luna/pc/search/playlist`（`aid=386088&device_platform=web&channel=pc_web&q=&cursor=`，解析 `result_groups[].data[].entity.playlist`，`next_cursor` / `has_more` 翻页，空结果返回空列表不报错）。
- **QQ**：匿名 `music.playlist.PlaylistSquare / GetRecommendFeed`（`From` / `Size`）列表自带 `basic.cover` 对象（`medium_url` / `big_url` / `small_url`，统一升级 HTTPS）、`song_cnt` 与 `creator.nick`，首屏直接出封面 / 歌曲数 / 作者；个别缺封面时后台按 `uniform_get_Dissinfo` 的 `dirinfo`（`picurl` / `songnum` / `host_nick` / `desc`）并发 2 张按固定待补 id 列表补齐（不漏项），失败保留占位。歌单歌曲用同一详情接口的 `songlist`（`song_begin` / `song_num` 分页）；曲目专辑封面地址用 QQ 主站同域的 `https://y.qq.com/music/photo_new/T002R300x300M000{album.mid}.jpg`（与 `y.gtimg.cn` 同一张图，封面 provider 在主域名失败时自动回退到另一域名），封面请求统一带浏览器 `User-Agent` 与 `Referer: https://y.qq.com/`。歌单搜索匿名 `music.search.SearchCgiService / DoSearchForQQMusicDesktop`（PC 端网页 `comm`：`ct=19` / `cv=2276` / `tmeAppID=qqmusic`，`search_type=3`、`remoteplace=sizer.newclient.playlist`、`num_per_page`、`page_num` 从 1 开始，按页号游标翻页），解析 `data.body.songlist.list` 的 `dissid` / `dissname`（剥离 `<em>` 高亮）/ `imgurl`（升级 HTTPS、带封面头）/ `song_count` / `listennum` / `creator.name` / `introduction`，空结果返回空列表不报错。
- **网易云**：匿名 `GET /api/personalized/playlist?limit=&offset=` 返回 id / 名称 / 封面 / 播放量 / 歌曲数；歌单详情 `GET /api/v6/playlist/detail?id=&n=100000&s=8` 取 `trackIds` 顺序，本机按 100 首切片，再用 `/api/v3/song/detail` 每批 100 首补曲目（接口忽略 `offset`，分页在客户端完成）。歌单搜索 `GET /api/search/get/web?s=&type=1000&limit=&offset=&total=true`，解析 `result.playlists`（`coverImgUrl` 升级 HTTPS、带封面 UA 头、`trackCount` / `playCount` / `creator.nickname` / `description`），按 `result.playlistCount` 判断 `hasMore`，空结果返回空列表不报错。
- **播放**：曲目转换成 `MusicTrack(remote: RemoteMusicInfo(id, sourceId, streamUrl: ''))`，播放时由普通播放器的 `refreshRemoteTrack`（`resolveLibraryPlayback`）匿名解析并处理过期刷新；汽水 / QQ / 网易云沿用现有规则：免费歌曲完整播放、无权益 / 会员歌曲播放公开试听片段并标记「试听」；B 站直接播放公开视频音频流，无试听片段、写共享最近播放并按规则在线缓存；YouTube 直接播放公开音频流，无试听片段、写共享最近播放并按规则在线缓存，不写本地进度与会话快照。
- **边界**：不登录、不读账号歌单、不跨源回退（某平台接口失败只在该 tab 显示错误并可重试）；搜索只搜平台公开歌单、不清空或混入推荐列表、不落盘；汽水推荐歌单数量由平台决定（约 8–10 张 / 批，可能只有个位数），查看更多是再取随机批并去重，不伪造条目、不混入榜单与电台。

- **B 站**：推荐歌单使用从音乐区排行榜 / 最新 / 相关视频中发现的公开合集（`ugc_season`），卡片显示合集名 / UP 主 / 集数，详情按 30 条分页并支持加载更多；B 站没有公开合集搜索接口，tab 保留搜索框但提交搜索时轻提示「B 站暂不支持搜索歌单」且不发网络请求；搜索模式、换一批、查看更多与上次 tab 记忆沿用现有控制器。
- **YouTube**：推荐歌单使用公开播放列表搜索（主题轮换 + 关键词搜索 + continuation 翻页），详情走 `browse` `VL<playlistId>` 分页；tab 支持关键词搜索，空结果 / 错误沿用现有控制器。

## 音乐首页榜单

音乐首页「榜单」磁贴进入 `ChartsPage`，展示五个已接入平台各自的**公开匿名榜单目录**（不读账号私有数据；不搜索、不换一批、不落盘）。

- **页面**：顶部标题栏（返回 / 榜单）与「汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube」五个平台 tab（`PixelChipTabs`：唯一的独立标签可横向滑动，恢复上次 tab 时自动滚进视野）固定不随内容滚动，只有下方内容区独立滚动；2 列封面网格（封面 / 标题 / 副标题：更新说明或歌曲数，QQ 无歌曲数时显示播放量，汽水无更新信息时显示简介），缺封面显示主题占位块。每个 tab 首次进入时请求一次全量目录，页面先展示前 8 个，底部「查看更多」每次从内存追加下一批 8 个、不再发网络请求，目录取完后显示「没有更多榜单了」；汽水只有 4 个内置榜，直接到底。切 tab 各自保留已展开批次且不重复请求，退出榜单页再进重新拉目录；上次平台 tab 单独持久化到 `<support>/music-charts-tab.json`。加载失败在内容区显示错误与「重试」；空目录显示空态；切换 tab 回顶。
- **榜单详情**：卡片点开进入 `ChartDetailPage`，头部为封面 / 榜单名 / 歌曲数 / 更新说明 / 描述（有才显示），提供「播放全部」；曲目按名次显示序号（1、2、3…，前 3 名用强调色，不显示升降 / 上榜周数），点某首从该首开始播放整张已加载榜单，曲目行「更多」只有「下一首播放」；首屏 100 首，平台还有更多时底部「加载更多」，名次延续。榜单只读，不提供收藏 / 关注 / 下载到下载目录。
- **能力层**：新增 `music_feed_charts.dart` 定义可选接口 `MusicFeedChartSource`（`fetchCharts` / `fetchChartTracks`）与 `MusicFeedChart` / `MusicFeedChartPage` / `MusicFeedChartTrackPage`；汽水 / QQ / 网易云 / B 站 / YouTube 五个源各自实现，`MusicRecommendationController` 用独立音源实例（与推荐流、推荐歌单、账号库播放解析分开）转发目录与详情；`session/music_charts_controller.dart` 持有五个 tab 的目录状态、8 个一批展示 / 追加、加载失败重试、上次 tab 记忆。
- **网易云**：`GET /api/toplist` 一次返回 66 个榜单（含 id / 名称 / 封面 / 更新频率 / 歌曲数 / 播放量 / 描述）；目录把飙升榜（`19723756`）/ 新歌榜（`3779629`）/ 原创榜（`2884035`）/ 热歌榜（`3778678`）显式置顶，其余按接口原顺序全量保留。榜单详情复用 `/api/v6/playlist/detail?id=&n=100000&s=8` 的 `trackIds` 顺序并按 100 首客户端切片，再用 `/api/v3/song/detail` 分批补曲目。
- **QQ**：匿名 `GET c.y.qq.com/v8/fcg-bin/fcg_myqq_toplist.fcg` 一次返回 25 个榜单（`topTitle` / `picUrl` 升级 HTTPS / `listenCount` / Top3 歌曲名），过滤没有可播放歌曲的「巅峰榜·MV」（201）与「有声榜」（75）后剩 23 个；把热歌（26）/ 流行指数（4）/ 新歌（27）/ 飙升（62）四个巅峰榜核心置顶，其余原顺序保留；封面请求带浏览器 `User-Agent` 与 `Referer: https://y.qq.com/`。详情走 `musicToplist.ToplistInfoServer / GetDetail`（`topId` / `offset` / `num`），按 `data.data.totalNum` 判断 `hasMore` 并解析 `songInfoList`。
- **汽水**：匿名接口没有公开榜单目录，内置 4 个公开可用官方榜（热歌榜 `7036274230471712007` / 新歌榜 `7060812597884869927` / 欧美榜 `7061475546400005410` / 音乐人歌曲榜 `7415959718721494311`），卡片封面内置已实测可加载的官方封面静态地址（失败回退占位），简介来自内置官方说明；详情 `GET /luna/pc/charts/{id}` 解析 `chart.track_ranks[]` 顺序，按 `offset` / `limit` 切片返回（单榜 27–50 首）。
- **播放**：曲目转成 `MusicTrack(remote: RemoteMusicInfo(id, sourceId, streamUrl: ''))`，播放时沿用普通播放器的 `refreshRemoteTrack` 匿名解析与过期刷新；免费歌曲完整播放、无权益 / 会员歌曲播放公开试听片段并标记「试听」、写共享最近播放并按规则在线缓存，不写本地进度与会话快照。
- **边界**：不登录、不读账号私有数据、不做收藏 / 关注 / 下载榜单、不跨源回退、不伪造条目；某平台接口失败只在该 tab 显示错误并可重试；榜单详情为空 / 失败在该详情页显示错误与重试。

- **B 站**：内置 12 个榜单（音乐区总榜 + 11 个音乐子分区榜），总榜走 `ranking/v2?rid=3`，子分区榜走 `ranking/region?rid=&day=7`；目录卡片不预取封面，使用主题占位与说明副标题，详情头部取该榜第一首曲目封面；曲目按视频名次展示，不显示升降 / 周数，首屏 100 首并可加载更多。
- **YouTube**：内置 12 个主题榜单（音乐热门 MV / 华语流行 / 欧美流行 / 日韩流行 / 说唱 / 电子 / 摇滚 / 民谣 / 现场 / 新歌 / 经典 / 纯音乐），由公开搜索 + 相关推荐结果生成并缓存（不标榜官方实时榜）；目录卡片使用主题占位，详情头部取第一首曲目封面，首屏 100 首并可加载更多。

## 自定义授权音源（可选）

设置页选择「自定义授权音源」后，配置 HTTPS 服务地址与访问 Token；Token 只保存在本机凭据保险库（`music_feed` 键），不写普通设置、不回显、不进日志。未配置完整时不会发起请求，空态仍给本地音乐 / 已下载音乐入口。

契约 JSON Schema 见 `packages/contract/schema/music-recommendation.schema.json`。

### 鉴权

所有请求带：

```http
Authorization: Bearer <token>
Accept: application/json
```

### 推荐列表

`POST {baseUrl}/v1/recommendations`

请求：

```json
{
  "cursor": "上一页返回的 nextCursor，可为空",
  "limit": 9,
  "excludeIds": ["已拿过的歌曲 id"],
  "recentTrackIds": ["最近播放 id"],
  "likedTrackIds": []
}
```

响应：

```json
{
  "items": [
    {
      "id": "track-id",
      "title": "歌名",
      "artist": "作者",
      "album": "专辑，可选",
      "durationMs": 210000,
      "coverUrl": "https://cdn.example.com/cover.jpg",
      "streamUrl": "https://cdn.example.com/song.mp3",
      "source": "授权音源",
      "expiresAt": "2026-12-20T12:00:00Z",
      "headers": {},
      "preview": false
    }
  ],
  "nextCursor": "下一页游标或 null",
  "hasMore": true
}
```

- `id` / `title` / `artist` 必填；`streamUrl` 可选（省略时客户端播放前调用播放地址接口），存在时必须是 `https://`（本机联调可 `http://localhost` / `127.0.0.1`）；
- `coverUrl`、`headers` 校验规则与音源地址一致；`headers` 最多 32 项且不能含换行；
- `preview` 可选，标记平台只返回试听片段；
- `expiresAt` 为可选 ISO-8601 时间；过期前 30 秒或打开失败时客户端刷新播放地址。

### 播放地址刷新

`POST {baseUrl}/v1/tracks/{id}/playback`（`id` URL 编码）

```json
{
  "streamUrl": "https://cdn.example.com/fresh.mp3",
  "expiresAt": "2026-12-20T13:00:00Z",
  "headers": {},
  "preview": false
}
```

- 选填 `expiresAt` / `headers` / `preview`；`streamUrl` 必填且为受允许地址；
- 打开地址为空、已过期或首次打开失败时调用一次；仍失败显示「播放失败，请稍后重试」并保留重试按钮。

## 播放器行为（全部推荐源共用）

- 仿汽水音乐「音乐」tab 顶部右侧不再放推荐按钮；顶部居中显示「推荐源」文字按钮，下一行显示当前来源名称（`本地` / `汽水音乐` / `QQ 音乐` / `网易云音乐` / `自定义授权音源`），两行文字与旁边图标按钮同色（`palette.foreground`），不随封面取色强调色变化；点击弹出底部选择面板（顶部「推荐源 / 登录可选」两个 tab，来源与账号分开展示，默认停在「推荐源」；面板高度按较高的一组固定，切换 tab 不改变高度），选择后立即持久化并加载新来源；重复选择当前在线来源即换一批；
- 仿汽水音乐「更多」面板圆形操作行第一位提供「推荐源」按钮（图标 + 文案），点击后先关闭更多面板再弹出同一选择面板；选中后切换来源，取消则留在播放器；同一行里的「播放速度」（显示当前倍速）与「曲目信息」点击后不关闭面板宿主，直接在当前面板内切到对应弹窗；
- 仿汽水音乐「更多」面板、倍速 / 曲目信息面板与推荐源 / 加入歌单等弹出动作面板统一跟随外层 App 主题（含日 / 夜间与自定义主题令牌），不使用封面取色或仿汽水配色；点击更多面板顶部圆形操作按钮（推荐源 / 加歌单 / 播放模式 / 定时关闭 / 下载 / 少推荐）会自动关闭更多面板后再执行或弹出对应面板；
- 仿汽水播放页歌词：仅支持歌词的在线源（汽水音乐 / QQ 音乐 / 网易云音乐）曲目在封面下方、歌名正上方显示左对齐两行歌词（与歌名共用同一左边距；不再套用五级 `t.type`，改用 `ThemeTokens.soda.lyric` 专属样式：当前行约 16sp / w500、下一句约 15sp / w400、行高 1.35，颜色从封面氛围色 / 前景色派生），随播放位置推进自动向上滚动（旧行滑出、下一句上移成为当前行并补入新的下一句；减少动画时直接切换），加载中「歌词加载中…」/ 无歌词「暂无歌词」/ 失败「歌词加载失败，点按重试」也左对齐；整页背景为封面面积平均色派生的不透明三段氛围渐变（按封面明暗方向，不铺封面图、不叠半透明层），无封面 / 取色失败回退主题渐变；歌名上方不再显示来源 / 推荐序号等队列文字，临时提示与推荐预取状态移到歌手下方；普通在线曲目歌名右侧不显示来源标签，只有试听片段显示「试听」；点按歌词在 `MusicPlayerStage` 的 Overlay 宿主打开全屏歌词面板（标题 + 歌名 / 歌手、可滚动歌词列表、当前行高亮与自动居中、点按行跳到行起始时间、试听曲目超过可播放时长的行不跳转、关闭按钮与系统返回先关闭）；歌词面板覆盖底部 tab 栏并沿用仿汽水封面氛围色；本地 / 自定义曲目和经典模式不显示歌词区；
- 启动时等 `MusicPlaybackSession` 读取旧快照和 `MediaSettingsStore` 读取完成后，进入仿汽水音乐 tab 时按保存的 `musicFeedSource` **始终重新生成 9 首推荐流**；首次安装默认 `local`；已有保存的 `soda` / `qq` / `netease` / `custom` 继续沿用，旧版自定义配置仍自动迁移为 `custom`；推荐流不保存 / 恢复队列与当前曲；推荐流播放器是独立会话（与普通播放器共享口味 / 最近播放 / 逐曲进度，但队列、播放状态与会话快照独立），同一次 app 内暂停后保留当前曲、位置与当前窗口；同一轮 app 内切去其它底部 tab 再回来且推荐流仍生效时保留当前 9 首窗口；进入 tab 时如果普通播放器（歌单 / 本地 / 已下载等）有歌，推荐流只加载暂停态、不抢播放；普通播放器开始播放时推荐流暂停并记住状态，推荐流开始播放时普通播放器关闭清空且迷你条消失；
- 在线来源进入 tab 且当前无歌时自动加载；自定义源未配置完整时保留本地空态与配置入口；在线空态保留「为你推荐」按钮；
- 仿汽水模式下迷你播放条只属于普通播放器：普通播放器有歌时在全屏播放页以外显示（含仿汽水 tab 底部 tab 栏上方），点迷你条回到它的全屏播放页；推荐流播放时普通播放器为空，任何 tab / 二级页都不显示迷你条；
- 仿汽水模式下从音乐首页（音乐库）点本地音乐 / 已下载 / 歌单 / 搜索 / 最近 / 收藏里的歌：普通播放器开始播放并自动进入全屏播放页（仿汽水皮肤），退出后显示迷你条；普通播放器被推荐流接管后不保留状态；仿汽水模式下普通播放器不保存 / 恢复上次 app 会话快照；切回经典模式时推荐流暂停并保留状态，切回仿汽水停在上次那首与位置；
- **滑动窗口队列（本地 / 汽水 / 自定义共用）**：首次取 9 首放入当前播放列表，播放第 1 首；向上滑（下一首）或自然播完自动下一首时，当前曲从当前播放列表移走，下一首顶到第一位；当前曲滑到倒数第三首（当前播放列表只剩 3 首）时，再取 6 首追加到末尾补回 9 首，持续循环；纯向上滑时当前播放列表最多 9 首；
- 向下滑（上一首，历史播放过的）时，把历史上一首重新插到当前播放列表第一位，继续向下滑继续往第一位加回历史歌曲，此时当前播放列表没有数量上限；从历史回滑后再向上滑会按原顺序走回去，不重复记录历史；第一首再向下滑不动；
- 推荐流播放模式只有两态：默认「顺序播放」，可切「单曲循环」重复当前曲；播放列表胶囊与更多面板圆形模式按钮都可切换，切换来源 / 重新生成 9 首时保留本次 app 内的选择，下次打开 app 回到默认顺序播放；经典模式仍是四态（顺序 / 列表循环 / 单曲循环 / 随机）；
- 推荐流补歌失败不打断当前播放，在倒数第三首 / 末尾提示「… · 点按重试」，重试成功后继续追加并清除提示；
- 当前播放列表只展示「当前曲 + 后续歌曲」，已经滑走的历史不显示在播放列表卡片中但保留给下滑回看；推荐流播放列表不显示序号，每行上行是歌名、下行是「作者 · 专辑」（没有专辑时只显示作者，不出现「本地音乐」等推荐来源），并用紧凑行距；队列序号只在经典队列里保留；
- 在线推荐歌曲只存在于当前内存会话，不写入已下载、本地进度或会话快照；成功开始播放的在线曲目（含推荐流与账号库曲目）会记录到共享最近播放（只保存元数据，不保存播放直链与请求头）并可在播放时自动缓存在线音频；本地推荐曲目保留进度与最近播放，但不写会话快照；旧版本遗留的 `music-session.json` 全量队列快照不会进入仿汽水推荐播放列表；
- 远程曲目信息弹窗显示标题 / 作者 / 专辑（如有）/ 平台 / 时长，不显示本地文件名；普通在线曲目歌名旁不显示来源标签，试听片段在歌名旁标签仅标记「试听」，平台行也标记「试听」；
- 顶部「推荐源」选择面板或设置页切换来源后立即按新来源重载；重复选择当前在线来源可重新拉取一批。

## 最近播放与在线缓存

- **存储**：最近播放与在线缓存使用独立 SQLite `<support>/music.db`（`MusicDatabase`，表 `music_recent` / `online_cache` / `music_meta`），不与解析 / 下载历史的 `chengyu.db` 混用 schema 版本；首次建库把旧 `<support>/music-recent.json` 一次性导入最近播放表，旧文件保留但不再写入；设置项存 `media-settings.json`：`recentLimit`（默认 500）、`onlineCacheLimit`（默认 100）、`cacheFolder`（默认 `chengyu/Cache`），均只接受 0–9999 整数，0 表示关闭对应功能。
- **最近播放**：记录所有成功开始播放的曲目（本地 / 已下载 / 在线推荐流 / 账号库在线曲目），按 `progressKey` 去重前置，最多保留 `recentLimit` 首；在线曲目只存元数据（来源 / 曲目 id / 专辑 / 试听 / 收藏状态，不存播放直链与请求头），未缓存的在线记录点开时按来源重新解析在线播放；调小上限立即截断最旧记录；最近播放与在线缓存的上限 / 清空互不影响；退出账号不清空。
- **在线缓存**：只缓存在线曲目（本地 / 已下载不参与），覆盖汽水 / QQ / 网易云 / B 站 / YouTube / 自定义在线源及公开试听片段并保留「试听」标记；HLS 清单（`.m3u8` / `hls_playlist`）不作为单文件缓存。在线曲目成功开始播放后边播边在后台下载完整音频，同一时间只缓存当前播放的一首；切歌 / 关闭播放取消未完成下载，完整下载后才写入缓存索引。已缓存曲目再次播放直接读本地文件、不联网；文件缺失或损坏时自动清理索引并回退在线解析。缓存目录不可写 / Android 10 拒绝存储权限时不缓存并轻提示，不静默改用私有目录；下载失败 / 磁盘满不打断播放、不自动重试，仅轻提示一次。
- **文件与离线元数据**：音频、封面、歌词都放在缓存目录（默认 `Download/chengyu/Cache/`，Android 11+ 直写，Android 10 首次写入申请公共存储权限），共用基础文件名：`作者 - 标题.<ext>`、`作者 - 标题.cover.<ext>`、`作者 - 标题.lrc`；重名 / 过长统一追加短 id。音频完整下载后先入索引，再主动请求封面与歌词（支持歌词的音源）；封面 / 歌词失败不影响音频缓存；下载时使用的请求头 / 凭据不写入数据库。只删除数据库记录过的文件，不清空目录中的其他文件。
- **淘汰与目录**：超过 `onlineCacheLimit` 或调小上限时按最近播放时间 LRU 淘汰最久未播放条目并删除音频 / 封面 / 歌词与数据库记录；在线缓存页按最近播放优先、其次缓存时间倒序，播放缓存曲目后置顶。缓存目录独立于下载目录，支持手动填写 Download 下相对路径（目录不存在自动创建）与文件夹选择器（仅 Download 内）；非法路径、绝对路径、`..` 拒绝保存；修改目录时移动现有文件失败回滚，正在播放缓存歌曲时拒绝修改；外部删除的音频文件在打开缓存页 / 播放时自动清理索引。离线点开未缓存歌曲提示「当前离线，该歌曲尚未缓存」。
- **界面**：音乐首页「最近播放」下方新增「在线缓存」行（显示缓存首数与占用大小），进入 `OnlineCachePage` 查看 / 离线播放 / 单首删除 / 清空全部；设置页新增「音乐」入口进入 `MusicSettingsPage`，包含「最近播放 记录 n 首」「在线缓存 保存 n 首」「缓存目录」与恢复默认。第一版仅 Android 启用（Web 隐藏音乐模块，iOS 留能力层接口后续接）；缓存能力在 `lib/capabilities/music_cache/`。

## 合规边界

客户端默认只请求公开匿名数据或平台允许的试听片段；用户主动扫码登录时只保存对应平台登录凭据到本机保险库：汽水音乐仅在官方推荐流与账号库请求中附带账号标识且播放解析保持匿名；QQ 音乐匿名播放只请求公开 vkey / 公开试听片段且不携带 Cookie，登录后的凭据仅用于账号权益内播放地址、账号库与用户主动触发的账号写请求，账号写请求使用纯 Dart 的 QQ 网页请求签名（zzc）与 ag-1 请求加密，不用于音频解密；网易云音乐匿名推荐与歌词不携带 Cookie / 登录态，未登录播放只附带静态客户端参数 `os=pc; appver=8.9.70`（非账号 Cookie），登录后的凭据仅用于账号权益内普通播放接口、账号库与用户主动触发的账号读写请求，登录请求使用纯 Dart eapi（AES-128-ECB + MD5 digest）请求加密、账号读写使用纯 Dart weapi（AES-128-CBC + RSA）请求加密并附带现代 Web 身份（`os=web` + 浏览器设备字段），均不用于音频解密；不读取或保存平台解析 Cookie，不调用特殊 VIP 整曲接口，不破解 DRM / 加密音频。自定义授权音源由用户按合法授权部署，客户端只连接配置的服务地址并播放其返回的合法地址。

## 参考与许可边界

内置汽水公开推荐与车机 OAuth 的接口行为参考了开源项目 `guowenye/qishui-api`、`guohuiyuan/music-lib` 与 `qishui-music-api` 的公开接口部分，但客户端是独立编写的 Dart 实现，未复制其源码、加密模块或签名桥接代码，也不依赖 AGPL 组件。若后续要使用其代码或新增其他平台实现，仍遵守项目「只读公开匿名数据、不绕过登录 / 付费 / DRM」的边界。
