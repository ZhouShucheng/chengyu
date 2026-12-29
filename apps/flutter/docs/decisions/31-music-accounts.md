# ADR · 平台登录、音乐账号库与收藏 / 歌单同步

返回 [`../decisions.md`](../decisions.md) 索引。

## ADR-0084 公共平台登录能力与汽水音乐车机 OAuth 扫码登录

**背景**：汽水音乐需要可选登录态与官方推荐流，但旧的网页通行证二维码通道（`ucenter_web/app/sdk-next` / `light/invoke/scan_login`）已失效，手动导入 Cookie 又要求用户从 PC 客户端提取、普通手机用户不可用。抖音开放平台车机 OAuth 可下发抖音 App 可直接识别的
`aweme://authorizedy?...` 深链二维码，确认后换取 access_code、P-256 ticket-guard 证书与 ticket，并用同一车机协议读取官方 `feed/song-tab` 推荐流。扫码、轮询、账号管理与凭据存储应作为公共组件，不绑死在推荐源或播放器上。

**决定**：

- **公共登录能力层**：新增 `lib/capabilities/platform_login/`：`platform_login_types.dart` 定义 `PlatformLoginProvider`（二维码创建 / 状态轮询 / 资料读取 / 凭据格式校验）、`PlatformQrLogin`、`PlatformQrStatus`、
  `PlatformAccountProfile`、`PlatformLoginResult` 与二维码图片 data URL 解码；`platform_login_registry.dart` 登记平台提供方；`providers/soda/soda_login_provider.dart` 实现汽水音乐抖音开放平台车机
  OAuth：`GET /oauth/get_qrcode/` → `GET /oauth/check_qrcode/` → `GET /api/luna/v1/platform/access/code/get/` → `POST /passport/open/get_access_ticket/` →
  `POST /api/luna/v1/platform/me/info/`；`soda_car_crypto.dart` 用纯 Dart BigInt 实现 P-256 密钥生成、PKCS#10 CSR、ECDSA SHA-256 DER 签名与 ticket-guard 请求头，不新增依赖。`MusicFeedHttpResponse` 增加通用
  `headers`，IO 网络层收集响应头供换票读取 `bd-ticket-guard-server-data`。
- **公共界面与控制器**：新增 `lib/features/platform_login/`：`PlatformLoginController` 按提供方管理账号，把车机登录凭据 JSON（`ticket` / `guardKey` / `guardCert` / `guardTsSign` / `accessCode` / `openId` /
  `userId` / `deviceId` / `expiresAt`）与账号资料存入 `CredentialVault` 的 `platform_login:<平台 id>` 键（当前 `platform_login:soda`），不写 `media-settings.json` 并从平台解析 Cookie 映射排除；初始化时清理旧版不兼容凭据，
  刷新资料遇到失效时自动退出；`qr_login_dialog.dart` 为通用扫码弹窗：直接显示服务端下发 PNG、约 5 分钟有效期倒计时、每 2 秒只查询状态、后台暂停 / 回前台立即查询、过期显示「二维码已过期」与手动刷新按钮且不自动刷新、关闭停止轮询并清理临时状态；`platform_login_page.dart` 为「平台登录管理」子页，
  显示昵称 / 账号 ID / 会员标记，可扫码登录、刷新资料、确认退出。
- **入口**：设置 tab 新增「平台登录管理」；仿汽水「推荐源」选择面板在汽水音乐下方增加账号状态行（未登录点击登录 / 已登录点击管理）；在线推荐设置页选中汽水音乐时显示「汽水音乐账号（可选）」区块（扫码登录 / 账号管理 / 退出登录）；`AppShell` 创建并注入同一个控制器，仿汽水「更多」面板 5 个圆形按钮保持不变。
- **推荐源接入**：`SodaIdentityStore` 持久化稳定 19 位 `carDeviceId` 供登录与车机推荐流共用；新增 `soda_car_protocol.dart` / `soda_car_api.dart`，默认先请求 `client/token/get/` 获取公开 `client_token`，再调用
  `feed/song-tab/`（`err_no=28001008` 时刷新 token 重试一次；登录后只在 `common_params.user_id` 附带账号标识）；解析 `track_entity` 为现有 `SodaTrack` / `MusicFeedItem`；车机推荐流失败时回退现有发现页电台 / 推荐歌单 / 热歌榜，
  `MusicFeedPool` 继续负责分页与换一批。本轮不做熟悉 / 新鲜 / 场景选择器，也不混入账号歌单 / 喜欢。
- **播放解析保持匿名**：`resolvePlayback` 继续走公开 H5 SEO / Web `track_v2`，不携带 Cookie 或登录凭据、不调用 App 整曲接口、不移植解密；会员歌曲仅返回公开试听片段并标记 `preview`，带 `PlayAuth` 的候选直接拒绝。旧的网页扫码与手动导入入口、代码及无用 Cookie
  规范化代码全部移除。
