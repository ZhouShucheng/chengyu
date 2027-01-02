# 架构

## 1. 分层

```text
┌─────────────────────────────────────────────┐
│ lib/app      路由、AppShell、首页模块组合、底部导航 │
├─────────────────────────────────────────────┤
│ lib/features 页面与交互（禁止平台判断）      │
├─────────────────────────────────────────────┤
│ lib/core     领域纯函数、存储（书签 / JSON） │
│ lib/ui       主题、原子 / 组合组件、插槽     │
├─────────────────────────────────────────────┤
│ lib/capabilities  平台能力（差异唯一容身处） │
└─────────────────────────────────────────────┘
          ↓ Dart                 ↓ 原生 / JS
   dart:io / HttpClient     MethodChannel / native
```

**依赖方向只向下**。`core` 不认识 `features`；`features` 不认识具体平台。

## 2. 能力层

每个能力一个抽象接口 + 按目标编译的实现：

```dart
// capabilities/merge.dart
export 'merge_stub.dart'
  if (dart.library.io) 'merge_io.dart';
```

当前 `merge_io.dart` 通过 `chengyu/ffmpeg` 通道执行 Android 原生 ffmpeg；iOS 的 AVFoundation 实现到 Phase 6 再加，`merge_stub.dart` 返回不支持。分段下载另有纯 Dart 能力 `capabilities/clip/`：`range_proxy_io.dart` 用
`dart:io` 在本机回环启动一次性令牌 Range 代理（Android / iOS 共用），Web / stub 返回 `supported = false`；网络、进度、取消都在 Dart 层，只有最终无损裁剪调用 `MediaMerger.trim` 的平台实现。

所有 Dart `HttpClient` 统一经 `capabilities/network/system_proxy.dart` 按 Android 系统代理决定路由：原生 `chengyu/network_proxy` 通道读取当前活动网络的 `LinkProperties.httpProxy` 与系统 `ProxySelector`，返回
`DIRECT` 或 `PROXY host:port`；`SystemHttpClients` / `createSystemHttpClient` 先异步取得系统规则，再按规则复用或切换独立 `HttpClient`，不固定直连或代理；非 Android IO 沿用环境代理，Web 由浏览器决定。

下载历史回放由 `capabilities/playback/` 提供：`PlaybackEngine` / `MediaPlaybackController` 收敛平台播放器与图片读取。`playback_io.dart` 在 Android 用自建 Media3 控制层 `Media3VideoController`（`media3_video_io.dart` + `chengyu/media3_player` 原生 ExoPlayer + Flutter 外部纹理）播放视频、其它平台用 `video_player`，音频统一用 `just_audio` 打开已保存文件路径或 Android MediaStore `content://`，图片直接读文件或经 `chengyu/files.readMediaBytes` 读取 MediaStore 字节；控制器提供倍速、音量、缓冲、已缓冲区间 `bufferedRanges` 与播放完成状态，并可通过
`loadVideoFrame` 按时间点读取预览帧、`captureFrame` 读取应用当前滤镜的精确截图（Android `chengyu/video_frames` 原生通道 `VideoFrameChannel` 用 `MediaMetadataRetriever` 抽帧，预览 2 秒超时 / 失败返回 null 由页面显示占位，截图 8 秒超时），音频 `play()` 不再阻塞等待播完；Android Media3 控制器额外暴露音轨 / 字幕轨、字幕文本与样式 `subtitleCueDetails`、本地内嵌章节 `chapters`、外挂字幕挂载、扩展画面滤镜（亮度 / 对比度 / 饱和度 / 色相 / 伽马 / 锐化）、五段均衡器与解码器偏好；`background_playback.dart` 经 `chengyu/background_playback` 驱动 `MediaPlaybackService` 前台服务并接收通知动作；`text_decoding_io.dart` 的 `decodeTextBytes` 用 `chengyu/text_codec` 补 GB18030 / Big5；`playback_stub.dart` 不支持。
`RemoteVideoPlaybackEngine.openRemoteVideo` 接收本机回环流地址加 `progressive` / `dash` 格式提示，Android 交给同一 Media3 播放器（`remoteDash` / `remoteProgressive`）、其余平台 `video_player`，并透出原生 `buffered` 区间。
`capabilities/playback/audio_focus*.dart` 通过 `audio_session` 提供音频焦点 / 临时打断 / duck / 拔出耳机事件，Web 与测试使用空实现。页面只通过抽象控制器渲染视频画面、读取状态与控制播放，不直接 import 插件；不使用 ffmpeg 或 WebView 做播放。
**平台判断只允许出现在能力层。**

视频播放由两套竖屏形态共用一套会话与舞台：推荐流用 `features/video/player/video_feed_player.dart`（一屏一部、上下滑换剧、控件常驻、顶部两行来源按钮、紧凑操作列、单击暂停 / 继续）；其余入口统一下载历史 / 本地视频库 / 搜索 / 收藏与推荐流点标题进整剧都走
`video_series_player.dart`（只播选中这一部、竖屏三级清屏、上下滑切集、显式横屏全屏）。两者共用 `features/video/session/` 的 `VideoFeedSession`（同时只保留一个控制器、按集落盘续播、播放模式 / A-B 循环 / 章节跳转 / 截图 / 后台通知同步）、`video_gesture_layer.dart`（双击三区配置与长按无级变速）、`video_hud_editor.dart`（HUD 四槽与手势设置面板）、`video_extra_panels.dart`（章节 / 字体库 / 在线字幕搜索 / 设置备份）、`video_player_widgets.dart` 的播放舞台 / 进度条 / 横屏叠层、`video_player_panels.dart` 的更多（播放 / 画面 / 字幕 / 工具页签 + 记住上次页签 + 重面板下钻）/ 选集 / 工具面板、`video_tool_popovers.dart` 的轻量工具锚定气泡与共享工具内容，与 `video_subtitles.dart` 的本地字幕选择 / 落盘；整剧页进入锁竖屏 + 沉浸式，横屏片按首帧显示宽高比识别并显式进入横屏，退出恢复。`VideoPlaybackStage` 叠加 Flutter 字幕浮层（`VideoSubtitleOverlay`，支持时间轴校准、字体库、扩展颜色 / 描边 / 阴影 / 偏移 / 缩放 / 粗体与内嵌 cue 样式），画面与控制仍由 `MediaPlaybackController` 输出；`features/video/pages/video_settings_page.dart` 提供设置页「播放器」子页，`features/video/session/` 的 `video_subtitle_timeline.dart` / `video_font_library.dart` / `video_online_subtitles.dart` / `video_settings_backup.dart` 分别承载字幕时间轴、字体库、在线字幕搜索与设置备份。`capabilities/player_system` 提供窗口亮度、系统媒体音量、锁竖屏 / 锁横屏 / 恢复朝向、沉浸式系统栏与画中画（设备支持时工具菜单进入；小窗期间隐藏控件、不暂停、返回不退出，退出恢复状态；页面不直接调用 `SystemChrome`）。
下载历史只把同类型视频列表传入；本地视频库在 `features/video_library/`，通过 `capabilities/video_library` 读取系统媒体库，2 列缩略图网格 + 搜索 / 排序 / 刷新 / 只读文件信息，点击后只播选中这一部；`onPlaybackStarted` 回调供宿主暂停音乐，不感知音乐会话。

公共音乐播放器在 `features/music/`，不复用视频页面、不依赖下载任务或曲库模型；目录按职责拆分为 `pages/`（统一音乐页 / 音乐库 / 最近播放 / 搜索 / 已下载音乐 / 在线推荐设置）、`player/`（模式分发壳 + `shared/` 共享面板与控件 + `classic/` 唱机页 + `soda/` 仿汽水竖滑页）、
`session/`（会话 / 模型 / 存储 / 本地库控制器 / 听歌模式 / 在线推荐控制器）与 `widgets/`（迷你条 / 浮层 / 封面 / 曲目行）。

- `AppShell` 底部导航使用汽水式 `PixelTabBar`：5 列等宽纯文字，内容高度 `tabBarHeight` 默认 52dp（不含底部安全区），选中基准 16sp / w700 + 主文字色、未选中 14sp / w600 + 次级文字色（`ThemeTokens.tabBar` 随主题字体族与 `fontScale` 缩放），去掉图标列与选中胶囊；整条底栏透明，直接透出页面背景（棋盘格 / 背景图 / 环境动效连续延伸），不铺面板底色、不画顶边与阴影；视频推荐流 / 仿汽水音乐沉浸态同样透明，叠在各自内容 / 封面取色局部主题上。`PixelTabItem.leading` 供「音乐」tab 注入 `MusicTabCover`（22dp 圆角小封面，普通模式取普通播放器当前曲、仿汽水模式取推荐流当前曲，无曲回退主题化占位）；选中视频或仿汽水「音乐」tab 时仍通过 `PixelTabBar.overrides` 覆盖为播放 / 暂停圆键。
- `session/music_track.dart` / `session/music_session.dart` / `session/music_player_mode.dart`：通用 `MusicTrack`（标题、位置、作者、专辑、来源、文件名、时长、封面与 headers、可选共享进度用 `filePath`、在线歌曲可选
  `remote`：id / 音源 id / 播放地址 / 播放请求头 / 专辑 / 过期时间 / 试听标记）与 `MusicPlaybackSession`（应用内全局会话：队列、当前曲、循环 / 随机、倍速、续播、最近播放记录、持久化、音频焦点、生命周期、错误与提示）。
  倍速分全局持久化（会话快照内）与仅当前曲目临时生效两层：`setSpeed(..., applyToAll: false)` 只改当前曲且不写快照，切歌 / 重新打开其它曲目即回落全局值；勾选「应用到全部音乐」时写全局并清临时值，再次勾选会把当前倍速提升为全局。会话通过 `PlaybackEngine.openAudio` 逐曲打开，播完自动下一首；
  有进度时续播并提示「已从 mm:ss 继续」，剩余不足 5 秒或播完从头并清除该曲进度；随机保留当前曲并打乱其余、关闭恢复原队列；自动连播遇到缺失曲目跳过并轻提示，主动打开缺失曲目显示错误与重试。成功开始播放的曲目（本地 / 已下载 / 在线推荐流 / 账号库在线曲目）写入最近播放（按 `progressKey` 去重前置，上限读取音乐设置默认 500
  首，存 `<support>/music.db`，支持清空）。在线曲目走过期前 30 秒或首次打开失败时调用注入的 `refreshRemoteTrack` 刷新播放地址并重试一次；已缓存的在线曲目直接打开缓存目录里的本地音频文件（缺失 / 损坏时清理索引并回退在线），成功开始播放后触发在线缓存后台下载；在线曲目仍不写会话快照 / 本地进度；会话记录
  `restoredFromSnapshot` 与队列操作代次（防止启动时异步读取旧快照晚于新队列操作恢复回来）；推荐流只保留顺序播放 / 单曲循环两态（`cycleFeedPlayMode`），`playFeedQueue` 清空旧本地快照并开启仿汽水滑动窗口：完整队列保留历史前缀，当前播放列表是当前曲及之后（`activeQueue` /
  `activeQueueStart` / `activeQueueLength`），向上滑下标前进使当前曲离开当前播放列表，向下滑下标后退把历史曲目重新放回第一位（可超过 9 首且无上限）；`appendToQueue` 只与当前播放列表去重（允许历史里同一首歌保留旧位置，队列条目用出现序号保证键唯一），补歌追加不打断当前曲、自然播完停驻时可接续下一首；
  本地推荐流保留进度与最近播放但不写会话快照。`MusicPlayerMode` 区分经典模式与仿汽水音乐（默认经典），由 `MusicPlayerModeController` 全局持有并持久化到 `music-player-mode.json`，经 `MusicPlayerModeScope` 提供给全屏播放页、底部「音乐」tab 与侧边栏；
  侧边栏「听歌模式」两个单选项与全屏播放页顶栏快捷切换按钮双向同步、立即生效不打断播放。
