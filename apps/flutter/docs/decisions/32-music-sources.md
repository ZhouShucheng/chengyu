# ADR · 音乐公开推荐源、发现页、自定义音源、歌单与榜单

返回 [`../decisions.md`](../decisions.md) 索引。

## ADR-0073 授权在线推荐音源与仿汽水推荐流

**背景**：希望在仿汽水音乐 tab 像汽水 App 一样上下滑推荐歌曲。汽水音乐没有可直接调用的公开推荐 API，非官方接口涉及登录签名 / 风控 / 音频解密，不稳定且存在版权与合规风险；客户端也不应内置抓取或解密。

**决定**：

- **契约与接入**：在 `packages/contract/schema/music-recommendation.schema.json` 与 `docs/music-recommendation.md` 定义授权音源契约：`POST /v1/recommendations` 分页推荐（Bearer Token、游标、limit、excludeIds、
  recentTrackIds、likedTrackIds）与 `POST /v1/tracks/{id}/playback` 刷新播放地址；只接受 HTTPS（本机联调允许 localhost / 127.0.0.1）的播放 / 封面地址，校验字段、请求头数量与换行。客户端不实现任何非官方抓取或解密。
- **配置与隐私**：设置页新增「在线推荐」子页（`MusicRecommendationSettingsPage`），保存开关 / 服务地址到 `media-settings.json`，访问 Token 只存 `CredentialVault` 的 `music_feed` 键（不写 JSON、不回显、不进日志），
  支持测试连接（`limit=1`）与清除配置；未配置或平台不支持安全保存时仿汽水 tab 不发请求并保留本地空态与「配置推荐音源」入口。
- **播放能力**：`PlaybackEngine` 保持原接口，新增可选 `RemoteAudioPlaybackEngine.openRemoteAudio(RemoteAudioSource)`；Android / iOS 的 `just_audio` 实现用 `AudioSource.uri` 附加请求头播放远程流，测试 fake 实现同一能力，
  不支持远程流的平台仍可编译。`MusicTrack` 新增可选 `RemoteMusicInfo`（id / 播放地址 / 专辑 / 过期时间 / 请求头），`progressKey` 使用 `remote:<id>`；远程曲目跳过本地进度读写、最近播放与会话快照持久化。
- **控制器与会话**：`MusicRecommendationController` 负责分页、已见 id 去重 / 排除、距队尾 3 首预取下一页、失败保留当前播放并在末尾点按重试、向会话注入播放地址刷新回调；`MusicPlaybackSession` 新增 `playRecommendationQueue`（固定顺序、清空旧本地快照）、
  `appendToQueue`（追加不打断当前曲、自然播完可接续）、`isRecommendationQueue`；`_openTrackAudio` 在地址过期前 30 秒或首次打开失败时刷新一次再重试。
- **仿汽水 UI**：配置后 tab 顶栏显示「为你推荐 / 换一批推荐」，空态显示「为你推荐」；进入 tab 且无歌时自动加载首批；曲目信息弹窗对远程曲目显示标题 / 作者 / 专辑 / 平台 / 时长；更多面板在推荐流固定顺序播放，模式按钮不改队列顺序；预取失败 / 加载中 / 没有更多提示显示在末页提示行，失败时点按重试；未配置时保留本地音乐 /
  已下载入口。
- **测试与文档**：新增音源客户端、设置保险库、控制器 / 会话、设置页、仿汽水推荐流 widget 测试与契约文档；新增推荐流与在线推荐设置页 golden（共 49 张），同步架构、能力、兼容性、测试、计划、ADR 与 AGENTS。总测试 696 个。

**后果**：仿汽水音乐推荐流体验与汽水 App 一致且可对接任意符合契约的授权后端；未配置时行为与本地播放完全兼容；客户端不承担第三方平台抓取 / 解密风险。远程流只播放不下载，推荐歌曲不写入本地历史 / 会话快照；Web 音乐播放当前不启用，远程流网络层保留桩实现。
---

## ADR-0074 内置无服务器汽水公开推荐与多平台音源目录

**背景**：用户希望无需部署 Go 服务，直接加载汽水热歌和推荐歌单并支持上下滑、预取与刷新播放地址；并希望音源代码集中在一个目录、按平台分文件管理，便于以后新增 QQ 音乐、网易云音乐。项目规则禁止移植 Cookie、官方客户端签名器、VIP 整曲或音频解密；参考过的 `guohuiyuan/music-lib` 采用 AGPL-3.0，不把其 Go
代码复制进客户端。

**决定**：

- **目录与接口**：`lib/capabilities/music_feed/` 按「共享层 + `sources/<platform>/`」组织：`music_feed_types.dart` / `music_feed_source.dart` 定义通用 DTO 与 `MusicFeedSource`，
  `music_feed_registry.dart` 登记内置音源与创建；`shared/music_feed_pool.dart` 统一候选池 10 分钟缓存、轮转游标、排除 id 过滤，`shared/music_feed_validation.dart` 统一地址 / 请求头 / 错误映射；`music_feed_http*.dart`
  保留条件导出的设备端匿名 JSON 网络层。每平台目录只放 endpoints / models / source；以后新增 QQ / 网易云只需新增目录、登记注册表与固定样本单测，不改播放器或其他平台。
- **内置汽水公开推荐**：默认音源 `soda`（设置页「汽水音乐」），无需服务器、Token 或 Cookie。`SodaMusicFeedSource` 匿名请求公开热歌榜、发现页 `discover/mix` 推荐歌单及歌单详情，多源去重混合进候选池；推荐列表只返回元数据、不预取 `streamUrl`。播放时才匿名请求
  `seo_track`（失败回退 Web `track_v2`）及 `url_player_info` 的 `PlayInfoList`；只选择 `PlayAuth` 为空的候选，免费歌曲播放公开完整流，会员歌曲返回 `preview: true` 并由界面标记「试听」，全部候选需 `PlayAuth` 时抛出「该歌曲需要会员，暂不支持播放完整版本」，
  绝不请求 App 整曲接口或调用解密。
