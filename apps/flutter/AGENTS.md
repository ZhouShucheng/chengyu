# AGENTS.md

Flutter 客户端，Android 优先，随后 iOS 与 Web。**不承载旧 Vue 工程的运行时或页面。**

## 当前状态

- Flutter 3.50.3，Android 优先；Phase 0 / 2 / 3 已完成，Phase 4 基本完成：本地 Dart 五平台解析器（抖音 / 快手 / B 站 / 百度 / 微博）、选择下载项（结果卡展示全部视频画质与音频格式，保留视频 / 音频独立勾选下载项与上方类型选择器，选择器只改类型不改勾选；默认勾选视频与图片，音频下载项默认不勾选但勾选视频时保证带音轨；保留图片整组全选与单图选择，顶部无全选按钮）、任务（暂停 / 恢复 / 重启恢复）、通知与前台服务、解析 / 下载历史（SQLite `chengyu.db`，分页加载；下载任务卡与解析结果共用头部，已完成卡用纯文本显示实际文件数 / 体积，已下载的图片 / 音频 / 视频类型按钮只打开对应类型内容，查看器无跨类型选项、同类型多条可切换，已完成且有保存位置的下载记录可点击打开查看器回放，旧记录与 Web 不提供）、保存到系统下载、下载目录设置、ffmpeg 合流 / 抽轨、只下载其中一段（视频 / 音频片段：Dart 本机 Range 代理按需读取 + ffmpeg 无损复制，服务器不支持 Range 时回退完整下载后裁剪；Web 隐藏入口）、解析设置（默认画质仅决定默认选中，卡片改选优先；平台 Cookie 已移至平台登录管理）、书签 / 回收站 / HTML 导入导出 / 搜索 / 拖拽排序、JSON 工具、4 套内置主题与可配置日间 / 夜间主题绑定、可拖动快捷主题悬浮按钮、`.tooltheme` / 主题色预设 / 删除二次确认、可插拔 UI 动画与按主题绑定动画预设的自定义预设（首个虚拟预设「主题默认」）、主题色预设（只读「主题默认」+ 三套组合内置（暖霞 / 青岚 / 暮紫）/ 自定义全局预设按主题绑定）、就近锚点轻提示原子组件、特殊位置动画（统一「应用位置」列表：默认卡片打开 / 单卡覆盖 / 三横线侧边栏 / 解析中卡片 / 按钮按下，卡片打开含卡片动作与页面进入，解析中卡片含呼吸 + 边框流光 / 流光扫过 / 扫描线循环成品，各两套以上内置拼装、编辑页顶部草稿预览、新建拼装复制调参、就近选择浮层与白名单拼装）、账号资料 / 密码 / 删除账号 / 书签与 Cookie 同步、首页模块容器（底部首页 / 视频 / 音乐 / 工具 / 设置五 tab，书签不再占 tab、改为首页胶囊磁贴与工具页卡片，顶部笔记 / 首页 / 解析 / 本地视频 / 记账 + 4×4 单位可编辑磁贴、可多选首页编辑入口（显示图标 / 下拉编辑 / 长按编辑）+ 侧边栏内置「听歌模式」与插件插槽；音乐 tab 经典模式显示音乐首页、仿汽水音乐显示竖滑播放器，首页音乐磁贴跳转音乐 tab）、视频 tab（永远直接落在竖滑推荐流，不持久化「上次表面」：一屏一部剧、上下滑换剧，左上「视频首页」图标、右上搜索、顶部居中两行「推荐源 / 本地·红果短剧」文字按钮；竖屏片默认铺满全屏，顶部 / 底部控件直接浮在视频上（不再有上下黑边把画面往下挤；横屏片在竖屏页仍完整显示不裁切；旧版默认「适应」读取时迁移为「铺满」），顶部 / 右侧 / 底部浮层使用系统无衬线纯白字与纯白实心图标、进度条纯白（`ThemeTokens.player.type` / `AppPlayerTokens`，不跟主题强调色），按钮更大且带阴影；单击暂停 / 继续，双击左右 ±10 秒、水平拖进度、长按临时 2x，竖屏控件常驻，点标题 / 剧集信息区进入整部剧，底部常驻进度条与「视频」tab 中心的播放暂停键；视频首页像音乐库一样是从推荐流打开的带返回键二级页（搜索 + 最近播放 + 四张磁贴（本地视频 / 收藏 / 下载管理 / 解析）+ 开始刷剧入口），返回键 / 系统返回 / 「开始刷剧」都回到推荐流并保留队列 / 位置 / 播放状态，旧 `video-feed.json` 里的 `surface` 字段直接忽略；推荐流里横屏片也显示「全屏观看」，进入后只播当前一部、上下滑不切、控件播放中 3 秒自动隐藏；收藏与最近播放按「剧」记一条并写入 `video-collection.json`，续播位置写 `video-progress.json`，界面偏好写 `video-feed.json`（画幅默认铺满，不存表面 / 清屏等级）；推荐源注册表 `capabilities/video_feed/` 先只有本地来源（系统媒体库 + 已下载成品按加权随机洗成队列，剩 1 补 6），红果短剧只有灰态占位、未接任何网络；下载历史 / 本地视频库 / 搜索 / 收藏统一进默认竖屏整剧播放器 `VideoSeriesPlayer` 并只播选中的这一部，旧 `VideoPlayerPage` 与「入口列表当竖滑队列」已删除；整剧页进页默认锁竖屏 + 沉浸式，三级清屏循环（完整含顶栏 / 右侧操作列 / 标题信息 / 进度 / 选集 / 清屏 → 精简去掉操作列与标题信息 → 全屏只剩铺满整屏的画面；完整 / 精简级视频画面从屏幕顶端（顶栏背后）铺到进度条触控带下沿，进度条以下不显示视频，底栏压成 44dp 紧凑行（选集小胶囊 + 清屏图标）；返回箭头行及以上整块拦截视频手势；清屏按钮两态使用递进图标，完整级为空心四角内带顶部 / 底部居中短横线，精简级为纯空心四角；等级 1/2 单击暂停继续；等级 3 进入时控件立即隐藏、画面铺满整屏，原本暂停 / 播完时中央直接保留播放 / 重播键，点画面只切换顶栏 / 进度条 / 紧凑底栏 / 中央播放暂停键显隐，播放中约 3 秒自动隐藏而暂停 / 缓冲 / 拖动 / 面板打开时不隐藏，右下角为退出全屏图标并回到精简级，系统返回仍一键退出整剧页），三级都能上下滑切上下集（首尾不跨剧、保留清屏等级与播放 / 暂停态），全屏级保留上下滑切集 / 双击 ±10 秒 / 长按 2x，控件显示时顶栏与底栏拦截视频手势；竖屏推荐流 / 竖屏整剧 / 横屏底栏共用可交互进度条（点击跳到对应时间并播放、未长按直接拖动跟手且松手才提交、长按只进入当前播放位置预览不跳到手指落点，之后左右滑动按相对位移调整目标，松手才提交，未滑动不 seek 并恢复原播放态；长按放大并显示预览小图与目标 / 总时间，当前播放位置与目标位置分段区分；长按 / 拖动期间暂停并临时隐藏其它浮层；Android 原生按时间抽帧并缓存，失败显示占位；暂停显示纯白播放三角，播完显示环形重播并在重播 / 跳转后清除完成态）；横屏片由首帧显示宽高比识别后显式点带竖屏手机 + 小横屏图标的「全屏观看」（完整 / 精简级都有）进入横屏，左上为返回箭头、只由用户退出、不跟传感器旋转，控件叠层播放中 3 秒自动隐藏（暂停 / 缓冲 / 拖动 / 面板打开时保持），横屏也能上下滑切集并短暂提示「第 N 集」，退出回竖屏原集原等级；竖屏片没有横屏入口；多集播完自动下一集并保留横屏，单集 / 末集只给重播 / 返回；更多面板 = 倍速 / 画面比例 / 亮度 / 音量 / 定时关闭 / 文件信息（不显示不存在的在线清晰度与投屏 / 弹幕，整剧页不重复清屏 / 横屏入口），单集不出现选集条，多集用 4 列选集面板）与独立本地视频库（Android 系统媒体库 / 2 列网格搜索排序 / 只读文件信息 / 权限态，作为二级页打开时带返回键）、公共音乐播放器（应用内全局会话 / 经典唱机与仿汽水竖滑两种听歌模式，侧边栏「听歌模式」与播放页顶栏双向切换并持久化 / 跟随主题浅色与夜间、`music*` / `soda*` 主题包覆盖 / 经典六个操作入口含占位按钮 / 仿汽水竖向滑动换歌 + 队列信息与占位操作 / 贴底实心播放键 / 四态播放模式单按钮 / 更多面板内倍速 / 全局迷你播放条 / 队列 / 续播 / 音频焦点与播放视频时暂停）与仿 MusicFree 的音乐首页（顶部搜索栏进入合并搜索已下载与本地音乐 / 最近播放真实记录（本地 / 已下载 / 在线曲目，SQLite `music.db`，默认 500 首可调）/ 在线缓存行（已缓存的在线音频 / 封面 / 歌词，可离线播放、单首删除 / 清空，默认保存 100 首可调；SQLite `music.db` 索引）/ 本地音乐磁贴（Android MediaStore 全部音频不过滤 + SAF 指定文件夹只读扫描，内嵌封面按需读取；本地音乐页搜索与排序同处一行、计数在标题下，按名称 / 按作者为拼音排序并支持拼音与首字母搜索，条目 ≥ 30 时出现右侧 A–Z 索引条（数字桶 `0-9`）与分组标题；顶部可横向滑动四个浏览方式（全部音乐 / 指定文件夹 / 艺术家 / 专辑），艺术家与专辑各自记住自己的来源、用来源列表选择（默认全部音乐，其它选项是已添加扫描的文件夹），艺术家按名字归并、专辑按「专辑名 + 艺术家」拆分，专辑为 2 列封面网格，右侧同样有字母索引；点开艺术家 / 专辑进入曲目详情页（专辑带封面头图），都可播放全部）/ 下载管理跳转 / 榜单（音乐首页「榜单」进入新页面：顶部标题栏 / 汽水音乐 · QQ 音乐 · 网易云音乐 · B 站 · YouTube 五个平台 tab（可横向滑动的独立标签）固定吸顶、仅下方内容区独立滚动；目录一次取全量、每次展示 / 底部「查看更多」追加 8 个，网易云 / QQ 核心官方榜置顶，QQ 过滤 MV / 有声两个非歌曲榜（剩 23 个），汽水无公开目录内置热歌 / 新歌 / 欧美 / 音乐人歌曲榜 4 个官方榜与官方封面；2 列封面网格；点开榜单详情显示名次（前 3 强调）、播放全部 / 从某首播放 / 下一首播放，首屏 100 首并可加载更多；会话内每 tab 保留展开进度、错误重试、上次 tab 记忆 `music-charts-tab.json`，榜单只读不提供收藏）/ 推荐歌单（音乐首页「推荐歌单」进入新页面：顶部标题栏 / 搜索行 / 汽水音乐 · QQ 音乐 · 网易云音乐 · B 站 · YouTube 五个平台 tab（可横向滑动的独立标签）固定吸顶、仅下方内容区独立滚动；搜索走各平台匿名公开歌单搜索 API（汽水 luna/pc/search/playlist 游标、QQ SearchCgiService search_type=3、网易云 search/get/web type=1000），关键词与结果按 tab 独立保留，空关键词轻提示、清除恢复推荐、搜索模式隐藏换一批；2 列封面网格；推荐与搜索结果底部「查看更多」追加（QQ / 网易云 offset 翻页，汽水 discover/mix 再取随机批去重、空批重试一次后提示，QQ / 网易云到底显示没有更多歌单了）；QQ 列表直接取 basic.cover / song_cnt 并在缺封面时并发 2 张按固定列表补齐，封面统一走 headers.set 的封面 provider（QQ 专辑封面走 y.qq.com 并与 y.gtimg.cn 双域名互备、网易云带浏览器 UA）；点开歌单详情可播放全部 / 从单曲开始播放 / 下一首播放，首屏 100 首并可加载更多；支持换一批、错误重试、会话内缓存与上次 tab 记忆，歌单只读不提供收藏）/ 我的与收藏标签 / 已下载音乐入口 / 全局迷你播放条不变）；「仿汽水音乐」模式支持仅在「音乐」tab 与全屏仿汽水播放页局部封面氛围色（封面面积平均色压成低饱和中等偏深底 + 浅色文字，日 / 夜间播放页统一，其它页面跟随主题日 / 夜、对比度保护），播放页渐变方向跟随封面明暗分布（暗→亮）且变化幅度收窄，整屏无分割线、底部 tab 栏透明悬浮，播放器每首歌整屏渐变背景与播放时间进度条铺满全屏并随上下滑整屏切换（全屏路由保持固定底部进度条与播放键），底部中间音乐 tab 仅选中该模式音乐 tab 时被播放 / 暂停键覆盖，更多面板顶部为可横向滑动的圆形操作行（推荐源 / 加歌单 / 播放速度 / 曲目信息 / 播放模式 / 定时关闭 / 下载 / 少推荐，倍速按钮显示当前倍速）+ 播放列表卡片（默认 4 首可展开）；播放速度 / 曲目信息点按在同一面板宿主内切到独立弹窗，底部只保留「关闭播放」；倍速弹窗为 0.5x–2.0x、0.1x 步进的刻度滑杆与「应用到全部音乐」开关，取消勾选只临时改当前曲、切歌恢复持久化的全局倍速；经典更多仍为折叠播放速度 / 曲目信息，面板宿主在 Overlay 上并盖住底部 tab 栏、系统返回先关面板；更多面板与倍速 / 曲目信息 / 弹出动作面板跟随外层 App 主题（不使用封面取色或仿汽水配色），点击更多面板的推荐源 / 加歌单 / 播放模式 / 少推荐会先关闭更多面板再执行或弹出对应面板，播放速度 / 曲目信息在同一面板宿主内直接切换，占位按钮提示后关闭；推荐源默认本地（首次安装默认「本地」= 本地音乐库 + 已下载音频合并去重，按收藏 / 歌单 / 播放次数 / 完播 / 跳过 / 最近播放 / 新歌探索加权随机推荐；本地收藏、歌单与播放统计存 `music-taste.json`，喜欢 / 收藏、加歌单、少推荐对本地曲目真实生效，首页收藏列表与本地歌单可查看播放；无权限或空库时不弹权限、保留空态与本地 / 已下载入口）；仿汽水推荐流（本地 / 汽水 / QQ / 网易云 / B 站 / YouTube / 自定义共用）采用 9 首滑动窗口：首次 9 首，向上滑移走当前曲，滑到倒数第三首（剩 3 首）再补 6 首回 9 首；向下滑把历史曲目加回当前播放列表第一位且数量无上限；播放列表卡片只显示当前及后续（推荐流不显示序号，每行上行歌名、下行「作者 · 专辑」，没有专辑只显示作者、不显示推荐来源），本地曲库耗尽后按口味重新加权随机循环，当前播放列表内不重复；仿汽水音乐「音乐」tab 顶部居中「推荐源」文字按钮 + 下方当前来源（与旁边按钮同色），「更多」面板圆形操作行第一位也提供「推荐源」按钮，点击弹出选择面板（面板顶部「推荐源 / 登录可选」两个 tab）切换并持久化（本地 / 内置 Dart 汽水公开推荐 / 内置 Dart QQ 音乐 / 内置 Dart 网易云音乐 / 内置 Dart B 站 / 内置 Dart YouTube / 自定义授权音源），账号入口只在「登录可选」tab（行右侧显示未登录 / 昵称，未登录点击扫码、已登录点击管理；面板高度按最高一组固定，切换 tab 不改变高度），启动后进入仿汽水音乐 tab（可见时）等设置读取完成后按保存来源始终重新生成 9 首推荐流（推荐流播放器与歌单 / 本地 / 已下载 / 搜索 / 最近 / 收藏等普通播放器拆成两个独立会话并共享口味 / 最近播放 / 逐曲进度：普通播放器播放时推荐流暂停并记住当前曲与位置，推荐流播放时普通播放器停止清空且迷你条消失；推荐流播放时任何页面都不显示迷你条；普通播放器有歌时在仿汽水 tab 底部 tab 栏上方显示迷你条；仿汽水模式下从音乐首页点歌自动进入全屏播放页、退出显示迷你条并可点回全屏；仿汽水模式下普通播放器不保存 / 恢复上次 app 会话快照，经典模式仍保留；切回经典模式时推荐流暂停保留状态，切回仿汽水停在上次位置；进入仿汽水 tab 时普通播放器有歌只加载推荐流暂停态不抢播；推荐流不保存恢复上次 app 队列状态；同一轮 app 内切走再回保留当前窗口），重复选择当前在线源换一批；汽水源默认读取抖音开放平台车机官方推荐流（公开 `client_token` + 登录后 `common_params.user_id`，`client_token` 失效刷新一次；失败时回退公开发现页电台 + 推荐歌单 + 电台歌曲流，再失败回退热歌榜），持久化稳定匿名设备参数与 19 位车机设备标识并轮换换一批，免费歌曲播放公开完整流、会员歌曲仅播放公开试听片段并标记「试听」，播放解析保持匿名公开 H5 SEO / Web `track_v2`，不移植签名器、VIP 整曲或音频解密；汽水推荐歌曲歌词复用匿名 `seo_track` 的 KRC `lyric.content`，解析为行级时间轴并按曲目在会话内缓存，仿汽水播放页（含从音乐首页 / 在线缓存等列表进入的全屏页）封面下、歌名上方显示左对齐两行歌词（专属歌词 token：当前行中等字重、下一句常规字重，字号接近且均大于正文；随播放自动向上滚动，加载中 / 暂无歌词 / 失败点按重试），背景为封面面积平均色派生的不透明纯色氛围渐变（不铺封面图 / 不叠半透明层），去掉歌名上方的来源 / 推荐序号文字并把临时提示移到歌手下方，普通在线曲目歌名右侧不显示来源标签、试听片段仅标记「试听」，点按歌词打开全屏歌词面板（当前行高亮、自动滚动、点按跳转、系统返回先关闭），仅汽水 / QQ / 网易云在线曲目显示，本地 / 自定义曲目与经典模式不显示，第一版不做逐字动画 / 翻译 / 导出 / 第三方歌词源；内置 QQ 音乐推荐源匿名读取公开推荐歌单 + 推荐新歌 + 热歌榜兜底并轮换换一批（登录后优先多批取猜你喜欢持续补货），匿名 / 登录后均可通过普通 vkey 播放：免费歌曲完整播放，会员或无权益歌曲回退公开 60 秒试听片段并标记「试听」，只请求普通音频 / 公开试听片段，歌词走公开 LRC；内置网易云音乐推荐源与账号库（匿名每日推荐 + 推荐新歌 + 轮换榜单 2:1:1 去重混合，过滤付费专辑，轮换换一批；匿名 / 登录后普通播放接口，账号权益内完整播放，无权益回退 30 秒公开试听并标记「试听」，付费专辑提示需要会员 / 暂无版权，公开 LRC 歌词；扫码登录（新版 PC 协议 eapi `type=5` + 本地 `scanlogin` 二维码 PNG，支持粘贴 Cookie 兜底）、账号资料、音乐首页第五个 tab「网易云音乐」收藏 / 歌单 / 新建歌单、播放页收藏 / 加歌单同步；登录请求使用纯 Dart eapi、账号读写接口使用纯 Dart weapi 请求加密并附带 `os=web` Web 身份与稳定 `deviceId`（收藏走 `/weapi/song/like`、歌单加删走 `/weapi/v1/playlist/manipulate/tracks`，`-460/-462` 风控提示不自动重试），仅用于登录 / 账号请求，不用于音频解密）；QQ 登录凭据只存保险库 `platform_login:qq`，账号库支持收藏 / 自建 / 收藏歌单读取与红心 / 自建歌单写操作（账号写接口使用纯 Dart zzc 签名 + ag-1 请求加密，仅用于账号写请求、不用于音频解密），音乐首页第四个 tab「QQ 音乐」展示与管理账号收藏 / 歌单，播放页收藏与加歌单同步 QQ 账号，普通播放器播放 QQ 账号库曲目时用当前登录凭据解析播放地址（无权益回退公开试听）；公共平台登录能力（`capabilities/platform_login/` + `features/platform_login/`，通用 `PlatformLoginProvider` / 扫码弹窗 / `PlatformLoginController`，汽水 provider 使用抖音开放平台车机 OAuth 扫码，二维码为服务端下发 PNG，确认后换取 access_code、P-256 guard 证书与 ticket 再读取账号资料；QQ provider 使用官方 xui 通道 QQ 扫码（先 xlogin 取 `pt_login_sig`，经 `xui.ptlogin2.qq.com/ssl/ptqrshow` / `ptqrlogin` → `check_sig` → `login_jump` → OAuth code）换取 QQ 音乐 musickey，凭据只存 `platform_login:qq`；网易云音乐 provider 使用新版 PC 协议 eapi `type=5` 获取 unikey + 本地生成 `scanlogin` 二维码 PNG（带 `chainId`）轮询确认并读取账号资料，风控码明确提示并支持「粘贴 Cookie 登录」兜底，凭据只存 `platform_login:netease`）把车机登录凭据仅存本机保险库 `platform_login:soda`，登录态用于车机推荐流 `user_id` 与官方账号库（收藏 / 歌单读写），播放解析仍保持匿名；音乐首页在「我的 / 收藏」右侧新增第三个 tab「汽水音乐」、第四个 tab「QQ 音乐」、第五个 tab「网易云音乐」、第六个 tab「B 站」与第七个 tab「YouTube」（不改现有「我的 / 收藏」；网易云登录后可新建歌单）；未登录显示登录空态与扫码登录按钮；登录后「收藏 / 歌单」二级切换与刷新，收藏列出官方「我喜欢的音乐」曲目并支持播放 / 下一首播放 / 取消收藏 / 加载更多 / 重试，歌单列出「我喜欢的音乐」「我创建的歌单」、只读「系统歌单」（如「抖音收藏的音乐」）与只读「收藏的歌单」，点击进入歌单详情可播放 / 移除自建歌单歌曲 / 喜欢歌单取消收藏；车机协议没有新建歌单接口，官方新建歌单需在汽水音乐 App 创建后刷新，汽水 tab 不显示 `+`；官方自建歌单 `base_info.type` 为 `2 / 3 / 11`，`type == 1` 为喜欢歌单、`4 / 10` 及未知类型为只读系统歌单），仿汽水播放页收藏按钮对汽水远程曲目同步官方收藏（未登录先弹扫码，初始状态取推荐流 `media_state.is_collected`），更多面板加歌单对汽水远程曲目只列出「我喜欢的音乐」与自建歌单（系统歌单只读、不提供新建歌单）；官方账号库数据仅会话内存缓存、不写 `music-taste.json`，退出登录清空，普通播放器播放官方收藏 / 歌单曲目走匿名播放解析且不写本地进度 / 会话快照 / 下载历史（成功播放会记录最近播放并按规则在线缓存）；写操作登录失效不自动换票重放；账号库加载 / 刷新去重、喜欢歌单首屏空游标、写操作兼容无 `data` 响应，加载失败停留错误态可手动重试（不自动重试闪烁），本次会话已成功收藏的歌曲合并进收藏列表；歌单歌曲数兼容列表嵌套字段，列表缺失或返回 0 时通过详情首屏 / 实际曲目数补齐并保留已验证计数，加歌 / 移出按已知计数或详情校正、重复加歌不重复计数；歌单曲目读取使用公开 `client_token`（过期刷新重试一次，失败不误报账号登录失效），账号接口才使用 ticket-guard；设置 tab 新增「音乐」入口（最近播放记录 n 首默认 500、在线缓存保存 n 首默认 100，0–9999，0 表示关闭；缓存目录默认 `Download/chengyu/Cache`，可手动填写 Download 下相对路径自动创建或选择文件夹，修改目录移动缓存文件失败回滚，播放缓存歌曲时拒绝修改）；在线曲目成功开始播放后边播边后台缓存完整音频（单首串行、切歌 / 关闭取消，按 4 MB 有界分段下载），音频 / 封面 / 歌词同放缓存目录并共用基础名，封面歌词失败不影响音频，已缓存直接本地播放（含缓存歌词离线读取），缺失封面自动后台补抓（大封面下载放宽响应体上限、按音源公开静态请求头回退），封面缺失 / 缓存音频打开失败回退在线时清掉失效 `cachefile:` 并恢复远程封面，推荐流上下滑切歌同样优先缓存本地文件，缺失 / 损坏清理索引并回退在线，按最近播放 LRU 淘汰，下载请求头 / 凭据不落库，Android 10 首次写入申请公共存储权限，权限拒绝 / 目录不可写不缓存并提示，Web 隐藏音乐模块；设置 tab「平台登录管理」子页顶部「全部 / 解析 / 音乐」三个 tab，统一查看平台账号与解析平台 Cookie（汽水音乐、QQ 音乐、网易云音乐、B 站、YouTube 登录归入全部 / 音乐；抖音 / 快手 / B 站平台 Cookie 从设置→解析移到这里，归入全部 / 解析），账号卡可扫码登录 / 刷新资料 / 退出（刷新与退出同一行），Cookie 卡可保存 / 清除；仿汽水「推荐源」面板「登录可选」tab 与在线推荐设置页汽水 / QQ / 网易云 / B 站 / YouTube 账号区块为第二入口，二维码约 5 分钟有效、2 秒轮询只查扫码状态不刷新二维码、过期手动刷新；推荐流仍不做熟悉 / 新鲜 / 场景选择器，也不混入账号歌单 / 喜欢（官方账号库在音乐首页独立 tab 展示）；推荐源按 `capabilities/music_feed/sources/<id>/` 分目录管理（`local/`、`soda/`、`qq/`、`netease/`、`bilibili/`、`youtube/`、`custom/`）并在注册表登记，同时通过可选接口 `MusicFeedPlaylistSource`（`music_feed_playlists.dart`）提供平台公开推荐歌单列表与歌单歌曲（`session/music_playlists_controller.dart` + `pages/recommended_playlists_page.dart` / `recommended_playlist_page.dart`），通过可选接口 `MusicFeedChartSource`（`music_feed_charts.dart`）提供平台公开榜单目录与榜单歌曲（`session/music_charts_controller.dart` + `pages/charts_page.dart` / `chart_detail_page.dart`）；音乐在线平台新增 B 站（推荐源 id `bilibili`：匿名音乐区排行榜 + 最新 + 相关推荐 2:1:1 去重混合，登录后首页推荐筛选音乐区失败回退匿名池；视频当一首歌、多 P 只播第一 P、不按时长过滤；播放走公开 `playurl` 最高可用 DASH 纯音频流（优先 FLAC / 杜比，无 DASH 回退渐进 MP4），带浏览器 UA 与视频 Referer，登录后带账号 Cookie 失败回退匿名流，不绕过会员 / 充电专属，不提供试听与歌词，不调用 ffmpeg、不写下载历史；推荐歌单用公开视频合集 `ugc_season`（`seasons_archives_list` 分页），B 站 tab 保留搜索框但提交搜索轻提示「B 站暂不支持搜索歌单」；榜单内置音乐区总榜 + 11 个音乐子分区榜；官方网页扫码（本地 `qr` + `archive` 生成 PNG）+ 粘贴完整 Cookie（必须含 `SESSDATA` 与 `bili_jct`）登录，凭据只存 `platform_login:bilibili`，与解析页 B 站 Cookie 分开；账号库读取收藏夹与曲目（默认收藏夹优先），收藏 / 加收藏夹 / 新建收藏夹 / 移除曲目写操作带 CSRF 且失败回滚，不做点赞 / 稍后再看 / 他人合集；音乐首页第六个 tab「B 站」、推荐歌单与榜单第四个平台 tab、推荐源面板 / 在线推荐设置页 / 平台登录管理音乐分类同步接入，播放页收藏与加歌单对 B 站曲目同步收藏夹）；音乐在线平台新增 YouTube（推荐源 id `youtube`：匿名主题榜单搜索 + 主题新歌搜索 + 相关推荐 2:1:1 去重混合，发现列表过滤直播 / 首播，登录后优先用喜欢视频 + 歌单种子拉相关推荐并回退匿名池；视频当一首歌、不按时长过滤、Shorts 计入；播放请求公开 `player`：登录态用 Cookie 获取当前网页会话 `visitorData` / 完整上下文 / `STS`，带 Cookie + `SAPISIDHASH` 先试 `WEB_CREATOR`（独立 1.x 版本 + Safari UA，预签名 HLS / 直链），再试 `WEB_EMBEDDED_PLAYER`（先取 embed 页专属 visitor / 上下文 / `encryptedHostFlags`）与 `WEB_SAFARI`（解析 HLS 主清单音频子清单），再试 `TVHTML5`（`/tv` 会话 + 播放器 JS 正则 `signatureTimestamp` + Cookie，跳过 DRM / SABR / cipher），随后匿名 `VISIONOS` / `IOS_PRODUCER` / `ANDROID_VR`；首页与响应 `visitorData` 持久化并随请求携带，会话缓存按完整 Cookie 摘要区分、重新粘贴 Cookie 刷新冷却，机器人校验后按节流刷新并短时冷却；优先 AAC 最高码率、其次 Opus，只接受直链 `url` 或 `googlevideo` HLS 音频子清单，按 `expire` / HLS 路径过期，带获胜客户端 UA / Referer，所有 Dart HTTP 请求（推荐接口 / 预检 / 封面 / 下载 / 解析 / 同步 / 缓存 / 裁剪）统一经 `capabilities/network/` 按 Android 系统 `ProxySelector` / `LinkProperties` 决定直连或 HTTP 代理（不固定直连或代理，Web 由浏览器决定）；提取出的直链与 HLS 首个音频分片先做非空字节 Range 探测验证可播放并跳过 DRM / 加密 HLS，失败客户端阶段 10 分钟内排后；在线音频经本机 127.0.0.1 回环流式网关统一走系统代理 / VPN 与完整请求头并透传精确上游错误（仅 127.0.0.1 放行明文，不落盘）；googlevideo 会对超过约 8 MB 的整段请求限速（实测 6~16 KB/s），网关因此按「首段 512 KB + 之后每段 4 MB」的有界区间续取并回写本地 `Content-Range` / `Content-Length`（拖动从新位置重新分段，上游不支持 `Range` 时保持直通），在线缓存同样按 4 MB 分段顺序落盘；播放器首次打开 / 异步错误都会刷新地址重试一次、失败按网络 / 超时 / HTTP / 格式 / 受保护给出可读提示而不是停在 0:00 / 0:00；网页会话页面（首页 / embed / tv）单独放宽响应体上限（首页已超 2 MB，默认 2 MB 上限会让会话拿不到 `STS`，YouTube 会判「需要重新加载页面」）、相对 `PLAYER_JS_URL` 补成绝对地址、遇到该提示时重取会话重试一次；直链带未解 `n` 或 `signatureCipher` 的 `s` 时先经「YouTube 签名服务」（`POST /api/youtube/nsig`，纯计算、不收 Cookie、不转媒体字节，一次算完 `s` 与 `n`）换成可播放地址再探测，换不出来就跳过探测、缺少配置或鉴权失败时提示「去设置」并可跳到平台登录管理；签名请求 5xx / 超时自动重试一次并短暂熔断（20 秒），`401/403` 冷却 10 分钟并提示检查 Token，解析播放时后台预热签名服务（10 分钟节流，地址写设置文件、Token 只进保险库）；设置 → 平台登录管理的 YouTube 卡片提供「播放诊断」（用当前凭据逐条线路记录 player 状态 / 格式数量 / HLS 分片状态码与字节数，只写媒体域名与地址是否带 `pot` / `n`，日志保存到下载目录），播放失败卡片对该平台曲目提供「在浏览器打开」；不绕过会员 / 年龄 / 地区 / 直播 / 首播限制，不提供试听与歌词，不调用 ffmpeg、不写下载历史；推荐歌单用公开播放列表搜索（主题轮换 + 关键词搜索 + continuation 分页），详情走 `browse` `VL<playlistId>`；榜单内置 12 个主题榜单（公开搜索 + 相关推荐生成并缓存，不标榜官方实时榜）；只支持粘贴含 `SAPISID` 的浏览器 Cookie 登录（`PlatformManualOnlyLoginProvider` 直接显示「粘贴 Cookie 登录」，保存前校验 `account/account_menu`，凭据只存 `platform_login:youtube`，与解析页平台 Cookie 分开）；账号库读取喜欢视频（`VLLL`）与 `FEplaylist_aggregation` / `VL<playlistId>` 歌单，点赞 / 新建歌单 / 加歌 / 移除写操作失败回滚且不自动重放，不做稍后再看 / 订阅 / 评论；音乐首页第七个 tab「YouTube」、推荐歌单与榜单第五个平台 tab、播放页收藏与加歌单对 YouTube 曲目同步喜欢视频与歌单，参与最近播放与在线缓存）；自定义授权音源保留可选服务地址与 Token，Token 仅本机保险库保存；在线源上下滑切歌并在倒数第三首自动补 6 首，补歌失败在倒数第三首 / 末尾点按重试，推荐流播放模式只有顺序播放 / 单曲循环两态且不写会话快照 / 本地进度 / 已下载（成功开始播放的在线曲目会记录最近播放并按规则在线缓存，试听片段保留标记），播放时才解析 / 刷新播放地址，信息弹窗显示专辑 / 平台 / 时长，与固定签名 APK。Web（Phase 7）核心能力已实现：同源 `/api/direct` 解析、浏览器虚拟文件层（OPFS / IndexedDB / 内存回退）、`BrowserDownloader` 直接保存 / 新标签 / 图片 ZIP、同源 Cookie 账号同步、PWA 自定义 Service Worker（首次安装预缓存入口 / `main.dart.js` / 本地 CanvasKit / 字体）与 Cloudflare Pages 发布工作流（项目 `chengyu`）；已通过本地 Playwright Chromium 冒烟（离线重载、OPFS / IndexedDB / 内存回退、同源解析与下载、Cookie 登录恢复）。
- 待做：真机回归；iOS 在 Phase 6；Web 真机（Android Chrome / iOS Safari）验收。解析后端保留在同一仓库的 `apps/services/media-resolver`，与 Flutter 客户端按目录、依赖与部署隔离；完整能力与阶段见 `docs/plan.md`、`docs/architecture.md`、`docs/capabilities.md`。
- 旧 Android 客户端已移除，源码在 `backup/2026-12-11`；旧 Vue Web 已移除，源码在 `backup/2026-12-18-pre-vue-removal`；`apps/services` 仍是现役解析后端。