- `session/music_recent_controller.dart` / `session/music_session.dart`：仿汽水模式下 `AppShell` 持有两个独立 `MusicPlaybackSession`：普通播放器（歌单 / 本地 / 已下载 / 搜索 / 最近 / 收藏 / 任务音频 / 经典模式，负责全屏播放页与迷你条，
  会话快照只在经典模式读写）和推荐流播放器（给统一音乐页「推荐」顶部 tab / 底部 tab 播放键 / 推荐控制器，内存会话存储不写快照，暂停后保留队列 / 当前曲 / 位置）；两者共享同一个 `MusicTasteController`、`MusicRecentController`、`MusicProgressStore` 与
  `MusicOnlineCacheController` 实例，避免互相覆盖 `music-taste.json` / `music.db` / `music-progress.json`；`AppShell` 监听两个会话做互斥协调（普通播放器播放 → 推荐流暂停；推荐流播放 → 普通播放器 `close()` 清空、迷你条消失；视频播放暂停两者），
  `MusicRecommendationController.shouldAutoPlay` 在普通播放器有歌时只加载推荐流暂停态；
- `capabilities/platform_login/` + `features/platform_login/`：公共平台登录能力。`platform_login_types.dart` 定义 `PlatformLoginProvider`（二维码创建 / 状态轮询 / 资料读取 / 凭据格式校验、`PlatformLoginCategory`
  分类）、可选 `PlatformManualLoginProvider`（无法扫码时手动粘贴凭据校验登录）与 `PlatformManualOnlyLoginProvider`（只支持手动登录，界面直接打开粘贴凭据弹窗）、二维码登录 / 状态 / 账号资料模型与二维码图片解码；`platform_login_registry.dart` 登记平台提供方；
  `providers/soda/soda_login_provider.dart` 实现「汽水音乐」抖音开放平台车机 OAuth（音乐分类）（`oauth/get_qrcode` / `check_qrcode` → `access/code/get` → `get_access_ticket` → `me/info`），
  `soda_car_credential.dart` 提供登录与账号库共用的车机凭据模型，`soda_car_crypto.dart` 用纯 Dart 生成 P-256 密钥、PKCS#10 CSR、ECDSA SHA-256 签名与 ticket-guard 请求头；`providers/qq/qq_login_provider.dart` 实现「QQ
  音乐」QQ 扫码登录（官方 `xlogin` 会话 + `xui.ptlogin2.qq.com/ssl/ptqrshow` / `ptqrlogin` → 回调 `check_sig` → `login_jump` → OAuth code → `QQConnectLogin.LoginServer/QQLogin`），凭据模型在
  `sources/qq/qq_credential.dart`，只存保险库 `platform_login:qq`；`providers/bilibili/bilibili_login_provider.dart`（B 站官方网页扫码 + 粘贴完整 Cookie，音乐分类）、
  `providers/youtube/youtube_login_provider.dart`（YouTube 仅粘贴含 `SAPISID` 的浏览器 Cookie，实现 `PlatformManualOnlyLoginProvider` 直接打开手动登录）、`providers/netease/netease_login_provider.dart`
  实现「网易云音乐」新版 PC 协议 eapi 扫码（`interfacepc.music.163.com/eapi/login/qrcode/*`、`type=5`、`scanlogin` 二维码带 `chainId`，风控码明确提示）与 `PlatformManualLoginProvider` 粘贴 `MUSIC_U` / Cookie 兜底，
  凭据模型在 `sources/netease/netease_credential.dart`，只存保险库 `platform_login:netease`；`features/platform_login/` 提供通用 `PlatformLoginController`（`CredentialVault` 键 `platform_login:<id>`，
  JSON 保存车机登录凭据与资料，并从平台解析 Cookie 映射排除，旧格式凭据自动清理）、通用扫码弹窗（服务端 / 本地 PNG 二维码、约 5 分钟有效期倒计时、后台暂停 / 恢复、过期手动刷新不自动刷新；支持手动登录的平台显示「粘贴 Cookie 登录」入口）、「平台登录管理」子页（顶部 `PixelTopTabs`「全部 / 解析 / 音乐」，
  全部展示登录账号与解析平台 Cookie，按 `PlatformLoginCategory` 过滤；已登录账号刷新资料与退出登录同一行）与解析平台 Cookie 卡片（`platform_cookie_panel.dart`，复用 `MediaSettingsStore.saveCookie` / `removeCookie` 与原保险库键，
  设置→解析页只保留默认画质 / 文件名模板 / 第三方兜底）；设置 tab「平台登录管理」、仿汽水「推荐源」面板账号行、在线推荐设置页汽水 / QQ / 网易云账号区块与统一音乐页「我的」tab 平台歌单区（收藏 / 汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube）共用同一控制器，`PlatformLoginController.fetchProfile` / `refreshProfile`
  支持 `forceRefresh` 强制换票，`AppShell` 创建并注入，`PlatformLoginPage` 还需传入 `MediaSettingsStore` 供解析 Cookie 卡片读写；
- `capabilities/music_feed/` + `session/music_recommendation_controller.dart`：推荐音源能力层按「共享基础设施 + 平台目录」组织。`music_feed_types.dart` / `music_feed_source.dart` 定义统一 DTO 与
  `MusicFeedSource` 接口，`music_feed_registry.dart` 登记内置音源（默认 `local`，可选 `soda` / `qq` / `netease` / `bilibili` / `youtube` / `custom`），每个源在 `sources/<id>/`
  独立子目录（`local/local_source.dart`、`soda/`、`qq/`、`netease/`、`bilibili/`、`youtube/`、`custom/`），`bilibili/` 提供音乐区推荐池、公开视频合集推荐歌单、音乐区总榜与子分区榜、公开 `playurl` 纯音频解析与账号收藏夹
  API（`bilibili_source.dart` / `bilibili_account.dart` / `bilibili_login_provider.dart`），`youtube/` 提供主题搜索推荐池、公开播放列表、12 个主题榜单、登录会话 `player` 与匿名多客户端音频解析（登录 `WEB_CREATOR`（独立 1.x 版本 +
  Safari UA）/ `WEB_EMBEDDED_PLAYER`（embed 页 visitor / `encryptedHostFlags`）/ `WEB_SAFARI` HLS / `TVHTML5`（`/tv` + 播放器 JS `signatureTimestamp`），匿名 `VISIONOS` / `IOS_PRODUCER` /
  `ANDROID_VR`；直链与 HLS 首分片非空 Range 探测、DRM / 加密 HLS 过滤、失败阶段排后、按 Android 系统代理路由与在线音频本机回环流式网关（`RemoteAudioLoopbackProxy`）及播放失败分类 / 反馈）与账号喜欢视频 / 歌单
  API（`FEplaylist_aggregation`）（`youtube_source.dart` / `youtube_account.dart` / `youtube_login_provider.dart`）；`shared/music_feed_pool.dart` 统一候选池 10 分钟缓存、轮转游标分页与 `excludeIds` /
  `recentTrackIds` 过滤，`shared/music_feed_validation.dart` 统一地址 / 请求头 / 错误映射，`music_feed_http*.dart` 做条件导出的匿名 JSON 网络层。默认内置 `sources/soda/`：`soda_endpoints.dart` 只放汽水公开匿名接口地址与静态 App
  / PC / Web 头，`soda_models.dart` 解析发现页电台 / 推荐歌单 / 电台歌曲流 / 榜单 / 歌曲详情 / 播放候选，`soda_identity.dart` 在本机持久化随机匿名设备参数、19 位车机设备标识与轮换计数，`soda_car_protocol.dart` 收敛车机公共参数，
  `soda_car_api.dart` 获取公开 `client_token` 并解析车机 `feed/song-tab`（`28001008` 刷新重试一次，登录后附加 `common_params.user_id`），`soda_models.dart` 的 `parseSodaCarTrack` 兼容推荐流 / 歌单详情 / App 曲目结构并解析
  `media_state.is_collected` 收藏状态（`MusicFeedItem.collected` → `RemoteMusicInfo.collected`），`soda_car_account.dart` 提供车机官方账号库 `SodaCarAccountApi`（`me/playlist`、`me/collection/mixed`、
  `media/collect`、`media/cancel/collect`、`playlist/append`、`playlist/delete`（仅 `type` 为 `2 / 3 / 11` 的自建歌单）复用 ticket-guard 与 `common_params.user_id`；`playlist/detail` 使用公开
  `client_token` 并缓存，令牌过期刷新重试一次，鉴权失败不误报账号登录失效），`soda_source.dart` 默认先读车机推荐流并实现 `MusicFeedSource`（失败回退发现页电台歌曲与推荐歌单，再回退 PC 发现页与热歌榜），播放时才解析公开 SEO / Web 播放信息（保持匿名不带登录凭据），只选无需
  `PlayAuth` 的候选，会员歌曲返回 `preview` 试听标记，不使用签名器、不调用 VIP 整曲接口或解密；`soda_lyrics.dart` 从 `seo_track` 的 `lyric.content` 解析 KRC / LRC 行级歌词（去掉逐字标签），`SodaMusicFeedSource` 实现可选
  `MusicFeedLyricsSource` 并在音源实例内缓存 `seo_track` 结果，让播放解析与 `fetchLyrics` 共享一次请求；`MusicFeedSourceInfo.supportsLyrics` 标记汽水在线源支持歌词；`sources/qq/` 提供内置 QQ 音乐：`qq_endpoints.dart` /
  `qq_models.dart` 解析公开推荐歌单、推荐新歌、热歌榜与歌词，`qq_identity.dart` 持久化匿名 `guid` 与轮换计数，`qq_protocol.dart` 统一 `musicu.fcg` 信封 / Cookie / 错误码与 `musics.fcg` 签名通道，`qq_crypto.dart` 用纯 Dart 实现
  zzc 请求签名与 ag-1 AES-128-GCM 请求加密（仅账号写请求），`qq_source.dart` 实现 `MusicFeedSource` + `MusicFeedLyricsSource`（匿名 / 登录后 vkey 播放普通音频，完整音频无权限时回退 `RS02` 公开试听并标记 `preview`，LRC 歌词），
  `qq_account.dart` 提供 QQ 账号库读写（`fcg_user_created_diss` / `fcg_get_profile_order_asset` / `CgiGetDiss` / `uniform_get_Dissinfo` / `IsSongFanByMid`，红心走签名 `musics.fcg`、自建歌单增删走登录态
  `musicu.fcg`）；`sources/netease/` 提供内置网易云音乐推荐与账号库：`netease_source.dart` 实现每日推荐 + 推荐新歌 + 轮换榜单 2:1:1 去重混合、过滤付费专辑、匿名 / 登录后普通播放（账号权益内完整播放，无权益回退试听）、LRC 歌词与封面请求头，登录后每日推荐优先账号 Cookie
  失败回退匿名；`netease_credential.dart`（含 52 位 `deviceId`，旧凭据由 `MUSIC_U` 稳定派生）/ `netease_crypto.dart`（eapi AES-128-ECB + MD5 digest 仅登录请求，weapi AES-128-CBC + RSA 仅账号请求）/
  `netease_qr.dart`（新版 `scanlogin` 二维码内容与本地 PNG 生成）/ `netease_account.dart` 提供扫码 / 粘贴 Cookie 登录凭据、歌单 / 喜欢歌曲 / 红心读取与红心（`/weapi/song/like`）、
  歌单增删（`/weapi/v1/playlist/manipulate/tracks`）、新建歌单写接口，写请求使用现代浏览器 UA 与 `os=web` Web 身份 Cookie；`sources/custom/` 保留可选自定义授权音源（Bearer Token + `/v1/recommendations` /
  `/v1/tracks/{id}/playback`，Token 仅入保险库）。`MusicRecommendationController` 通过注册表选择当前音源，并提供 `resolveLibraryPlayback` 为普通播放器里的汽水 / QQ / 网易云账号收藏 / 歌单曲目使用独立音源实例解析播放地址（汽水保持匿名，QQ /
  网易云登录时使用登录凭据、未登录 / 无权益回退匿名免费或试听；不写本地历史）；当前曲目为支持歌词的在线源时自动加载歌词并按 `sourceId:trackId` 在内存会话内缓存（`music_lyrics.dart` 定义 loading / ready / empty / error 状态与当前行下标），切歌不重复请求，切换来源 /
  重新生成队列清空缓存，失败可 `retryLyrics`，不落盘；统一音乐页的「推荐」顶部 tab 由 `AppShell` 传入 `active`（当前选中音乐 tab、顶部停在「推荐」且没有二级页面遮挡），可见时若当前无歌或队列来自上次会话快照恢复（`session.restoredFromSnapshot`）会先 `close()` 清空旧状态再
  `startFresh()` 重新生成 9 首（设置读取完成后执行，未配置完整的自定义源不自动加载），同一轮 app 内切走再回且推荐流仍生效时保留当前窗口，本次会话手动播放的普通队列保持只换皮不打断；本地来源 `local` 由
  `LocalMusicFeedSource`（`sources/local/local_source.dart`）合并注入的本地音乐库与已下载音频（按 `progressKey` 去重），再用 `local_recommender.dart` 按收藏 / 歌单 / 播放次数 / 完播 / 跳过 / 最近播放 / 新歌探索 /
  少推荐计算权重并做加权随机排列（指数竞赛、无放回），`loadCatalog` / `loadBatch` 支持按当前播放列表排除后分批补歌，曲库耗尽后重新生成一轮循环（只有一首歌时循环该曲）；全部来源都通过 `MusicPlaybackSession.playFeedQueue` 进入仿汽水滑动窗口队列：首批 9 首，当前播放列表滑到倒数第三首（剩 3
  首；本地曲库不足 3 首时剩 1 首）时补 6 首追加到队尾，补歌失败保留当前播放并在倒数第三首 / 末尾点按重试；在线来源按注册表拉首批（`limit: 9`）、维护已见 id 游标、补歌（`limit: 6`）、去重追加、向会话注入播放地址刷新回调；`switchSource` 持久化来源并立即重载，设置页外部修改来源也会触发重载；
  在线推荐歌曲只存在当前内存会话，不写会话快照 / 本地进度 / 下载历史（成功开始播放会写入最近播放并触发在线缓存；缓存歌词优先于在线歌词）。新平台在 `sources/<platform>/` 增加实现并登记即可；推荐歌单能力独立于推荐流：`music_feed_playlists.dart` 定义可选接口
  `MusicFeedPlaylistSource`（平台公开推荐歌单列表与歌单歌曲分页），汽水 / QQ / 网易云 / B 站 / YouTube 五个源各自实现，`MusicRecommendationController` 用独立实例缓存并提供 `fetchRecommendedPlaylists` / `fetchPlaylistTracks`；
  `session/music_playlists_controller.dart` 管理五个平台 tab 的加载 / 换一批 / 会话内缓存 / QQ 封面补抓与上次 tab 持久化（`music-playlists-tab.json`），`pages/recommended_playlists_page.dart` 与
  `recommended_playlist_page.dart` 只组合设计系统组件，曲目播放复用普通播放器会话与在线曲目解析 / 试听 / 最近播放 / 在线缓存规则。榜单能力独立于推荐流与推荐歌单：`music_feed_charts.dart` 定义可选接口 `MusicFeedChartSource`（平台公开榜单目录与榜单歌曲分页），汽水 /
  QQ / 网易云 / B 站 / YouTube 五个源各自实现；`MusicRecommendationController` 用独立实例提供 `fetchCharts` / `fetchChartTracks`；`session/music_charts_controller.dart` 管理五个平台 tab 的全量目录加载、每次展示 / 追加 8
  个、错误重试与会话内缓存，上次 tab 存 `music-charts-tab.json`；`pages/charts_page.dart` 固定顶栏（标题 / 平台 tab）+ 2 列封面网格，`chart_detail_page.dart` 显示名次序号（前 3 强调）、播放全部 / 单曲播放 / 下一首播放与加载更多，曲目播放复用普通播放器在线解析
  / 试听 / 最近播放 / 在线缓存规则。契约见 `docs/music/README.md`、`docs/music/recommendation.md` 与 `packages/contract/schema/music-recommendation.schema.json`。