- **测试与文档**：新增 `soda_car_crypto_test.dart`、重写 `test/media/platform_login_test.dart` 与 `test/widgets/platform_login_test.dart`，扩展 `soda_source_test.dart` 覆盖车机推荐流、登录后 `user_id`、token
  刷新重试、失败回退与播放匿名；`flutter analyze` 0 issue、`flutter test` 共 757 个全部通过；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.78+79`。

**后果**：汽水登录重新使用可用的官方车机 OAuth 扫码，二维码可由抖音 App 直接确认并截图使用；车机登录凭据只在本机保险库，推荐流默认使用官方推荐流并在失败时自动回退匿名发现页（取代 ADR-0083 中以发现页电台 / 推荐歌单为默认来源的行为，发现页改为兜底）；播放解析保持匿名，后续 QQ 音乐 / 网易云可复用公共平台登录组件。
---

## ADR-0085 平台登录管理按全部 / 解析 / 音乐分类并迁入平台 Cookie

**背景**：平台登录管理页此前只显示扫码登录账号；平台 Cookie 留在「设置 → 解析」页，与账号凭据分散在两处。同时登录卡里的「汽水音乐」容易和推荐源名称混淆，需要标明车机版 OAuth；已登录卡片的「刷新资料」与「退出登录」在窄宽度下可能换行，需要固定在同一行。

**决定**：

- **分类模型**：`PlatformLoginProvider` 增加 `PlatformLoginCategory`（`parse` / `music`）；汽水 provider 的分类为 `music`，显示名改为「汽水音乐·车机版」。推荐源名称仍保留「汽水音乐」，与登录平台名区分；扫码弹窗、退出确认、
  在线推荐设置页账号区块和推荐源面板账号行使用车机版名称。
- **顶部 Tab**：`PlatformLoginPage` 顶部复用 `PixelTopTabs` 提供「全部 / 解析 / 音乐」三个 Tab（默认「全部」）；「全部」显示全部登录账号卡与解析平台 Cookie 卡（登录账号在前），「解析」只显示解析类登录账号与平台 Cookie 卡，「音乐」只显示音乐类登录账号卡；切换 Tab 清空页内操作提示；
  无内容时显示「暂无可登录平台」。
- **平台 Cookie 迁入**：新增 `features/platform_login/platform_cookie_panel.dart`，按抖音 / 快手 / B 站三张卡展示已配置 / 未配置、密文输入、保存 / 清除与用途帮助；从 `MediaSettingsPanel` 移除平台 Cookie 输入区，解析页只保留默认画质、
  文件名模板与第三方解析兜底。Cookie 继续通过 `MediaSettingsStore.saveCookie` / `removeCookie` 使用原保险库键保存，同步与备份、旧数据均不受影响；安全存储不可用时分别提示平台 Cookie 或第三方兜底不可用。
- **入口传参**：`PlatformLoginPage` 增加必填 `MediaSettingsStore settings`；设置页、在线推荐设置页与推荐源面板打开管理页时都传入同一 store，保证任意入口看到相同的三个 Tab 与 Cookie 数据。
- **卡片按钮**：已登录账号的「刷新资料」与「退出登录」改为 `Row` + 两个等宽 `Expanded` 按钮，固定同一行不换行；忙碌时一起禁用；未登录仍显示「扫码登录」。
- **测试与文档**：新增 / 扩展 `test/widgets/platform_login_test.dart`（Tab 过滤、按钮同一行、Cookie 保存 / 覆盖 / 清除、安全存储不可用提示）、更新 `media_settings_copy_test.dart` / `settings_page_test.dart`；新增平台登录管理「全部 /
  解析」两张 golden；`flutter test` 共 761 个全部通过；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.79+80`。

**后果**：设置里的账号与平台凭据集中到「平台登录管理」，按解析 / 音乐分类浏览；平台 Cookie 存储与同步链路不变，汽水音乐登录以「汽水音乐·车机版」与推荐源区分，已登录操作按钮在窄屏也保持一行。
---

## ADR-0090 汽水音乐·车机版官方账号库接入音乐首页与播放页收藏 / 歌单同步

**背景**：车机 OAuth 登录此前只用于车机推荐流 `common_params.user_id`。用户希望登录后在音乐首页查看和管理官方账号的「我喜欢的音乐」与歌单，并让仿汽水播放页的收藏、更多面板的「加歌单」真正同步到官方账号；明确要求不改现有「我的 / 收藏」内容，而是在「收藏」右侧新增第三个 tab「汽水音乐·车机版」；
未登录时先提示并打开扫码登录，收藏与歌单数据以官方接口为准，不把本地歌单伪装成官方同步。

**决定**：

- **共享凭据与强制换票**：把 `SodaCarCredential` 从登录 provider 抽到 `soda_car_credential.dart`，`PlatformLoginProvider.fetchProfile` 与 `PlatformLoginController.refreshProfile` 增加 `forceRefresh`；
  账号接口遇到登录失效错误码（`28001003 / 28001007 / 28001008 / 10007 / 28003048`）时强制刷新资料换票并重试一次，仍失败提示重新扫码。
- **官方账号接口**：新增 `capabilities/music_feed/sources/soda/soda_car_account.dart` 的 `SodaCarAccountApi`，复用 ticket-guard 签名头与 `common_params.user_id` 调用
  `me/playlist/`（含系统「我喜欢的音乐」`type == 1`）、`me/collection/mixed/`（只读收藏歌单）、`playlist/detail/`（喜欢歌单 `type: 1`）、`media/collect/`、`media/cancel/collect/`、`playlist/append/`、
  `playlist/delete/` 与 `playlist/create/`；`28035006` 映射 `UNSUPPORTED`。`playlist/create` 按 `{name}` 发送并兼容解析 `playlist` / `playlist_info` / `playlist_id`，字段与权限尚未用真实账号验证，失败时抛错提示，不伪装成功。

- **曲目与收藏状态解析**：`soda_models.dart` 抽出 `parseSodaCarTrack` 兼容推荐流、歌单详情与 App 曲目结构，读取 `media_state.is_collected` 为 `SodaTrack.collected`，经 `MusicFeedItem.collected` →
  `RemoteMusicInfo.collected` 作为播放页红心初始状态；`soda_car_api.dart` 复用同一解析器。