## 硬约束（不可协商）

### 1. 禁止 WebView

不引入 `webview_flutter` / `flutter_inappwebview`；不用隐藏 WebView 执行 JS；不嵌 HTML 渲染任何界面。

- Android / iOS：解析走本地 Dart 解析器（`lib/capabilities/parse/src/`），不引入本地 JS 引擎或 WebView
- Web：平台接口没有 CORS，**不加载本地解析器**；解析走同源 `/api/direct`（`DirectApiParseEngine` 映射为 `MediaPlan`），不引入 WebView 或本地 JS 解析引擎
- 平台改版时 Dart 解析器要与 `apps/services/media-resolver` 的 TypeScript 解析器同步修改，固定样本测试两套都要过

### 2. 依赖要报批

新增依赖按体积决策：预估增量 ≤ 2 MB 可直接用，并在提交说明里写清用途；> 2 MB 先说明用途 / 体积 / 替代方案 / 能否手写，得到用户同意后再改 `pubspec.yaml`。

禁止：UI 组件库、状态管理框架、代码生成框架（`build_runner` 等）、HTML 渲染库、任何 WebView 相关包。

### 3. 平台差异只允许出现在 `lib/capabilities/`

`lib/features/` 与 `lib/core/` 里出现 `Platform.isAndroid`、`dart:io`、`dart:html` 均视为错误。差异通过抽象接口 + 条件导入收敛。

