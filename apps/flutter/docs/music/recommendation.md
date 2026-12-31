# 推荐源与发现

返回 [`README.md`](README.md)。这里包含推荐源目录与扩展约定、本地推荐源、自定义授权音源、统一音乐页「歌单」「榜单」两个顶部 tab 内嵌的推荐歌单与榜单。播放器行为见 [`player.md`](player.md)，各在线平台见 [`platforms/`](platforms/)。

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

来源 id 为 `local`，名称「本地」，实现位于 `lib/capabilities/music_feed/sources/local/`：`local_source.dart`（`LocalMusicFeedSource`）负责读取目录与口味信号，`local_recommender.dart` 负责权重计算与加权随机排序；不发起网络请求，本地音乐库、
下载历史与口味数据通过 `AppShell` 注入的回调提供，`music_feed` 不反向依赖 `features`。

- 合并本地音乐库已扫描歌曲（`MusicLibraryController.items`）与已下载音频（`MediaTaskStore` 历史），按 `progressKey` 去重；
- 按本地口味信号计算权重后做加权随机排列（无放回，当前播放列表内不重复）：基础 `1.0`；收藏 `+4.5`；每加入 1 个歌单 `+1.2`（最多 3 个）；播放次数 `log2(1 + 次数) × 1.0`（封顶 `+4.0`）；完播率 `+1.5 × 完播/播放`；跳过率 `-2.0 × 跳过/(播放+跳过)`；「少推荐」权重 `× 0.08`；
  最近播放 6 小时 / 24 小时 / 7 天内分别 `× 0.35 / 0.55 / 0.8`；从未播放 `+1.2`，超过 30 天未播 `+0.5`；最后乘 `0.6–1.4` 随机扰动，用指数竞赛（`-ln(U) / weight` 升序）生成顺序；首次取 9 首，之后每次补 6 首时按最新口味重新加权随机，排除当前播放列表内已有歌曲；
  曲库全部出现过后重新生成一轮继续循环（历史里允许保留同一首歌的旧位置），只有一首歌时循环该曲；每次打开软件、切换来源或重新选择本地源都会重新生成首批；
- 本地收藏、歌单与播放统计保存在 `<support>/music-taste.json`（`MusicTasteStore` / `MusicTasteController`）：收藏列表、本地歌单（id / 名称 / 曲目快照）、按 `progressKey` 记录的播放次数 / 完播次数 / 跳过次数 / 最近播放 / 最近跳过 / 少推荐；
  会话在本地或已下载曲目真正开始播放时计数一次（暂停继续不重复），自然播完记完播，播放不到 30% 手动切歌记跳过，远程曲目不记录；
- 仿汽水与经典播放器的「喜欢 / 收藏」对本地与已下载曲目真实切换（实心图标 + 强调色）；「加歌单」支持选择已有本地歌单或新建歌单并去重加入；「少推荐」可切换负反馈；在线歌曲仍保持占位提示；
- 首页「收藏」标签展示真实收藏列表并可播放 / 取消收藏；「我的」标签展示本地歌单，`+` 新建歌单，点击进入 `MusicPlaylistPage` 查看 / 播放 / 移除歌曲 / 删除歌单；
- 以仿汽水滑动窗口队列播放，保留进度与最近播放；不写会话快照（启动后按来源重新生成推荐）；
- 启动时不主动弹媒体权限：先用本地缓存与已下载音频，无权限 / 无歌曲时显示空态和「本地音乐」「已下载音乐」入口；
- 从本地音乐页授权 / 扫描后返回，若当前为本地源且队列为空会自动刷新本地推荐队列；
- 本地来源不显示在线「为你推荐」空态按钮。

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

## 音乐 tab 推荐歌单

统一音乐页「歌单」顶部 tab 内嵌 `RecommendedPlaylistsPage(embedded: true)`（去掉原标题与返回键，点具体歌单仍进详情页），展示五个已接入平台各自的**公开匿名推荐歌单**（不读账号私有歌单；账号收藏 / 自建歌单在音乐 tab「我的」的平台歌单区「汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube」标签）。「榜单」顶部 tab 内嵌 `ChartsPage(embedded: true)`（见下节）。