- `player/music_player_page.dart` / `player/music_player_stage.dart` / `player/classic/` / `player/soda/`：竖屏锁定、保持应用统一 edge-to-edge 系统栏（不切沉浸式，经 `PlayerSystem` 只锁竖屏与退出恢复朝向）的全屏播放页（`openMusicPlayer` 路由与底部「音乐」tab 共用同一套舞台；`playMusicQueue`
  在仿汽水模式下播放普通队列后自动打开全屏播放页），路由以 `useRouteChrome: false` 跳过迷你条外壳，`PixelMediaStage` 传当前模式背景兜底色；舞台按听歌模式渲染经典唱机主体或仿汽水竖滑主体，统一管理队列 / 更多底部面板与轻提示浮层。经典模式视觉全部走 `ThemeTokens.music`（`AppMusicPlayerTokens`，按当前主题日间 / 夜间派生，`music*`
  额外键可被主题包覆盖，不读取封面动态取色）。布局参考 QQ 音乐：柔和主题渐变背景；顶栏收起 / 正在播放与来源；中心唱机卡片内是黑胶唱片与固定唱臂，唱片中心嵌封面 / 主题占位，播放时缓慢旋转、暂停停住、减少动画时静止；下方 `heading` 曲名、作者与来源 / 时长信息行；操作行是六个等宽无底框图标入口（收藏 / 已下载 / 评论 / 高音质 /
  音效 / 更多），前五项暂无真实功能，常态 muted 占位、点击显示「暂未支持」轻提示，只有「更多」打开面板；其下是带发光滑块的进度条与左右时间；传输行贴底，从左到右是四态播放模式单按钮（顺序 → 列表循环 → 单曲循环 → 随机，会话层映射为 `shuffle` + `repeatMode`）、上一首、大号实心强调色播放暂停键（错误态为描边重试键）、
  下一首、队列；音乐页使用 rounded 图标变体（`playRounded` / `pauseRounded` / `skipPreviousRounded` / `skipNextRounded` / `repeatRounded` / `repeatOneRounded` / `shuffleRounded` /
  `queueMusicRounded`），侧键触控区 `actionButtonHeight`、侧键图标 `icon + md + sm`、播放图标 `buttonHeight + md`、播放圆盘 `buttonHeight * 2`，传输行左右内边距 `md`；轻提示改为不占布局高度的浮层，显示续播、自动跳过与占位提示（没有歌词或 VIP 横幅）。
  面板含完整队列（当前高亮、待播拖动 / 下一首播放 / 移除、点选跳转）与「更多」（经典模式为折叠的播放速度 6 档预设 / 曲目信息，不提供关闭播放；仿汽水音乐为独立底部弹窗入口，见下），背景与文字同样跟随主题浅 / 深；左上收起、下滑收起、Android 返回都保持播放；顶栏右侧新增切换听歌模式按钮。V1 不做歌词入口与视频式半屏手势。
- 仿汽水音乐（`player/soda/soda_music_player.dart`）：基础视觉走 `ThemeTokens.soda`（`AppSodaPlayerTokens`，与经典模式分开配色，按主题日 / 夜间派生，`soda*` 额外键可覆盖）；当前曲目封面分析成功时，仅统一音乐页「推荐」tab 内容与全屏仿汽水播放页通过局部
  `MusicCoverTheme` 覆盖 `AppThemeScope` 为封面氛围色派生的主题（`ui/theme/cover_tint.dart` + `session/music_cover_color.dart`，见 ADR-0071）；封面分析同时取主色、整张封面面积平均氛围色（近似模糊毛玻璃底色）与明暗分布方向（网格亮度最小二乘拟合，
  从封面较暗区域指向较亮区域）。氛围色压成低饱和中等偏深底色，播放器局部统一使用浅色文字 / 图标，不再跟随日间主题变浅底深字；每页渐变按明暗方向绘制且明度差收窄为小幅过渡，不再固定顶部到底部与固定角光晕；其它 tab、二级页、全局弹窗与抽屉保持用户主题，无封面 / 取色失败回落主题 token。统一音乐页顶部一行固定为「左侧三横线菜单按钮 + 居中 `PixelTopTabs` 五 tab（歌单 / 榜单 / 推荐 / 我的 / 音乐库）+ 右侧搜索按钮」，五 tab 等宽且窄屏可横滑，「推荐」位于正中（索引 2）；「推荐」tab 内容区顶部只保留居中的当前来源文字（本地 / 汽水音乐 / QQ 音乐 / 网易云音乐 / 自定义授权音源等，交互色、无箭头 / 胶囊底 / 描边，文字中心与上方「推荐」同线；点击热区只包住文字 + 极小余量、无按压底色 / 按压动画；点击播放推荐源锚点 `tap` 绑定默认飘雪并同时弹出底部选择面板切换来源，不触发全局屏幕点击动画；不带「推荐源」标题、不放搜索与听歌模式切换），听歌模式改由左侧菜单打开的侧边栏切换；「推荐」tab 内容在顶部 tab 行下方、
  底部 tab 栏 / 迷你条上方，PageView 与每首歌按封面明暗方向生成的柔和渐变背景铺满该内容区并随上下滑整屏切换，每首歌的播放时间进度条与当前时间 / 总时长属于该曲页面本身、随页面滑动（非当前页只显示该曲时长与 0 进度且不可拖动），全屏路由仍保持固定底部进度条与播放键；
  底部 tab 栏按外层主题常规绘制（不再整屏悬浮在封面取色层上），底栏中间音乐 tab 在仿汽水模式选中音乐 tab 时仍被播放 / 暂停圆键覆盖。全屏大圆角封面卡下方、歌名正上方是支持歌词的在线源（汽水音乐 / QQ 音乐 / 网易云音乐）曲目的左对齐两行歌词（`soda_lyrics_widgets.dart` 的 `SodaLyricStrip`，读取
  `ThemeTokens.soda.lyric` 专属样式：当前行约 16sp / w500、下一句约 15sp / w400，颜色由封面氛围色 / 前景色派生；随播放位置自动向上滚动，减少动画时直接切换；加载中 / 暂无歌词 / 失败点按重试，点按打开歌词面板），整页背景 `_SodaPageBackdrop`
  使用封面面积平均色派生的不透明三段氛围渐变（不铺封面图、不叠半透明层；无封面回退主题渐变）；歌名上方不再显示来源 / 推荐序号等队列文字；歌名 + 来源标签（普通在线曲目隐藏来源标签，试听片段仅显示「试听」；本地曲目保留来源标签）、作者，续播 / 跳过 / 推荐预取中 / 加载失败点按重试 / 没有更多推荐等临时提示移到歌手下方；全屏歌词面板
  `SodaLyricsOverlay` 挂在 `MusicPlayerStage` 的 OverlayPortal 上（覆盖底部 tab 栏、当前行高亮与自动滚动、点按行跳转、关闭 / 系统返回先关闭），本地 / 自定义曲目与经典模式不显示歌词区；操作行是喜欢（本地 / 已下载曲目真实切换本地收藏；汽水 / QQ / 网易云远程曲目分别通过
  `SodaAccountLibraryController` / `QqAccountLibraryController` / `NeteaseAccountLibraryController` 同步官方收藏，未登录先弹扫码登录，失败回滚并提示；其他在线曲目占位）/ 评论 / 分享（占位，不显示伪造计数）与真实「更多」按钮；
  「更多」面板的加歌单对本地曲目走本地歌单、对汽水 / QQ / 网易云远程曲目打开对应官方歌单面板（只列出「我喜欢的音乐」与自建歌单，网易云还提供新建歌单，只读歌单不提供新建），少推荐对本地曲目真实生效（本地负反馈），其余占位。底栏不再放播放模式与队列：tab 内由底部中间「音乐」tab 被播放 / 暂停圆键覆盖（仅选中仿汽水音乐的「音乐」tab 时；
  切其它 tab 恢复普通音乐 tab），路由内在底部居中保留同款播放 / 暂停圆键，进度条与时间在播放键上方。「更多」面板按汽水样式：顶部圆形操作按钮 4 列 × 2 行（推荐源 / 加歌单 / 倍速 / 曲目信息 / 播放模式 / 定时关闭 / 下载 / 少推荐，无横向滚动；推荐源打开同一来源选择面板并关闭更多后切换，播放模式真实四态循环，其余「暂未支持」），下方「播放列表」卡片（只展示当前播放列表：当前曲
  - 后续歌曲，不含已滑走历史；默认 4 首 + 查看更多展开全部，当前曲目高亮、点按跳转、待播曲目下一首播放 / 移除 / 拖动排序，序号按当前播放列表计算，右上胶囊同步当前播放模式并可点按切换；推荐流固定顺序播放时模式与胶囊不改变队列顺序），再下方「播放速度」（右侧显示当前倍速）与「曲目信息」入口行：点按后立即取消更多，在同一 Overlay
    宿主内从底部弹出独立弹窗（倍速弹窗为大标题 `倍速播放 1.1x` + 0.5x–2.0x / 0.1x 步进胶囊刻度滑杆 + `0.5x / 1.0x / 1.5x / 2.0x` 刻度 + 「应用到全部音乐」勾选，滑动实时生效、松手持久化；曲目信息弹窗本地曲目沿用标题 / 作者 / 平台 / 文件名 / 时长，在线推荐曲目改为标题 / 作者 /
    专辑（如有）/ 平台 / 时长），仿汽水与经典「更多」均不再提供「关闭播放」。更多 / 倍速 / 曲目信息面板由 `MusicPlayerStage` 通过 `OverlayPortal` 挂到页面路由之上，遮罩与表面盖住底部 tab 栏；面板配色改用 `MusicBaseThemeScope` 保留的外层 App 主题（不跟随封面取色 / 仿汽水配色），点击更多面板的推荐源 /
    加歌单 / 播放模式 / 少推荐会先关闭更多面板再执行，播放速度 / 曲目信息在同一面板宿主内切到对应弹窗，占位按钮提示后关闭；推荐源 / 加歌单等弹出动作面板也跟随外层主题；tab 内打开面板时加局部历史记录，系统返回先关面板，全屏页沿用 `PopScope`。feed 使用仿汽水滑动窗口队列，竖向 PageView：向上滑 = 下一首（沿用会话
    `skipNext` 四态语义，当前曲从当前播放列表移走，单曲循环仍切下一首）、向下滑 = 上一首（历史曲目重新放回当前播放列表第一位，数量无上限），顺序模式到边界回弹，列表循环 / 单曲循环 / 随机到边界回绕；无歌时显示空态（「本地音乐」切到顶部「音乐库」tab，「已下载音乐」打开二级页；本地来源不显示在线「为你推荐」，
    在线来源配置完整时加「为你推荐」并在加载中 / 鉴权失败等状态显示提示；默认本地来源在无歌时自动加载合并队列，自定义源未配置完整时显示「配置推荐音源」）。取消整页下滑收起，改用顶栏收起 + 系统返回；「音乐」tab 内不锁方向、路由内仍锁竖屏。
