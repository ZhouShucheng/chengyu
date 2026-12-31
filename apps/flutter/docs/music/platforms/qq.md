# QQ 音乐

返回 [`../README.md`](../README.md)；登录与账号库公共约定见 [`../accounts.md`](../accounts.md)。

## 内置 QQ 音乐公开推荐与账号库

来源 id 为 `qq`，显示「QQ 音乐」，不需要服务地址或 Token。推荐池匿名读取公开推荐歌单、推荐新歌与热歌榜，播放地址也无需登录：免费歌曲播放完整普通音频，会员 / 无权限歌曲回退公开 60 秒试听片段并标记「试听」；账号库与账号权益内完整歌曲需要可选 QQ 扫码登录；客户端不调用 VIP 整曲或加密音频接口。

- 推荐池：公开推荐歌单 `POST music.playlist.PlaylistSquare/GetRecommendFeed`（`From=0&Size=20`）→ 歌单详情 `music.srfDissInfo.aiDissInfo/uniform_get_Dissinfo`；推荐新歌
  `POST newsong.NewSongServer/get_new_song_info`（类型按轮换计数在 5 最新 / 1 内地 / 2 欧美 / 6 港台 / 4 韩国 / 3 日本之间切换）；歌单与新歌按 2:1 去重混合，全部失败时回退热歌榜
  `musicToplist.ToplistInfoServer/GetDetail`（`topId=26`）。登录后优先尝试 `music.radioProxy.MbTrackRadioSvr/get_radio_track`（单次 `num=5`，接口每次最多返回 5 首且无游标）：按当前需要的 9 / 6 首循环取多批，按 MID
  去重并保留未消费余量，持续保持可补歌；首次拿不到足够新歌或失败时回退公开池，后续补歌失败保留当前队列并可重试；
- 匿名身份与轮换：`<support>/qq-anonymous.json` 持久化 10 位随机 `guid` 与轮换计数，每次重新加载推荐池递增计数用于轮换歌单 / 新歌类型；生成 / 读取时避开平台会拒绝的测试值（如 `1234567890`，匿名 vkey 会返回 code 1000）；候选池复用 `MusicFeedPool` 的 10 分钟缓存、
  游标分页、排除 id 与「换一批」；
- 播放地址：无需登录；匿名请求使用 `comm.uin=0`、`param.uin=0`、`loginflag=0` 且不带 Cookie，登录后附加 Cookie 与 `comm.uin/authst`（`loginflag=1`）；
  `POST music.vkey.GetVkey/UrlGetVkey`（`guid/songmid/songtype/uin/loginflag/platform=20/filename`），失败回退 `vkey.GetVkeyServer/CgiGetVkey`；按 `M500{mediaMid}{mediaMid}.mp3`、
  `C400...m4a` 依次尝试普通音频流，完整音频无地址时回退公开试听文件 `RS02{mediaMid}.mp3`（单个 `media_mid`）并标记 `preview: true`；`mediaMid` / `size_try` 缺失时先查 `music.trackInfo.UniformRuleCtrl/CgiGetTrackInfo`，
  `size_try == 0` 跳过试听；仍无地址时提示「该歌曲需要会员或暂无版权，暂不支持播放」；只播放平台普通音频 / 公开试听流，不请求加密格式，不解密音频；CDN 地址校验 HTTPS 与 QQ 域名白名单，播放请求头带桌面 UA 与 `Referer: https://y.qq.com/`；
- 歌词：优先 `POST music.musichallSong.PlayLyricInfo/GetPlayLyricInfo`（兼容 Base64 LRC），失败回退公开
  `GET https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=...&format=json&nobase64=1`；`qq_lyrics.dart` 解析 `[mm:ss.xx]` 行级时间轴（支持一行多时间标签），同一音源实例内缓存；无歌词返回 null；
  仿汽水播放页的两行歌词与全屏歌词面板对 QQ 在线曲目同样生效；