- **页面**：顶部标题栏（返回 / 推荐歌单 / 换一批）、搜索行（`PixelTextField` + 「搜索」按钮，输入非空时显示清除 ×）与「汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube」五个平台 tab（`PixelChipTabs`：每项按内容宽度展开的独立标签，放不下时左右滑动，
  不再缩小文字硬塞进一屏）整体固定不随内容滚动，只有下方内容区独立滚动；键盘弹出只压缩内容区。每 tab 的推荐与搜索状态（关键词 / 结果 / 翻页位置 / 加载更多 / 错误）按会话在内存中独立保留，切 tab 恢复该 tab 上次视图且不自动请求，搜索框文本跟随当前 tab 关键词。搜索按钮与键盘回车触发搜索，不实时搜索；空 /
  纯空格提示「请输入搜索关键词」不改动列表；清除 × 清空关键词并回到该 tab 推荐列表（推荐已加载页与 offset 保留）；新搜索整批替换搜索结果并回顶；搜索模式隐藏「换一批」。2 列封面网格（封面 / 标题两行 / 歌曲数，网易云有播放量时显示播放量），封面缺失显示主题占位块。所有封面（歌单卡片 `PixelThumb` 与曲目
  `MusicArtwork`）都走 `headers.set` 写入请求头的封面 provider（`PixelImage` 不再用 `Image.network` 的 `headers.add`），避免网易云 CDN 因默认 Dart UA 或重复 UA 返回 403。右侧「换一批」只作用于推荐列表：按当前 offset 取下一批整批替换（没有更多时回
  0），清空已追加页；三个平台都可能换不出新内容，此时轻提示「暂时没有更多歌单」并不改动列表。底部「查看更多」推荐与搜索共用：按平台接口返回一页去重追加（QQ 推荐 `From` 20 张 / 页、QQ 搜索按 `page_num` 20 张 / 页、网易云推荐与搜索 20 张 / 页、汽水搜索按 `cursor` 20 张 / 页；汽水推荐
  `discover/mix` 无游标，每次约 8–10 张随机，去重后新增为 0 时自动重试一次，仍为 0 只轻提示「暂时没有更多歌单」并保留列表与按钮，不标记到底）；加载中按钮禁用，加载更多失败保留列表并底部显示错误与「重试」，`hasMore=false` 底部显示「没有更多歌单了」。加载失败显示错误态与「重试」，搜索错误保留关键词且不影响推荐状态；
  切换 tab 即时生效并持久化到 `<support>/music-playlists-tab.json`，下次进入回到上次平台。
- **歌单详情**：卡片点开进入 `RecommendedPlaylistPage`，头部为封面 / 标题 / 歌曲数 / 作者 / 描述（有才显示），提供「播放全部」；曲目列表复用 `MusicTrackTile`，点某首从该首开始播放整张歌单，曲目行「更多」只有「下一首播放」；首屏 100 首，平台还有更多时底部「加载更多」。歌单只读，不提供收藏 /
  关注 / 下载到下载目录。
- **能力层**：`music_feed_playlists.dart` 定义可选接口 `MusicFeedPlaylistSource`（`fetchPlaylists` / `searchPlaylists` / `fetchPlaylistTracks`）与 `MusicFeedPlaylist` / `MusicFeedPlaylistPage`
  / `MusicFeedPlaylistTrackPage`；`MusicFeedPlaylistPage` 新增可选 `nextCursor` 供游标 / 页号翻页。汽水 / QQ / 网易云 / B 站 / YouTube 五个源各自实现，`MusicRecommendationController` 用独立音源实例（与推荐流、
  账号库播放解析分开）转发列表、搜索与详情请求；`session/music_playlists_controller.dart` 持有五个 tab 的推荐与搜索独立状态、加载 / 搜索 / 清除 / 查看更多 / 换一批 / 会话内缓存 / QQ 缺封面补抓（覆盖推荐与搜索结果）/ tab 记忆。
- **汽水**：PC 公开 `POST https://api.qishui.com/luna/pc/discover/mix`（`block_type=discover_playlist_mix`）解析 `inner_block[].resources[].entity.playlist`（标题 / 封面 `url_cover` / 简介 /
  `count_tracks`，`has_more` 决定能否换一批），失败回退 App `POST beta-luna.douyin.com/luna/discover` 的推荐歌单块（数量少）；歌单歌曲用 App `luna/playlist/detail`（`playlist_id` + `cursor` + `count`，
  `next_cursor` 翻页），失败回退 PC `luna/pc/playlist/detail`。歌单搜索 `GET https://api.qishui.com/luna/pc/search/playlist`（`aid=386088&device_platform=web&channel=pc_web&q=&cursor=`，解析
  `result_groups[].data[].entity.playlist`，`next_cursor` / `has_more` 翻页，空结果返回空列表不报错）。