### 4. 不引用旧工程代码

不 import 旧工程的运行时源码，也不直接 import 服务端解析代码。允许的跨目录输入只有：

- `packages/contract` 的 JSON Schema（数据契约）
- 解析语义与固定样本参考 `apps/services/media-resolver`，但客户端在 `lib/capabilities/parse/src/` 用 Dart 维护自己的实现

### 5. 数据与隐私

- 数据只存本机文件；所有读写包 `try/catch`
- 凭据进 Android Keystore / iOS Keychain，明文不落盘
- 日志不打印完整分享链接、Cookie、Token
- 不代理媒体字节，只消费平台 CDN 直链

### 6. 主题 = 组件化 + 令牌化 + 插槽

高度自定义主题的前提，不是「写一套换肤 CSS」，而是把 UI 做成可替换外观的组件：

```text
高度可定制的主题 = 彻底的 UI 逻辑分离（组件化）
              + 强制使用设计变量（令牌化）
              + 预留扩展点（插槽机制）
```

- **组件化**：页面只组合 `lib/ui/` 里的设计系统组件，不内联布局与样式；
  业务状态留在 `features`，视觉结构留在 `ui/primitives` 与 `ui/components`。
  换主题时不碰页面逻辑。
- **令牌化**：`ThemeTokens` 是唯一视觉来源（`colors` / `type` / `metrics` /
  `patterns` / `motion` / `backgroundMotion` / `icons`）。页面与组件禁止写死颜色、字号、间距、动效时长、
  `Icons.x`；`test/widgets/design_system_test.dart` 会静态扫描并失败。
