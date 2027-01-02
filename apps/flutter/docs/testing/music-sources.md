# 音乐在线源、歌词与账号库测试

返回 [`../testing.md`](../testing.md)。播放器与统一音乐页见 [`music.md`](music.md)。

## 在线源、歌词、歌单 / 榜单与账号库

- 网易云音乐测试：`test/media/music_feed/netease_source_test.dart` 覆盖每日推荐 + 推荐新歌 + 轮换榜单混合去重、过滤付费专辑、匿名无 Cookie、轮换切换榜单并旋转推荐池、单个子接口失败降级 / 全部失败提示、免费歌曲完整播放、会员歌曲试听 `preview`、付费专辑无地址提示、
  非法地址与空标识拒绝、歌词 LRC 解析 / 缓存 / 空歌词 / 失败重试、封面请求头、登录后播放携带账号 Cookie 完整播放与无地址回退匿名试听、登录后每日推荐携带账号 Cookie 与失败回退匿名；`test/media/music_feed/netease_crypto_test.dart` 覆盖 weapi AES-128-CBC +
  RSA 与 eapi AES-128-ECB + MD5 digest 固定向量、随机 secretKey；`test/media/music_feed/netease_login_provider_test.dart` 覆盖新版 PC 协议 eapi `type=5` 请求、`scanlogin` 二维码内容与 `chainId`、本地 PNG、
  轮询 801/802/803/800、Cookie 规范化与缺少 `__csrf` 补生成、账号资料 / 会员解析、风控码 8821 提示与停止轮询、粘贴完整 Cookie / `MUSIC_U` 登录与无效凭据、失效凭据；`test/widgets/platform_login_test.dart` 覆盖网易云扫码弹窗粘贴 Cookie
  兜底失败重试与成功保存；`test/media/music_feed/netease_account_api_test.dart` 覆盖歌单分页 / 喜欢歌单识别 / `trackIds` 分批取歌曲详情 / 红心集合、现代网页目标（`/weapi/song/like`、
  `/weapi/v1/playlist/manipulate/tracks`）与固定 secretKey 加密 payload、`os=web` Web 身份 Cookie / 稳定 deviceId、红心 / 歌单增删 / 512 重试 / 502 已存在 / 新建歌单、`-460` 映射 `RISK_CONTROL` 且不自动重试与错误映射；
  `test/media/netease_account_library_test.dart` 覆盖登录加载、收藏乐观回滚、歌单增删与计数、新建歌单、退出清空与写操作失效不自动重试；`test/widgets/netease_account_test.dart` 覆盖统一音乐页「我的」tab 平台歌单区「网易云音乐」未登录 / 登录收藏与歌单详情、推荐流登录播放 / 歌词 /
  收藏与加歌单同步；`test/media/music_recommendation_test.dart` 覆盖网易云推荐流首批 9 首与倒数第三首自动补 6 首及封面请求头透传；`test/media/music_artwork_image_test.dart` 用本地 `HttpServer` 验证封面图片 provider 覆盖默认 Dart
  UA 后可加载、未覆盖时被拒绝；`test/widgets/music_recommendation_settings_page_test.dart` 覆盖网易云无需登录测试连接与账号区块；`test/golden/pages_golden_test.dart` 新增 `netease_account_tab.png` 并更新
  `music_home*.png` / `platform_login_all.png` 等 golden。