- **自定义授权音源**：原有 HTTPS 地址 + Token 服务保留为可选来源 `custom`；`media-settings.json` 新增 `musicFeedSource`（默认 `soda`，旧版已启用自定义配置自动迁移为 `custom`），Token 仍只存保险库 `music_feed` 键。设置页提供来源切换、内置源测试连接、
  自定义源配置 / 测试 / 清除；自定义源未配置完整时保留本地空态与配置入口。
- **延迟播放与试听**：契约与客户端放宽推荐条目的 `streamUrl` 为可选，播放器打开时若地址为空或过期则调用 `resolvePlayback`；播放结果增加可选 `preview`，写入 `RemoteMusicInfo`，曲目进度 key 纳入音源 id（`remote:<sourceId>:<id>`）；
  试听片段在仿汽水来源标签与曲目信息平台行显示「· 试听」。`MusicRecommendationController` 通过注册表选择音源，保留分页预取、失败重试、固定顺序、不写本地历史等行为。
- **测试与文档**：新增 `test/fixtures/music_feed/soda/` 固定 JSON 样本与 `soda_source_test.dart`、自定义源延迟取流 / preview 测试、设置来源持久化与迁移测试、设置页与仿汽水默认汽水源 widget 测试；更新 Golden（在线推荐设置页与 tab 顶栏入口，共 49 张）；
  同步更新 `music-recommendation.md`、契约 schema、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；`flutter test` 共 706 个全部通过。

**后果**：装上 APK 后无需任何服务器即可在仿汽水音乐 tab 上下滑汽水热歌与推荐歌单歌曲；免费歌曲播放公开完整流，会员歌曲只播放公开试听片段；客户端不承担 Cookie / 签名 / 解密风险。平台公开接口若改版或限流，会降级为可重试错误并保留本地入口；音源目录结构让后续 QQ / 网易云接入保持隔离。
---

## ADR-0075 在线音频关闭本机明文代理，直接由平台播放器发送请求头

**背景**：1.0.66 的汽水推荐流可以正常加载列表，但所有歌曲播放都提示「播放失败，请稍后重试」。排查发现播放地址本身有效（CDN 返回 `HTTP 206`、`audio/mp4`，`ffprobe` 识别为 AAC 44.1kHz 立体声），问题在 `just_audio`：`AudioSource.uri` 带 `headers` 时默认开启
`useProxyForRequestHeaders`，把地址改写成 `http://127.0.0.1:<port>/...` 的本机 HTTP 代理；应用 `minSdk = 29` 且 release 清单未允许明文流量，Android 直接拦截该代理请求，ExoPlayer 尚未连接 CDN 就失败。

**决定**：`IoPlaybackEngine.openRemoteAudio` 创建 `AudioPlayer(useProxyForRequestHeaders: false)`，由 Android ExoPlayer / iOS AVPlayer 原生直接发送请求头，不启用全局明文流量，也不改动本地音频播放路径；汽水播放地址继续携带桌面 UA，
同时兼容自定义音源的请求头。

**后果**：在线音频不再依赖本机 HTTP 代理，修复 release 包全部远程歌曲无法播放的问题；以后新增需要请求头的在线音源直接复用该能力，不引入明文网络配置。
---

## ADR-0083 汽水公开推荐改用发现页电台 + 电台歌曲流，并持久化匿名设备参数与轮换

**背景**：原内置汽水源只用固定热歌榜加 PC `discover/mix` 前两个通用编辑歌单，按 2:1 交错，且每次请求都用当前毫秒时间戳生成 `device_id` / `iid` / `fp`；结果是推荐内容固定、刷新只是在同一池里轮转，也没有使用官方发现页的电台和电台连续推荐歌曲流。对照 `guowenye/qishui-api`
的公开匿名接口后确认：App 端 `/luna/discover` 返回 `discover_radio` 电台与 `discover_playlist` 歌单，`/luna/feed/radio/tracks` 匿名可返回带 `has_more` 的推荐歌曲 Feed，`/luna/playlist/detail` 可匿名取歌单歌曲；而
`/luna/feed/song-tab`（DailyMix）裸调返回 `1000006 当前设备无法访问`，账号个性化仍需登录，VIP 完整播放需要解密，均不在本次匿名增强范围内。

**决定**：

- **App 公开发现页与电台优先**：`SodaMusicFeedSource` 先请求 `POST https://beta-luna.douyin.com/luna/discover`（`Luna/19.1.0 Android`，`first_request=true`）解析电台与歌单资源；按当前轮换选择最多 2 个电台请求
  `POST /luna/feed/radio/tracks`（`radio_id` + `count` + `cursor`）并选择最多 1 个发现页歌单请求 `POST /luna/playlist/detail`（`count=100`）；电台歌曲与歌单歌曲按 2:1 去重混合，不再以热歌榜为主内容。
- **逐级降级**：App 发现页失败时回退公开 PC `POST /luna/pc/discover/mix` 取歌单；App 歌单详情失败时回退 PC `GET /luna/pc/playlist/detail`；电台与歌单全部失败时回退公开热歌榜 `GET /luna/pc/charts/7036274230471712007`；
  全部失败返回「汽水音乐暂时不可用，请稍后重试」。
- **稳定匿名身份与轮换**：新增 `soda_identity.dart`：`JsonSodaIdentityStore` 在 `<support>/soda-anonymous.json` 首次生成随机 16 位数字 `deviceId` / `installId` / `fp` 并持久化，后续复用；`rotation` 每次重新加载推荐池递增，
  用于轮换下一组电台与歌单（「换一批」不再只是同一池轮转）。`MusicFeedRegistry.create` 与 `MusicRecommendationController` 支持注入 `SodaIdentityStore`，`AppShell` 传入 `JsonSodaIdentityStore(files: _files)`；测试注入
  `MemorySodaIdentityStore`。只保存随机匿名参数与计数，不保存账号、Cookie 或 Token。
