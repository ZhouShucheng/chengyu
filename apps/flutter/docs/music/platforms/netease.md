# 网易云音乐

返回 [`../README.md`](../README.md)；登录与账号库公共约定见 [`../accounts.md`](../accounts.md)。

## 内置网易云音乐推荐与账号库

来源 id 为 `netease`，显示「网易云音乐」，不需要服务地址或 Token。匿名可读取每日推荐、推荐新歌与轮换榜单，过滤无法匿名播放的付费专辑；播放地址走公开接口：未登录或账号无权益时免费歌曲完整播放、会员歌曲返回公开 30 秒试听片段并标记「试听」，公开 LRC 歌词。可选扫码登录：登录后播放请求携带本人账号 Cookie，
账号权益内歌曲走官方普通播放接口完整播放，无权益 / 失效 / 无地址回退匿名静态参数试听；并同步账号收藏与歌单。不调用特殊 VIP 整曲接口，不做 DRM / 音频解密。

- 推荐池：每日推荐 `GET https://music.163.com/api/v3/discovery/recommend/songs`（`data.dailySongs`；登录后携带账号 Cookie 获取个性化每日推荐，失败或为空回退匿名请求）；推荐新歌
  `GET https://music.163.com/api/personalized/newsong?limit=100`（`result[].song`）；榜单 `GET https://music.163.com/api/v6/playlist/detail?id=<榜单ID>&n=100`（`playlist.tracks`，按轮换计数在飙升榜
  `19723756` / 新歌榜 `3779629` / 原创榜 `2884035` / 热歌榜 `3778678` 之间切换）。三类歌曲按 2 份每日推荐 : 1 份新歌 : 1 份榜单去重混合；过滤 `fee == 4` 等无公开地址的付费专辑，保留免费（`fee=0/8`）与可试听的会员歌曲（`fee=1`）；
- 匿名身份与轮换：`<support>/netease-anonymous.json` 只保存轮换计数，每次重新加载推荐池递增计数，用于切换榜单并按 `rotation × 9` 旋转推荐池起点，实现「换一批」；候选池复用 `MusicFeedPool` 的 10 分钟缓存、游标分页、排除 id；登录状态变化后下一次加载检测凭据变化重新生成候选池；
  单个子接口失败时使用剩余来源，全部失败提示「网易云音乐暂时不可用，请稍后重试」；
- 扫码登录：使用新版网易云 PC 客户端协议，`POST https://interfacepc.music.163.com/eapi/login/qrcode/unikey`（`type=5`，eapi 加密，带 `os=pc` / `appver` / `deviceId` / `requestId=0` / `osver` 头与 Cookie，
  `e_r=false` 取明文响应）获取 `unikey`，二维码内容为 `https://st.music.163.com/st/platform/scanlogin?codekey=<unikey>&chainId=v1_<deviceId>_pc_login_<ms>&hdw_device=pc&hdw_appid=pc&hitExp=1`，
  客户端用纯 Dart `qr` 依赖生成矩阵并用 `archive` zlib 编码为 PNG data URL（不请求第三方二维码服务）；轮询 `POST https://interfacepc.music.163.com/eapi/login/qrcode/client/login`（`key, type=5`）映射 `800` 过期 / `801`
  等待 / `802` 已扫码 / `803` 成功；成功后从响应 `cookie` 与 `Set-Cookie` 提取 `MUSIC_U`、`__csrf`（缺失时补生成），并请求 `GET /api/nuser/account/get` 读取 `userId` / `nickname` / `vipType` 作为账号资料。旧版
  `music.163.com` + `type=1` 接口已触发网易风控（扫码确认后返回 `8821`「请切换其他登录方式或升级新版本再试」或 `-462`），不再使用；风控码统一提示稍后重试 / 切换网络 / 使用粘贴 Cookie 登录并停止轮询。扫码被风控拦截时可在扫码弹窗点「粘贴 Cookie 登录」，粘贴浏览器登录
  `music.163.com` 后的 `MUSIC_U` 或整段 Cookie（含可选 `__csrf`，缺失补生成），校验 `/api/nuser/account/get` 资料后保存同一保险库。凭据（`MUSIC_U` / `__csrf` / `uid` 等）只保存到保险库 `platform_login:netease`；扫码 Cookie 不走
  `/login/refresh`，失效后重新扫码；
