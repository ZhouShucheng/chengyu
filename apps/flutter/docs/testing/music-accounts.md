# 音乐推荐歌单、榜单与账号库测试

返回 [`../testing.md`](../testing.md)。在线推荐源与歌词见 [`music-sources.md`](music-sources.md)。这里记录统一音乐页推荐歌单 / 榜单、B 站 / YouTube 推荐与各平台账号库测试。

## 推荐歌单、榜单与平台账号库

- 推荐歌单：`test/media/music_feed/playlists_source_test.dart` 用固定样本覆盖汽水 PC 发现页歌单块（封面 / 歌曲数 / `has_more`）与歌单详情游标、QQ 歌单广场列表 + 详情 `dirinfo` 歌曲数与作者、网易云 `personalized/playlist` 的 `offset`
  与服务端忽略 `offset` 时按 `trackIds` 本地切片分批取歌；`test/media/music_playlists_controller_test.dart` 覆盖读取上次 tab、换一批整批替换、重复批次返回 false、QQ 卡片后台补封面与歌曲数、加载失败错误态与重试恢复；
  `test/widgets/recommended_playlists_test.dart` 覆盖平台 tab 切换、卡片歌曲数 / 播放量、点开歌单详情、播放全部进队列、加载更多与曲目「下一首播放」、失败错误态、首屏卡片错峰与前 8 项外直接显示；搜索与查看更多补充：`test/media/music_feed/playlists_source_test.dart`
  覆盖三平台匿名歌单搜索请求参数 / 解析 / 游标与 `hasMore`，`test/media/music_playlists_controller_test.dart` 覆盖搜索按 tab 独立保留与清搜索恢复推荐、搜索失败保留关键词重试与空结果、推荐查看更多去重 / 错误重试 / 到底不再请求、QQ 搜索结果补封面，
  `test/widgets/recommended_playlists_test.dart` 覆盖固定顶栏不随内容滚动、底部查看更多追加与没有更多、按钮 / 回车搜索、空关键词提示、清除恢复推荐、每 tab 独立搜索状态、搜索失败重试 / 空态与搜索结果查看更多；
  封面修复补充：`test/media/music_feed/playlists_source_test.dart` 覆盖 QQ `basic.cover` 对象取 `medium_url` 并升级 HTTPS / `song_cnt` / 作者，`test/media/music_playlists_controller_test.dart` 覆盖
  6 张卡片补封面不漏项，`test/media/music_cover_fallback_test.dart` 覆盖 QQ 专辑封面 `y.qq.com` / `y.gtimg.cn` 双域名互备与其它地址不回退，`test/widgets/pixel_image_test.dart` 用本机 HttpServer 拒绝 Dart 默认 UA 验证
  `PixelImage` 用 `headers.set` 发送自定义 UA 并成功加载图片。榜单：`test/media/music_feed/charts_source_test.dart` 用固定样本覆盖汽水 4 个内置官方榜目录 / 封面 / 描述与 chart 详情名次顺序 / offset 翻页、QQ 榜单目录过滤 MV / 有声 /
  核心巅峰榜置顶 / 封面升级 HTTPS 与 `GetDetail` 分页 / `totalNum`、网易云 `/api/toplist` 全量解析 / 核心四榜置顶与 playlist detail 曲目顺序；`test/media/music_charts_controller_test.dart` 覆盖读取上次 tab、每次展示 / 追加 8
  个不重复请求、切 tab 独立保留与保存、加载失败重试 / 空目录、无 fetcher 不支持提示与详情参数转发；`test/widgets/charts_test.dart` 覆盖固定顶栏不随内容滚动、2 列卡片副标题、查看更多追加 / 没有更多 / 汽水 4 个到底、每 tab 保留展开进度、详情页名次与前 3 强调色、播放全部 / 从某首播放
  / 下一首播放 / 加载更多名次连续、榜单页与详情页错误重试、首屏卡片错峰与查看更多追加直接显示；榜单 / 推荐歌单封面 Hero 测试同时断言同 tag、两端 `cacheWidth` / provider 相同、详情返回不同封面元数据不覆盖列表传入封面；`test/golden/pages_golden_test.dart` 新增 `charts.png` 与 `chart_detail.png` golden。B 站：`test/media/music_feed/bilibili_source_test.dart` 用
  `test/fixtures/music_feed/bilibili/` 固定样本覆盖匿名推荐池音乐区排行榜 + 最新 + 相关推荐 2:1:1 去重与匿名指纹、轮换种子 / 池起点、登录后首页推荐筛选音乐区（带账号 Cookie）与失败回退匿名池、DASH 最高音轨 / FLAC 优先 / 渐进 MP4 回退 / 请求头与 deadline 过期、
  登录请求失败回退匿名流与无权限错误、推荐歌单合集发现 / 详情分页 / 搜索不支持、榜单 12 项目录与总榜 / 子分区榜切片与时长解析；`test/media/bilibili_login_test.dart` 覆盖扫码生成 / 等待 / 已扫码 / 确认解析 Cookie 与资料 / 过期 / 取消、粘贴 Cookie 必须含
  `SESSDATA` 与 `bili_jct` 与 nav 校验、资料刷新与 `platform_login:bilibili` 保存退出；`test/media/bilibili_account_library_test.dart` 覆盖默认收藏夹排序、收藏夹曲目 20 条分页、收藏乐观更新与失败回滚、加歌单 / 重复加 / 移出、新建收藏夹、
  无收藏夹自动创建默认收藏夹、收藏状态补查与退出清空；`test/widgets/bilibili_account_test.dart` 覆盖统一音乐页「我的」tab 平台歌单区「B 站」未登录空态 / 登录后收藏与收藏夹详情、推荐歌单 B 站 tab 搜索提示、榜单 B 站 tab 8 + 4 展开、推荐源面板 / 在线推荐设置页 / 平台登录管理 B 站入口；
  并更新 `music_recommendation_settings.png`、`recommended_playlists.png`、`charts.png` golden 加入 B 站入口 / tab。YouTube：`test/media/music_feed/youtube_source_test.dart` 用
  `test/fixtures/music_feed/youtube/` 固定样本覆盖匿名推荐池主题榜单 + 新歌 + 相关推荐 2:1:1 去重与直播过滤、轮换种子 / 池起点、登录后喜欢视频种子（带 Cookie / `SAPISIDHASH`）与失败回退匿名池、AAC 优先 / 码率排序 / 请求头 / `expire` 过期与登录回退匿名流、
  直播 / 会员 / 年龄 / 地区错误映射、推荐歌单主题轮换 / 关键词搜索 / continuation 分页、公开歌单详情分页、12 个主题榜单与搜索 continuation 分页、多客户端回退（机器人校验 / 无直链继续下一个客户端）、登录态全部失败提示与短时冷却、visitorData 首页获取与响应同步持久化、登录态首页会话读取与
  `WEB_EMBEDDED` 直链、embed 页 visitor / `encryptedHostFlags` / 播放器 JS `signatureTimestamp`、`WEB_SAFARI` HLS 音频子清单解析与路径过期、`TVHTML5` `/tv` 会话与 STS 直链回退、重新粘贴 Cookie 清掉旧冷却、TV 仅返回 DRM
  格式时跳过并回退匿名直链、直链探测 403 跳过并继续下一个格式、加密 HLS 子清单拒绝、全部拒绝 / 全部 DRM 的明确错误、上报失效地址后下次解析跳过、embed 会话序号 / STS 从首页补齐、登录态优先 `WEB_CREATOR` 独立版本与请求头、SABR 0 字节 200 响应跳过、HLS 首分片 403 阶段回退与 10
  分钟内失败阶段排后、内嵌限制不终止回退；`test/media/music_session_test.dart` 覆盖在线播放异步失败刷新地址重试一次、再次失败显示错误而不是停在 0:00 / 0:00、首次打开失败刷新地址重试与按失败类别显示可读提示；`test/media/playback_failure_test.dart`
  覆盖播放失败分类（网络 / 超时 / HTTP / 格式 / 受保护 / 未知）；`test/capabilities/system_proxy_test.dart` 用本机代理与目标服务验证系统代理规则走代理 / 直连、规则变化切换客户端与独立客户端按 URI 路由；`test/media/remote_audio_proxy_test.dart`
  用本机代理 / 上游 HttpServer 覆盖回环网关直链 Range 透传、整段流被限速时改用有界分段续取（首段 512 KB、其余 4 MB，3 MB 文件在数秒内取完且上游收到全是有界 Range）与拖动后从新位置继续，`test/media/music_cache_download_test.dart` 覆盖在线缓存对同一类限速上游按 4
  MB 分段完整落盘、请求头与响应头保留、HLS 主清单与媒体清单分片改写回环、上游 403 / 0 字节 / HTML / 受保护 HLS / 连接失败 / 超时的精确失败分类；`apps/services/media-resolver/test/serial-queue.test.ts` 覆盖串行队列只跑一个任务、超量直接拒绝、抛错不阻塞后续；
  `apps/services/media-resolver/test/youtube-nsig.test.ts` 用假求解器脚本 + 假播放器请求覆盖 `urls` + `ciphers` 一次算完、第二次命中缓存、并发请求串行不串结果；`test/media/local_music_index_test.dart` 覆盖拼音分组桶（数字 / 拉丁
  / 中文首字母 / 标点开头 / 其它）、排序（数字在前、中文按拼音、同一作者内再按标题）、拼音与首字母搜索、连续分组合并；`test/widgets/pixel_index_bar_test.dart` 覆盖点按即时回调、拖动逐格回调与结束只触发一次、当前分组高亮与拖动跟手，并用 mock 平台通道断言每跨一格恰好一次
  `selectionClick`（同格不重复、松手不额外震）与按住的字母上报；`test/widgets/local_music_page_test.dart` 覆盖顶部只剩搜索 + 排序、计数在标题下、无播放全部按钮、条目 ≥ 30 时分组与索引条跳转、搜索与按时长排序隐藏索引条、艺术家视图（分组 / 索引条 / 详情页播放全部）、
  专辑视图（两列网格、同名专辑按艺术家拆开、详情页封面与播放全部）、来源用列表选择（默认全部音乐、可选已添加文件夹、切完不影响歌曲列表）、文件夹来源为空时的空态；`test/media/music_library_controller_test.dart` 覆盖艺术家 / 专辑来源文件夹独立持久化、文件夹被移除或载入时已不在授权列表则回落全部音乐、
  `itemsInFolder` 只保留该文件夹（含子目录、按路径段匹配）与 `refreshSource` 只更新那一路缓存；`test/media/local_music_index_test.dart` 另覆盖艺术家归并（忽略大小写）、专辑按「专辑名 + 艺术家」拆分与缺标签落 `#`；
  `test/widgets/pixel_choice_chip_test.dart` 覆盖可选标签的前置图标 / 文案、可选 `trailing`（下拉箭头）与父级限宽时长文案省略、不限宽时按内容撑开；`test/widgets/pixel_chip_tabs_test.dart` 覆盖可横向滑动标签条：放不下时能滑到最后一个、挂载时把选中项滚进视野、
  点按切换不自己滚动；`test/widgets/recommended_playlists_test.dart` / `charts_test.dart` 断言固定顶栏与可点击的当前平台标签；`test/media/music_feed/youtube_source_test.dart` 额外覆盖会话与签名服务：5xx 自动重试一次后成功、`401`
  不重试且提示检查 Token、解析播放时后台预热一次、诊断直链探测的响应体上限足够拉 512 KB，网页会话请求放宽体积上限且相对播放器脚本地址补成绝对地址、带未解 `n` 的直链先换成解签名地址再探测并播放、只有 `signatureCipher` 的音频带 `s` / `sp` 交给服务并播放返回地址、服务 503
  时给出「需要签名设置」而不是误报网络、`STS` 过期（「需要重新加载页面」）重取会话并重试同一线路、诊断文本写出 `STS` / 签名服务状态且 HLS 清单 200 不算可播放；`test/widgets/music_player_page_test.dart` 覆盖在线曲目需要签名设置时显示「去设置」入口；
  `apps/services/media-resolver/test/youtube-nsig.test.ts` 覆盖只允许 YouTube 播放器脚本与 `googlevideo` 地址、解替换与缺解保留、求解器缺失与非法地址的错误码；`test/media/music_feed/youtube_diagnostics_test.dart`
  覆盖诊断文本的线路 / 状态 / 分片记录、直链探测耗时与吞吐（`X 秒（Y KB/s）`）、未登录只跑匿名线路、跳过与请求失败记录、汇总行，并断言输出不含 Cookie、签名参数与完整地址；`test/media/music_feed/youtube_source_test.dart` 额外覆盖 `diagnosePlayback()`
  逐条线路记录 `player` 状态与探测字节、可用线路提前停止；`test/media/music_feed/youtube_hls_test.dart` 覆盖 HLS 音频组选择 / 媒体清单直返 / 最低码率回退 / 非 `googlevideo` 地址拒绝 / `AES-128` 允许与 `SAMPLE-AES` 等 DRM 清单拒绝 /
  初始化片段与首分片预检目标与字节范围；`test/media/youtube_login_test.dart` 覆盖仅手动登录能力、必须含 `SAPISID` 与最小 Cookie 集、`account/account_menu` 资料校验、无效 Cookie 401 与 `platform_login:youtube` 保存 / 刷新 / 退出；
  `test/media/youtube_account_library_test.dart` 覆盖账号歌单列表、喜欢视频 20 条分页、红心乐观更新与失败回滚、喜欢状态补查、加歌 / 移出 / 新建歌单与退出清空；`test/widgets/youtube_account_test.dart` 覆盖统一音乐页「我的」tab 平台歌单区「YouTube」未登录空态
  / 登录后喜欢视频与歌单详情、推荐歌单 YouTube tab 关键词搜索、榜单 YouTube tab 8 + 4 展开、推荐源面板 / 在线推荐设置页 / 平台登录管理手动登录入口；并更新 `music_recommendation_settings.png`、`recommended_playlists.png`、`charts.png`
  golden 加入 YouTube 入口 / tab。
