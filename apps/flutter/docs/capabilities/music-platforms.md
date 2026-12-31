# 音乐平台推荐源与账号库

汽水、QQ 音乐、网易云音乐、B 站与 YouTube 的推荐源、播放 / 试听与官方账号库能力。公共播放器、缓存、歌词、推荐歌单 / 榜单与本地音乐见 [`music.md`](music.md)；协议与播放器行为见 [`../music/README.md`](../music/README.md)。

## 汽水音乐账号库

- **Android**：已实现：统一音乐页「我的」tab 平台歌单区提供「汽水音乐」标签（与收藏 / QQ 音乐 / 网易云音乐 / B 站 / YouTube 并列），专门展示与管理官方账号收藏与歌单（界面统一显示「汽水音乐」，账号数据全平台通用同步，仅接口调用来自车机开放平台）；未登录显示登录空态与扫码登录按钮；登录后顶部「收藏 /
  歌单」二级切换（`PixelSegmented`）与刷新（车机协议不支持新建歌单，汽水 tab 不显示 `+`）；收藏列出官方「我喜欢的音乐」曲目（播放 / 下一首播放 / 取消收藏 / 加载更多 / 重试），歌单列出「我喜欢的音乐」入口、「我创建的歌单」（为空时提示在汽水音乐 App 创建后刷新）、只读「系统歌单」（如 `type == 4`
  的「抖音收藏的音乐」）与只读「收藏的歌单」，点击进入 `SodaPlaylistPage` 查看 / 播放 / 移除自建歌单歌曲 / 喜欢歌单取消收藏；仿汽水播放页收藏按钮对汽水远程曲目同步官方收藏（未登录先扫码，初始状态取推荐流 `media_state.is_collected`），更多面板加歌单只列出「我喜欢的音乐」与自建歌单（系统歌单只读、
  不提供新建歌单）；账号接口（歌单列表 / 写操作）复用登录 ticket-guard 与 `common_params.user_id`，读取登录失效强制换票重试一次，写操作不自动重放；歌单曲目读取使用公开 `client_token`（过期刷新重试一次，失败不误报登录失效）；写操作失败回滚并提示；账号库数据仅会话内存缓存、不写
  `music-taste.json`，退出登录清空；加载 / 刷新去重，喜欢歌单首屏空游标、写操作兼容无 `data` 响应，加载失败停留错误态可手动重试（不自动重试闪烁），本次会话已成功收藏的歌曲合并进收藏列表；歌单歌曲数兼容列表嵌套字段，列表缺失或返回 0 时通过详情首屏 / 实际曲目数补齐并保留已验证计数，加歌 / 移出按已知计数或详情校正、
  重复加歌不重复计数；普通播放器播放官方收藏 / 歌单曲目走匿名播放解析且不写本地历史
- **iOS**：计划：同一接口扩展其他平台账号库
- **Web**：不支持（在线传输为桩）
- **降级 / 备注**：未登录操作先弹扫码登录；收藏的歌单只读；平台接口失败显示可读错误并可重试，不把本地歌单伪装成官方同步；QQ 音乐账号库作为第四个 tab「QQ 音乐」提供同类收藏 / 歌单 / 播放 / 取消收藏 / 自建歌单移除与播放页收藏 / 加歌单同步，账号写接口使用纯 Dart zzc 签名 + ag-1 请求加密（仅账号写请求，
  不涉及音频解密）

## QQ 音乐推荐源与账号库

- **Android**：已实现：`capabilities/music_feed/sources/qq/` 匿名推荐池（推荐歌单 + 新歌 + 热歌榜）、匿名 / 登录后 vkey 普通音频播放（完整音频无权限回退公开 60 秒试听并标记 `preview`）、公开 LRC 歌词、官方 xui 通道 QQ 扫码登录（`xlogin` →
  `xui.ptlogin2.qq.com/ssl/ptqrshow` / `ptqrlogin` → `check_sig` → `login_jump` → OAuth code → `QQLogin`）、`qq-anonymous.json` 匿名身份与轮换、账号库（自建 / 收藏歌单 / 我喜欢的音乐 / 收藏状态 / 红心与自建歌单写操作）、
  `platform_login:qq` 保险库凭据、`qq_crypto.dart` zzc 签名 + ag-1 AES-128-GCM（仅账号写请求）；统一音乐页「我的」tab 平台歌单区「QQ 音乐」与播放页收藏 / 加歌单同步；不调用 VIP 整曲 / 加密音频接口
- **iOS**：计划同 Android
- **Web**：匿名推荐、歌词与免费歌曲 / 公开试听播放可用；登录 / 账号库按现有保险箱能力禁用
- **降级 / 备注**：未登录可播放 QQ 推荐中的免费歌曲与 60 秒公开试听片段并显示「试听」；无可用地址提示需要会员 / 暂无版权；账号写失败回滚不自动重试；凭据只入保险库，不打印