- `widgets/mini_music_player.dart` / `widgets/music_overlay_host.dart` / `widgets/music_route_chrome.dart`：根路由迷你条绑定当前活跃会话——普通播放器有歌时始终显示普通会话，点按进入它的全屏播放页；音乐 tab 内停在非「推荐」顶部 tab 且推荐流有歌（普通播放器为空）时显示推荐流迷你条，点按切回「推荐」tab；其它底部 tab 不显示推荐流迷你条（由底栏音乐缩略图均衡器提示，普通播放器仍显示迷你条）；二级页由 `MusicOverlayHost` 通过 `PixelRouteChromeScope` 给每个 `pixelRoute` 内容套 `MusicRouteChrome`（迷你条位于路由内部、底部预留 padding、顶层路由为弹窗 / 底部动作表时隐藏；全屏播放页 / 整剧页用 `useRouteChrome: false` 跳过），退出全屏页时底层页迷你条随路由退场立即露出；迷你播放条是跟随主题浅 / 深色的圆角卡片，显示封面、标题、提示 / 作者、播放暂停、下一首与底部细进度条，高度随主题字号与控件尺寸自适应；更多面板不提供关闭播放，不会通过 UI 清空会话或移除迷你条。根级浮层（迷你播放条、`PixelToast`）不在 `Scaffold` / `Material` 内，必须自带 `Material(type: MaterialType.transparency)`，否则其中的 `Text` 会继承 `MaterialApp` 的根调试文本样式（黄色双下划线）。
- `pages/music_tab_page.dart` / `pages/music_mine_tab.dart`：底部「音乐」tab 统一为 `MusicTabPage`（经典与仿汽水共用），顶部一行固定为「左侧三横线菜单按钮（打开侧边栏抽屉）+ 居中等宽 `PixelTopTabs` 五 tab（歌单 / 榜单 / 推荐 / 我的 / 音乐库，文字在行高内居中 + 下划线独立定位、`FittedBox` 防裁字、未选中次级色）+ 右侧无底框同色搜索图标（与菜单图标等大且中心同高）」，「推荐」位于正中且默认选中，本次 app 运行内记住最后选中项，各 tab 首次进入才构建并经 `IndexedStack` 保留状态；系统返回与再次点击底栏「音乐」从其它顶部 tab 切回「推荐」。顶部行左侧按钮由 AppShell 注入并与首页共用同一抽屉动画，点击打开侧边栏抽屉；右侧为音乐搜索按钮（五 tab 页面均常驻）；「推荐」tab 内嵌 `MusicPlayerStage(embedded: true)` 并按当前听歌模式渲染：经典模式显示经典唱机播放器（外层主题，不套封面取色），仿汽水模式显示竖滑推荐流（`MusicCoverTheme` 仅在仿汽水模式启用）；推荐流自动加载逻辑提到 `MusicPlayerStage`，两种模式首次进入推荐 tab 都会按保存来源生成 9 首并显示当前来源文字（交互色、无箭头、与「推荐」中线对齐、紧凑热区无按压闪烁、点击播放推荐源锚点 `tap` 默认飘雪并消费该次全局屏幕点击），无歌兜底页两种模式共用（本地音乐切到音乐库 tab、已下载音乐打开二级页）；「歌单」「榜单」内嵌 `RecommendedPlaylistsPage(embedded: true)` / `ChartsPage(embedded: true)`，去掉原标题与返回键，保留平台 tab、歌单搜索与换一批，点具体歌单 / 榜单仍 push 详情页；「音乐库」内嵌 `LocalMusicPage(embedded: true)`（去掉原标题与返回键，保留视图 / 搜索 / 排序 / 刷新 / 文件夹管理）；「我的」`MusicMineTab` 顶部四行卡片入口（最近播放 / 在线缓存 / 已下载音乐 / 下载管理，点进现有二级页），下方平台歌单标签（收藏 / 汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube，始终显示全部，未登录保留登录引导）；「收藏」先显示本机自建歌单（支持时带 `+` 新建）再显示收藏歌曲，平台标签复用现有账号 tab 与新建歌单逻辑。搜索页仍由 `music_search_page.dart` 提供（音乐页顶部行右侧入口）；首页磁贴通过 `HomeHub.onOpenExternalModule` 切到底部「音乐」tab；不支持本地播放时隐藏音乐 tab 与磁贴。原仿汽水顶栏「音乐库」按钮与二级 `_MusicLibraryRoutePage` 已移除。
- `pages/local_music_page.dart` / `session/music_library_controller.dart`：本地音乐页支持来源切换「全部音乐 / 指定文件夹」、搜索、排序（名称 / 作者 / 时长 / 最近修改）、刷新、文件夹管理、「播放全部」与当前曲目高亮。`capabilities/music_library/`
  在 Android 通过 `chengyu/music_library` 通道读取 MediaStore 全部音频（**不过滤**，`READ_MEDIA_AUDIO` / 10–12 `READ_EXTERNAL_STORAGE`）或 SAF 目录树递归扫描常见音频格式（可取任意目录，持久只读授权，移除只释放授权），并按需读取内嵌封面；
  其他平台为不支持占位。扫描结果按文件身份（规范路径 / URI）去重并缓存，模式、文件夹授权与缓存保存在 `music-library.json`；本地音乐曲目通过 `MusicTrack.filePath` 与已下载音频共享续播进度、最近播放与搜索去重，内嵌封面以 `embedded:<uri>` 交给 `MusicArtwork` 异步加载与内存缓存；
  网络封面统一经 `capabilities/music_artwork/` 的图片 provider 加载（IO 用 `headers.set` 覆盖默认 UA，Web 委托 `NetworkImage`），`MusicArtwork` 在 State 中持有稳定 `ImageProvider` 并同步读取已缓存封面，父组件重建（列表 / 迷你条 /
  播放页监听会话进度）时不会闪回占位图。
- `pages/downloaded_music_page.dart`：二级页「已下载音乐」，汇总下载历史中已完成的音频成品；元数据取历史快照（标题 / 作者 / 平台 / 时长 / 封面 + headers），旧记录回退文件名与「未知作者」，封面失败 / 缺失用主题化音符占位；点击曲目把当前可见列表作为队列播放并留在列表，行尾「⋮」提供下一首播放。
- `session/soda_account_library_controller.dart` / `widgets/soda_account_tab.dart` / `widgets/soda_account_dialogs.dart` /
  `pages/soda_playlist_page.dart`：`SodaAccountLibraryController` 读取车机官方「我喜欢的音乐」收藏与歌单，维护分页 / 错误 / 加载状态；加载 / 刷新请求去重，`ensureLoaded()` 等待进行中的刷新，失败后停留错误态不自动重试；
  收藏与加歌单写操作直接请求官方接口（写操作兼容平台成功时不返回 `data`），收藏采用乐观更新、失败回滚，并把本次会话成功收藏的歌曲合并进收藏列表，读取遇到登录失效强制换票重试一次，写操作登录失效不自动换票重放；数据只在会话内存缓存，不写 `music-taste.json`。`SodaAccountTab` 渲染统一音乐页「我的」tab 平台歌单区「汽水音乐」的「收藏 /
  歌单」二级界面，`SodaPlaylistPage` 展示歌单曲目并支持播放、下一首播放、自建歌单移除与喜欢歌单取消收藏，两页都只在进入 / 切换二级 tab 时触发加载，失败后展示错误与手动重试按钮；歌单歌曲数兼容列表嵌套字段，列表缺失或返回 0 时通过详情首屏 / 实际曲目数补齐并保留已验证计数，详情加载回写元数据，
  写操作按已知计数或详情校正且重复加歌不重复计数；`soda_account_dialogs.dart` 负责未登录提示与扫码登录、官方歌单选择（仅「我喜欢的音乐」与自建歌单，不提供新建入口）与收藏切换提示。