- **QQ**：匿名 `music.playlist.PlaylistSquare / GetRecommendFeed`（`From` / `Size`）列表自带 `basic.cover` 对象（`medium_url` / `big_url` / `small_url`，统一升级 HTTPS）、`song_cnt` 与 `creator.nick`，
  首屏直接出封面 / 歌曲数 / 作者；个别缺封面时后台按 `uniform_get_Dissinfo` 的 `dirinfo`（`picurl` / `songnum` / `host_nick` / `desc`）并发 2 张按固定待补 id 列表补齐（不漏项），失败保留占位。歌单歌曲用同一详情接口的 `songlist`（`song_begin` /
  `song_num` 分页）；曲目专辑封面地址用 QQ 主站同域的 `https://y.qq.com/music/photo_new/T002R300x300M000{album.mid}.jpg`（与 `y.gtimg.cn` 同一张图，封面 provider 在主域名失败时自动回退到另一域名），封面请求统一带浏览器 `User-Agent` 与
  `Referer: https://y.qq.com/`。歌单搜索匿名 `music.search.SearchCgiService / DoSearchForQQMusicDesktop`（PC 端网页 `comm`：`ct=19` / `cv=2276` / `tmeAppID=qqmusic`，`search_type=3`、
  `remoteplace=sizer.newclient.playlist`、`num_per_page`、`page_num` 从 1 开始，按页号游标翻页），解析 `data.body.songlist.list` 的 `dissid` / `dissname`（剥离 `<em>` 高亮）/ `imgurl`（升级 HTTPS、带封面头）/
  `song_count` / `listennum` / `creator.name` / `introduction`，空结果返回空列表不报错。
- **网易云**：匿名 `GET /api/personalized/playlist?limit=&offset=` 返回 id / 名称 / 封面 / 播放量 / 歌曲数；歌单详情 `GET /api/v6/playlist/detail?id=&n=100000&s=8` 取 `trackIds` 顺序，本机按 100 首切片，再用
  `/api/v3/song/detail` 每批 100 首补曲目（接口忽略 `offset`，分页在客户端完成）。歌单搜索 `GET /api/search/get/web?s=&type=1000&limit=&offset=&total=true`，解析 `result.playlists`（`coverImgUrl` 升级 HTTPS、带封面
  UA 头、`trackCount` / `playCount` / `creator.nickname` / `description`），按 `result.playlistCount` 判断 `hasMore`，空结果返回空列表不报错。
- **播放**：曲目转换成 `MusicTrack(remote: RemoteMusicInfo(id, sourceId, streamUrl: ''))`，播放时由普通播放器的 `refreshRemoteTrack`（`resolveLibraryPlayback`）匿名解析并处理过期刷新；汽水 / QQ / 网易云沿用现有规则：免费歌曲完整播放、
  无权益 / 会员歌曲播放公开试听片段并标记「试听」；B 站直接播放公开视频音频流，无试听片段、写共享最近播放并按规则在线缓存；YouTube 直接播放公开音频流，无试听片段、写共享最近播放并按规则在线缓存，不写本地进度与会话快照。
- **边界**：不登录、不读账号歌单、不跨源回退（某平台接口失败只在该 tab 显示错误并可重试）；搜索只搜平台公开歌单、不清空或混入推荐列表、不落盘；汽水推荐歌单数量由平台决定（约 8–10 张 / 批，可能只有个位数），查看更多是再取随机批并去重，不伪造条目、不混入榜单与电台。

- **B 站**：推荐歌单使用从音乐区排行榜 / 最新 / 相关视频中发现的公开合集（`ugc_season`），卡片显示合集名 / UP 主 / 集数，详情按 30 条分页并支持加载更多；B 站没有公开合集搜索接口，tab 保留搜索框但提交搜索时轻提示「B 站暂不支持搜索歌单」且不发网络请求；搜索模式、换一批、查看更多与上次 tab 记忆沿用现有控制器。
- **YouTube**：推荐歌单使用公开播放列表搜索（主题轮换 + 关键词搜索 + continuation 翻页），详情走 `browse` `VL<playlistId>` 分页；tab 支持关键词搜索，空结果 / 错误沿用现有控制器。

## 音乐 tab 榜单

统一音乐页「榜单」顶部 tab 内嵌 `ChartsPage(embedded: true)`（去掉原标题与返回键，点具体榜单仍进详情页），展示五个已接入平台各自的**公开匿名榜单目录**（不读账号私有数据；不搜索、不换一批、不落盘）。

- **页面**：顶部标题栏（返回 / 榜单）与「汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube」五个平台 tab（`PixelChipTabs`：唯一的独立标签可横向滑动，恢复上次 tab 时自动滚进视野）固定不随内容滚动，只有下方内容区独立滚动；2 列封面网格（封面 / 标题 / 副标题：更新说明或歌曲数，QQ
  无歌曲数时显示播放量，汽水无更新信息时显示简介），缺封面显示主题占位块。每个 tab 首次进入时请求一次全量目录，页面先展示前 8 个，底部「查看更多」每次从内存追加下一批 8 个、不再发网络请求，目录取完后显示「没有更多榜单了」；汽水只有 4 个内置榜，直接到底。切 tab 各自保留已展开批次且不重复请求，退出榜单页再进重新拉目录；上次平台 tab
  单独持久化到 `<support>/music-charts-tab.json`。加载失败在内容区显示错误与「重试」；空目录显示空态；切换 tab 回顶。