- **保持边界**：播放地址解析仍走公开匿名 H5 SEO / PC `track_v2`，只选择无需 `PlayAuth` 的流，会员歌曲仅试听片段并标记 `preview`，不携带 Cookie、不使用签名头、不调用 App 整曲接口、不移植解密；音源描述与设置页文案改为「发现页电台与推荐歌单」。
- **测试与文档**：新增 `discover.json` / `radio_radio-*.json` 固定样本，重写 `soda_source_test.dart` 覆盖发现页电台 + 歌单混合分页、轮换下一组电台 / 歌单、匿名身份持久化与 PC 兜底复用稳定设备参数、App 发现页 / 歌单 / 电台逐级降级、全部失败提示与原有播放解析边界；
  更新设置页测试验证发现页请求与 App UA；`flutter test` 共 740 个全部通过；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.75+76`。

**后果**：汽水推荐源的内容从固定热歌榜 + 通用编辑歌单变为官方发现页电台与歌单 + 电台连续歌曲流，换一批会切换电台 / 歌单，匿名设备参数稳定；仍不是账号个性化推荐，DailyMix 与 VIP 完整播放不在范围内。
---

## ADR-0097 新增 QQ 音乐推荐源、QQ 登录与账号库

**背景**：推荐流架构已按平台分目录预留 QQ / 网易云扩展点，但 QQ 音乐与汽水公开源存在两点差异：匿名只能读取推荐歌单、新歌、热歌榜与公开歌词，vkey 播放地址接口匿名请求返回 code 1000（必须登录才能取普通音频 / 试听地址）；QQ 账号库的红心写接口需要网页端 zzc 请求签名与 ag-1 请求加密。用户确认按「可选 QQ 登录 +
完整账号库」实现，并允许纯 Dart 请求签名仅用于 QQ 账号写接口。

**决定**：

- **推荐源**：新增 `capabilities/music_feed/sources/qq/`（`qq_source.dart` / `qq_models.dart` / `qq_protocol.dart` / `qq_identity.dart` / `qq_endpoints.dart` / `qq_lyrics.dart`），注册表登记
  `qq`（显示「QQ 音乐」，`supportsLyrics: true`，无需配置）。匿名推荐池由公开推荐歌单 + 推荐新歌按 2:1 去重混合、热歌榜兜底，`<support>/qq-anonymous.json` 保存匿名 `guid` 与轮换计数；登录后优先尝试猜你喜欢并回退公开池；播放仅在登录后请求
  `music.vkey.GetVkey/UrlGetVkey`（回退 `CgiGetVkey`），按 `M500` / `C400` 尝试普通音频流，返回试听流时标记 `preview`，无地址提示需要会员 / 暂无版权，不调用 VIP 整曲或加密格式接口；歌词走 `PlayLyricInfo/GetPlayLyricInfo`（兼容 Base64
  LRC）并回退公开旧 CGI，解析为行级 LRC，复用仿汽水播放页两行歌词与全屏歌词面板。
- **登录**：新增 `capabilities/platform_login/providers/qq/qq_login_provider.dart`，实现 QQ 扫码（`ptqrshow` → `ptqrlogin` → `check_sig` → OAuth code →
  `QQConnectLogin.LoginServer/QQLogin`）与资料读取；凭据模型 `QqCredential` 只存保险库 `platform_login:qq`，二维码约 2 分钟有效、2 秒只查状态、过期手动刷新；第一版仅 QQ 扫码。设置页「平台登录管理」全部 / 音乐、推荐源面板账号行与在线推荐设置页显示 QQ 音乐账号入口。
- **账号库**：`qq_account.dart` 读取自建歌单、收藏歌单、我喜欢（`CgiGetDiss dirid=201`）、普通歌单曲目与收藏状态；红心 / 取消红心走 `musics.fcg` 的 `PlaylistDetailWrite/AddSonglist|DelSonglist`（`dirId=201`），自建歌单增删走登录态
  `musicu.fcg`；`qq_crypto.dart` 用纯 Dart 实现 zzc 签名与 ag-1 AES-128-GCM 请求加密（固定向量验证，不新增依赖），只用于账号写接口、不用于音频解密；`QqAccountLibraryController` 会话内存缓存、不写本地口味文件，支持刷新去重 / 加载更多 / 手动重试 / 收藏乐观回滚 /
  歌单数量校正 / 写失败不自动重试；音乐首页新增第四个 tab「QQ 音乐」（收藏 / 歌单二级切换、歌单详情、自建歌单移除、喜欢歌单取消收藏、收藏歌单只读；App 内不新建歌单）；仿汽水播放页收藏与更多面板加歌单对 QQ 曲目同步账号（未登录先扫码）；普通播放器播放 QQ 账号库曲目用当前登录凭据解析且不写本地历史 / 会话快照；播放页进入 QQ
  曲目时补查收藏状态。
- **基础设施**：`MusicFeedHttpResponse` 保留原始响应字节与多条 `Set-Cookie`，请求支持关闭自动跳转，供 QQ 二维码 PNG、OAuth 302 与 ag-1 响应解码复用；`MusicRecommendationController` 通过凭据回调让 QQ 音源在登录 / 退出后无需重建即可读取最新凭据。
- **测试与文档**：新增 QQ 源 / 账号 API / 登录 provider / 密码学向量 / 控制器 / widget 测试与 `test/fixtures/music_feed/qq/` 固定样本；新增 `qq_account_tab.png` golden 并更新音乐首页、在线推荐设置页、平台登录管理与工具页 golden；同步推荐流 /
  架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.91+92`。