- **会话内存账号库**：新增 `features/music/session/soda_account_library_controller.dart` 的 `SodaAccountLibraryController`：只在内存缓存歌单、喜欢歌曲与歌单曲目分页，不写 `music-taste.json`；登录后自动加载、退出登录立即清空；收藏采用乐观更新，
  失败回滚并抛出可读错误；加歌单 / 移出 / 新建歌单直接调用官方接口并更新数量与缓存；`SodaAccountLibraryScope` 在 `main.dart` 的 `MaterialApp.builder` 包裹全应用，`AppShell` 创建并注入。
- **音乐首页第三个 tab**：`pages/music_home_page.dart` 的标签行改为可横向滚动，在「我的 / 收藏」右侧新增「汽水音乐·车机版」tab；不改现有「我的 / 收藏」。未登录显示登录空态与扫码登录按钮；登录后 `widgets/soda_account_tab.dart` 提供「收藏 /
  歌单」`PixelSegmented` 二级切换与刷新按钮，右上 `+` 在该 tab 新建官方歌单（其他 tab 仍新建本地歌单）。收藏列出官方「我喜欢的音乐」曲目（播放、下一首播放、取消收藏、加载更多、重试）；歌单列出「我喜欢的音乐」入口、「我创建的歌单」与只读「收藏的歌单」；点击进入 `pages/soda_playlist_page.dart`
  查看 / 播放 / 加载更多 / 移除自建歌单歌曲 / 喜欢歌单取消收藏。
- **播放页同步**：`widgets/soda_account_dialogs.dart` 统一未登录提示与扫码登录。仿汽水播放页收藏按钮对汽水远程曲目调用官方收藏 / 取消收藏（未登录先扫码，初始状态取 `collected`，失败回滚并提示），本地曲目仍走本地口味收藏；「更多 → 加歌单」对汽水远程曲目打开官方歌单面板，
  可选择已有自建歌单或「新建歌单」后加入，本地曲目仍走本地歌单。经典模式与自定义远程曲目行为不变。
- **匿名播放**：`MusicRecommendationController.resolveLibraryPlayback` 用独立音源实例为普通播放器里的汽水账号收藏 / 歌单曲目解析匿名播放地址，`AppShell` 将其设为普通会话的 `refreshRemoteTrack`；不写本地进度 / 最近播放 / 会话快照 / 下载历史。
- **测试与文档**：新增 `test/fixtures/music_feed/soda/car_account_*.json` 固定样本与 `soda_account_api_test`（6）、`soda_account_library_test`（4）、`soda_account_test`（5）；`soda_source_test` 校验推荐流
  `collected` 透传；重出受影响的 `music_home.png` / `music_home_light.png` / `music_home_dark.png` 与 `tools.png`（实际渲染底部音乐 tab）golden；`flutter test` 共 794 个全部通过、golden 55 张；同步更新推荐流 / 架构 / 能力
  / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.84+85`。

**后果**：登录车机账号后可在音乐首页第三个 tab 直接查看与管理官方收藏和歌单，播放汽水推荐曲目时的收藏与加歌单同步到官方账号，未登录先引导扫码；本地「我的 / 收藏」与本地口味数据保持独立，退出登录清空官方账号缓存；播放解析仍保持匿名。`playlist/create` 等写接口字段仍需真实登录账号回归验证，
若平台不支持会在界面明确提示失败而不伪造成功。
---

## ADR-0091 修复汽水账号库收藏加载闪烁与收藏不同步

**背景**：车机账号库在真机使用中出现两个问题：在汽水推荐源收藏歌曲后进入音乐首页「汽水音乐·车机版」的收藏页，一直停在「正在加载收藏歌曲…」且页面持续闪烁，看不到刚收藏的歌曲。排查发现多个原因叠加：`SodaAccountTab.build()` 每次重建都注册 post-frame 自动加载，收藏加载失败后
`ensureFavoritesLoaded()` 自动再次 `loadFavorites(refresh: true)`，形成 error → 重建 → 再请求的无限重试循环（`SodaPlaylistPage` 同样存在）；`ensureLoaded()` 在 `loading` 时立即返回、不等待进行中的刷新，导致 `loadFavorites()`
可能提前把收藏标成空；收藏 / 取消收藏 / 歌单写入接口成功时平台可能不返回 `data`，旧 `_post` 将其判为 `BAD_RESPONSE` 导致收藏被回滚；喜欢歌单 `/playlist/detail/` 首屏按参考实现应使用空字符串 `cursor`（普通歌单用 `'0'`），且应始终发送 `owner_id`、兼容
`track_count / track_cnt / media_count`。

**决定**：

- **移除 build 内加载副作用**：`SodaAccountTab` 与 `SodaPlaylistPage` 改为在 `initState` / `didUpdateWidget` / 监听登录变化与二级 tab 切换时调度一次加载，加载失败停留在错误态并提供手动「重试」按钮，不再自动循环重试；`SodaPlaylistPage`
  歌单所属账号加载失败也显示错误与重试。
- **控制器并发与错误态**：`ensureLoaded()` 等待进行中的 `_refreshing`，`ensureFavoritesLoaded()` / `ensurePlaylistTracks()` 只在 `idle` 时自动加载，`error` 时等待用户手动刷新；收藏与歌单曲目加载增加 in-flight Future 去重；
  收藏列表刷新时过滤本会话已取消收藏的曲目。
- **写操作空 data 兼容**：`SodaCarAccountApi._post` 增加 `allowEmptyData`，`media/collect`、`media/cancel/collect`、`playlist/append`、`playlist/delete` 允许平台成功响应不带 `data`；`playlist/create`
  仍要求返回歌单信息。
- **喜欢歌单请求修正**：`fetchPlaylistTracks` 喜欢歌单首屏默认 `cursor: ''`、普通歌单默认 `'0'`，始终发送 `owner_id`；歌单曲目数兼容 `track_count / track_cnt / media_count / count_tracks`。
- **新收藏合并展示**：`toggleFavorite` 成功后记录到会话内 `_favoriteAdditions`，`loadFavorites` 成功后把服务端列表与本次会话成功收藏的歌曲合并（已存在则不重复），取消收藏时移除；退出登录仍清空全部账号库缓存。
- **测试与文档**：`soda_account_api_test` 更新喜欢歌单空游标 / `owner_id` 断言并让写操作响应不带 `data`；`soda_account_library_test` 新增写操作无 `data` 成功、未加载收藏列表也能看到新收藏、收藏 / 歌单加载失败不自动重试且显式刷新恢复、并发 `ensureLoaded`
  等待刷新 4 个测试；`soda_account_test` 新增失败停留错误态不自动重试与播放页收藏后进入 tab 可见 2 个 widget 测试；`flutter test` 共 800 个全部通过、golden 55 张不变；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试文档与 AGENTS；版本升 `1.0.85+86`。

**后果**：收藏 / 歌单加载失败会稳定显示错误与重试入口，不再闪烁或无限请求；收藏接口无 `data` 不再误判失败，刚收藏的歌曲进入汽水 tab 即可看到；喜欢歌单首屏请求与真实车机接口一致。`playlist/create` 字段与权限仍需真实账号验证。
---

## ADR-0092 汽水账号库歌单曲目改用公开 client_token 读取

**背景**：登录汽水音乐·车机版后进入音乐首页「汽水音乐·车机版」收藏页，账号歌单已加载但收藏歌曲显示「登录状态已失效，请重新扫码」。排查发现 `/me/playlist/` 与 `/me/collection/mixed/` 使用账号 ticket-guard 可以正常返回，而 `/playlist/detail/` 在车机开放平台属于公开
`client_token` 读取接口；旧实现用 ticket-guard 的 `access-token: ticket` 请求它，被平台拒绝后映射为 `AUTH_EXPIRED`，控制器又尝试账号换票重试，最终误报登录失效。

**决定**：

- **公开令牌读取路径**：`SodaCarAccountApi` 增加 `_postWithClientToken` 与 `_getClientToken`：先 `GET https://open.qishui.com/api/luna/v1/platform/client/token/get/`（车机公共参数 +
  `trigger_type=cold_start`）获取并缓存 `client_token`，再以 `access-token: client_token`、车机公共参数与 `common_params.user_id` 请求 `/playlist/detail/`，不携带 ticket-guard 头；`fetchPlaylistTracks`
  改走该路径。