- **榜单详情**：卡片点开进入 `ChartDetailPage`，头部为封面 / 榜单名 / 歌曲数 / 更新说明 / 描述（有才显示），提供「播放全部」；曲目按名次显示序号（1、2、3…，前 3 名用强调色，不显示升降 / 上榜周数），点某首从该首开始播放整张已加载榜单，曲目行「更多」只有「下一首播放」；首屏 100 首，
  平台还有更多时底部「加载更多」，名次延续。榜单只读，不提供收藏 / 关注 / 下载到下载目录。
- **能力层**：新增 `music_feed_charts.dart` 定义可选接口 `MusicFeedChartSource`（`fetchCharts` / `fetchChartTracks`）与 `MusicFeedChart` / `MusicFeedChartPage` / `MusicFeedChartTrackPage`；汽水 / QQ
  / 网易云 / B 站 / YouTube 五个源各自实现，`MusicRecommendationController` 用独立音源实例（与推荐流、推荐歌单、账号库播放解析分开）转发目录与详情；`session/music_charts_controller.dart` 持有五个 tab 的目录状态、8 个一批展示 / 追加、加载失败重试、上次 tab
  记忆。
- **网易云**：`GET /api/toplist` 一次返回 66 个榜单（含 id / 名称 / 封面 / 更新频率 / 歌曲数 / 播放量 / 描述）；目录把飙升榜（`19723756`）/ 新歌榜（`3779629`）/ 原创榜（`2884035`）/ 热歌榜（`3778678`）显式置顶，其余按接口原顺序全量保留。榜单详情复用
  `/api/v6/playlist/detail?id=&n=100000&s=8` 的 `trackIds` 顺序并按 100 首客户端切片，再用 `/api/v3/song/detail` 分批补曲目。
- **QQ**：匿名 `GET c.y.qq.com/v8/fcg-bin/fcg_myqq_toplist.fcg` 一次返回 25 个榜单（`topTitle` / `picUrl` 升级 HTTPS / `listenCount` / Top3 歌曲名），过滤没有可播放歌曲的「巅峰榜·MV」（201）与「有声榜」（75）后剩 23 个；
  把热歌（26）/ 流行指数（4）/ 新歌（27）/ 飙升（62）四个巅峰榜核心置顶，其余原顺序保留；封面请求带浏览器 `User-Agent` 与 `Referer: https://y.qq.com/`。详情走 `musicToplist.ToplistInfoServer / GetDetail`（`topId` / `offset` /
  `num`），按 `data.data.totalNum` 判断 `hasMore` 并解析 `songInfoList`。
- **汽水**：匿名接口没有公开榜单目录，内置 4 个公开可用官方榜（热歌榜 `7036274230471712007` / 新歌榜 `7060812597884869927` / 欧美榜 `7061475546400005410` / 音乐人歌曲榜 `7415959718721494311`），卡片封面内置已实测可加载的官方封面静态地址（失败回退占位），
  简介来自内置官方说明；详情 `GET /luna/pc/charts/{id}` 解析 `chart.track_ranks[]` 顺序，按 `offset` / `limit` 切片返回（单榜 27–50 首）。
- **播放**：曲目转成 `MusicTrack(remote: RemoteMusicInfo(id, sourceId, streamUrl: ''))`，播放时沿用普通播放器的 `refreshRemoteTrack` 匿名解析与过期刷新；免费歌曲完整播放、无权益 / 会员歌曲播放公开试听片段并标记「试听」、写共享最近播放并按规则在线缓存，
  不写本地进度与会话快照。
- **边界**：不登录、不读账号私有数据、不做收藏 / 关注 / 下载榜单、不跨源回退、不伪造条目；某平台接口失败只在该 tab 显示错误并可重试；榜单详情为空 / 失败在该详情页显示错误与重试。

- **B 站**：内置 12 个榜单（音乐区总榜 + 11 个音乐子分区榜），总榜走 `ranking/v2?rid=3`，子分区榜走 `ranking/region?rid=&day=7`；目录卡片不预取封面，使用主题占位与说明副标题，详情头部取该榜第一首曲目封面；曲目按视频名次展示，不显示升降 / 周数，首屏 100 首并可加载更多。
- **YouTube**：内置 12 个主题榜单（音乐热门 MV / 华语流行 / 欧美流行 / 日韩流行 / 说唱 / 电子 / 摇滚 / 民谣 / 现场 / 新歌 / 经典 / 纯音乐），由公开搜索 + 相关推荐结果生成并缓存（不标榜官方实时榜）；目录卡片使用主题占位，详情头部取第一首曲目封面，首屏 100 首并可加载更多。