- **插槽**：组件在固定位置留 `AppSlot`，功能模块通过 `AppUiSlots` 追加 widget；
  插槽只追加、不替换核心结构。主题包是 JSON + 受控资源，不能注入代码。

主题包可以覆盖 `ThemePalette` 的色板、`metrics` / `radii` / `motion` / `icons`，
并携带受控资源（字体 / 页面背景 / 预览图 / 图标，位图与安全 SVG）；不执行任意 CSS / JS / Dart，
也不能改布局。图标统一走 `ThemeTokens.icons` + `PixelIcon`。

**新增或修改任何 UI 样式前，先读 [`docs/theme-rules.md`](docs/theme-rules.md)。**
该文件是强制规则：新视觉值必须进 `ThemeTokens` 且能被主题覆盖；不能覆盖的必须写进
「不可主题化」清单。不允许先写死样式再补主题。

系统层同样跟随主题：Material 默认组件走 `buildMaterialTheme`，状态栏 / 导航栏走
`systemUiOverlayStyleFor`，键盘明暗走 `ThemeKind`，通知颜色走 `TaskNotifier` 的
`color` 参数。

界面文案遵循 [`docs/ui-copy.md`](docs/ui-copy.md)：只展示功能 / 用法 / 状态 / 风险，
不展示实现原理（存储、加密、并发、协议、ffmpeg 等）；新增解释性提示前先询问用户。
可用 `PixelHelp` 在控件旁原位展开「?」帮助，不要用页面中心弹窗。