- 数据：`<support>/soda-anonymous.json` / `<support>/qq-anonymous.json` / `<support>/netease-anonymous.json` / `<support>/bilibili-anonymous.json` / `<support>/youtube-anonymous.json`
  分别保存汽水 / QQ 公开推荐匿名设备参数与轮换计数、网易云匿名推荐轮换计数、B 站匿名指纹与轮换计数、YouTube 匿名访客标识（首页 / 接口响应获取，机器人校验时节流刷新）与轮换计数（首次生成随机值，不涉及账号 / Cookie），`<support>/music-progress.json` 保存逐曲进度（两个会话共享），
  `<support>/music-recent.json` 由共享 `MusicRecentController` 维护，`<support>/music-session.json` 保存普通播放器的本地队列会话快照（队列 / 当前索引 / 位置 / 循环 / 随机 / 全局倍速 / 随机前原队列；仅当前曲目的临时倍速不落盘；
  仿汽水模式下普通播放器关闭快照读写并清理旧快照，经典模式保留；推荐流播放器不落盘），`<support>/media-settings.json` 保存当前推荐来源 id（默认 `local`，可切 `soda` / `qq` / `netease` / `custom`）与自定义源开关 / 服务地址，自定义 Token 只进
  `CredentialVault`（`music_feed` 键），平台登录凭据与账号资料只进 `CredentialVault`（`platform_login:<平台 id>` 键，包括汽水 / QQ / 网易云 / B 站 / YouTube，不写设置 JSON、不混入解析 Cookie）；单独设置页「在线推荐」负责切换本地 / 内置汽水 / QQ
  音乐 / 网易云音乐 / 自定义来源、测试在线连接、保存 / 清除自定义配置（清除后回到默认本地），`<support>/music-recent.json` 保存最近播放，`<support>/music-taste.json` 保存本地收藏、本地歌单与逐曲播放统计（播放次数 / 完播 / 跳过 / 最近播放 / 少推荐，供本地推荐权重使用），
  `<support>/music-library.json` 保存本地音乐模式 / 文件夹 / 扫描缓存，`<support>/music-player-mode.json` 保存听歌模式（默认经典）；汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube 账号库（官方收藏 / 歌单与歌单曲目分页）只在会话内存缓存、不落盘，
  退出登录立即清空，`SodaAccountLibraryScope` / `QqAccountLibraryScope` / `NeteaseAccountLibraryScope` / `BilibiliAccountLibraryScope` / `YoutubeAccountLibraryScope` 在 `main.dart` 与
  `AppShell` 包裹全应用供全屏播放页与二级页访问；仿汽水推荐流（本地 / 在线）不写会话快照，冷启动恢复普通会话快照为暂停态不自动出声。根节点 `main.dart` 创建全局会话与听歌模式控制器并注入 `MusicPlayerModeScope`、`AppShell` 与根级 `MusicOverlayHost`；封面取色由
  `MusicCoverTheme` 只在仿汽水模式的统一音乐页「推荐」tab 内容与全屏仿汽水播放页局部覆盖 `AppThemeScope`（经典模式推荐 tab、顶部 tab 行与其它顶部 tab 保持外层主题；无封面 / 取色失败回落主题，切回经典 / 离开推荐 tab 或播放器立即恢复）；根 `AppThemeScope` 始终是用户主题，其它 tab、二级页、抽屉与全局弹窗不跟随封面变色；`AppShell` 底部为 首页 / 视频 /
  音乐 / 工具 / 设置 五个 tab（不支持本地播放时隐藏音乐），侧边栏内置「听歌模式」区块；它创建共享 `MusicLibraryController`（或测试注入）并把 `MediaTaskStore`、音乐会话、听歌模式与本地音乐控制器传给解析页和音乐页，在本地视频库 / 下载任务启动视频时通过 `onPlaybackStarted`
  暂停音乐且退出视频后不自动恢复。
- 入口与查看器：下载历史点「音频」按钮（或默认音频的卡片）把该任务全部音频替换为队列、从第一首自动播放并打开全屏播放页；`MediaViewerPage` 只处理图片（音频 / 视频项仅提示使用对应播放器）。`MediaTaskStore.loadAllHistory()` 供音乐页加载完整历史分页。底部「音乐」tab 统一显示 `MusicTabPage`（顶部五 tab 内嵌推荐流 / 歌单 / 榜单 / 我的 / 音乐库）；首页磁贴通过 `HomeHub.onOpenExternalModule` 切到该 tab。

在线缓存文件能力由 `capabilities/music_cache/` 提供（`MusicCacheStorage`）：IO 实现（Android）在公共 Download 的相对目录下创建 / 探测目录、写文件、移动、删除与流式下载音频，Android 10 首次写入申请公共存储权限，不可写时不静默回退；Web / stub 不支持。
`features/music/session/music_database.dart` 管理独立 SQLite `<support>/music.db`（最近播放 / 在线缓存索引 / 迁移标记，旧 `music-recent.json` 首次导入）；`music_online_cache_controller.dart` 负责后台单首缓存、音频 / 封面
/ 歌词文件、LRU 淘汰、目录切换移动与回滚、外部删除清理和缓存歌词读取；`music_session.dart` 在打开在线曲目前先查缓存、播放开始后触发缓存并在切歌 / 关闭时取消未完成下载；缓存封面缺失 / 音频打开失败回退在线时清理失效 `cachefile:` 路径并恢复数据库保存的远程封面与公开请求头；`app_shell.dart`
只在推荐流真正由暂停转为播放时关闭普通会话，普通会话建立队列即暂停推荐流，避免加载期间被推荐流通知误清空；`music_recommendation_controller.dart` 暴露 `fetchLyricsFor` 供缓存主动取歌词并在歌词加载时优先使用缓存歌词；`music_online_cache_controller.dart`
对已缓存但缺少封面的条目自动后台补抓（启动 / 打开缓存页 / 播放时触发，写入 `$基础名.cover.<ext>` 并更新索引），封面下载使用请求级 `maxBodyBytes`（10 MB，JSON 仍为 2 MB），曲目未带请求头时按音源描述的公开静态 `coverHeaders` 回退（不落库）；`MusicRecommendationScope`
由 `MaterialApp.builder` 注入全屏播放页与根级迷你播放条，仿汽水全屏页从在线缓存 / 最近播放 / 歌单 / 账号库等列表进入时同样能显示缓存歌词与全屏歌词面板；控制器同时监听普通播放器会话，普通会话在线曲目按自身 `sourceId` 独立取歌词，不依赖推荐流当前音源。

Android Kotlin 侧新增 `MusicLibraryChannel`（`chengyu/music_library`：权限 / MediaStore 全量音频 / SAF 文件夹扫描 / 文件夹选择与释放 / 内嵌封面）；音频焦点由 `audio_session` 插件承担，方向锁定 / 沉浸式统一经 `PlayerSystem` 调用 `SystemChrome`（音乐全屏页只锁竖屏并保持 edge-to-edge，视频播放器按需切沉浸式）。

Android 原生层按职责拆分，`MainActivity` 只保留生命周期、FlutterEngine、通道注册与 Activity / 权限回调转发：

```text
MainActivity.kt                 # 生命周期、注册通道、转发 Activity / 权限回调
channels/FilesChannel.kt        # chengyu/files：保存到下载（含可播放位置 / MediaStore URI）、读取媒体字节、SAF 文件 / 文件夹选择、权限
channels/NotifyChannel.kt       # chengyu/notify → DownloadService / DownloadNotifierBridge
channels/VaultChannel.kt        # chengyu/vault → VaultStore
channels/FfmpegChannel.kt       # chengyu/ffmpeg → nativeLibraryDir/libffmpeg.so
channels/VideoLibraryChannel.kt # chengyu/video_library：MediaStore 视频扫描 / 权限 / 缩略图
channels/PlayerSystemChannel.kt # chengyu/player_system：窗口亮度 / 系统媒体音量 / 画中画
channels/Media3PlayerChannel.kt # chengyu/media3_player：ExoPlayer 外部纹理 / 轨道 / 字幕 / 滤镜 / 均衡器 / 解码器 / 章节
channels/VideoFrameChannel.kt   # chengyu/video_frames：预览抽帧与带滤镜精确截图
channels/BackgroundPlaybackChannel.kt # chengyu/background_playback：后台播放前台服务与通知动作桥接
channels/TextCodecChannel.kt    # chengyu/text_codec：GB18030 / Big5 等文本解码
media3/Media3VideoPlayer.kt     # Media3 播放器封装（SurfaceProducer、DefaultTrackSelector、effect、Equalizer、PiP 状态、cueDetails / chapters）
media3/Media3Tuning.kt          # 纯 Kotlin 滤镜夹紧 / 显示与滤镜输出尺寸换算 / 均衡器频段映射 / 解码器偏好 / 锐化卷积（JVM 单测）
media3/ChapterParser.kt         # 本地 MP4 Nero chpl + mvhd 与 MKV EBML Chapters 解析（JVM 固定样本单测）
MediaPlaybackService.kt         # 后台播放前台服务与常驻通知（播放 / 暂停 / 停止）
storage/PathPolicy.kt           # 纯 JDK 路径策略：目录规范化、SAF tree ID、允许路径、MIME
DownloadService.kt / VaultStore.kt
```

通道名、方法名与参数键在 Kotlin 侧收进各通道常量，Dart 侧由 `test/capabilities/native_channel_contract_test.dart` 锁定；`PathPolicy` 由 JVM 单测覆盖。

能力清单与差异矩阵见 `capabilities.md`。

## 3. 解析实现

### 3.1 谁在哪里跑

| 平台    | 引擎                     | 方式                                                                                     |
| ------- | ------------------------ | ---------------------------------------------------------------------------------------- |
| Android | 本地 Dart 解析器         | `lib/capabilities/parse/src/`，随 APK 编译                                               |
| iOS     | 计划：同一份 Dart 解析器 | Phase 6 直接复用，不需要 JS 桥                                                           |
| Web     | 同源 `/api/direct`       | 平台接口无 CORS，`DirectApiParseEngine` 调同源代理并映射为 `MediaPlan`；不加载本地解析器 |

> 平台分享页 / 接口大多不返回 `Access-Control-Allow-Origin`，浏览器直连不可靠。Android / iOS 用本地 Dart 解析器；Web 端用 HTTP 客户端调用同源 `/api/direct`，请求带同源 Cookie；`direct_plan.dart` 把 `DirectResult` 映射成现有
> `MediaPlan`，错误码 / 超时 / 取消语义与设备版一致。

Dart 解析器是 `apps/services/media-resolver` 五平台（抖音 / 快手 / B 站 / 百度 / 微博）解析语义的 Dart 移植，纯解析代码位于 `lib/capabilities/parse/src/`：

- `douyin/`、`kuaishou/`、`bilibili/`、`baidu/`、`weibo/`：短链展开、分享页 / 动态 / 实况 / 状态接口、直链探测、DASH / 渐进式选流
- `shared/`：文件名模板、命名、`MediaPlan` 映射、画质筛选、编码优先级、封面候选、第三方回退
- `host.dart` / `models.dart`：`MediaHost` 宿主接口、请求响应模型、取消 / 超时信号

这些文件不 import `dart:io` 或 Flutter；网络、hash、状态与凭据由能力层注入。Node 服务端与云端仍运行 `media-resolver` 的 TypeScript 解析器，两侧用同一套固定样本与错误码保持行为一致；平台接口改版时需要同步修改两侧。

### 3.2 宿主与网络

`ParseEngine` 公开 `resolve(input, options, cancel)`。`parse_engine_io.dart` 里的 `DartParseEngine` 每次解析：

1. 用当前 `ParseHostConfig`（UA、超时、凭据、第三方配置）和 `ParseStateStore` 快照构造 `ParseHost`
2. 用 `ParseTransport` 发请求：设备上是 `IoParseTransport`（`dart:io HttpClient`，单响应上限 8 MB），测试与自检可注入假传输
3. 校验文件名模板，调用 `parseInput` 选择平台解析器，再用 `toMediaPlan` 生成 `MediaPlan`
4. 成功后把 `ParseHost` 的内存状态（如抖音 `ttwid`、B 站 `buvid`）写回 `ParseStateStore`

Web 端另有 `parse_engine_web.dart` / `direct_plan.dart`：不走 `ParseHost`，只调用同源 `/api/direct` 并把返回的直链结果映射为 `MediaPlan`（`format` 为 `progressive` / `image` / `live`，`requiresMerge` 为
false）；不加载本地 Dart 解析器，也不引入 WebView 或本地 JS 引擎。

`ParseHost` 实现 `MediaHost`：

| 方法                              | 方案                                                        |
| --------------------------------- | ----------------------------------------------------------- |
| `request`                         | `ParseTransport.send`，逐请求透传头 / 方法 / 手动重定向标记 |
| `hash`                            | Dart `crypto`（md5 / sha256），仅抖音实况签名与测试使用     |
| `state.get/set`                   | 解析前注入快照，解析成功结束后回写                          |
| `getCredential` / `getThirdParty` | 解析前注入配置快照；凭据只存内存，不落日志                  |
| `now`                             | `DateTime.now().millisecondsSinceEpoch`                     |

媒体字节不经过解析传输，下载器只消费解析结果里的平台 CDN 直链。

### 3.3 超时、取消与错误

- 单次解析总时限由 `ParseOptions.timeout` 控制（默认 45 秒）；平台解析器另有 `resolveTimeoutMs` / `directTimeoutMs` 约束
- `CancelToken.cancel()` 触发后取消在途解析，返回 `MediaFailure(code: CANCELED)`；引擎持有传输时关闭 `HttpClient`
- 解析器抛 `ParseAppError(code, message, status)`，引擎映射为 `MediaFailure` 的 `action` / `retryable` / `hint`
- 文件名模板不合法时返回 `INVALID_TEMPLATE`；未知错误统一回落 `INTERNAL`