## 网易云音乐推荐源与账号库

- **Android**：已实现：`capabilities/music_feed/sources/netease/` 每日推荐 + 推荐新歌 + 轮换榜单（飙升 / 新歌 / 原创 / 热歌）2:1:1 去重混合、过滤付费专辑、`netease-anonymous.json` 轮换计数与推荐池旋转换一批；公开
  `song/enhance/player/url` 免费歌曲完整 128k 播放，会员歌曲仅附带静态客户端参数 `os=pc; appver=8.9.70`（非账号 Cookie）获取公开 30 秒试听并标记 `preview`，付费专辑提示需要会员 / 暂无版权；HTTPS + `.music.126.net` 白名单与 `expi` 过期时间；
  封面携带浏览器 UA 请求头并通过 `capabilities/music_artwork/` 图片 provider 加载（CDN 拒绝 Dart 默认 UA）；公开 LRC 歌词解析 / 缓存；封面字段跳过空 `picUrl` 回退 `blurPicUrl` / 顶层字段；扫码登录（新版 PC 协议 eapi 加密请求
  `interfacepc.music.163.com/eapi/login/qrcode/*`，`type=5`，`st.music.163.com/st/platform/scanlogin` 二维码内容带 `chainId`，本地 `qr` 生成 PNG，轮询 800/801/802/803，`8821` / `-462` 等风控码明确提示，支持粘贴
  `MUSIC_U` / Cookie 兜底登录，`platform_login:netease` 保险库凭据）与账号资料；登录后播放携带账号 Cookie，账号权益内完整播放、无权益 / 失效 / 无地址回退匿名试听；每日推荐登录后携带账号 Cookie（失败回退匿名）；账号库读取歌单 / 喜欢歌曲（`/api/user/playlist`、
  `/api/v6/playlist/detail` + `/api/v3/song/detail` 分批、`/api/song/like/get`），写操作 `/weapi/song/like`（`trackId` / `userid` / `like`）、`/weapi/v1/playlist/manipulate/tracks`（512 重试 /
  502 已存在）、`/weapi/playlist/create` 使用纯 Dart weapi（AES-128-CBC + RSA，仅账号读写请求，不用于音频解密）并附带现代 Web 身份（`os=web` + 浏览器设备字段、`deviceId` 登录写入 / 旧凭据稳定派生、`e_r=false`），`-460/-462`
  映射为明确风控提示且不自动重试；统一音乐页「我的」tab 平台歌单区「网易云音乐」、播放页收藏 / 加歌单同步、新建歌单；不调用 VIP 整曲 / 加密接口
- **iOS**：计划同 Android
- **Web**：匿名推荐、歌词、登录后账号权益播放与收藏 / 歌单同步可用；Web 按保险库能力禁用登录 / 账号库
- **降级 / 备注**：推荐列表只保留可匿名播放条目；试听片段显示「试听」；无可用地址提示需要会员 / 暂无版权；登录失效写操作不自动重放；账号库仅会话内存缓存

## B 站音乐推荐与账号库

已实现：`capabilities/music_feed/sources/bilibili/` 以视频为一首歌（多 P 只播第一 P，不按时长过滤），匿名推荐池 = 音乐区排行榜 + 音乐区最新 + 相关推荐 2:1:1 去重混合（`bilibili-anonymous.json` 匿名指纹与轮换，412 刷新一次），登录后优先首页推荐筛选音乐区并回退匿名池；
播放请求公开 `playurl` 优先 FLAC / 杜比 / 最高码率 DASH 纯音频流，无 DASH 回退渐进 MP4，带浏览器 UA 与视频 Referer，登录后带账号 Cookie 失败回退匿名流，不绕过会员 / 充电专属，不提供试听与歌词，不调用 ffmpeg、不写下载历史；
推荐歌单使用从音乐区视频发现的公开视频合集（`seasons_archives_list` 分页），B 站 tab 搜索提示暂不支持；榜单内置音乐区总榜 + 11 个子分区榜；官方网页扫码（本地生成 PNG）+ 粘贴完整 Cookie（必须含 `SESSDATA` 与 `bili_jct`）登录，凭据存 `platform_login:bilibili`
与解析页 B 站 Cookie 分开；账号库读取收藏夹与曲目（默认收藏夹优先）、收藏 / 加收藏夹 / 新建收藏夹 / 移除曲目写操作带 CSRF 且失败回滚，统一音乐页「我的」tab 平台歌单区「B 站」、播放页收藏与加歌单同步、推荐源面板 / 在线推荐设置页 / 平台登录管理入口；无新增依赖与主题 token