**后果**：仿汽水推荐源新增「QQ 音乐」且匿名可浏览推荐与歌词，播放需 QQ 登录；QQ 账号收藏 / 歌单与播放页互动在会话内同步，退出登录清空；请求签名边界仅限 QQ 账号写接口，不涉及 VIP 音频解密或绕过付费；真实 QQ 扫码、登录后 vkey 播放与账号写操作仍需真机验证。
---

## ADR-0098 QQ 音乐匿名播放免费歌曲与公开试听片段

**背景**：ADR-0097 记录 QQ 播放 vkey 匿名请求返回 code 1000，因此将播放限制为登录。后续实测确认当时使用了会被平台拒绝的测试 `guid`（`1234567890`）；使用正常持久化的 10 位匿名 `guid`、`comm.uin=0`、`param.uin=0`、`loginflag=0` 且不带 Cookie 时，公开
vkey 可返回免费歌曲完整 `M500` / `C400` 音频（CDN 实测 206）；会员或无权益歌曲完整音频返回 `result=104003` 且 `purl` 为空，改用公开试听文件 `RS02{media_mid}.mp3`（单个 `media_mid`）可拿到 60 秒试听流并实测 206。

**决定**：

- **匿名播放**：`qq_source.dart` 移除未登录播放拦截：匿名请求使用 `uin=0`、`loginflag=0`、不带 Cookie；登录后附加 Cookie 与 `comm.uin/authst`。完整音频仍按 `M500` / `C400` 尝试，无地址时回退 `RS02{media_mid}.mp3` 并标记
  `preview: true`；`size_try == 0` 时跳过试听；仍无地址提示「该歌曲需要会员或暂无版权，暂不支持播放」。只请求普通音频 / 公开试听流，不调用 VIP 整曲、加密格式或签名 / 解密接口。
- **匿名身份与错误**：`qq_identity.dart` 生成 / 读取匿名身份时避开 `1234567890` 等被平台拒绝的测试 `guid`，内存默认值改为可用值；`qq_protocol.dart` 未登录时不把平台鉴权码映射成登录失效，`104003` 映射为无播放权限；`qq_models.dart` 解析 `file.size_try`。

- **界面与文案**：`soda_music_player.dart` 未登录 QQ 曲目不再显示「请先登录 QQ 音乐」，无可用地址显示「重试」；在线推荐设置页文案更新为匿名可播放免费歌曲与试听片段；试听片段沿用现有「试听」标记。
- **测试与文档**：覆盖匿名完整播放 / 匿名试听 / 匿名无可用地址 / 登录后播放与试听回退；同步推荐流、架构、能力、兼容性、测试、计划文档与 AGENTS；版本升 `1.0.92+93`。

**后果**：QQ 音乐推荐流匿名与登录状态都可直接刷歌播放：免费歌曲完整播放，会员 / 无权益歌曲播放 60 秒公开试听并显示「试听」；账号库与账号权益内完整歌曲仍由可选 QQ 扫码登录提供；不新增第三方代理解析或音频解密。
---

## ADR-0101 QQ 音乐登录后猜你喜欢按多批取歌并持续补货

**背景**：真机反馈 QQ 音乐推荐源最多刷 5 首就没有推荐。排查确认登录后走的 `music.radioProxy.MbTrackRadioSvr/get_radio_track` 单次最多返回 5 首且无分页游标（传 `num=20` 仍只返回 5 首），每次调用返回新的一批；原实现只调用一次并把 5 首直接设为完整候选池，`hasMore` 立即为
false，滑到第 5 首后不再补歌。匿名公开池数量足够，所以问题在登录后触发。

**决定**：

- **猜你喜欢多批取歌**：`qq_source.dart` 将猜你喜欢从公开池 `_loadPool` 拆出，按请求数量（首批 9 / 补歌 6）循环调用 `get_radio_track`（`num=5`），按 MID 去重并排除已看过歌曲；未消费完的批次余量留在内存缓冲，后续补歌优先使用。
- **持续补货**：猜你喜欢模式返回 `hasMore: true`，播放器在剩 3 首时继续自动补 6 首；单次页面最多尝试 8 批，避免重复 / 空批次无限请求；首次拿不到足够歌曲或接口失败时回退公开池，后续补歌失败抛错保留当前队列并走重试。
- **测试与文档**：`qq_source_test.dart` 覆盖每批 5 首多批去重凑够 9 首与连续补歌、重复批次有界回退公开池；`music_recommendation_test.dart` 覆盖登录后推荐流首批 9 首、滑过第 5 首后自动补到 15 首；同步推荐流、能力、兼容性、测试文档与 AGENTS；版本升 `1.0.95+96`。

**后果**：QQ 音乐登录后的猜你喜欢不再停在 5 首，按滑动窗口持续取新歌；匿名模式与公开池兜底保持不变，不新增第三方接口或凭据使用。
---

## ADR-0102 新增网易云音乐匿名推荐源

**背景**：推荐流架构已按平台分目录预留网易云扩展点，用户希望先实现与汽水 / QQ 一致的匿名推荐流。实测网易云公开匿名接口：`/api/v3/discovery/recommend/songs` 返回 32 首每日推荐，`/api/personalized/newsong?limit=100` 返回 100 首新歌，
`/api/v6/playlist/detail` 可读取榜单 100 首（普通推荐歌单详情匿名只返回前 10 首，因此不用于主池）；`/api/song/enhance/player/url` 对免费歌曲返回完整 128k MP3，附带静态客户端参数 `os=pc; appver=8.9.70` 时对会员歌曲返回 30 秒试听片段并带
`freeTrialInfo`，付费专辑无地址；`/api/song/lyric` 返回标准 LRC。平台接口不需要登录、签名或解密。

**决定**：