- QQ 音乐测试：`test/media/music_feed/qq_source_test.dart` 覆盖匿名推荐歌单 + 新歌混合分页 / 轮换 / 热歌榜兜底 / 登录后猜你喜欢每批 5 首多批去重持续补歌 / 重复批次有界回退公开池 / 匿名免费歌曲完整播放 / 匿名会员歌曲回退 RS02 公开试听 / 匿名无可用地址 / 登录后 vkey
  普通与试听 / 无权益回退试听 / 歌词主接口与旧 CGI 兜底 / zzc 与 ag-1 固定向量；`test/media/music_feed/qq_account_api_test.dart` 覆盖账号歌单 / 收藏歌单 / 我喜欢 / 歌单曲目 / 收藏状态读取、红心走 `u.y.qq.com` 签名 `musics.fcg`、
  自建歌单增删走登录态 `musicu.fcg` 与失败错误映射；`test/media/music_feed/qq_login_provider_test.dart` 覆盖官方 `xlogin` 会话 → `xui /ssl/ptqrshow` / `/ssl/ptqrlogin` → `check_sig` → `login_jump` →
  `authorize` → `QQLogin` → 资料全链路、过期 / 取消与缺少会话参数 / 无效凭据；`test/widgets/qq_account_test.dart` 覆盖统一音乐页「我的」tab 平台歌单区「QQ 音乐」未登录空态、登录后收藏 / 歌单 / 歌单详情与收藏 / 加歌单控制器；
  `test/widgets/qq_recommendation_test.dart` 覆盖 QQ 推荐流播放 / 歌词 / 收藏 / 加歌单与未登录免费播放 / 试听 / 无可用地址提示；`test/widgets/qq_settings_test.dart` 覆盖推荐源面板 QQ 账号入口、在线推荐设置页 QQ 账号区块与平台登录管理 QQ 音乐卡；
  `test/golden/pages_golden_test.dart` 新增 `qq_account_tab.png` 并更新 `platform_login_all.png` 等 golden。