文字层级遵循 [`docs/typography.md`](docs/typography.md)：所有文字只用 `t.type.*` 的五级
（`display` / `heading` / `label` / `body` / `caption`），`button` / `micro` 是 L4 / L5 变体；
禁止 `copyWith(fontSize:)`、`TextStyle(...)` 或在页面里临时改字重。

### 7. 最低 Android 版本

`minSdk = 29`（Android 10）。下载目录默认 `Download/chengyu/`，可在设置页选 Download 内其他文件夹；Android 11+ 通过 FUSE 直写下载目录里的隐藏任务子目录 `.tbx-<taskId>/` 再同目录改名，不需要存储权限；Android 10 在首次下载时申请 `WRITE_EXTERNAL_STORAGE`（`maxSdkVersion=29`）并开 `requestLegacyExternalStorage`，不可直写时回退 `MediaStore` 复制；通知渠道（26+）天然存在。
不要引入要求更低 minSdk 的依赖，也不要为了「兼容更老机器」去降这个值。

## 语言与平台能力选择（Dart 优先，原生按需）

**本项目是 Flutter 跨平台框架：代码优先用 Dart 写，尽量用一套 Dart 代码实现各端通用能力；确实无法用 Dart 实现时才用其他语言（Android Kotlin / Java，iOS Swift / ObjC）。** 平台 API / 系统集成 / 原生 SDK / 性能敏感边界按需用原生语言，优先成熟插件；不要为了「纯 Dart」重复造轮子，也不要把平台代码散落到页面。这条是长期规则，也是通用判断；本项目的硬约束（禁止 WebView / 本地 JS 引擎、平台差异只在能力层）优先。

