# 汽水音乐

返回 [`../README.md`](../README.md)；登录与账号库公共约定见 [`../accounts.md`](../accounts.md)。

## 内置汽水公开推荐

来源 id 为 `soda`，显示「汽水音乐」，不需要服务地址或 Token。默认先请求车机开放平台官方推荐流（匿名公开 `client_token`；登录后附加 `common_params.user_id`），失败时回退公开发现页电台 / 推荐歌单 / 热歌榜；全程不使用 Cookie 或 `x-helios` / `x-medusa` 签名头，也不请求
App 端整曲接口：

- 车机官方推荐流：`GET https://open.qishui.com/api/luna/v1/platform/client/token/get/` 获取公开 `client_token`（当前推荐源实例缓存；推荐接口返回 `err_no=28001008` 时刷新并重试一次）；
  `POST https://open.douyin.com/api/luna/v1/platform/feed/song-tab/`（`LunaOpenSDK/1.0.10`，车机公共参数含 19 位 `device_id` / `vehicle_id`、`access-token: client_token`，请求体 `played_media=[]`
  / `count=20` / `feed_preference`；登录后 `common_params.user_id`）解析 `data.items[].entity.media.track_entity` 的 `base_info` / `related_info` / `display_info`；本轮只读默认推荐流，不做熟悉 / 新鲜 /
  场景选择器，也不混入账号歌单或喜欢；
- 发现页（兜底）：`POST https://beta-luna.douyin.com/luna/discover`（App 公开匿名 UA `Luna/19.1.0 Android`，请求体 `first_request=true`）解析 `blocks[].inner_block[].resources[]` 里的 `discover_radio`
  电台与 `discover_playlist` 推荐歌单；
- 电台歌曲流（兜底）：`POST https://beta-luna.douyin.com/luna/feed/radio/tracks`（`radio_id` + `count` + `cursor`）拉取推荐歌曲 Feed，与发现页歌单歌曲按 2:1 去重混合；
- 推荐歌单（兜底）：`POST https://beta-luna.douyin.com/luna/playlist/detail`（`playlist_id` + `count=100`）取歌单歌曲；App 歌单接口失败时回退公开 PC `GET https://api.qishui.com/luna/pc/playlist/detail`；
- 轮换与匿名身份：本机 `<support>/soda-anonymous.json` 首次生成并持久化随机 `device_id` / `iid` / `fp`、19 位车机设备标识 `carDeviceId` 与轮换计数，后续复用；登录与车机推荐流共用同一 `carDeviceId`；每次重新加载推荐池递增计数用于车机请求计数与兜底电台 / 歌单轮换，
  实现「换一批推荐」；PC 接口复用同一份稳定设备参数；
- 兜底：车机推荐流失败时回退公开发现页（App 发现页失败再回退公开 PC `POST /luna/pc/discover/mix`，`block_type=discover_playlist_mix`，`sub_channel_id=0` 取歌单）；电台与歌单全部失败时回退公开热歌榜
  `GET https://api.qishui.com/luna/pc/charts/7036274230471712007`；
- 缓存：服务端无部署，客户端内存缓存候选池 10 分钟；同一批内分页与「换一批」由 `MusicFeedPool` 的本地轮转游标完成；
- 推荐列表：只返回标题 / 作者 / 专辑 / 封面 / 时长 / 来源，不预取播放地址；`excludeIds` 与 `recentTrackIds` 会过滤掉已拿过和正在播放的歌；
- 播放地址解析：保持匿名公开接口，优先 `GET https://beta-luna.douyin.com/luna/h5/seo_track`，失败时回退公开 Web `GET https://api.qishui.com/luna/pc/track_v2`（`device_platform=web`），再请求返回的 `url_player_info`
  获取 `PlayInfoList`，选择无需 `PlayAuth` 的最佳候选；不携带 Cookie 或登录凭据、不调用 App 整曲接口、不移植解密；直链带未解 `n` 或 `signatureCipher` 的 `s` 时先经「YouTube 签名服务」（`POST /api/youtube/nsig`）换成可播放地址，服务端只做纯计算、不接收
  Cookie、不转发媒体字节；音频由 `just_audio` 播放本机 `127.0.0.1` 回环网关转发的 CDN 流（按系统代理 / VPN 与完整请求头流式透传、不落盘、不下载），音频字节不经过远端服务器；