- `test/media/music_theme_test.dart` 校验经典音乐播放器与统一音乐页 token、仿汽水播放器 `ThemeTokens.soda` 独立派生配色（与经典模式分开）按日间 / 夜间主题派生背景渐变与配色（含实心播放键前景 / 光晕、强调色浅底 `accentSoft`、高对比进度条 `progressTrack/Played/Thumb` 默认值与 `sodaProgress*` 覆盖、底部播放圆键 `sodaTabPlaySize/Stroke/IconSize` 默认值与覆盖、进度条触控高度 `sodaProgressTouchHeight` 与操作行 `sodaAction*` 默认值和覆盖、操作行内置矢量图标可被主题包 `icons` 覆盖、底栏缩略图均衡器 `sodaTabEqualizer*` 指标与 `sodaTabEqualizer` / `sodaTabEqualizerScrim` 颜色默认值和覆盖）、视频保持固定深色、主题包 `music*` /
  `soda*` 额外键覆盖与旧主题包缺省回退；`test/media/music_player_mode_test.dart` 校验听歌模式默认经典、切换后写入 `music-player-mode.json` 并可重新读取、损坏文件回落经典、toggle 双向切换与通知、模式名称解析（仿汽水音乐）；
  `test/media/music_cover_tint_test.dart` 校验封面主色提取缓存与量化、失败回落、封面面积平均氛围色（不被高饱和主色带偏并压成低饱和中等偏深底色）、封面网格亮度拟合出的暗→亮方向（右下暗 / 左上亮、反向、左右方向与纯色回落默认纵向）、`coverBackdropColors` 起止 `Alignment`
  与收窄后的明度差、`coverTintedTheme` 保留原主题排版并把日 / 夜间统一重算为浅色文字深色氛围色板与文字对比度；`test/media/music_session_test.dart` 覆盖四档播放模式循环、倍速格式化与 0.1 步进吸附、临时倍速只改当前曲 / 切歌回落全局 / 提升为全局并落盘；
  `test/media/music_feed/custom_contract_source_test.dart` 覆盖自定义授权音源地址校验（仅 HTTPS / 本机 localhost）、Bearer Token 与游标请求体、响应解析与非法字段拒绝、可选 streamUrl 延迟取流、播放地址刷新与 preview、401 / 非 JSON /
  非法媒体地址 / 非法请求头错误映射；`test/media/music_feed/music_feed_http_test.dart` 校验 `MusicFeedTransport` 默认 2 MB 响应体上限与单请求 `maxBodyBytes` 放宽（封面大图下载）；
  `test/media/music_feed/soda_lyrics_test.dart` 覆盖 `seo_track` 顶层 / 嵌套 KRC 歌词解析、无歌词 / 空正文、普通 LRC 兼容、忽略元数据 / 空行 / 非法行与按时间排序；`test/media/music_feed/netease_source_test.dart`
  覆盖网易云曲目封面跳过空 `picUrl` 回退 `blurPicUrl` / 顶层字段；`test/media/music_feed/soda_source_test.dart` 用 `test/fixtures/music_feed/soda/` 固定样本覆盖汽水公开源默认读取车机推荐流（公开 `client_token`、登录后
  `user_id`、`28001008` 刷新重试、播放解析保持匿名）、歌词复用 `seo_track` 匿名请求且与播放解析共享一次请求 / 无歌词返回 null / 失败抛错、车机推荐流不可用时回退发现页电台 + 推荐歌单混合分页、电台 / 歌单轮换换一批、匿名身份与 19 位车机设备标识持久化、PC 兜底复用稳定设备参数、excludeIds
  / recentTrackIds 过滤、不带 Cookie / 签名头、免费完整地址、VIP 试听 preview、拒绝 PlayAuth 解密流、SEO 失败回退公开 Web track_v2、App 发现页 / 歌单 / 电台失败逐级降级与全部失败提示；
  `test/media/music_feed/soda_account_api_test.dart` 用 `test/fixtures/music_feed/soda/car_account_*.json` 固定样本覆盖车机账号接口读取我的歌单（ticket-guard 头与车机参数、喜欢歌单 / 自建类型 2 / 3 / 11 / 系统歌单只读 /
  分页）、收藏歌单解析并跳过非歌单、歌单曲目使用公开 `client_token` 解析与收藏状态 / 分页、喜欢歌单空游标 / 默认已收藏、公开令牌过期刷新重试与重试后失败不误报登录失效、收藏 / 取消收藏 / 加入歌单 / 移出歌单请求结构、账号接口登录失效与不支持错误映射；
  `test/media/soda_account_library_test.dart` 覆盖登录后加载官方歌单与收藏歌单、懒加载收藏歌曲、收藏乐观更新失败回滚、加入 / 移出歌单并更新数量与缓存、系统歌单只读不可加入或移除且不发写请求、写操作登录失效不自动换票重放、退出登录清空与未登录操作提示、写操作无 `data` 成功、
  收藏后未加载列表也能看到新歌曲、收藏 / 歌单曲目加载失败不自动重试且显式刷新恢复、并发 `ensureLoaded` 等待进行中刷新、列表缺歌曲数 / 返回 0 时通过详情补齐与刷新保持、加歌从正确总数递增与重复加歌不增加；`test/widgets/soda_account_test.dart` 覆盖统一音乐页「我的」tab 平台歌单区「汽水音乐」
  未登录空态与扫码登录、登录后收藏 / 歌单展示（含系统歌单只读分组、汽水 tab 无新建按钮）与歌单详情播放、收藏加载失败停留错误态不自动重试并可手动重试、仿汽水播放页收藏后进入 tab 可见、仿汽水播放页收藏同步官方账号、更多面板加歌单只列出「我喜欢的音乐」与自建歌单且不提供新建入口；
  `test/media/soda_car_crypto_test.dart` 校验 P-256 密钥生成、ECDSA SHA-256 签名验证、PKCS#10 CSR 结构与 ticket-guard 请求头；`test/media/platform_login_test.dart` 覆盖车机 OAuth 二维码创建与状态映射、确认后
  access_code → CSR 换票 → guard 签名读取账号资料、临近过期自动刷新换票、错误映射、`PlatformLoginController` 保存 / 恢复 / 刷新 / 退出与旧版 Cookie 凭据清理、`platform_login:*` 不混入解析 Cookie 与不支持安全存储的平台拒绝保存；
  `test/widgets/platform_login_test.dart` 覆盖平台登录管理页顶部「全部 / 解析 / 音乐」Tab 过滤（汽水音乐在全部与音乐、平台 Cookie 在全部与解析）、车机 OAuth 扫码弹窗显示二维码、2 秒轮询只查状态不重新创建二维码、过期不自动刷新且手动刷新才重新获取、已登录账号刷新资料与退出（按钮同一行）、
  解析 Tab 平台 Cookie 保存 / 覆盖 / 清除与不支持安全存储提示、在线推荐设置页汽水音乐账号区块与推荐源面板账号入口打开扫码弹窗；`test/media/media_settings_test.dart` 覆盖推荐来源默认本地 / 持久化切换 / 旧版自定义配置迁移、设置已加载标记、自定义开关与地址写设置 JSON、Token
  只进保险库不混入平台 Cookie、留空保留 Token 与清除配置；`test/media/local_music_feed_test.dart` 覆盖 `LocalMusicFeedSource` 合并去重、本地音乐 / 已下载转换为本地条目并保留位置、控制器默认本地加载 / 切换来源持久化并重载、设置未加载不自动启动、本地空结果不报错、
  本地滑动窗口初始 9 首 / 倒数第三补 6 首 / 曲库耗尽后循环补歌且当前播放列表不重复、推荐流不写会话快照；`test/media/music_session_test.dart` 覆盖会话快照恢复标记 `restoredFromSnapshot` 与关闭 / 新队列清除；
  `test/media/local_recommendation_test.dart` 覆盖收藏 / 歌单 / 播放次数 / 完播 / 跳过 / 少推荐 / 最近播放 / 新歌探索权重、加权随机可复现与收藏更靠前 / 少推荐更靠后、本地源接入口味信号生成顺序、分批补歌排除当前播放列表与单曲循环；
  `test/media/music_taste_test.dart` 覆盖收藏 / 歌单 / 统计状态与推荐信号、`music-taste.json` 持久化恢复、会话播放次数（暂停继续不重复）/ 完播 / 跳过统计与远程曲目不记录；`test/media/music_recommendation_test.dart`
  覆盖远程曲目过期前刷新与打开失败重试、推荐不写会话快照 / 最近播放 / 进度、控制器分页游标 / 排除 id / 预取追加不打断当前曲 / 失败重试 / 自然播完接续 / 切回本地后停用、未配置与空结果提示、仿汽水滑动窗口初始 9 首 / 倒数第三补 6 首 / 上滑移除当前曲 / 下滑加回历史且数量无上限 / 自然播完按上滑处理；
  `test/widgets/music_recommendation_settings_page_test.dart` 覆盖设置页默认本地、切换汽水公开源走车机推荐流测试连接、切换自定义源后保存 / 测试 / 清除并回到本地、拒绝非 HTTPS 与鉴权失败提示；`test/widgets/soda_recommendation_test.dart`
  覆盖统一音乐页推荐 tab 自动加载推荐流 / 上下滑切歌 / 预取下一页 / 远程曲目信息弹窗、滑动窗口倒数第三补 6 首 / 播放列表卡片只显示当前及后续 / 下滑加回历史、推荐流播放列表无序号且第二行为「作者 · 专辑」（不显示推荐来源）/ 模式按钮只在顺序播放与单曲循环间切换、旧会话快照进入仿汽水 tab 丢弃并重新生成 9
  首（播放列表不再出现上百首）/ tab 不可见时不替换旧快照 / 本次 app 手动普通队列保持只换皮不打断；`test/widgets/music_integration_test.dart` 覆盖推荐流播放中普通会话开始加载时不被推荐流通知清空、仿汽水模式下推荐流与普通播放器独立互斥（普通播放暂停推荐流并记住位置 /
  推荐流播放关闭普通播放器并在其它底部 tab 隐藏迷你条 / 音乐 tab 内切到非推荐顶部 tab 显示推荐迷你条并可点回推荐 tab）、从歌单 / 榜单 / 我的 / 音乐库点歌两种模式都留在当前页面显示普通迷你条、点迷你条进全屏页、普通播放器在播时仿汽水 tab 底部 tab 栏上方显示迷你条且推荐流进度条在迷你条上方、普通播放器在播时进入仿汽水 tab 推荐流只加载暂停态不抢播、
  经典 ↔ 仿汽水切换不暂停推荐流并保留当前曲与位置、只切换全屏播放器皮肤、仿汽水模式启动不恢复普通播放器旧会话快照并重新生成 9 首本地推荐流、同一轮 app 切去其它 tab 再回来保留当前推荐流与顶部 tab；顶部居中只显示当前来源文字（交互色、无箭头 / 胶囊底 / 描边、与上方「推荐」中线对齐、紧凑热区无按压闪烁、点击播放推荐源锚点 `tap` 默认飘雪并覆盖全局屏幕点击烟花、无「推荐源」标题）点击面板切换并持久化、更多面板第一位「推荐源」切换并关闭面板、默认本地合并队列自动加载、本地空态不显示在线推荐按钮、
  点击推荐源文字只播放推荐源锚点 `tap` 默认飘雪且不触发全局屏幕点击烟花、其他位置点击播放烟花、缩略热区与无按压闪烁、启动等待设置读取完成再按上次来源加载、选择汽水公开源无需配置与播放时取地址 / 试听标记、自定义源未配置空态进配置页与鉴权失败提示、预取失败末页点按重试、歌名上方不显示队列文字、普通在线曲目无来源标签且试听曲目仅标记「试听」；`test/widgets/settings_page_test.dart`
  覆盖设置页「在线推荐」与「平台登录管理」入口（打开后显示全部 / 解析 / 音乐 Tab 与 Cookie 卡）并适配新增行后的同步与备份入口；`test/widgets/music_player_page_test.dart` 校验经典全屏页曲目信息（标题用 `heading`）/ 进度拖动 / 暂停播放 / 上下首、传输行图标与触控区尺寸、
  六个操作入口与占位提示「暂未支持」自动消失、黑胶唱片播放旋转 / 暂停停住 / 减少动画静止、四态播放模式单按钮切换、更多面板内播放速度 / 曲目信息默认只显示标题、点击独立展开与收起、倍速选择、队列面板完整队列 / 当前不可移除 / 待播拖动 / 下一首播放 / 移除 / 点击跳转、更多面板不提供关闭播放且保留会话、续播提示 / 缺失错误态重试、收起与系统返回 /
  下滑收起并继续播放、全屏播放页只锁竖屏不切沉浸式系统栏并在退出恢复朝向、经典队列拖拽排序接入抬起 / 落位反馈；`test/media/music_lyrics_test.dart` 覆盖歌词行下标推进、控制器自动加载 / loading / error 重试 / 按曲目缓存 / 切歌不重复请求 / 自定义源不请求 / 重新生成队列清空缓存 / 普通会话在线曲目按音源独立读取歌词（不依赖推荐流当前音源）；
  `test/widgets/soda_lyrics_test.dart` 覆盖汽水曲目在歌名上方显示左对齐两行歌词（专属字号 / 字重、与歌名同左边距、无队列文字、普通在线曲目无来源标签）、播放推进时向上滚动过渡与结束位置、点按打开全屏歌词面板、当前行高亮、点按行跳转、关闭与系统返回、无歌词 / 加载失败重试（占位左对齐）、全屏自动滚动跟随、本地 /
  自定义音源不显示歌词区；`test/media/music_theme_test.dart` 覆盖仿汽水歌词专属样式 token 与 `sodaLyric*` 颜色 / 字号 / 字重覆盖及旧主题缺省回退；`test/widgets/soda_music_player_test.dart` 校验经典顶栏切换仿汽水音乐只换皮不打断播放并可切回、
  全屏仿汽水页仅局部套用封面取色且切回经典立即恢复主题、日间主题下仿汽水页改用深色氛围底与浅色文字且切经典恢复日间主题、仿汽水音乐竖向滑动上一首 / 下一首 / 边界回弹 / 列表循环回绕 / 单曲循环仍切下一首、底栏只保留进度与居中播放键、顶部圆形操作按钮 4 列 × 2 行（仅播放模式真实其余占位）且无关闭播放、播放列表默认 4 首 + 查看更多展开 / 点按跳转 / 下一首播放 / 拖拽排序接入抬起与落位反馈
  / 移除 / 排序、播放速度与曲目信息入口行点按后收起更多并弹出独立弹窗、倍速滑杆 0.1 步进与「应用到全部音乐」切换（取消时仅当前曲临时生效、切歌恢复全局）、曲目信息弹窗、错误态重试与进度拖动、路由内空态不显示本地 / 已下载按钮、每首歌背景按封面主色与明暗方向绘制（渐变起止方向 / 颜色随曲目变化）并随滑动切换、
  更多面板与弹出动作面板跟随外层主题且顶部圆形操作按钮自动关闭更多面板；本地曲目喜欢 / 加歌单（含新建与重复提示）/ 少推荐真实生效、经典收藏真实切换、首页收藏列表与本地歌单新建 / 查看 / 移除 / 删除。