- **优先 Dart**：UI 布局与交互、路由、状态管理、业务逻辑、数据模型、校验、网络请求 / 缓存 / 序列化、与平台无关的算法和流程编排，以及 Android / iOS / Web 共享的代码。
- **按需原生（Android Kotlin / Java，iOS Swift / ObjC）**：平台 API（后台服务、通知、传感器、文件与存储、剪贴板、深链等）、系统集成（Widget、App Shortcuts、Share Extension、后台任务等）、硬件 / 厂商能力、只有原生 SDK 的第三方能力、性能敏感边界（音视频编解码、图像处理、加密、大计算量）。统一经 `lib/capabilities/` 的抽象接口 + 插件 / Platform Channel / FFI 接入，平台差异仍然只能出现在能力层。
- **插件优先**：按上面的依赖体积规则评估；维护良好的成熟插件直接用，不手写 Kotlin / Swift，也不在 Dart 里重造平台能力。Web 的平台差异用条件导入 / `dart:js_interop`；当前 Flutter Web 只走同源 `/api/direct`，不加载本地解析器。
- **不教条化**：稳定的轻量 JS / 跨端逻辑如果桥接成本明显更低可以桥接，但本项目已经将平台解析器（现覆盖抖音 / 快手 / B 站 / 百度 / 微博）迁为 Dart，并明确禁止本地 JS 引擎和 WebView；高频、大数据不要走 MethodChannel，必要时用 FFI、原生实现或放到后端。
- **当前例子**：分段下载的时间范围模型、弹窗、本机 Range 代理、进度 / 取消 / 任务编排全部是共享 Dart；只有最终无损裁剪调用 `MediaMerger.trim` 的平台实现（Android 当前为 ffmpeg，iOS Phase 6 计划用 AVFoundation）。