- 歌词：复用同一匿名 `seo_track` 响应里的 `lyric.content`（KRC 逐字格式，兼容 `seo_track.lyric` 与普通 LRC 行），`soda_lyrics.dart` 解析为行级时间轴（起始时间 / 时长 / 去掉 `<...>` 逐字标签后的正文）；同一音源实例内缓存 `seo_track` 结果，
  让播放解析与歌词读取共享一次请求；没有正文返回 null，不携带 Cookie / 登录 / 签名，不请求新域名；第一版不做逐字动画、翻译、导出或第三方歌词源；
- 试听标记：公开接口只返回会员歌曲的试听片段时，`resolvePlayback` 返回 `preview: true`，歌名旁标签仅显示「试听」（不再拼接来源名），普通在线曲目歌名右侧不显示来源标签，信息弹窗也标记「试听」；
- 拒绝解密：候选流带非空 `PlayAuth` 时直接返回错误「该歌曲需要会员，暂不支持播放完整版本」，不做任何解密；若候选列表同时有需要解密的流和无需解密的公开流，只选择无需解密的流；
- 失败降级：车机推荐流失败时回退发现页；电台、歌单或热歌其中一条失败时使用仍可用的内容；全部失败时返回「汽水音乐暂时不可用，请稍后重试」并可继续重试，不会伪造歌曲。

限制：这些是平台公开接口，不是官方授权 API；平台改版、限流或网络环境变化时可能失效。VIP 歌曲只能播放公开试听片段，不提供完整版本；自动刷新只覆盖免费歌曲或平台公开允许的试听流。

## 汽水音乐官方账号库（可选）

扫码登录后，音乐首页在现有「我的 / 收藏」右侧新增「汽水音乐」tab（后续「QQ 音乐」「网易云音乐」「B 站」为第四 / 第五 / 第六个 tab），专门展示与管理官方账号的收藏和歌单；不改动现有「我的 / 收藏」内容。界面统一显示「汽水音乐」，不再区分车机版（账号数据全平台通用同步，仅登录与账号接口调用来自车机开放平台）。
未登录时显示登录空态与「登录汽水音乐」按钮（打开通用扫码弹窗）；登录后顶部为「收藏 / 歌单」二级切换（`PixelSegmented`）与刷新按钮；车机协议没有新建歌单接口，汽水 tab 不显示 `+`（其他 tab 仍新建本地歌单），官方新建歌单需在汽水音乐 App 创建后刷新。

- 能力层 `capabilities/music_feed/sources/soda/soda_car_account.dart`：`SodaCarAccountApi` 使用与登录相同的 ticket-guard 签名头与 `common_params.user_id` 请求
  `https://open.douyin.com/api/luna/v1/platform/` 下的车机开放平台账号接口：`me/playlist/`（我的歌单，含系统「我喜欢的音乐」`base_info.type == 1`、用户自建歌单 `type` 为 `2 / 3 / 11` 与只读系统歌单，如 `type == 4` 的「抖音收藏的音乐」；
  未知类型按只读处理）、`me/collection/mixed/`（收藏的歌单，只读）、`playlist/detail/`（歌单曲目分页使用公开 `client_token` 读取，先请求 `open.qishui.com/api/luna/v1/platform/client/token/get/` 并在实例内缓存，携带车机公共参数与
  `common_params.user_id`；喜欢歌单 `type: 1` 且首屏 `cursor` 为空字符串、普通歌单首屏 `cursor` 为 `'0'`，始终发送 `owner_id`；令牌过期错误码 `28001008` 等刷新一次并重试一次，仍失败映射为「汽水音乐暂时不可用」，不会误报登录失效或触发重新扫码）、
  `media/collect/` 与 `media/cancel/collect/`（收藏 / 取消收藏单曲）、`playlist/append/` 与 `playlist/delete/`（只用于 `base_info.type` 为 `2 / 3 / 11` 的用户自建歌单）；写操作允许平台成功时不返回 `data`。车机协议没有新建歌单端点，不调用
  `playlist/create/`。账号 ticket-guard 接口登录失效错误码 `28001003 / 28001007 / 28001008 / 10007 / 28003048` 映射 `AUTH_EXPIRED`，`28035006` 映射 `UNSUPPORTED`；读取遇到 `AUTH_EXPIRED` 时强制刷新资料换票并重试一次，
  写操作（收藏 / 加歌单 / 移出歌单）不自动换票重放；公开 `client_token` 接口的鉴权失败只刷新客户端令牌，不会让账号退出或提示重新扫码。
