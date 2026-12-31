# B 站音乐

返回 [`../README.md`](../README.md)；登录与账号库公共约定见 [`../accounts.md`](../accounts.md)。

## 内置 B 站音乐推荐与账号库

来源 id 为 `bilibili`，显示「B 站」，不需要服务地址或 Token。匿名即可读取音乐区排行榜、最新视频与相关推荐并播放公开视频的纯音频流；可选 B 站官方网页扫码登录或粘贴完整 Cookie 兜底（凭据只存保险库 `platform_login:bilibili`，与解析页原有 B 站 Cookie 卡互不影响）。

- **内容模型**：一个视频（`bvid`）对应一首歌，多 P 视频只播放第一 P（`cid` 取视频详情 / 分 P 第一项），不按时长过滤，所有音乐区 / 合集 / 收藏夹视频原样保留；标题取视频标题、歌手取 UP 主、封面取视频封面并升级 HTTPS，来源显示「B 站」。不提供歌词（`supportsLyrics: false`），不接入第三方歌词源。

- **推荐池**：匿名请求音乐区排行榜 `GET /x/web-interface/ranking/v2?rid=3&type=all`、音乐区最新 `GET /x/web-interface/newlist?rid=3&type=0&pn=1&ps=30` 与相关推荐
  `GET /x/web-interface/archive/related?bvid=`，按 2:1:1 去重混合，复用 `MusicFeedPool` 10 分钟缓存、轮换起点与「换一批」；登录后优先请求首页推荐 `GET /x/web-interface/index/top/feed/rcmd`，逐条用视频详情筛选音乐区 / 音乐子分区 `tid`，
  拿不到音乐视频或失败时回退匿名池，不混入账号收藏夹内容。匿名指纹 `buvid3` / `buvid4` 通过 `/x/frontend/finger/spi` 获取并保存在 `<support>/bilibili-anonymous.json`，遇到 412 刷新一次重试。
- **播放**：`resolvePlayback` 先取视频详情补 `cid`，再请求 `GET /x/player/playurl?bvid=&cid=&fnval=4048&fnver=0&qn=64&fourk=1`：优先 `dash.flac.audio`、`dash.dolby.audio`，其次按码率选择 `dash.audio` 最高档；没有
  DASH 音频时回退 `durl` 渐进 MP4；播放请求头带浏览器 `User-Agent` 与 `Referer: https://www.bilibili.com/video/<bvid>`，地址过期时间取 URL `deadline`（缺失时 2 小时）。登录后播放请求携带账号 Cookie，失败回退匿名公开流；不绕过会员 / 充电专属 /
  地区限制，没有「试听」片段，不调用 ffmpeg、不写下载历史。
- **推荐歌单**：B 站没有公开歌单目录，推荐歌单使用公开视频合集（`ugc_season`）：从音乐区排行榜 / 最新 / 相关视频中抽样读取视频详情，提取所属合集去重后作为歌单卡片（合集名 / UP 主 / 集数 / 简介 / 封面），详情走 `GET /x/polymer/web-space/seasons_archives_list` 按 30
  条分页（首屏最多 100 首并可加载更多）；歌单 id 编码为 `<mid>:<season_id>`。B 站 tab 保留搜索框，但提交搜索直接轻提示「B 站暂不支持搜索歌单」，不发网络请求；换一批与查看更多在已发现的合集池中轮换 / 追加，池耗尽时重新按轮换计数发现新一批。
- **榜单**：内置 12 个榜单目录：音乐区总榜（`ranking/v2?rid=3`，约 97 首）置顶，后面是原创音乐 / 翻唱 / VOCALOID·UTAU / 演奏 / 音乐现场 / 音乐综合 / MV / 乐评盘点 / 电台 / AI 音乐 / 音乐教学 11 个子分区榜（`ranking/region?rid=&day=7`，每榜条数较少）；
  榜单目录不预取封面（卡片使用主题占位），详情头部使用该榜第一首曲目封面，名次与加载更多沿用现有榜单详情。
- **登录**：`capabilities/platform_login/providers/bilibili/bilibili_login_provider.dart` 使用官方网页二维码 `GET /x/passport-login/web/qrcode/generate`（客户端用现有 `qr` + `archive` 本地生成 PNG）与
  `GET /x/passport-login/web/qrcode/poll`（2 秒轮询只查状态，约 3 分钟有效，过期手动刷新）；确认后从响应 `Set-Cookie` 与跳转 URL 查询参数提取 `SESSDATA`、`bili_jct`、`DedeUserID`、`DedeUserID__ckMd5`、`sid`，请求
  `GET /x/web-interface/nav` 读取 UID / 昵称 / 头像 / 大会员状态；粘贴 Cookie 兜底必须同时包含 `SESSDATA` 与 `bili_jct`，否则拒绝并提示需要完整 Cookie。凭据只存 `platform_login:bilibili`，不打印、不回显。
- **账号库**：`bilibili_account.dart` 使用登录 Cookie 读取 `GET /x/v3/fav/folder/created/list-all?up_mid=`（收藏夹列表，默认收藏夹按标题「默认收藏夹」识别并排第一，否则用列表第一个）、
  `GET /x/v3/fav/resource/list?media_id=&pn=&ps=20&platform=web&order=mtime&type=0&tid=0&keyword=`（收藏夹曲目分页，按 20 条追加）、`GET /x/web-interface/archive/relation?bvid=`（收藏状态补查）；写操作使用
  `POST /x/v3/fav/resource/deal`（`rid=aid`、`type=2`、`add_media_ids` / `del_media_ids`、`csrf=bili_jct`）、`POST /x/v3/fav/folder/add`（新建收藏夹，`title` / `privacy=0` / `csrf`）；`aid`
  缺失时通过视频详情补查并缓存。写操作失败不自动重放，登录失效由读取刷新凭据或重新扫码处理。
- **控制器与界面**：`features/music/session/bilibili_account_library_controller.dart` 只在会话内存缓存收藏夹与曲目、登录变化自动加载 / 退出清空、刷新去重、加载更多、手动重试、收藏乐观更新失败回滚、新建收藏夹、移除曲目与计数校正；统一音乐页「我的」tab 平台歌单区「B 站」提供「收藏 /
  歌单」二级切换（收藏 = 默认收藏夹曲目，歌单 = 全部收藏夹，支持新建收藏夹与查看 / 移除曲目），播放页红心同步默认收藏夹、更多面板「加歌单」列出收藏夹并支持新建；无收藏夹时首次收藏自动创建「默认收藏夹」。`+` 在 B 站 tab 新建收藏夹；收藏夹数据不写 `music-taste.json`。
- **边界**：只读取平台公开匿名数据与用户本人登录后的收藏夹 / 视频信息；不映射点赞、稍后再看、他人合集；不下载视频 / 音频到下载目录；不调用付费 / 充电专属 / DRM 绕过接口；Web 端按现有规则隐藏音乐模块与登录。