- **令牌过期与错误隔离**：公开令牌请求遇到 `28001008`（以及 `28001003 / 28001007 / 10007`、HTTP 401 / 403）时清空缓存并刷新重试一次；重试仍失败映射为 `UPSTREAM`「汽水音乐暂时不可用」，不触发账号重新扫码或退出登录。账号 ticket-guard 接口（`me/playlist`、
  `me/collection/mixed`、收藏 / 歌单写操作）保持原逻辑，只有这些接口真正的登录失效才强制换票 / 提示重新扫码。
- **测试与文档**：`soda_account_api_test` 更新歌单曲目 / 喜欢歌单测试断言公开 `client_token` 请求头、查询参数、`common_params.user_id` 与实例内缓存，并新增「公开令牌过期 28001008 刷新重试」「重试仍失败映射 UPSTREAM 不误报登录失效」2 个测试；账号库与 widget
  测试的假传输补上 `client/token/get/` 响应；`flutter test` 共 802 个全部通过、golden 55 张不变；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试文档与 AGENTS；版本升 `1.0.86+87`。

**后果**：登录状态下收藏歌曲与歌单曲目通过公开 `client_token` 正常读取，不再误报「登录状态已失效」；公开令牌失效只影响当前读取并自动重试一次，不会清空或要求重新扫码登录账号。
---

## ADR-0093 汽水账号库系统歌单只读与移除官方新建歌单入口

**背景**：真机反馈「加入歌单和新建歌单不行」。排查发现两个问题：账号库只把 `base_info.type == 1` 的「我喜欢的音乐」标为只读，其余 `isOwned` 歌单都当成可编辑自建歌单，导致系统歌单「抖音收藏的音乐」（非 `type == 0`）被放进加歌单面板并尝试 `/playlist/append/`，
被平台拒绝后兜底提示「汽水音乐暂时不可用」；同时车机开放平台没有新建歌单端点，旧实现调用的 `/playlist/create/` 不存在，PC 端创建需要额外应用签名，不在本项目可移植范围。

**决定**：

- **歌单可写判定**：`SodaAccountPlaylist` 保留 `type`，只有 `isOwned && !isLiked && type == 0` 的用户自建歌单可编辑；`type == 1` 为喜欢歌单（走收藏接口），其余 `isOwned` 歌单为只读系统歌单。控制器提供 `editablePlaylists` 与
  `systemPlaylists`，`addToPlaylist` / `removeFromPlaylist` 对只读歌单直接抛出 `UNSUPPORTED`，不发写请求。