- 账号库：`netease_account.dart` 读取 `GET /api/user/playlist?uid=&limit=&offset=&includeVideo=true`（`specialType == 5` 识别「我喜欢的音乐」，`creator.userId == uid` 区分自建与收藏歌单），
  `GET /api/v6/playlist/detail?id=&n=100000&s=8` 获取完整 `trackIds` 顺序，再按每批 100 首调用 `GET /api/v3/song/detail?c=[{"id":...}]` 补歌曲详情并按页返回；`GET /api/song/like/get?uid=` 读取红心 id
  集合补全初始收藏状态；写接口通过 `netease_crypto.dart` 的 weapi 请求加密（AES-128-CBC 两次 + RSA，仅用于账号读写请求，不用于音频解密）并附带现代 Web 身份（浏览器 UA、Cookie `os=web` / `__remember_me` / `_ntes_nuid` / `_ntes_nnid` /
  `WEVNSM` / `WNMCID` / `deviceId` / `ntes_kaola_ad` / `NMTID`，payload 含 `csrf_token` 与 `e_r=false`；`deviceId` 登录时写入凭据，旧凭据缺失时从 `MUSIC_U` 稳定派生 52 位十六进制标识）：`/weapi/song/like` 红心 /
  取消（`alg=itembased, trackId, userid, like, time=3`）、`/weapi/v1/playlist/manipulate/tracks` 加 / 删歌（`op=add|del, pid, trackIds=JSON数组, imme=true`，返回 `512` 时按官方行为把 id 列表重复一遍重试一次，
  `502` 视为已存在）、`/weapi/playlist/create` 新建歌单（`name, privacy=0, type=NORMAL`）；`301/302` 登录失效、`405` 操作频繁、`-460/-462` 风控提示稍后再试或切换网络、`400/401` 歌曲不可操作按错误映射提示；写操作不自动重试；
- 播放地址：`GET https://music.163.com/api/song/enhance/player/url?id=<id>&ids=[<id>]&br=128000`；未登录只带桌面 UA、`Referer: https://music.163.com/` 与静态客户端参数 `Cookie: os=pc; appver=8.9.70`（非账号
  Cookie），免费歌曲返回完整 128k MP3，会员歌曲返回公开 30 秒试听片段并带 `freeTrialInfo`，解析为 `preview: true`（同时兼容 `fee == 1` 且时长不超过 61 秒的试听响应）；登录后请求携带 `MUSIC_U` / `__csrf` 与静态参数，账号权益内完整播放，无地址 / 登录失效 /
  无权益回退一次匿名静态参数请求；无地址或 `code == -110` 时提示「该歌曲需要会员或暂无版权，暂不支持播放」；媒体地址统一 `http` 升级为 `https` 并校验 `.music.126.net` 域名白名单，按响应 `expi` 设置 `expiresAt` 过期前自动刷新；
- 封面：专辑封面使用网易云 CDN 地址并统一升级为 HTTPS；CDN 拒绝 Dart 默认 `User-Agent`（403），因此在线推荐条目携带浏览器 UA 封面请求头（`MusicFeedItem.coverHeaders` → `MusicTrack.coverHeaders`），由 `capabilities/music_artwork/`
  的图片 provider 用 `headers.set` 加载（Flutter 内置 `NetworkImage` 的 `add` 会因重复 `user-agent` 抛异常）；Web 端委托浏览器 `NetworkImage`；播放页、队列、迷你条与封面取色 / 氛围底共用同一 provider；
- 歌词：`GET https://music.163.com/api/song/lyric?id=<id>&lv=1&kv=1&tv=-1`，读取 `lrc.lyric` 并由共享 `shared/music_feed_lrc.dart` 解析为行级时间轴（与 QQ 共用 LRC 解析，支持一行多时间标签）；同一音源实例内缓存最近 24 首，无歌词返回
  null，网络 / 格式错误抛 `MusicFeedException` 供播放页重试；
- 账号库控制器与界面：`features/music/session/netease_account_library_controller.dart` 只在会话内存缓存，不写 `music-taste.json`，登录变化自动加载 / 退出清空，支持刷新去重、加载更多、手动重试、收藏乐观回滚与歌单数量校正；统一音乐页「我的」tab 平台歌单区在「QQ 音乐」后提供
  tab「网易云音乐」（横向滚动，未登录登录空态；登录后收藏 / 歌单二级切换、刷新；收藏列表播放 / 下一首 / 取消收藏 / 加载更多 / 重试；歌单列表含「我喜欢的音乐」「我创建的歌单」「收藏的歌单」；歌单详情支持播放 / 自建歌单移除 / 喜欢歌单取消收藏；`+` 可新建网易云歌单）；
  仿汽水播放页收藏与更多面板加歌单对网易云曲目同步账号（未登录先扫码登录，加歌单列出「我喜欢的音乐」、自建歌单与新建歌单，收藏歌单只读）；普通播放器播放网易云账号库曲目时通过音源动态读取登录凭据解析播放地址（无权益回退公开试听），不写本地历史 / 会话快照；
- 界面与边界：仿汽水播放页歌词区与全屏歌词面板、歌名旁「试听」标签、曲目信息弹窗沿用现有通用逻辑；推荐源面板账号行、平台登录管理（全部 / 音乐）与在线推荐设置页均提供网易云音乐账号入口；登录请求 eapi 与账号写接口 weapi 仅用于登录 / 账号请求，不调用 VIP 整曲接口、不做音频解密；Web 端按现有保险库能力禁用登录 / 账号库，
  匿名推荐与歌词仍可用。