- 曲目解析：`parseSodaCarTrack` 兼容推荐流 `entity.media.track_entity`、歌单详情 `media_entities` 与 App `track_wrapper.track` 结构，解析 `base_info` / `related_info` / `display_info` 与封面，并读取
  `media_state.is_collected` 作为初始收藏状态（`SodaTrack.collected` → `MusicFeedItem.collected` → `RemoteMusicInfo.collected`）。
- 控制器 `features/music/session/soda_account_library_controller.dart`：`SodaAccountLibraryController` 只在会话内存缓存歌单、喜欢歌曲与歌单曲目分页，不写入 `music-taste.json`；登录状态变化时自动加载或清空缓存；支持刷新、加载更多、重试、
  收藏乐观更新失败回滚与自建歌单移除歌曲；区分可编辑自建歌单与只读系统歌单，写操作登录失效不自动换票重放。收藏列表会合并本次会话已成功收藏的歌曲，避免服务端列表延迟导致暂时看不到；加载 / 刷新请求去重，`ensureLoaded()` 等待进行中的刷新；加载失败后停留在错误态由用户点按重试，不在界面重建时自动重试。歌单歌曲数兼容
  `track_count / track_cnt / count_tracks / media_count` 等列表嵌套字段，缺失时保持未知而不当成 0；列表缺少计数或返回 0 时通过 `playlist/detail/` 首屏 / 实际曲目数补齐并保留已验证计数，刷新不归零；详情加载回写计数与元数据，加歌 / 移出 / 收藏只在计数已知且确有变化时调整，
  计数未知时写成功后向详情校正，重复加歌不重复计数。`SodaAccountLibraryScope` 在 `main.dart` 包裹全应用，`AppShell` 创建并注入音乐首页、全屏播放页、更多面板与二级歌单页。
- 音乐首页 tab 内容：`widgets/soda_account_tab.dart` 的「收藏」列出官方「我喜欢的音乐」曲目（点击以当前列表为队列播放、下一首播放、取消收藏、加载更多、重试）；「歌单」列出「我喜欢的音乐」入口、「我创建的歌单」（为空时提示在汽水音乐 App 创建后刷新）、只读「系统歌单」（如「抖音收藏的音乐」）与只读「收藏的歌单」。
  点击歌单进入 `pages/soda_playlist_page.dart`（`SodaPlaylistPage`）查看 / 播放 / 加载更多；自建歌单可移除歌曲，喜欢歌单可取消收藏，系统歌单与收藏的歌单只读。两个页面都只在进入 / 切换二级 tab 时触发一次加载，失败后显示错误与手动重试按钮，不自动循环重试。
- 播放页同步：`widgets/soda_account_dialogs.dart` 提供未登录时先弹扫码登录的 `ensureSodaAccountLogin` / `runWithSodaAccount`。仿汽水播放页对汽水推荐曲目（`remote.sourceId == 'soda'`）点收藏 / 喜欢时同步官方收藏（未登录先扫码，
  成功后更新红心并提示，失败回滚并提示），初始红心取推荐流 `media_state.is_collected`；本地曲目仍走本地口味收藏，其他远程曲目保持占位。仿汽水「更多 → 加歌单」对汽水推荐曲目打开官方歌单面板，只列出「我喜欢的音乐」（走收藏接口）与自建歌单；系统歌单与收藏的歌单不能加入歌曲，也不提供新建歌单。
- 普通播放器播放官方收藏 / 歌单曲目时，`MusicRecommendationController.resolveLibraryPlayback` 用独立音源实例走匿名公开播放解析，不写本地进度 / 会话快照 / 下载历史（会记录最近播放并按规则缓存在线音频）；`AppShell` 将其设为普通会话的 `refreshRemoteTrack`。
- 限制：账号接口与车机推荐流同属未公开文档接口，平台改版需同步解析与固定样本测试；车机协议不支持新建歌单，官方新建歌单需在汽水音乐 App 创建后刷新；系统歌单只读，不能加入或移除歌曲。