- **移除新建歌单入口**：删除 `SodaCarAccountApi.createPlaylist` 与控制器 `createPlaylist`，音乐首页汽水 tab 不再显示 `+`，加歌单面板不再出现「新建歌单」；汽水 tab 在无自建歌单时提示在汽水音乐 App 创建后刷新。
- **加歌单面板只列可写目标**：面板列出「我喜欢的音乐」（走已正常工作的收藏接口）与 `type == 0` 的自建歌单，不列出系统歌单与收藏歌单；没有可写目标时提示去汽水音乐 App 创建。
- **系统歌单展示**：音乐首页汽水 tab 增加「系统歌单」分组并标注「只读」；歌单详情页只对可编辑自建歌单显示「从歌单移除」。
- **写操作不自动重放**：`_withAccount` 增加 `retryOnAuthExpired`，收藏 / 加歌单 / 移出歌单等写操作遇到 `AUTH_EXPIRED` 直接提示，不自动换票重放；读取仍保留换票重试。
- **测试与文档**：固定样本新增系统歌单 `pl-system`（`type: 2`）；`soda_account_api_test` 校验系统歌单只读并移除新建歌单用例；`soda_account_library_test` 新增系统歌单只读不发写请求、写操作登录失效不自动换票重放 2 个测试；`soda_account_test`
  更新为系统歌单只读分组、汽水 tab 无 `+`、加歌单面板只列可写目标且无「新建歌单」；删除 `car_account_create.json`；`flutter test` 共 804 个全部通过、golden 55 张不变；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.87+88`。

**后果**：加歌单面板不再把只读系统歌单伪装成可写目标，系统歌单与收藏歌单只读；车机版不再提供无法工作的新建歌单入口，需要新歌单时在汽水音乐 App 创建后刷新；「我喜欢的音乐」和自建歌单可正常加入。`/playlist/append/` 对真实自建歌单的可用性仍需用户创建自建歌单后真机回归确认。
---

## ADR-0094 修正汽水自建歌单类型判定

**背景**：用户在汽水音乐 App 新建歌单后，音乐首页「汽水音乐·车机版」→「歌单」刷新能看到它，但它出现在「系统歌单（只读）」分组，播放页「更多 → 加歌单」里也看不到。排查确认上一版把可写自建歌单类型写成了 `base_info.type == 0`，而官方实际把用户自建歌单标记为 `2 / 3 / 11`：`type == 1` 为「我喜欢的音乐」，
`type == 4`（以及部分账号的 `10`）为「抖音收藏的音乐」等系统歌单，未知类型也不应授予编辑权限。

**决定**：

- `SodaAccountPlaylist.isEditable` 改为 `isOwned && !isLiked && const {2, 3, 11}.contains(type)`；`type == 1` 走收藏接口，`4 / 10 / 0 / 缺失 / 未知类型` 均按只读系统歌单展示。
- 固定样本更新：`pl-1` 改为 `type: 2`、`pl-2` 改为 `type: 3`、`pl-system` 改为 `type: 4`、歌单详情样本改为 `type: 2`；`soda_account_api_test` 新增类型判定测试，覆盖 `2 / 3 / 11` 可编辑与 `1 / 4 / 10 / 0 / 缺失` 只读。
- 更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.88+89`。

**后果**：汽水音乐 App 创建的歌单会出现在「我创建的歌单」分组与「更多 → 加歌单」面板，系统歌单与未知类型继续保持只读。若自建歌单加歌仍被平台拒绝，再按实际错误码适配 `/playlist/append/`。
---

## ADR-0095 修复汽水账号库歌单歌曲数量不正确

**背景**：真机反馈在仿汽水推荐源里一首首把歌曲加入歌单时，「更多 → 加歌单」面板里的歌曲数量从 1 开始往上加，没有包含歌单原有的歌曲；回到音乐首页「汽水音乐·车机版」刷新歌单后，歌单数量又变成 0。排查确认 `/me/playlist/` 列表响应没有提供当前解析能识别的歌曲数字段（或返回 0），旧实现把未知计数直接回退为 0；控制器在 0
的基础上本地 `+1`，刷新重新拉列表后又被重置为 0；同时 `/playlist/detail/` 返回的 `playlist` 元数据被丢弃，曲目全部加载完后也没有用实际曲目数校正。

**决定**：

- `SodaAccountPlaylist.trackCount` 改为可空，`null` 表示未知而非 0 首；`_parsePlaylist` 扩展解析 `track_count / track_cnt / count_tracks / media_count / song_count / song_cnt` 及 `resource_cnt` /
  `stats_info` / `stats` 等嵌套字段，避免把未知计数当成 0。
- 刷新歌单列表时合并本会话已知 / 已验证的计数，避免刷新后归零；对计数缺失、为 0 且尚未验证的歌单顺序请求 `/playlist/detail/` 首屏补齐，详情元数据优先，其次在无更多页时用实际曲目数，仍无法确定时保持未知，界面不显示误导性的 0 首。
- 加载 / 刷新歌单详情或收藏列表时把详情元数据与实际曲目数回写到歌单列表；加歌 / 移出 / 收藏只在计数已知且确有变化时本地调整，计数未知或为 0 时写成功后向详情校正；重复加入已在列表里的歌曲直接提示已在歌单中且不增加计数；加歌单面板、歌单列表与详情页统一按已知计数展示。
- 固定样本与测试新增嵌套计数、缺计数、列表明确返回 0、详情缺计数按实际曲目数校正、刷新保持、加歌从正确总数递增、重复加歌不增加、widget 列表 / 详情展示与刷新不归零；更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.89+90`。

**后果**：歌单歌曲数量以详情 / 实际曲目为准，加歌面板与歌单列表不再从 1 开始或刷新归零；详情补齐会对计数缺失或为 0 的歌单额外发一次首屏请求，已验证计数在会话内复用，不改变播放解析匿名与写操作失败回滚策略。
---

## ADR-0096 仿汽水更多面板主题化与统一汽水音乐名称

**背景**：真机反馈仿汽水音乐模式下「更多」面板使用封面取色 / 仿汽水配色，与应用当前主题不一致；点击更多面板顶部圆形操作按钮后更多面板仍停留在背后；推荐源、加入歌单等弹出动作面板也需要与主题一致。同时音乐首页「汽水音乐·车机版」tab、平台登录管理账号卡与相关文案均带「车机版」，但汽水音乐账号数据全平台通用同步，只是登录与账号接口调用走车机开放平台，
界面没有必要区分车机版。

**决定**：

- **面板跟随外层主题**：`MusicCoverTheme` 新增 `MusicBaseThemeScope` 保留封面取色前的 App 主题；`MusicPlayerStage` 为底部面板使用外层主题的 `MusicPlayerPalette.fromMusic(base.tokens.music)`，不再使用封面取色 / 仿汽水配色，覆盖更多、
  播放速度、曲目信息面板及播放列表卡片 / 圆形按钮 / 入口行；弹出动作面板沿用基础主题的 `showPixelActionSheet` 样式。
- **顶部操作按钮自动关闭更多面板**：推荐源 / 加歌单由 `MusicPlayerStage` 先关闭更多面板再用仍挂载的舞台上下文弹出选择 / 歌单面板；播放模式 / 定时关闭 / 下载 / 少推荐执行后关闭更多面板；顶栏按钮回调也在面板打开时先关闭面板再执行动作。
- **统一名称**：`SodaLoginProvider.name` 改为「汽水音乐」，音乐首页第三个 tab、未登录空态与登录按钮、歌单页未登录提示、控制器未登录操作提示、在线推荐设置页账号区块与退出 / 登录提示、推荐源面板账号行等所有用户可见文案统一为「汽水音乐」；代码注释与文档保留「接口来自车机开放平台」的技术说明。
- **测试与文档**：更新面板关闭行为与名称断言；新增外层主题面板 / 弹出动作面板配色测试；重出 `soda_more_sheet` / `soda_speed_sheet` / `soda_recommend_playlist` / `soda_music_tab_more` / `music_home*` / `platform_login_all`
  等 golden 并人工检查；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.90+91`。