## 结构

```text
lib/
  app/             # 路由、AppShell、底部五个 tab
  core/            # 领域纯函数：书签 / JSON / MediaPlan / 首页磁贴排布（禁止 dart:io）
  ui/              # 所有共享 UI 代码（不含业务）
    ui.dart        # 设计系统统一入口
    theme/         # ThemeTokens、色板、主题推导
    primitives/    # 原子组件：按钮、输入、面板、缩略图、进度条
    components/    # 组合组件：页面骨架、列表行、对话框、标签栏
    slots/         # AppSlot / AppUiSlots
  features/        # home / media / music（pages / player / session / widgets）/ video（pages / player / session / widgets）/ video_library / bookmarks / json / platform_login / settings / themes（禁止平台判断）
  capabilities/    # clip / download / files / merge / music_artwork / music_cache / music_feed / network / notify / parse / platform_login / playback / player_system / probe / share / storage / sync / vault / video_feed / video_library
                    # parse/src 下是纯 Dart 的五平台解析器与命名 / 计划映射；playback/audio_focus 收敛音频焦点与打断
third_party/
  ffmpeg/          # ffmpeg：版本 / 组件配置 / 构建 / 产物（README 为唯一说明）
assets/
  fonts/           # 点阵字体与授权
docs/              # 计划、架构、能力矩阵、主题、测试、决策
```

## 依赖策略

默认可以使用维护良好、采用率高的包，不需要为了「少一个依赖」去手写平台代码。判断标准只有体积：

- **预估增量 ≤ 2 MB**：直接用，在提交说明里写清用途
- **预估增量 > 2 MB**：先说明「用途 / 体积 / 替代方案」，**等用户确认**再改 `pubspec.yaml`
- 体积以 **CI 实测**为准（APK 前后差、Web gzip 前后差），不看 pub 缓存大小；纯 Dart 包编译后通常远小于源码体积