- 登录：`capabilities/platform_login/providers/qq/qq_login_provider.dart` 实现 QQ 扫码登录：先 GET 官方 `xlogin` 页面建立会话并取 `pt_login_sig` 等 Cookie，再经官方 xui 代理通道
  `xui.ptlogin2.qq.com/ssl/ptqrshow` 取 PNG + `qrsig`（直连 `ssl.ptlogin2.qq.com` 生成的二维码会被手机 QQ 拒绝），每 2 秒用 `xui.ptlogin2.qq.com/ssl/ptqrlogin`（带 `login_sig`、`pt_uistyle=40`、
  `js_ver=26111016` 与会话 Cookie）查询等待 / 已扫描 / 过期 / 取消；确认后使用回调 `check_sig` 地址（校验 HTTPS、主机与路径）→ 302 到 `graph.qq.com/oauth2.0/login_jump` 收集 `p_uin` / `p_skey` / `pt_oauth_token`（忽略空值与
  `Max-Age=0` 的删除项，避免覆盖有效 `p_skey`）→ `graph.qq.com/oauth2.0/authorize` 取 code（随机 `state` 并校验；表单保留 `switch=` 空值）→ `QQConnectLogin.LoginServer/QQLogin` 换 `musicid` + `musickey`；
  凭据（`uin` / `musicKey` / `loginType` / 资料）只存保险库 `platform_login:qq`，不打印、不回显；二维码约 2 分钟有效、2 秒只查状态不自动刷新、过期手动刷新；`fetchProfile` 读取 `fcg_get_profile_homepage.fcg`，登录失效映射 `AUTH_EXPIRED`
  并清理登录态；第一版只支持 QQ 扫码，微信扫码后续再评估；
- 账号库：`qq_account.dart` 的 `QqAccountApi` 使用登录 Cookie 读取 `fcg_user_created_diss`（自建歌单，缺失时合成「我喜欢的音乐」入口）、`fcg_get_profile_order_asset.fcg`（收藏歌单，隐私错误按空列表处理）、
  `music.srfDissInfo.DissInfo/CgiGetDiss`（`dirid=201` 我喜欢的音乐）、`uniform_get_Dissinfo`（普通歌单曲目，`song_begin/song_num` 分页）与 `SongFavRead/IsSongFanByMid`（收藏状态）；写操作中，红心 / 取消红心走
  `u.y.qq.com/cgi-bin/musics.fcg` 的 `PlaylistDetailWrite/AddSonglist|DelSonglist`（`dirId=201`，zzc 签名 + ag-1 AES-128-GCM 请求加密；与普通接口共用同一官方域名，避免 `u6.y.qq.com` 在部分网络解析到不可用节点导致 TLS
  握手失败），自建歌单加歌 / 移出歌单走登录态 `musicu.fcg` 的 `AddSonglist/DelSonglist`（`dirId/tid/dirName/v_songInfo`）；收藏歌单只读，不提供 App 内新建歌单（需在 QQ 音乐 App 创建后刷新）；写操作失败回滚且不自动重试；
- 账号库控制器与界面：`features/music/session/qq_account_library_controller.dart` 只在会话内存缓存，不写 `music-taste.json`，登录变化自动加载 / 退出清空，支持刷新去重、加载更多、手动重试、收藏乐观回滚与歌单数量校正；统一音乐页「我的」tab 平台歌单区在「收藏 / 汽水音乐」后提供
  tab「QQ 音乐」（横向滚动，未登录登录空态；登录后收藏 / 歌单二级切换、刷新；收藏列表播放 / 下一首 / 取消收藏 / 加载更多 / 重试；歌单列表含「我喜欢的音乐」「我创建的歌单」「收藏的歌单」；歌单详情支持播放 / 自建歌单移除 / 喜欢歌单取消收藏）；仿汽水播放页收藏与更多面板加歌单对 QQ 曲目同步账号（未登录先扫码登录，
  加歌单只列「我喜欢的音乐」与自建歌单）；普通播放器播放 QQ 账号库曲目时用当前登录凭据解析播放地址（无权益回退公开试听），不写本地历史 / 会话快照；
- 边界：QQ 登录凭据仅用于登录后的播放地址、账号库与用户主动触发的账号写请求；匿名播放只请求公开 vkey / 公开试听片段且不携带 Cookie；`qq_crypto.dart` 的 zzc / ag-1 仅用于账号写请求，不用于音频解密；不调用 VIP 整曲、加密音频或第三方代理解析；Web 端按现有保险库能力禁用登录 / 账号库 / QQ 播放，
  匿名推荐与歌词仍可用。