**后果**：仿汽水音乐播放器的底部面板与弹出动作面板跟随当前主题，封面取色只影响播放器主体；点击更多面板顶部按钮不再残留面板；界面统一显示「汽水音乐」，账号数据仍通过车机开放平台接口读取 / 写入并与全平台账号同步。
---

## ADR-0099 QQ 音乐扫码登录改用官方 xui 通道

**背景**：真机反馈 QQ 音乐扫码登录不可用：App 用直连 `https://ssl.ptlogin2.qq.com/ptqrshow` 生成的二维码，手机 QQ 扫码提示「糟糕发送错误了，点击屏幕重新尝试」，截图扫码打开 QQ 下载页。对照测试中 QQ 空间二维码同样失败，但用官方 QQ
登录页（`xui.ptlogin2.qq.com/cgi-bin/xlogin` + `https://xui.ptlogin2.qq.com/ssl/ptqrshow` / `/ssl/ptqrlogin`，带 `xlogin` 会话 Cookie 与 `login_sig`）生成的二维码可以正常确认。

**决定**：

- **官方通道**：`qq_login_provider.dart` 取码前先请求官方 `xlogin` 页面，保存 `pt_login_sig` / `pt_local_token` 等 `.ptlogin2.qq.com` 会话 Cookie；二维码改用 `https://xui.ptlogin2.qq.com/ssl/ptqrshow`，轮询改用
  `https://xui.ptlogin2.qq.com/ssl/ptqrlogin`，补齐 `login_sig`、`pt_uistyle=40`、`js_ver=26111016` 等官方参数，并按域名过滤 Cookie。
- **换票校验**：确认后直接使用回调的 `check_sig` 地址（校验 HTTPS、主机与路径），跟随 302 到 `graph.qq.com/oauth2.0/login_jump` 收集 `p_uin` / `p_skey` / `pt_oauth_token`；忽略 `Set-Cookie` 中空值与 `Max-Age=0`
  的删除项（`check_sig` 会返回 `Domain=qq.com` 的空 `p_skey` 覆盖项，不能覆盖 `Domain=graph.qq.com` 的有效值）；OAuth authorize 使用随机 `state` 并校验回调 `state`，表单编码保留空值（`switch=`，`Uri(queryParameters:)`
  会丢掉等号导致 QQ 跳回登录页），随后沿用 `QQConnectLogin.LoginServer/QQLogin` 换 `musicid` / `musickey`。
- **测试与文档**：`qq_login_provider_test.dart` 覆盖 `xlogin` → `xui /ssl/ptqrshow` / `/ssl/ptqrlogin` → `check_sig` → `login_jump` → `authorize` → `QQLogin` 全链路、空值 / 过期 Cookie 覆盖、
  `switch=` 表单编码、过期 / 取消与缺少会话参数失败；同步推荐流、架构、能力、兼容性、测试、计划文档与 AGENTS；版本升 `1.0.93+94`。

**后果**：QQ 音乐扫码登录恢复可用；登录协议继续只走 QQ 官方接口，不引入第三方代理、Cookie 或音频解密；真实账号已通过 Dart 版 `QqLoginProvider` 端到端验证取码、扫码确认、`check_sig` / `login_jump`、OAuth code、`QQLogin` 换票与资料读取成功。
---

## ADR-0100 QQ 音乐收藏写接口改用 `u.y.qq.com` 签名网关

**背景**：真机登录后歌单数据可以同步，但收藏 / 取消收藏均提示「无法建立安全连接，请检查服务地址」。排查确认读取接口走 `u.y.qq.com` / `c.y.qq.com`，而红心写接口走 `u6.y.qq.com/cgi-bin/musics.fcg`；当前网络下 `u6.y.qq.com` 解析到不可用节点，TLS 握手直接失败（Dart
`HandshakeException`），同一域名的其他解析结果与 `u.y.qq.com` 均正常。

**决定**：