### 3.4 线程

解析是普通 Dart 异步代码，网络等待不会阻塞 UI；当前在 UI isolate 中运行。若后续大 HTML 造成卡顿，可把纯解析逻辑放进后台 isolate，宿主接口保持不变。

### 3.5 解析 → 选择 → 下载

解析页不再「解析即下载」：

解析页作为首页模块时列表顶部使用 `sm` 内边距，提示行紧贴模块标题栏；解析进行中先显示通用结果卡轮廓（封面占位块、标题 / 作者占位条与底部操作行，不展示平台细节），由 `MotionLoop` 按 `anchor:parsingCard` 的 `loading.loop` 绑定程序持续循环播放（默认 `builtin.loading.breathe` 呼吸 + 边框流光：整卡明暗呼吸，强调色高亮沿边框循环绕行；可切换 / 自建流光扫过 / 扫描线 / 单独边框流光程序，
遵循减少动画）。解析结果返回后轮廓立即替换为正式结果卡并停止循环，失败或取消则移除轮廓。

1. `ParseSession` 只负责 `输入 → MediaPlan`，结果展示标题、作者、封面、类型、资源列表
2. 用户在结果卡片里通过「视频画质」「音频格式」选择器改选视频档位与音频格式（实况保持逐项勾选）；下方保留视频、音频等独立下载项复选框，只有勾选的下载项才会下载；图片可整组或单张勾选，封面独立勾选
3. `MediaAsset` 对视频 / 音频候选带可选 `width` / `height` / `codec` / `bitrate`（bps），契约、服务端与 Dart 解析器同步；旧任务缺这些字段时仍按标签（分辨率 / `1080p`）与索引兼容。平台返回的全部视频档位与音频流都映射为 `assets[]`，不在解析阶段按设置上限丢弃。
   非实况视频计划的结果卡先展示「视频画质」「音频格式」两个 `PixelSelect`，点开统一单选弹窗 `showPixelChoiceDialog`：视频只列全部档位（编码 / 码率 / 大小，不含「仅音频」），音频列出全部可选格式（编码 / 码率 / 容器 / 大小）；选择器只决定对应下载项的类型，不改变勾选状态。操作行依次为「已选 n 项 /
   剪刀（只下载其中一段）/ 下载」，下方恢复「视频」「音频」两个独立勾选下载项（各显示当前所选类型的标签与大小），剪刀只在平台支持、非实况且已勾选视频 / 音频时可用
4. 封面尺寸 / 大小不在 MediaPlan 里：解析完成后 `CoverProbe` 只读图片开头 64 KB，从 `Content-Range` / `Content-Length` 和文件头拿到大小与宽高
5. 顶部不再放「全选 / 全不选」；视频与音频下载项各有独立复选框，图片区「图片 N 张」整组复选框控制全部图片，单张图片仍可点按勾选（长按预览不切换勾选），封面独立勾选
6. 默认选择与下载项：设置里的默认画质上限只决定初始视频档位——选不超过上限的最高档，同分辨率优先 AVC > HEVC > AV1 > VP9 > VP8（再比码率 / 大小），全部档位高于上限时选最低可用档；解析完成默认勾选该视频项与图片，音频下载项默认不勾选，音频格式选择器默认指向最佳格式（可直链优先，其次码率 / 大小）。视频画质 /
   音频格式选择器只改对应下载项的下载类型：已勾选时替换所选资源索引并保持勾选，未勾选时只记住选择；卡片改选覆盖设置默认，改选后不再被设置更新覆盖。只有勾选的下载项才会下载；勾选视频时视频必须带音轨——渐进式自带音轨，B 站 DASH 自动用音频格式选择器当前音轨临时合流（音频下载项未勾选时不另存独立音频）；
   勾选音频下载项时才额外保存所选音频格式（抽轨平台从当前所选视频档位提取，视频未勾选时临时下载该档位且不保存视频）；旧任务 / 未记录选择时 DASH 合流取最高码率音轨（不另存）。Web 没有 ffmpeg：隐藏抽轨音频 / 合流 / 仅音频，只列可直接保存 / 打开的渐进式档位与直链音频
7. `MediaTaskStore.submit(plan, selectedIndices, cover:, clip:, videoVariantIndex:, audioVariantIndex:)` 创建下载任务（选择器当前索引随任务落盘，供下载项未勾选时 DASH 合流 / 抽轨源视频使用；旧任务缺字段时回退），队列并发按设置
8. 任务支持暂停 / 继续：`CancelToken.pause()` 保留 `.part`，恢复换新的 token 并从已完成资源之后继续
9. 下载项超过 2 个时（封面算一项）放进下载目录里的同名文件夹（文件夹名与旧 ZIP 主体一致，不含扩展名）；同批输出文件名重复时追加 `_2`、`_3` 避免互相覆盖，建文件夹或发布失败时退回逐个文件保存
10. 点按结果卡封面缩略图打开放大预览弹窗，并可从弹窗直接下载封面；长按图文图片打开放大预览弹窗，不改变图片勾选状态
11. 只下载其中一段：点剪刀打开时间范围弹窗，显示视频总时长、开始 / 结束的时 / 分 / 秒输入、`将下载 m:ss ~ m:ss，共 m:ss` 摘要与画质不变 / 开头可能提前几秒提示，校验顺序、总时长与分秒范围 0–59；确认后 `MediaTaskStore.submit(..., clip:)` 创建带 `clip` 的任务并持久化。
    任务执行器只对视频 / 音频项生效（图片与封面完整下载，实况动图暂不参与）：`ClipRangeProxy` 探测并启动本机回环代理，`MediaMerger.trim` 通过 ffmpeg `-ss <start> -i <loopback> -t <duration> -c copy` 只读取所需 Range 并无损封装；DASH 的视频 /
    音频流分别裁同一范围后合流，抽轨音频从裁剪后的源视频提取。代理探测失败、服务器不支持 Range 或 ffmpeg 读取失败时，自动回退为完整下载后用同一 `trim` 裁剪并记任务警告；取消 / 暂停不误触发回退。片段文件名在扩展名前加 `_片段_<start>-<end>`，任务卡显示片段范围；裁剪结果先写隐藏临时名，
    防止进程中断留下半截文件被恢复复用。Web 隐藏剪刀且不引入 ffmpeg.wasm；iOS Phase 6 复用同一套 Dart 代理 / 模型 / 任务，仅把 `trim` 接到 AVFoundation 导出
12. 下载历史与任务卡：解析结果卡的头部抽成共享 `MediaSummaryHeader`（封面、类型 / 平台 / 时长徽标、标题、作者），解析结果卡、进行中 / 已暂停任务卡与已完成 / 失败 / 取消历史卡统一使用。任务完成时把作品头部快照（`author` / `durationMs` / `cover` / `coverHeaders`）写入
    `MediaHistoryEntry`；`media_history` schema v3 新增可空列，旧 v1 / v2 库逐级 `ALTER TABLE` 迁移且不重导旧 JSON，旧记录以占位封面 / 无作者时长兜底。任务执行器发布成品时，若存储实现 `PlayableDownloadStorage`，记录每个成品的类型、实际文件名与
    `DownloadLocation`（Android 直写为真实文件路径，MediaStore 回退为 `content://` URI）；文件夹发布按输出顺序记录每个文件，`MediaTask.savedFiles` / `MediaHistoryEntry.downloadedFileCount` 按「一个视频 / 音频 /
    图片各算一个文件」统计实际成品数（修正文件夹只显示 1 个文件的问题）。已完成历史卡改为独立 `PixelPanel`：头部下方左侧只用 `t.type.caption` 显示 `N 个文件 · X MB`（没有边框、底色，比右侧按钮文字小一级），右侧只显示已下载类型的 `图片` / `音频` / `视频` 紧凑按钮，按钮组整体贴卡片右边缘（`视频`
    在最右，`图片` / `音频` 依次向左）；点击类型按钮时先按类型筛选 `playables`：视频传给默认竖屏整剧播放器 `VideoSeriesPlayer`，音频替换全局音乐会话队列并打开公共 `MusicPlayerPage`，图片传给只查看图片的 `MediaViewerPage`，点击卡片其他区域打开默认首项所属类型。
    查看器不再显示跨类型的 `视频` / `音频` / `图片` 选项：多图继续用 `PageView` 左右滑动 + 双指缩放，视频默认只播选中的这一部（同剧内切集），音频队列 / 循环 / 随机在音乐播放器内控制。进行中 / 已暂停卡保留进度、状态、片段范围与暂停 / 继续 / 取消；失败 / 取消卡保留状态提示与已有统计，不显示类型按钮。
    视频与图片同一时间只保留页面级控制器，离开页面或切后台暂停并释放；音乐由全局会话持有，切后台暂停、回前台保留位置，视频开始播放时自动暂停音乐；文件缺失提示并可重试，音乐自动连播会跳过缺失曲目并轻提示；旧记录、失败记录与 Web 不显示播放入口

解析历史与下载历史存入本地 SQLite：`<support>/chengyu.db` 的 `parse_history` / `media_history` 表（`media_history` schema v3 含 `playables`、`author`、`duration_ms`、`cover`、`cover_headers` 列），按时间倒序每页
50 条，列表底部「加载更多」；首次建库导入旧版 `parse-history.json` / `media-history.json`，旧 JSON 保留作备份但不再重复导入；数据库打开失败或 Web（无 SQLite 能力）退回原 JSON sink。任务落盘仍用 `tasks.json`。

Web 没有真实应用目录：`WebAppFiles` 把 `/app/...` 映射到 OPFS（不可用时 IndexedDB，再不行会话内存），承载设置、书签 / 回收站、JSON 草稿、主题包与资源、任务与历史。Web 媒体下载不进入任务队列，由 `BrowserDownloader` 直接 fetch 成 Blob 保存（≤64
MB）或新标签打开（大文件 / 只有开放地址 / 跨域受限），结果卡隐藏任务入口并说明降级；设置页隐藏后台并发与下载目录。

## 4. 状态管理

不引入状态管理框架。约定：

- 每个 feature 一个 `Store extends ChangeNotifier`
- 页面用 `ListenableBuilder`，跨页共享用 `InheritedNotifier`
- 异步结果规划统一为 `AsyncValue<T>`（`idle / loading / data / error`）；当前 media 页用 `ParsePhase` / store 字段表达
- 写入磁盘走 `core/storage`，统一原子写（临时文件 + rename）

### 4.1 主题与 UI 组件

主题能力由三件事共同保证：组件化、令牌化、插槽。

- `lib/ui/theme/` 定义 `ThemeTokens`（`colors` / `type` / `metrics` / `patterns` /
  `motion` / `icons` / `homeShapes`），内置主题与 `.tooltheme` 都只是它的值；主题包资源
  （字体 / 背景 / 预览图 / 图标位图）由 `ThemeResources` 承载
- `lib/ui/primitives/` 是原子组件：面板、按钮、输入、复选框、缩略图、进度条、可拖动进度条
  `PixelSlider`、可选标签 `PixelChoiceChip`、图标按钮、骨架占位、三横线菜单按钮
- `lib/ui/components/` 是组合组件：页面骨架、页头、列表行、空状态、提示卡、对话框、
  底部动作表、标签栏、顶部模块标题栏、侧边栏、首页磁贴
- `lib/ui/slots/` 定义 `AppSlot` / `AppUiSlots`；`lib/ui/ui.dart` 是功能层的唯一入口
- 组件只读 token，不读写业务数据
- `lib/features/` 的页面只组合组件；不写颜色 / 字号 / 间距 / 动效时长，不自己拼
  `Scaffold`。`test/widgets/design_system_test.dart` 会静态扫描违规
- `AppUiSlots` / `AppSlot` 提供追加式扩展点：标题栏、结果卡底部、设置页、任务页、
  空状态与侧边栏（header / body / footer）。插槽只追加，不替换核心结构；主题包是 JSON，
  不能注入代码