- **音源与推荐池**：新增 `capabilities/music_feed/sources/netease/`（`netease_source.dart` / `netease_endpoints.dart` / `netease_models.dart` / `netease_protocol.dart` /
  `netease_lyrics.dart` / `netease_identity.dart`），注册表登记 `netease`（显示「网易云音乐」，`supportsLyrics: true`，无需配置）。每日推荐 + 推荐新歌 + 按轮换计数切换的榜单按 2:1:1 去重混合，过滤付费专辑（`fee=4`），保留免费与可试听会员歌曲；
  `<support>/netease-anonymous.json` 只保存轮换计数，用于切换榜单并按 `rotation × 9` 旋转推荐池起点实现「换一批」；复用 `MusicFeedPool` 分页与过滤。
- **播放与试听**：`resolvePlayback` 请求公开 `song/enhance/player/url`，只附带桌面 UA / Referer 与静态客户端参数 `os=pc; appver=8.9.70`（非账号 Cookie），不发送账号 Cookie、签名或解密参数；免费歌曲返回完整 128k MP3，会员歌曲返回 30 秒试听并标记
  `preview: true`，无地址 / `code=-110` 提示需要会员或暂无版权；媒体地址统一 `https` 并校验 `.music.126.net` 白名单，按 `expi` 设置过期时间。
- **歌词**：调用公开 `song/lyric` 读取 `lrc.lyric`，把 QQ 通用 LRC 解析抽到 `shared/music_feed_lrc.dart` 复用，按曲目缓存最近 24 首；无歌词返回 null，错误抛 `MusicFeedException`。
- **界面与边界**：推荐源面板与在线推荐设置页新增「网易云音乐」，设置页显示匿名说明、不显示账号区块；试听标记 / 歌词 / 曲目信息沿用通用播放器逻辑；本期不做网易云登录、账号库、收藏同步，收藏 / 加歌单保持占位提示；不调用 VIP 整曲接口、不移植签名器或音频解密。
- **测试与文档**：新增 `test/fixtures/music_feed/netease/` 与 `netease_source_test.dart` 覆盖混合去重 / 轮换 / 降级 / 免费完整播放 / 会员试听 / 付费无地址 / 非法地址 / 歌词解析缓存；补充推荐流控制器与设置页测试；更新
  `music_recommendation_settings.png` golden 并同步推荐流、架构、能力、兼容性、测试、计划文档与 AGENTS；版本升 `1.0.96+97`。

**后果**：推荐源新增「网易云音乐」匿名选项，可连续刷歌、播放免费歌曲、试听会员歌曲并显示 LRC 歌词；不需要登录或额外配置，不涉及账号 Cookie、请求签名或音频解密；平台接口改版或限流时按现有降级 / 重试规则处理。
---

## ADR-0103 音乐封面改用可覆盖请求头的图片 provider

**背景**：网易云音乐推荐源上线后真机播放页没有封面。实测网易云封面 CDN（`p1/p2.music.126.net`）对 `Dart/3.x (dart:io)` 默认 UA 返回 403，浏览器 UA 返回 200；Flutter 内置 `NetworkImage` 在 IO 平台用 `request.headers.add` 写请求头，而
`user-agent` 是单值 header，直接传 `User-Agent` 会抛 `HttpException: More than one value for header user-agent`，同样只能回退占位图。

**决定**：

- 新增 `capabilities/music_artwork/`（条件导出）：IO 实现 `MusicNetworkImage` 用 `HttpClient` + `headers.set` 覆盖默认 UA 并解码，Web 委托浏览器 `NetworkImage`；`MusicArtwork` 与 `MusicCoverColorCache` 统一通过
  `musicArtworkImage(url, headers: ...)` 加载封面。
- `MusicFeedItem` 增加可选 `coverHeaders`，网易云 `toFeedItem()` 附带 `{'User-Agent': neteaseUserAgent}`，推荐流控制器透传到 `MusicTrack.coverHeaders`；播放页、队列、迷你条与封面取色 / 氛围底一并恢复。
- 测试：`test/media/music_artwork_image_test.dart` 用本地 `HttpServer` 模拟拒绝 Dart UA 的 CDN，验证覆盖 UA 可加载、未覆盖时失败；网易云源与推荐流测试断言封面请求头透传。

**后果**：网易云推荐曲目在 Android / iOS 正常显示封面并可提取氛围色；平台差异收敛在 `capabilities/music_artwork/`，后续其他需要自定义请求头的封面可直接复用。
---

## ADR-0113 音乐首页推荐歌单：三平台公开匿名推荐 + 只读歌单详情

**背景**：音乐首页「推荐歌单」磁贴一直是占位。汽水 / QQ / 网易云三个在线音源已经接入推荐流与账号库，但都只把歌单当作推荐池原料，没有面向用户的「发现推荐歌单 → 打开歌单 → 播放整张歌单」路径。

**决定**：

- **能力层**：新增 `capabilities/music_feed/music_feed_playlists.dart`，定义可选接口 `MusicFeedPlaylistSource`（`fetchPlaylists` / `fetchPlaylistTracks`）与 `MusicFeedPlaylist` /
  `MusicFeedPlaylistPage` / `MusicFeedPlaylistTrackPage`。汽水 / QQ / 网易云三个源各自实现，不改现有 `MusicFeedSource` 签名；本地与自定义源不实现，界面按不可用处理。
- **数据来源（只读公开匿名）**：汽水用 PC `discover/mix` 的 `discover_playlist_mix` 块（8 张 / 次，`has_more`，失败回退 App 发现页歌单），歌曲走 App `playlist/detail` 游标翻页；QQ 用 `PlaylistSquare/GetRecommendFeed`（只有 id
  - 标题）加 `uniform_get_Dissinfo` 的 `dirinfo` / `songlist`（`song_begin` / `song_num`）；网易云用 `/api/personalized/playlist?limit=&offset=` 与 `/api/v6/playlist/detail` 的 `trackIds` +
    `/api/v3/song/detail`（每批 100 首，客户端按 100 首切片，因为接口忽略 `offset`）。