- **网关**：`qq_endpoints.dart` 的 `qqMusicSignedGateway` 改为 `https://u.y.qq.com/cgi-bin/musics.fcg`；该官方域名同时承载 `musicu.fcg` 与支持签名 / ag-1 的 `musics.fcg`，与账号读取共用域名，避免依赖 `u6` 的解析节点。
- **边界**：签名、ag-1 请求加密、Cookie 与错误处理保持不变；写操作仍不自动重试，避免重复收藏 / 取消。
- **测试与文档**：`qq_account_api_test.dart` 断言红心写请求使用 `u.y.qq.com`；同步推荐流、兼容性与测试文档；版本升 `1.0.94+95`。

**后果**：收藏 / 取消收藏不再经过当前网络不可达的 `u6.y.qq.com`；签名与加密通道不变，待真机复测写操作成功。
---

## ADR-0104 网易云音乐扫码登录、账号库与 weapi 边界

**背景**：网易云推荐源上线后，用户要求补齐登录相关能力，对齐 QQ 音乐的扫码登录、账号库与播放页同步。实测匿名接口 `/api/login/qrcode/unikey`（`type=1`）可返回 `unikey`，轮询 `/api/login/qrcode/client/login` 返回 `801` 等待扫码；二维码没有直接 PNG 接口，
官方网页使用登录页地址由客户端生成二维码；账号只读接口可用登录 Cookie 普通 GET，写接口（红心 / 歌单增删 / 新建歌单）走网页端 `weapi` 加密。

**决定**：

- **扫码登录**：新增 `capabilities/platform_login/providers/netease/netease_login_provider.dart`；`unikey` + 本地二维码内容 `https://music.163.com/login?codekey=...`，新增纯 Dart `qr` 依赖（无原生代码，体积远小于
  2 MB）生成矩阵，并用现有 `archive` zlib 写极简 PNG 编码器，复用现有扫码弹窗；轮询 `800/801/802/803`，成功提取 `MUSIC_U` / `__csrf`（缺失补生成）并读取 `/api/nuser/account/get` 资料；凭据 JSON 只存保险库 `platform_login:netease`，扫码
  Cookie 不走 `/login/refresh`，失效重新扫码。
- **账号库与请求加密**：`netease_account.dart` 读取 `/api/user/playlist`（`specialType == 5` 喜欢歌单、`creator.userId` 区分自建 / 收藏）、`/api/v6/playlist/detail` 的完整 `trackIds` + `/api/v3/song/detail`
  每批 100 首补详情、`/api/song/like/get` 红心集合；写接口 `/weapi/radio/like`、`/weapi/playlist/manipulate/tracks`（512 重复 id 重试一次，502 视为已存在）、`/weapi/playlist/create` 使用 `netease_crypto.dart` 的
  weapi 加密（AES-128-CBC 两次 + RSA，固定向量单测）；**仅用于账号读写请求，不用于音频解密**，边界与 QQ zzc / ag-1 一致。写操作登录失效不自动重放；错误映射 301/302 登录失效、405 频繁、400/401 不可操作、502 已存在。
- **播放策略（用户确认）**：未登录 / 账号无权益继续匿名静态参数 30 秒试听；登录后播放请求携带本人账号 Cookie，账号权益内歌曲走官方普通 `/api/song/enhance/player/url` 完整播放，无权益 / 失效 / 无地址回退一次匿名静态参数请求；不调用特殊 VIP 整曲接口，不移植签名器或音频解密。
  登录后推荐池每日推荐优先携带账号 Cookie，失败 / 为空回退匿名每日推荐。
- **界面与账号库**：`NeteaseAccountLibraryController` 仅会话内存缓存，退出登录清空，不写 `music-taste.json`；音乐首页新增第五个 tab「网易云音乐」（收藏 / 歌单 / 歌单详情 / 新建歌单），仿汽水播放页收藏与加歌单同步账号（未登录先扫码，加歌单含「我喜欢的音乐」、自建歌单与新建歌单，
  收藏歌单只读）；普通播放器播放账号库曲目通过 `neteaseCredentialProvider` 解析；平台登录管理、推荐源面板与在线推荐设置页自动 / 增量接入网易云账号入口。
- **测试与文档**：新增 `netease_crypto_test.dart`、`netease_login_provider_test.dart`、`netease_account_api_test.dart`、`netease_account_library_test.dart`、`widgets/netease_account_test.dart`、
  账号 fixtures 与 `netease_account_tab.png` golden；补充源测试的登录播放 / 每日推荐回退；更新推荐流、能力、兼容性、测试、架构、计划文档与 AGENTS；版本升 `1.0.98+99`。

**后果**：网易云音乐支持扫码登录、账号收藏与歌单读写、播放页同步与登录后账号权益内完整播放；账号凭据只进保险库，账号库不落盘；weapi 仅用于账号请求，不引入音频解密或 VIP 绕过；真实账号的扫码确认、写接口与账号权益播放仍需真机联调确认。
---

## ADR-0105 网易云扫码登录切换新版 eapi 协议与粘贴 Cookie 兜底

**背景**：ADR-0104 使用 `music.163.com/api/login/qrcode/*` + `type=1` 的旧网页扫码协议。真机扫码并确认后，轮询返回网易风控码 `8821` 与「请切换其他登录方式或升级新版本再试」（部分网络为 `-462`），登录 Cookie 未下发；手机端授权成功但客户端被拒绝。网易云 PC 客户端已改为
`interfacepc.music.163.com` 的 eapi 加密扫码（`type=5`）并使用带 `chainId` 的 `st.music.163.com/st/platform/scanlogin` 二维码内容；同时网易风控为 IP / 账号级别，新版协议仍可能被拦截，而项目硬约束禁止 WebView，无法内嵌网页登录。

**决定**：