不要提前把用不到的插件写进 `pubspec.yaml`：插件的原生代码会随包编译，即使用不上也会进 APK。按阶段引入。

### 当前依赖

| 依赖            | 用途                                                                                                                          |
| --------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `material_ui`   | Material 官方包                                                                                                               |
| `crypto`        | md5 / sha256                                                                                                                  |
| `archive`       | `.tooltheme` zip 读写；网易云二维码 PNG 压缩                                                                                  |
| `qr`            | 网易云音乐扫码登录本地生成二维码矩阵（纯 Dart，无原生代码）                                                                   |
| `path_provider` | 应用目录                                                                                                                      |
| `flutter_svg`   | 主题包 SVG 资源                                                                                                               |
| `sqflite`       | 解析 / 下载历史本地 SQLite（系统 SQLite，无额外 native 库）                                                                   |
| `video_player`  | 下载历史回放：视频播放（Android Media3 / ExoPlayer、iOS AVPlayer，Web 不启用播放入口；界面自绘）                              |
| `just_audio`    | 公共视频 / 音乐播放器的音频播放（Android 与 `video_player` 共用 Media3 / ExoPlayer，iOS AVPlayer）                            |
| `audio_session` | 音乐播放器音频焦点、临时打断恢复 / 压低与耳机拔出暂停（`just_audio` 已传递携带，改为直接依赖，不新增原生包与 APK 体积）       |
| `web`           | 浏览器能力层的 `package:web` / `dart:js_interop` 绑定（fetch / OPFS / IndexedDB / Blob / 文件选择；原为传递依赖，不进入 APK） |
| `pinyin`        | 本地音乐按名称 / 按作者的中文拼音排序、分组首字母与拼音搜索（纯 Dart 字典表，无原生代码，源包 1.3 MB、零传递依赖）            |

`sqflite_common_ffi` 只在 `dev_dependencies` 用于宿主机 SQLite 单测，不进入 APK。

不在 `pubspec.yaml` 里的包按需引入；先按上面的规则说明用途 / 体积 / 替代方案，预估增量 > 2 MB 等用户确认；不要提前把用不到的插件写进去。

## 体积记录

**不设 APK 硬上限**（用户已取消 20 MB 限制）。体积怎么方便怎么来，但必须可观察：

- CI 的 `apk` job 每次报告各 ABI 体积
- 单次增加 5 MB 以上、或比上一版大 20% 以上，要在提交说明里写原因
- Web 首屏（JS + wasm，gzip）仍以 2 MB 为观察线；当前为离线 PWA 本地携带 CanvasKit，Flutter 引擎基线的 gzip 会高于该观察线，CI 报告实测值，改动时需说明原因

新增依赖的体积门槛见上面的「依赖策略」：超过 2 MB 先问。

## 安装包交付

每次产出可安装的 APK（CI 构建或本地构建），都要复制到手机公共目录：

```text
/storage/emulated/0/Download/OpenCode/
```

规则：

- 主包（arm64）固定命名 `chengyu-flutter-arm64.apk`，始终放最新一份
- 需要回溯时另存 `chengyu-flutter-arm64-<短提交>.apk`
- 其它 ABI 按需命名 `chengyu-flutter-<abi>.apk`
- **不要覆盖旧版回退 APK**（已有的旧版客户端安装包保持原样）
- CI 产物在 Actions 的 `flutter-apk` artifact 里；下载后复制，不要把 APK 提交进仓库
- 安装前确认 `applicationId` 与签名一致（当前 `com.chengyu.app`）；新包名与旧版不互通，需先卸载旧版再安装
- release 侧载包固定用仓库内 `android/app/debug.keystore` 签名：本地与 CI 同一把 key，后续版本可直接覆盖安装
- 这把 key 只用于侧载，不用于应用商店；不要换成每次临时生成的新 key

## 常用命令

常用命令：

```bash
flutter analyze
flutter test
flutter test --update-goldens      # 重出视觉基线，需人工看图
flutter build web
flutter build apk --release --split-per-abi
flutter run -d web-server --web-port 5199   # 本机唯一的开发预览方式
```

APK 由 CI 构建，**不在手机上跑 Gradle**。

## 文档地图

| 要改什么                               | 先读                           |
| -------------------------------------- | ------------------------------ |
| 阶段拆解、验收标准、风险、变更控制     | `docs/plan.md`                 |
| 分层、数据流、解析链路、状态与错误模型 | `docs/architecture.md`         |
| 平台能力矩阵、降级规则、接口签名       | `docs/capabilities.md`         |
| 主题 token、组件层、插槽、主题包格式   | `docs/theming.md`              |
| 新增 UI 样式的主题化强制规则           | `docs/theme-rules.md`          |
| 动画分层、事件 / 效果词表、动画配方    | `docs/motion.md`               |
| 文字层级、五级字号与对比度             | `docs/typography.md`           |
| 页面文案、提示、帮助与副标题规范       | `docs/ui-copy.md`              |
| 单元 / golden / 集成测试、CI、基线更新 | `docs/testing.md`              |
| 关键决策记录（为什么这么选）           | `docs/decisions.md`            |
| Phase 0 兼容性结论、已知约束           | `docs/compatibility.md`        |
| ffmpeg 组件、构建、体积、许可          | `third_party/ffmpeg/README.md` |

## 完成标准

每个 Phase 收尾按顺序：

```text
dart format --output=none --set-exit-if-changed .
flutter analyze              # 0 error
dart test                    # 纯 Dart 单测
flutter test                 # widget + golden
flutter build web            # 护栏：共享层不许混入平台 API
```

改 UI 追加：golden 对比 + 真机（或 CI APK）安装验证。
文档在 Phase 收尾统一更新一次，记录当前状态，不写变更日志。

## 每轮收尾约定（必须执行）

每轮对话完成修改或新功能后，最后一个环节固定为：

1. 完成对应验证并在本地提交
2. push `main` 和 `feat/flutter-rewrite`（两分支同步同一提交）
3. 等 GitHub Actions 的 FFmpeg / split APK 构建通过
4. 只把最新 `chengyu-flutter-arm64.apk` 复制到 `/storage/emulated/0/Download/OpenCode/`，保留旧版回退 APK，不附加其他 ABI 或额外版本文件

这是长期约定，无需用户每轮再提醒。