新增页面 / 组件的检查清单见 `theming.md` 第 7 节，主题包检查清单见 `theme-pack.md` 第「新增主题时的检查清单」节，强制规则见
`theme-rules.md`。系统层（Material / 系统栏 / 键盘 / 通知）由
`lib/ui/theme/material_theme.dart` 与 `TaskNotifier` 映射主题。

### 4.2 首页模块容器与磁贴

- 底部标签为 **首页 / 书签 / 工具 / 设置**，默认启动首页；首页内顶部为三横线菜单按钮 +
  横向可滑动模块标题栏，顺序为 **笔记 / 首页 / 解析 / 音乐 / 记账**，默认选中首页
- 点击标题或左右滑动内容区切换模块（`PageView` 子页保活，解析页状态不丢）；首页编辑态
  禁用左右滑动。解析页嵌入模块容器，不再占用底部标签，原「下载任务 / 解析历史」入口
  保留在解析内容顶部紧凑动作行
- 笔记 / 音乐 / 记账目前是 `ComingSoonPage` 占位页；模块描述与页面构造器集中在
  `lib/app/home_modules.dart` 组合根，后续实现真实页面只替换模块构造器
- 首页磁贴默认顺序 **解析 / 音乐 / 记账 / 笔记**；4×4 单位网格由 `lib/core/home/home_tile.dart`
  自动排布，支持 `1×1` 到 `4×4` 的 16 种尺寸与圆角 / 切角 / 胶囊 / 圆形四种形状；
  旧 `small` / `wide` / `tall` / `large` 分别映射为 `2×2` / `4×2` / `2×4` / `4×4`
- 编辑态：入口由设置页「首页编辑」的多选开关控制（`显示图标` / `下拉编辑` / `长按编辑`，默认仅显示图标，至少保留一项）：
  未编辑时显示图标为开启才在首页内容右上角显示透明底铅笔；下拉编辑为开启时，首页列表位于顶部并继续下拉超过
  `buttonHeight × 1.5` 阈值进入编辑（内容不足一屏也可下拉，编辑态与惯性回顶不触发）；长按编辑为开启时长按卡片进入并选中该卡片。
  进入编辑后右上角始终显示完成勾号；可拖拽排序、切换选中卡片的尺寸与形状、重置、完成；尺寸与形状选项按四列紧凑排列
  编辑态禁用模块左右滑动，离开首页或切换底部标签自动退出编辑
- 布局与编辑入口由 `HomeLayoutStore` 读写 `<support>/home-layout.json`（v1：`editMethods[]` 的 `icon` / `pull` / `longPress` 与
  `tiles[]` 的 id / size / shape），新模块自动补默认项，损坏回退默认；编辑入口缺失、未知或为空时回退为仅 `icon`，
  「重置布局」只重置磁贴不修改入口；主题通过 `ThemeTokens.homeShapes` 决定可用形状，
  已保存形状在主题不支持时显示回退到第一个可用形状但不覆盖用户偏好
- 侧边栏由三横线按钮打开，当前为空壳 + `AppSlot.drawerHeader` / `drawerBody` /
  `drawerFooter` 插槽；遮罩 / 关闭按钮 / 返回键关闭，不预放菜单项
- 系统返回由 `AppShell` 的 `PopScope` 统一分发：抽屉打开先关抽屉；视频 tab 推荐流自身按根返回处理，从推荐流打开的视频首页是带返回键的二级路由，返回（含系统返回 / 「开始刷剧」）回到推荐流并保留队列 / 位置 / 播放态；整剧页（含全屏级）系统返回一键退出页面，横屏全屏时只先退出横屏；书签页按搜索 → 批量管理 →
  上一级文件夹回退；其余情况（已在根页面）在 Android 第一次弹出「再返回一次回到桌面」轻提示，2 秒内第二次经 `SystemNavigation.moveToBackground` 把任务切到后台。浮层、对话框与设置子页由各自路由先消费返回；非 Android 平台不拦截系统返回

### 4.3 视频 tab

视频目录、剧集模型、推荐流布局、竖屏整剧三级清屏、横屏行为、可交互进度条、更多面板与红果在线源统一写在 [`video.md`](video.md) 与 [`video-online.md`](video-online.md)。这里只保留架构位置：

```text
capabilities/video_feed/     来源契约 + 注册表（sources/local/ 本地，sources/hongguo/ Android 可用）
capabilities/video_remote/   在线加密分集本机回环渐进流：Range 读取、纯 Dart CENC 解密、长片 DASH（Android）
features/video/session/      VideoCatalog / VideoFeedSession / VideoFeedController / VideoPrefsController / 收藏最近存储 / video_subtitles /
                             video_subtitle_timeline / video_font_library / video_online_subtitles / video_settings_backup
features/video/player/       video_feed_player / video_series_player / video_gesture_layer / video_hud_editor / video_extra_panels /
                             video_player_widgets（含字幕浮层） / video_player_panels（工具 / 选集 / 章节 / 字体 / 在线字幕 / 备份） /
                             video_tool_popovers（轻量工具气泡与工具内容） / video_route
features/video/pages/        视频首页 / 搜索 / 收藏与最近 / 播放器设置子页 / 解析空态
features/video_library/      本地视频库页面
```

两者共用 `VideoFeedSession` 与播放舞台，从推荐流进整剧不换控制器、不重载；推荐流与整剧的数据文件、布局、手势和播放器规则见 [`video.md`](video.md)。

## 5. 错误模型

对齐现有服务端错误约定，Dart 侧统一结构：

```dart
class MediaFailure {
  final String code;        // UNSUPPORTED_PLATFORM / DOWNLOAD_FAILED / ...
  final String message;
  final FailureAction action; // 去设置 / 配置 Cookie / 改画质 / 重新解析
  final bool retryable;
  final String? hint;
}
```

UI 只根据 `action` 渲染动作按钮，不解析文案。

## 6. 存储布局

```text
<appSupport>/              # path_provider 给出的应用目录
  chengyu.db               # 本地 SQLite（sqflite 系统 SQLite）：parse_history / media_history（v3 含头部快照与 playables），PRAGMA user_version 管理迁移
  parse-history.json       # 旧版解析历史（建库后只作备份；数据库不可用 / Web 时回退使用）
  media-history.json       # 旧版下载历史（同上）
  home-layout.json         # 首页磁贴顺序 / 尺寸 / 形状与编辑入口（v1：editMethods[] / tiles[]）
  tasks.json               # 未结束任务：计划 / 选择 / 进度 / 片段范围 / .part 检查点
  video-progress.json      # 视频续播位置（推荐流与整剧共用，`<剧 id>#<集下标>` → positionMs / durationMs）
  video-collection.json    # 视频收藏与最近播放（按剧一条：sourceId / 标题 / 位置或封面 / 集下标 / 位置 / 时间；最近上限 200）
  video-feed.json          # 视频偏好 v3：推荐源、倍速、画幅、定时关闭、静音 / 镜像 / 氛围、字幕样式扩展、滤镜 / 均衡器 / 解码器、手势、HUD 四槽、播放模式、后台播放、自定义预设、在线字幕配置（不含密钥）；兼容 v1 / v2，不存表面 / 清屏等级，旧 surface 忽略
  video-subtitles/         # 外挂字幕副本与来源元数据（<id>.json；不上传、不保存分享链接）
  video-subtitle-fonts/    # 用户导入的字幕字体文件（TTF / OTF）
  video-screenshots/       # 当前帧截图的私有副本（随后保存到公共下载目录）
  video-settings-backup.json # 最近一次导出的播放器设置备份源文件（另存公共下载目录）
  music-progress.json      # 公共音乐播放器逐曲续播位置（来源 key → positionMs / durationMs）
  music-session.json       # 公共音乐播放器会话快照（队列 / 当前索引 / 位置 / 循环 / 随机 / 倍速 / 随机前原队列）
  music.db                 # 独立音乐 SQLite：最近播放 / 在线缓存索引 / 旧 JSON 迁移标记（music_recent / online_cache / music_meta）
  music-recent.json        # 旧版最近播放 JSON（首次建库导入 music.db 后只作备份，不再写入）
  music-library.json       # 本地音乐来源模式 / 已授权文件夹 / 扫描缓存
  soda-anonymous.json      # 汽水公开推荐匿名设备参数 / 车机设备标识与轮换计数
  qq-anonymous.json        # QQ 音乐公开推荐匿名 guid 与轮换计数
  netease-anonymous.json   # 网易云音乐匿名推荐轮换计数
  media-settings.json      # 默认画质上限、文件名模板、第三方地址、下载目录、推荐来源、最近播放 / 在线缓存上限与缓存目录
  account.json             # 服务地址、邮箱、rev、同步时间（不含 Token / Cookie）
  bookmarks.json           # 书签树 { version: 1, sort, root }
  bookmarks-trash.json     # 回收站快照与删除时间
  themes.json              # 模式 / 显式主题 / 日间夜间主题绑定 / 快捷按钮开关与位置（v11；旧版主题色覆盖启动时迁移成自定义预设）
  themes/<id>.tooltheme    # 自定义主题包：一个主题一个文件（含资源）
  motion-presets.json      # 动画预设状态（v3：theme id → 预设 id 的 bindings，未绑定跟随「主题默认」）
  motion-presets/<id>.json # 自定义动画预设：一个预设一个文件（选择表快照）
  theme-color-presets.json # 主题色预设状态（v1：theme id → 预设 id 的 bindings，未绑定跟随「主题默认」）
  theme-color-presets/<id>.json # 自定义主题色预设：一个预设一个文件
  json-draft.json          # JSON 工具草稿
  downloads/.tbx-<taskId>/ # Android 回退模式下的下载产物与 .part / .part.json 检查点（旧版为 downloads/<taskId>/，启动时兼容清理）