- **控制器与状态**：`MusicRecommendationController` 为推荐歌单分配独立音源实例（与推荐流、账号库播放解析分开），提供 `fetchRecommendedPlaylists` / `fetchPlaylistTracks`；`session/music_playlists_controller.dart` 管理三个 tab
  的加载 / 换一批整批替换 / 重复批次检测 / 会话内缓存 / QQ 封面并发 2 张后台补抓，并把上次 tab 写入 `<support>/music-playlists-tab.json`（失败静默）。
- **播放**：歌单曲目转成带空 `streamUrl` 的在线 `MusicTrack`，播放时沿用普通播放器的 `refreshRemoteTrack`（`resolveLibraryPlayback`）匿名解析与过期刷新；试听标记、最近播放、在线缓存沿用现有在线曲目规则，不新增例外、不写本地进度 / 会话快照。
- **界面**：`pages/recommended_playlists_page.dart`（`PixelSegmented` 三平台 tab、2 列封面网格、换一批、错误重试、会话内缓存、tab 记忆）与 `recommended_playlist_page.dart`（头部信息 + 播放全部 + 曲目「下一首播放」+ 加载更多），只组合设计系统组件、
  全走 tokens；首页「推荐歌单」磁贴接线，「榜单」磁贴保持占位。
- **边界**：不读账号私有歌单、不做收藏 / 关注 / 下载歌单、不跨源回退、不伪造数量；汽水歌单数量由平台决定，可能只有个位数，换一批可能提示「暂时没有更多歌单」。

**后果**：音乐首页多了一条公开歌单发现路径，歌单曲目仍复用既有在线播放 / 缓存链路；代价是 QQ 卡片需要额外的详情请求补封面，失败时卡片仅保留标题与占位封面，不影响打开歌单。无新增依赖与主题 token。
---

## ADR-0114 推荐歌单封面修复：道次请求头与 QQ 封面来源

**背景**：真机实测推荐歌单里网易云歌单卡片无封面但歌曲有封面，QQ 歌单部分无封面且歌曲全部无封面，汽水正常。

**原因**：

- 网易云歌单卡片走 `PixelThumb` → `PixelImage` → `Image.network(headers: ...)`，Flutter 内置 `NetworkImage` 用 `HttpHeaders.add` 写 `User-Agent`，与 Dart 默认 UA 冲突后被网易云 CDN 403（不带 UA 同样 403）；曲目走
  `MusicArtwork` 的 `MusicNetworkImage`（`headers.set`）所以正常。
- QQ 歌单广场列表的 `basic.cover` 是对象（`medium_url` 等，且是 `http://`），旧实现按字符串读导致初始封面恒为空；后台补封面又用递增游标去索引不断缩短的待补列表，隔批漏项并提前结束。
- QQ 曲目封面 `album.mid` 数据齐全，但旧地址走 `y.gtimg.cn` 且不带 UA / Referer，在手机网络上该 CDN 边缘节点可达性不稳定。

**决定**：

- `PixelImage` 改走 `musicArtworkImage`（IO 用 `headers.set` 覆盖请求头、Web 仍委托浏览器 `NetworkImage`），`cacheWidth` 通过 `ResizeImage.resizeIfNeeded` 包装；网易云歌单封面恢复，所有 `PixelThumb` 带请求头的场景一并修复。
- QQ 列表直接解析 `basic.cover`（优先 `medium_url` / `big_url`，统一 `http://` → `https://`）、`song_cnt`、`creator.nick`；`dirinfo.picurl` 同样升级 HTTPS；补封面改为固定待补 id 列表按并发 2 分批，只作缺封面兜底，列表首屏不再依赖 20
  次详情请求。
- QQ 专辑封面地址改用 `https://y.qq.com/music/photo_new/T002R300x300M000{album.mid}.jpg`，QQ 封面统一带浏览器 `User-Agent` + `Referer: https://y.qq.com/`；`music_cover_fallback.dart` 提供
  `/music/photo_new/` 路径的 `y.qq.com` ↔ `y.gtimg.cn` 双域名自动回退，由 `MusicNetworkImage` 在请求失败时重试备用地址。
- 测试：新增 `pixel_image_test.dart`（拒绝 Dart UA 的本机 HttpServer 验证自定义 UA 生效）、`music_cover_fallback_test.dart`、QQ 列表 `basic.cover` 解析用例、控制器 6 张卡片补全用例，更新 QQ 源封面地址期望。

**后果**：QQ 歌单列表首屏即有封面与歌曲数；网易云歌单封面恢复；QQ 曲目封面走主站同域并具备双域名回退。无新增依赖与主题 token。
---

## ADR-0115 推荐歌单查看更多、平台歌单搜索与固定顶栏

**背景**：推荐歌单首版每个平台只提供固定一页（汽水 PC `discover/mix` 约 8 张，QQ / 网易云 20 张），无法继续浏览；需要不局限于已加载推荐、按当前平台搜索平台全部公开歌单，并把顶部操作区固定。

**决定**：

- 接口 `MusicFeedPlaylistSource` 新增 `searchPlaylists(query, offset, limit, cursor)`，`MusicFeedPlaylistPage` 新增可选 `nextCursor`；三个平台走各自匿名公开歌单搜索接口（汽水 `luna/pc/search/playlist`、QQ
  `SearchCgiService/DoSearchForQQMusicDesktop` 搜索专用 PC comm、网易云 `/api/search/get/web?type=1000`），只搜公开歌单、不读账号私有数据。
- 控制器把每个 tab 状态拆成推荐列表与搜索状态（关键词 / 结果 / 翻页 / 加载更多 / 错误），按会话内存独立保留；搜索与推荐共用底部「查看更多」追加去重；汽水推荐无游标，按「再取一批随机并去重、空批重试一次后提示但不标记到底」处理；清搜索只回到推荐，不动推荐已加载页；换一批只作用于推荐并整批替换，搜索模式隐藏；QQ 缺封面补抓覆盖推荐与搜索结果。