- **扫码协议**：`netease_login_provider.dart` 改用 `interfacepc.music.163.com/eapi/login/qrcode/unikey` 与 `.../client/login`，请求通过 `netease_crypto.dart` 新增的 eapi 加密（AES-128-ECB + MD5
  digest，密钥 `e82ckenh8dichen8`，`e_r=false` 取明文 JSON）发送，参数 `type=5`，带 PC 客户端静态参数与每次 provider 实例内存随机生成的 52 位 `deviceId`（不落盘）；二维码内容改为
  `https://st.music.163.com/st/platform/scanlogin?codekey=...&chainId=v1_<deviceId>_pc_login_<ts>&hdw_device=pc&hdw_appid=pc&hitExp=1`；保留 800/801/802/803 与 `cookie` / `Set-Cookie`
  解析。eapi 仅用于登录请求，不用于音频解密或 VIP 绕过。
- **风控提示**：`8821` / `-462` / `8810` / `-460` 统一映射为「网易云音乐暂时拦截了本次登录，请稍后重试或切换网络，也可使用粘贴 Cookie 登录」并清理二维码会话、停止轮询，不直接透传网易的「升级新版本」文案。
- **粘贴 Cookie 兜底**：新增可选 `PlatformManualLoginProvider` 能力接口；`NeteaseLoginProvider` 实现 `loginWithManualCredential`，接受浏览器登录 `music.163.com` 后的 `MUSIC_U` 值或完整 Cookie 字符串（提取 `MUSIC_U` /
  `__csrf`，缺失 `__csrf` 补生成），经 `/api/nuser/account/get` 校验并读取资料后写入同一保险库 `platform_login:netease`；无效 / 过期提示「Cookie 无效或已过期，请重新获取」。通用扫码弹窗对实现该能力的 provider 显示「粘贴 Cookie 登录」按钮与密文输入弹窗，
  覆盖平台登录管理、推荐源面板、在线推荐设置与账号 tab 等所有登录入口。
- **测试与文档**：`netease_crypto_test.dart` 增加 eapi 固定向量；`netease_login_provider_test.dart` 更新为新版 eapi 请求与 `scanlogin` / `chainId` 断言，新增风控码与手动 Cookie 登录测试；
  `widgets/platform_login_test.dart` 增加扫码弹窗粘贴 Cookie 失败重试与成功登录测试；更新推荐流、能力、兼容性、测试、架构、计划文档与 AGENTS；版本升 `1.0.99+100`。

**后果**：扫码登录走新版 PC 客户端协议，降低旧接口被风控直接拦截的概率；即使网易继续按网络 / 账号风控，也能通过粘贴 Cookie 完成登录并继续使用账号库与账号权益内播放。手动凭据仅存保险库、不打印不回显；仍需真机验证新版扫码确认、真实账号写接口与账号权益播放。
---

## ADR-0106 网易云账号写接口对齐现代网页目标与 Web 身份

**背景**：用户登录后反馈推荐流播放页点收藏失败，界面显示「检测到你的网络环境存在风险，请稍后再试」。该文案来自网易业务码 `-460`（风控），并非登录失效或本地解析错误。排查 `netease_account.dart` 发现两处与当前网易网页不一致：收藏仍调用旧路径 `/weapi/radio/like`（当前官方网页为
`/weapi/song/like`，已有第三方项目同样在旧路径触发 `-460` 后通过迁移恢复）；写请求 Cookie 只有 `MUSIC_U` 与 `__csrf`，缺少现代网页身份字段 `os=web` / `_ntes_nuid` / `_ntes_nnid` / `WEVNSM` / `WNMCID` / `deviceId` / `NMTID`
/ `__remember_me`，UA 与 payload（缺少 `e_r=false`）也不一致。歌单加 / 删仍使用旧路径 `/weapi/playlist/manipulate/tracks`（当前网页为 `/weapi/v1/playlist/manipulate/tracks`）。

**决定**：

- **红心接口**：`NeteaseAccountApi.setLiked` 改为 `/weapi/song/like`，参数 `alg=itembased`、`trackId`、`userid`（账号 uid）、`like`（布尔）、`time=3`。
- **Web 身份**：`_postWeapi` 统一使用现代浏览器 UA（`neteaseWebUserAgent`）与 `os=web` Cookie，按现代网页补齐 `__remember_me` / `_ntes_nuid` / `_ntes_nnid` / `WEVNSM` / `WNMCID` / `deviceId` /
  `ntes_kaola_ad` / `NMTID`，payload 增加 `csrf_token` 与 `e_r=false`；登录 provider 将 52 位 `deviceId` 写入 `NeteaseCredential`，旧凭据缺失时由 `MUSIC_U` 的 SHA-256 稳定派生 52 位十六进制标识，无需重新登录。
- **歌单写接口**：加 / 删歌曲（含 512 重复 id 重试）改用 `/weapi/v1/playlist/manipulate/tracks`；新建歌单保持 `/weapi/playlist/create`。
- **错误处理**：业务码 `-460` / `-462` 映射为 `RISK_CONTROL` 与「网易云音乐暂时拦截了本次操作，请稍后再试或切换网络」；写操作不自动重试，避免加重风控。
- **测试与文档**：`netease_account_api_test.dart` 校验新路径、payload 字段（固定 secretKey 加密向量）、`os=web` Cookie、`-460` 不自动重试与 deviceId 迁移；同步账号库 / widget fake transport 路径；更新推荐流、能力、兼容性、测试、架构、计划文档与
  AGENTS；版本升 `1.0.100+101`。

**后果**：账号写请求对齐当前网页目标与身份，降低旧接口 / 身份不一致触发 `-460` 的概率；歌单加删也同步现代路径。`-460` 仍属网易按 IP / 账号行为的实时风控，协议对齐后若偶发被拦仍需切换网络或稍后重试，不做绕过或自动重放。