```

下载存储走平台中立的 `DownloadStorage`（见 `capabilities.md` 第 6 节）。共享层只传相对文件夹名并调用 `prepareWorkspace` / `publish` / `cleanupTaskWork` / `cleanupOrphans` / `displayPath`，不拼接 `Download/...` 路径；
Android 实现是公共 Download 直写 + `MediaStore` 回退，iOS 计划是 App Documents（「文件」App），Web 的 `DownloadStorage` 为兼容空实现、媒体由 `BrowserDownloader` 直接保存。

Web PWA 资源放在 `web/`：`index.html` 注册 `sw.js`（应用壳预缓存 / 入口网络优先 / 静态资源 stale-while-revalidate / 清理旧缓存），`flutter_bootstrap.js` 自定义加载且不注册 Flutter 已废弃的默认 SW，`_worker.js` 负责同源 `/api/*` 与
`/api/edge-redirect`，`_headers` 让入口文件 `no-cache`；构建加 `--no-web-resources-cdn` 把 CanvasKit 放本地以支持离线。

Android 11+（以及已授予旧存储权限的 Android 10）的下载工作目录是所选下载目录里的
隐藏任务子目录 `<下载目录>/.tbx-<taskId>/`（默认 `<下载目录>` 为 `Download/chengyu/`）：
下载、合流、抽轨、同名文件夹发布都直接写公共下载目录，完成时同文件系统改名到下载目录，不再复制
字节，任务结束或取消后删除隐藏子目录；直写探测失败时自动回退到应用私有目录 +
`MediaStore` 复制。应用私有目录里旧的无前缀 `<taskId>/` 任务目录会在启动清理时删除。

凭据不进这里：平台 Cookie、第三方密钥、账号 Token 都走 `capabilities/vault`，
Android 用 AndroidKeyStore 包装 AES-GCM，iOS 计划 Keychain；明文不落盘。

## 7. 任务与下载

- `MediaTaskStore`：默认同时 2 个任务（设置页可调 1–4），新任务按提交顺序启动；ffmpeg 合流 / 抽轨在任务间串行
- 任务只下载用户选中的资源；解析在 `ParseSession` 里先完成
- 暂停 / 继续：`CancelToken.pause()` 保留 `.part`，恢复时换新的 token 并从已完成资源之后继续
- 进度按「下载资源 + 抽轨 / 合流 + 保存」步骤计，单资源下载内再按字节；合流与保存完成前不会提前到 100%；通知按 1% 节流
- 终态（成功 / 失败 / 取消）写入 `chengyu.db` 的 `media_history` 表（最新在前，按 50 条分页；v3 保存作品头部快照与可回放位置）；一个视频 / 音频 / 图片各算一个文件，文件夹任务按内部实际成品数统计；不再限制 50 条
- 下载沿用 `Downloader`：大于阈值用 Range 分块（4 路），否则单流；写 `.part` 检查点；主地址失败或迟迟无响应时错峰探测备用 CDN 地址并选用先可用的地址（主地址成功前不会访问备用地址）
- 单文件上限 512 MB（与服务端 `MAX_FILE_MB` 一致），超出直接报 `TOO_LARGE`
- 媒体下载目录保存为存储内的相对文件夹名（默认 `chengyu`），展示路径由 `DownloadStorage.displayPath` 提供；设置页仅在 `supportsFolderPicker` 为 true 时显示「选择文件夹」按钮（存 `media-settings.json` 的 `downloadFolder`）
- `prepareWorkspace(folder)` 返回工作区根目录，任务在 `<工作区>/.tbx-<taskId>/` 下载 / 合流 / 抽轨；完成后 `publish` 发布单文件、`FolderDownloadStorage.publishFolder` 把多个成品放进下载目录里的同名文件夹（Android 优先同目录改名；与已有文件重名加
  ` (1)`，同批成品重名追加 `_2`、`_3`）；`PlayableDownloadStorage.publishPlayable` / `publishPlayableFolder` 额外返回实际路径或 MediaStore `content://` URI，任务完成时写入历史供查看器回放
- 下载任务卡统一使用解析结果卡的共享头部：进行中 / 已暂停保留进度与暂停 / 继续 / 取消；已完成卡底部左侧用较小的说明文字显示实际文件数与体积，右侧只显示已下载类型的 `图片` / `音频` / `视频` 按钮并贴卡片右边缘（视频点击打开默认竖屏整剧播放器 `VideoSeriesPlayer`，音频替换全局音乐队列并打开
  `MusicPlayerPage`，图片打开仅图片的 `MediaViewerPage`；同类型多条可切换，图片左右滑动）；失败 / 取消卡显示状态与已有统计、不显示类型按钮；旧记录用占位封面兜底，Web 无播放入口；文件被移动或删除时提示“文件已不存在或无法打开”并可重试
- 每个任务记录提交时的下载文件夹，修改设置只影响之后的新任务；暂停 / 恢复沿用原文件夹和隐藏任务子目录
- Android 平台探测不允许直写或改名失败时，回退为应用私有目录下载 + `chengyu/files` 写 `MediaStore.Downloads` 复制，再删除副本；iOS 假实现测试（`test/support/fake_ios_files.dart`）保证共享层不依赖 Android 的公共 Download、`.tbx-`
  路径前缀或文件夹选择器
- 保存失败时保留工作目录副本，并在任务里记一条可见的警告；不会把成功的下载判成失败
- 取消任务会删除整个 `<工作目录>/<taskId>/`（`.part` / `.parts` / `.tmp` / 抽轨产物）；已经成功改名到系统「下载」的完整文件保留，不删用户可见成果
- 暂停不删除任务目录，下次继续从 `.part` / `.tmp` 断点恢复；取消暂停任务同样立即清理目录
- 多图结果在图块上按显示尺寸解码（`cacheWidth`），图片不会占满 image cache；任务进度也不再触发解析页整页重建
- 抽轨 / 合流通过 `nativeLibraryDir/libffmpeg.so` 执行；B 站 DASH 的视频流必须带音轨：音频下载项已勾选时用所选音频格式合流并另存一份独立音频文件，未勾选时仍按音频格式选择器当前音轨（旧任务取最高码率音轨）临时合入视频但不另存；合流失败时保留独立流并记警告。抽轨音频跟随所选视频档位，
  视频未勾选时按视频画质选择器当前档位（缺失时退回最高档）临时下载并只保存音频；恢复任务时若源视频已保存而抽轨未完成，会临时重取源视频补抽音频
- 只下载其中一段：`MediaTask.clip` 随任务持久化，仅视频 / 音频项走 `ClipRangeProxy` + `MediaMerger.trim`，图片 / 封面不受影响；`trim` 对回环 HTTP 输入传 `-recv_buffer_size 65536` 以触发 Range 跳转，失败回退完整下载后裁剪并记警告；片段输出先写到隐藏
  `.trim-*` 临时名，完成后作为任务临时成品参与合流 / 抽轨 / 保存
- ffmpeg 构建保留默认组件（编解码 / 滤镜 / 解析器 / 容器）与回环 HTTP 网络协议（不启用 TLS / 外部地址），`FfmpegChannel` 只放行匹配本地 Range 代理格式的 URL；采集层关闭
- 通知：`chengyu/notify` → Android `DownloadService` 前台服务；进度按 2% 节流，完成 / 暂停 / 失败都有通知；单色小图标，颜色取主题强调色
- 任务落盘：`tasks.json` 只保存进行中 / 暂停任务；启动时把进行中的任务转成暂停，清理不属于任何任务的临时目录

## 8. 书签 / JSON / 主题 / 账号

- 书签纯函数在 `lib/core/bookmarks/`：树模型、Netscape HTML 导入导出、搜索、排序与显式顺序、合并去重
- `BookmarkStore` 负责落盘、回收站与批量操作；页面只读 `orderedChildren`，拖拽排序写回当前排序模式
- 书签导入：`bookmark_import.dart` 逐个汇总多文件 / 分享 HTML（跨文件继续去重，单个失败不影响其他文件）；`AppShell` 在书签数据加载后与 App 回到前台时消费 `SharedFileSource` 的待处理分享，切到书签页并显示结果
- JSON 纯函数在 `lib/core/json/`：自己的扫描器给出行列号，格式化 / 压缩 / 深度排序；草稿由页面防抖写入本机
- 主题：`ThemePalette`（色板 + 尺寸 / 圆角 / 动效 / 图标映射 + `mode` 日夜分类）→
  `buildTokens`；页面与组件仍只读 `ThemeTokens`；主题包资源在 `ThemeResources`，
  插槽在 `AppUiSlots`
- 系统层：`buildMaterialTheme` 映射 Material 明暗与 ColorScheme，`systemUiOverlayStyleFor`
  映射状态栏 / 导航栏，键盘明暗取 `ThemeKind`；强制规则见 `theme-rules.md`
- `ThemeController`：默认模式（跟随系统 / 日间 / 夜间）解析默认日 / 夜主题；显式选择
  可覆盖；内置 4 套（浅色 / 深色 / 像素深 / 像素浅）；主题默认取自主题包本身且只读，
  管理暖霞 / 青岚 / 暮紫三套组合内置 / 自定义主题色预设与每主题绑定
- `MotionPresetStore`：内置「主题默认」与两个通用预设「轻简」「灵动」，自定义预设
  按一个预设一个文件存 `<support>/motion-presets/<id>.json`（事件 / 位置 → 目录成品
  选择表快照），状态文件 v3 只存按主题的 bindings；统一模型为 Trigger → Target/Scope →
  Program → Binding → Driver → Renderer（`lib/ui/motion/model/`）；App 内置动画目录
  `builtinMotionPrograms` 与每个全局事件的语义白名单 `motionGlobalWhitelists`，特殊
  位置继承所属事件白名单，用户只能选择白名单成品；`MotionPreset` 保存选择表，经
  `motionProfileFromSelections` 生成目录程序 + 绑定；主题 `motionProfile` 保留高级
  `{ programs, bindings }` 写法（可直接引用目录成品 id 或自定义程序），只在「主题默认」
  生效；`MotionScope` 注入当前预设与减少动画，`effectiveMotionProfile` 在预设选择表
  方案或 `builtinMotionProfile.merge(theme.motionProfile)` 上按
  `instance > anchor > role > surface > global` 解析绑定（同作用域精确 match 优先，
  `replace` 覆盖 / 主题可用 `add` 下层在前叠层，`none` 静音），缺失回落内置默认；
  `MotionScreenTapLayer` 挂在 `MaterialApp.builder` 的 `MotionScope` 下监听未消费的
  全局 `tap`（默认烟花），`MotionTapFeedback` / `MotionTapScope` 播放局部作用域 `tap`
  程序并消费该次指针；关闭 / 减少动画优先级最高，详见 `motion.md`
- **交互语义归属 `lib/ui/`**：屏幕交互的动画由共享组件 / 标准入口统一触发，页面只组合
  组件：路由 `pixelRoute`、对话框 / 动作表 / 自定义底部面板 / 浮层 / 轻提示
  `showPixelDialog` / `showPixelActionSheet` / `showPixelSheet` / `showPixelPopover` /
  `showPixelToast`、按压 `PixelButton` / `PixelPressable` 等、选择 `PixelSegmented` /
  `PixelChoiceChip` / `PixelCheckbox` 等、图片 `PixelImage` / `PixelImageReveal`、
  进度 `PixelProgressBar`、结果 `PixelMessageCard`、自定义 `OverlayPortal` 浮层
  `MotionSurfaceTransition`。`features/` 与 `app/` 不直接调用 Flutter 原始
  `showDialog` / `showModalBottomSheet` / `showMenu` / `MaterialPageRoute` /
  `PageRouteBuilder` / `SnackBar`，由 `test/widgets/motion_integration_test.dart` 扫描守卫；
  新增交互先按 `motion.md` 事件接入契约映射；手感层可选 M3 spring token（`SpringSimulation`）
  与 `PixelSheetDragSurface`；页面路由 `pixelRoute` 与根页面经 `pageTransitionsTheme`
  使用 Shared Axis 横向推进 / 退回（旧页 `secondaryAnimation` 反向错位且保持不透明），横向共享轴
  由 `ResolvedMotion.sharedAxisDx` 判定；列表封面与详情页封面用 `PixelSharedThumb`（同一
  tag 的 Hero 飞行，关闭图片 `asset.reveal` 避免飞行重挂闪烁，统一两端 `cacheWidth` /
  provider 并保留已有封面 URL，减少动画 / 空封面退化为普通缩略图）；二级页迷你条由
  `PixelRouteChromeScope` 外壳渲染在路由内，全屏舞台路由跳过；首屏列表用 `PixelListReveal`
  按 `item.add` 错峰、删除用 `PixelMotionExit` 收拢空位，拖拽排序（书签 / 音乐队列）用
  `buildMotionReorderLift` + `MotionReplay(reorder.settle)`；空状态动效统一走
  `empty.reveal` 事件与可选 `MotionTarget`，`PixelEmptyState` 解析后渲染受控
  `MotionVisualKind` 视觉成品（`PixelMotionVisual`，主题色映射、减少动画静态首帧、失败回退）
  或交给 `MotionReplay` 播放通用入场，见 `docs/motion.md`
- `.tooltheme` 是 zip，只允许 `theme.json`（即 `ThemePalette.toJson()`）与受控资源；
  自定义主题在 `<support>/themes/` 按「一个主题一个 `.tooltheme` 文件」保存，导入文件即
  生成/覆盖一个主题；应用状态仍写 `themes.json`（v11，含日间 / 夜间主题绑定与快捷按钮位置，无内嵌 custom 与 overrides）
- 账号：`AccountStore` 管理登录态与 rev；Token 进保险库；书签整份文档同步，Cookie 同步只对 App 开放
- 同步请求走 `capabilities/sync` 的 `SyncApi`：Android / iOS 用 `HttpClient` + Bearer + 保险库 Token；Web 用 `CookieSyncApi` 调同源接口 + `credentials: include`，会话在 HttpOnly Cookie，`restoreSession`
  在启动时确认登录态，不把 Token 存进浏览器

## 9. 数据契约

- `packages/contract` 的 JSON Schema 仍是唯一事实来源
- Dart 侧手写模型 + 一个校验函数（由 schema 派生的固定样本做单测），不引入代码生成
- `MediaPlan` 字段变化时，服务端、schema、TypeScript 类型、Dart 模型与接口文档一起改
- 文件名（`assets[].fileName` / `coverFileName` / `archiveBase`）由服务端生成；Dart 侧只兜底服务端早期版本缺失 `coverFileName` 的情况