- 页面改为固定顶栏（标题栏 / 搜索行 / 平台 tab）+ 下方独立滚动内容区；搜索按钮与回车触发、不实时搜索，空关键词提示，清除 × 恢复推荐；切换 tab / 新搜索 / 换一批回顶；错误 / 空态在内容区且不影响推荐状态。

**后果**：三个平台可继续加载更多推荐与搜索结果，搜索覆盖平台全量公开歌单；状态复杂度上升但集中在控制器；汽水推荐并非严格分页，可能偶尔查不到新条目。无新增依赖、无新增主题 token。
---

## ADR-0116 音乐首页榜单：全量目录分批展示、平台差异与名次详情

**背景**：音乐首页「榜单」磁贴原为占位。需要打开独立页面，用三个平台 tab 获取各自公开榜单目录，每次展示 8 个并支持底部「查看更多」追加；官方榜优先；点开榜单可查看带名次的曲目并播放。实测：网易云 `/api/toplist` 一次返回 66 个、QQ `fcg_myqq_toplist.fcg` 一次返回 25 个（其中「巅峰榜·MV」201、
「有声榜」75 详情没有歌曲）、汽水没有公开榜单目录接口，只有已知官方榜可匿名取详情且详情不返回封面。

**决定**：

- 新增可选接口 `MusicFeedChartSource`（`fetchCharts` / `fetchChartTracks`）与 `MusicFeedChart` / `MusicFeedChartPage` / `MusicFeedChartTrackPage`；三个平台源各自实现，`MusicRecommendationController`
  用独立音源实例转发目录与详情。
- 目录一次取全量、客户端每批展示 8 个；「查看更多」只从内存追加下一批 8 个，不重复请求；退出榜单页再进重新拉目录；每 tab 会话内独立保留已展开批次，上次 tab 单独存 `<support>/music-charts-tab.json`；不做搜索 / 换一批 / 下拉刷新。
- 排序与过滤：网易云把飙升 / 新歌 / 原创 / 热歌置顶，其余 66 个原顺序全保留；QQ 把热歌 / 流行指数 / 新歌 / 飙升置顶，过滤非歌曲的 MV 榜与有声榜后剩 23 个；汽水内置热歌 / 新歌 / 欧美 / 音乐人歌曲榜 4 个官方榜与实测可用的官方封面静态地址（失败回退占位），直接到底不显示「查看更多」。
- 页面 `ChartsPage` 固定顶栏（标题栏 + 平台 tab）+ 2 列封面网格 + 底部「查看更多」/「没有更多榜单了」/ 错误重试 / 空态；`ChartDetailPage` 显示名次序号（前 3 名强调色，不展示平台不统一的升降 / 周数）、播放全部 / 从某首播放 / 下一首播放、首屏 100 首 + 加载更多；只读不收藏；
  播放复用普通播放器在线解析 / 试听 / 最近播放 / 在线缓存规则。
- 新增三平台榜单源固定样本测试、控制器与 widget 测试，并新增 `charts.png` / `chart_detail.png` golden。

**后果**：音乐首页四个磁贴全部有真实功能；榜单目录与详情走现有在线音频链路。汽水因平台无公开目录只能内置 4 个官方榜，网易云 / QQ 为全量目录分批展示。无新增依赖、无新增主题 token。
---

## ADR-0117 音乐在线平台接入 B 站：视频当歌曲、纯音频流与收藏夹账号库

**背景**：音乐首页与在线推荐需要新增第四个在线平台「B 站」。B 站音乐内容以视频 / MV 为主，没有独立音频曲库与歌曲 LRC；公开接口可拿到音乐区排行榜、最新 / 相关推荐、视频详情与 `playurl` 的 DASH 纯音频流，登录后可读取账号收藏夹；B 站没有公开的推荐歌单目录与合集搜索接口。

**决定**：

- 新增 `capabilities/music_feed/sources/bilibili/` 独立目录实现 `MusicFeedSource`、`MusicFeedPlaylistSource`、`MusicFeedChartSource`；`MusicRecommendationController` 与 `MusicFeedRegistry`
  登记为第四个内置在线源，名称「B 站」。
- 一个视频（`bvid`）对应一首歌，多 P 只播放第一 P，不按时长过滤；标题 / UP 主 / 封面 / 时长作为曲目信息，来源显示「B 站」；`supportsLyrics: false`，不接第三方歌词。
- 匿名推荐池 = 音乐区排行榜 + 音乐区最新 + 相关推荐按 2:1:1 去重混合，复用 `MusicFeedPool` 轮换与 10 分钟缓存；登录后优先尝试首页推荐过滤音乐区视频，失败回退匿名池，不混入账号收藏夹。匿名 `buvid3` / `buvid4` 存 `bilibili-anonymous.json`，412 刷新重试一次。
- 播放走 `playurl`（`fnval=4048`）：优先 FLAC / 杜比，其次最高码率 DASH 音轨，无 DASH 回退 `durl` 渐进 MP4；播放头带浏览器 UA 与视频 Referer，按 `deadline` 设过期时间。登录后带账号 Cookie，失败回退匿名公开流；不绕过会员 / 充电专属 / 地区限制，不提供试听片段，不调用
  ffmpeg，不写下载历史。
- 推荐歌单用公开视频合集（`ugc_season`）：从音乐区排行榜 / 最新 / 相关视频抽样读取详情提取合集并去重，详情走 `seasons_archives_list` 分页；B 站 tab 保留搜索框，提交搜索提示「B 站暂不支持搜索歌单」且不发请求。
- 榜单内置音乐区总榜 + 11 个音乐子分区榜（原创 / 翻唱 / VOCALOID·UTAU / 演奏 / 音乐现场 / 音乐综合 / MV / 乐评盘点 / 电台 / AI 音乐 / 音乐教学）；总榜走 `ranking/v2`，子分区走 `ranking/region?day=7`；目录不预取封面，详情取首曲封面。
- 登录独立于解析页 B 站 Cookie：`platform_login/providers/bilibili/` 使用官方网页扫码（本地 `qr` + `archive` 生成 PNG）+ 粘贴完整 Cookie 兜底（必须含 `SESSDATA` 与 `bili_jct`），凭据只存 `platform_login:bilibili`。
- 账号库读取收藏夹列表与收藏夹曲目，默认收藏夹按标题「默认收藏夹」识别并排第一（否则列表第一个，无收藏夹时首次收藏自动创建）；红心 = 加入 / 移出默认收藏夹，加歌单 = 选择或新建收藏夹；写操作走 `fav/resource/deal` 与 `fav/folder/add`（CSRF），失败回滚且不自动重放；不做点赞、稍后再看、他人合集。
- 音乐首页新增第六个 tab「B 站」、推荐歌单与榜单新增第四个平台 tab、推荐源面板 / 在线推荐设置页 / 平台登录管理「音乐」同步接入；播放页红心与更多面板加歌单对 B 站曲目同步收藏夹；新增固定样本源 / 登录 / 账号库 / widget 测试并更新三张受影响 golden。

**后果**：B 站与汽水 / QQ / 网易云共用推荐流、推荐歌单、榜单、普通播放器、最近播放与在线缓存；无新增依赖与主题 token。B 站推荐歌单依赖合集抽样发现，数量受可发现合集影响；榜单目录卡片无官方封面使用主题占位；B 站接口均为公开网页接口，平台改版时需同步更新固定样本测试。
---

## ADR-0118 音乐在线平台接入 YouTube：公开 InnerTube、主题搜索与 Cookie 账号库

**背景**：音乐 tab 需要新增第五个在线平台「YouTube」。YouTube 官方 Data API 不提供音频流，播放只能走非官方 InnerTube；项目硬约束禁止 WebView / 本地 JS 引擎，在线播放不调用 ffmpeg、不中转媒体字节，也不绕过会员 / 年龄 / 地区限制。

**决定**：

- 新增 `capabilities/music_feed/sources/youtube/` 独立目录实现 `MusicFeedSource`、`MusicFeedPlaylistSource`、`MusicFeedChartSource`，在 `MusicFeedRegistry` 登记为 `youtube`，名称「YouTube」。
- 一个视频（`videoId`）对应一首歌，不按时长过滤、Shorts 计入；标题 / 频道名 / 缩略图作为曲目信息，来源显示「YouTube」；`supportsLyrics: false`。
- 匿名推荐池 = 主题榜单搜索 + 主题新歌搜索 + 相关推荐按 2:1:1 去重混合，复用 `MusicFeedPool` 10 分钟缓存与轮换；发现列表过滤直播 / 首播。登录后优先用账号喜欢视频 + 播放列表作种子拉相关推荐，失败或为空回退匿名池。匿名 `visitorData` 与轮换计数存 `youtube-anonymous.json`；
  接口返回 400 时从首页刷新公开 API Key / 客户端版本重试一次。
- 播放请求公开 `player` 接口（`ANDROID_VR` 上下文 + 浏览器 UA + `visitorData`），优先 `audio/mp4`（AAC）最高码率，其次 `audio/webm`（Opus），只接受直链 `url`；按 URL `expire` 设过期时间，带客户端 UA / Referer / Origin；登录后带账号
  Cookie 与 `SAPISIDHASH`，失败回退匿名公开流。直播 / 会员 / 年龄 / 地区 / 首播限制映射为可读错误，不提供试听片段，不调用 ffmpeg、不写下载历史。
- 推荐歌单使用公开播放列表搜索（主题轮换 + 关键词搜索 + continuation 分页），详情走 `browse` `VL<playlistId>`；B 站 tab 保留“暂不支持搜索歌单”，YouTube tab 支持搜索。
- 榜单内置 12 个主题榜单（音乐热门 MV / 华语流行 / 欧美流行 / 日韩流行 / 说唱 / 电子 / 摇滚 / 民谣 / 现场 / 新歌 / 经典 / 纯音乐），由公开搜索 + 相关推荐结果生成并缓存，不标榜官方实时榜；目录卡片使用主题占位，详情头部取首曲封面。
- 登录只支持粘贴浏览器 Cookie（必须含 `SAPISID`，保留认证相关最小 Cookie 集），通过 `PlatformManualOnlyLoginProvider` 在登录管理与弹窗中直接提供「粘贴 Cookie 登录」，不显示扫码；保存前请求 `account/account_menu` 校验并读取频道资料，凭据只存
  `platform_login:youtube`。
- 账号库使用 Cookie + `SAPISIDHASH`：喜欢视频（`VLLL`）与 `FEplaylists` 播放列表、`VL<playlistId>` 歌单曲目分页；写操作走 `like/like` / `like/removelike`、`playlist/create`、`browse/edit_playlist`（加 / 移除视频），
  失败回滚且不自动重放；不做稍后再看、订阅、评论，不删除 / 重命名歌单。
- 音乐首页新增第七个 tab「YouTube」、推荐歌单与榜单新增第五个平台 tab；推荐源面板 / 在线推荐设置页 / 平台登录管理同步接入；播放页红心与更多面板加歌单对 YouTube 曲目同步喜欢视频与歌单。YouTube 参与最近播放与自动在线缓存。
- 新增固定样本源 / 登录 / 账号库 / widget 测试并更新三张受影响 golden；无新增依赖与主题 token。

**后果**：YouTube 与现有在线平台共用推荐流、推荐歌单、榜单、普通播放器、最近播放与在线缓存；推荐列表 / 播放依赖非官方 InnerTube 接口，平台改版或机器人校验时可能失效，需要在 `sources/youtube/` 内更新固定样本与解析；匿名播放遇到机器人登录验证时提示粘贴 Cookie；账号写接口需用真实账号在真机回归。Web
端按现有规则隐藏音乐模块与登录。
