# ADR · 音乐播放器、音乐首页、本地音乐、歌词、缓存与推荐流交互

返回 [`../decisions.md`](../decisions.md) 索引。

## ADR-0064 公共音乐播放器与下载音频列表

**背景**：下载音频此前由页面内的 `MediaViewerPage` 播放，没有全局播放状态、队列、循环 / 随机、续播与跨页面持续播放；用户希望按主流音乐播放器重做，并把播放器抽成不依赖下载历史的公共组件，后续可接更多音源与功能（歌词、歌单、本地音乐库、后台播放等）。

**决定**：

- **公共播放器边界**：新增 `features/music/`。`MusicTrack` 只包含标题、位置、作者、来源、文件名、时长、封面与 headers，不依赖媒体任务模型；`MusicPlaybackSession` 是应用内全局会话（队列、当前曲、循环 / 随机、倍速、续播、持久化、音频焦点、生命周期），不依赖任何页面；
  `MusicPlayerPage` 与 `MusicMiniPlayer` 只观察和操作会话。下载历史通过 `features/media/audio_tracks.dart` 把音频成品适配成 `MusicTrack`。
- **会话与持久化**：`<support>/music-progress.json` 保存逐曲进度（key 为 `file:` / `contentUri:` + 位置），`<support>/music-session.json` 保存队列 / 当前索引 / 位置 / 循环 / 随机 / 倍速 / 随机前原队列（暂停态冷启动恢复，不自动出声）；
  进度规则与视频一致（有记录续播并提示「已从 mm:ss 继续」，剩余不足 5 秒或播完从头，播完清除该曲进度）。「关闭播放」清空会话与快照并移除迷你条，保留逐曲进度。播放进度与队列变更串行落盘，读写失败静默降级。
- **播放行为**：打开自动播放；上一首在当前曲超过 3 秒时先回到开头；顺序 / 列表循环 / 单曲循环与独立随机开关；随机开启保留当前曲并打乱其余队列，关闭恢复原顺序；队列支持下一首播放、移除（当前曲不可移除）、待播重排与点选跳转；倍速 `0.5x–2.0x`；缺失曲目在用户主动打开 / 手动切歌时显示错误并可重试，自动连播时跳过并轻提示，
  整队不可播停在错误态；播完后再点播放从当前曲 0 秒开始。
- **UI**：全屏播放页使用 `PixelMediaStage`、竖屏锁定（退出恢复）、顶部收起 / 来源 / 更多、大封面与主题化占位、标题与作者 / 来源、可拖动进度条与时间、随机 / 上一首 / 播放暂停 / 下一首 / 循环、底部倍速 / 队列 / 更多；面板含倍速档位、完整队列（当前高亮、待播拖动 / 下一首播放 / 移除）与曲目信息 /
  关闭播放；左上收起、下滑收起、系统返回都保持播放。迷你播放条显示封面、标题、提示 / 作者、播放暂停、下一首与细进度条，根级 `MusicOverlayHost` 在二级页面浮在底部并让出安全区，在根路由由 `AppShell` 放在底部导航上方；`PixelMediaStage` 通过 `MediaStageScope` 隐藏迷你条，弹窗 /
  底部动作表通过 `AppRouteTracker` 隐藏。页面全部视觉走现有 `ThemeTokens.player`（`AppPlayerTokens`）与 `icons`，不新增独立主题组（后续改版改用独立音乐令牌与 QQ 音乐式布局，见 ADR-0065）；新增随机 / 循环 / 单曲循环 / 上一首 / 下一首图标 token。V1 不做歌词入口、
  视频式半屏手势、滑走迷你条关闭。
- **首页与下载历史入口**：首页「音乐」模块改为 `DownloadedMusicPage`，汇总已完成历史记录中的音频成品（历史快照元数据、旧记录回退文件名、未知作者 / 主题占位封面兜底），点击以当前可见列表为队列播放并留在列表，行尾「⋮」提供下一首播放；`PlaybackEngine.supported == false`（Web /
  桌面）时隐藏模块与磁贴。下载历史点「音频」按钮（或默认音频的卡片）用该任务全部音频替换队列、从第一首开始播放并打开全屏播放页；`MediaViewerPage` 只处理图片，不再播放音频。
- **能力与联动**：复用 `PlaybackEngine.openAudio` / `just_audio`，补全音频控制器的倍速、音量、缓冲、完成状态与非阻塞 `play()`；`capabilities/playback/audio_focus*.dart` 封装 `audio_session`（直接声明已在 `just_audio`
  中传递携带的依赖，无新增原生包），处理短暂打断暂停后恢复 / duck 压低恢复、永久丢失焦点与耳机拔出暂停；切后台 / 锁屏暂停，回前台保留位置。`VideoPlayerPage` 增加可选的 `onPlaybackStarted` 回调，`AppShell` 用它暂停音乐会话且视频结束后不自动恢复。`MediaTaskStore` 提升到
  `AppShell` 共享给解析页与音乐页，并增加加载全部分页供下载音频列表汇总。
- **测试与文档**：新增 `music_stores_test.dart`、`music_session_test.dart`、`music_player_page_test.dart`、`downloaded_music_page_test.dart`、`mini_music_player_test.dart`、
  `music_integration_test.dart`；重写 `media_viewer_page_test.dart` 为图片查看，更新 `tasks_page_test.dart` 与音频入口 / 视频暂停音乐测试；golden 新增音乐播放器、迷你播放条、下载音频列表并更新媒体查看器，共 29 张；同步架构、能力矩阵、主题、测试、兼容性、计划与
  AGENTS 文档。

**后果**：音乐播放器与下载历史、任务和视频播放器解耦，后续新增音源只需提供 `MusicTrack`；应用内播放、队列、续播、迷你条与视频互斥完整可用，但后台播放 / 通知栏 / 锁屏 / 蓝牙线控、歌词、睡眠定时器、均衡器、收藏 / 歌单、本地系统音乐库、在线音源与无缝播放仍留二期。
---

## ADR-0065 音乐播放器主题化与 QQ 音乐式视觉改版

**背景**：首版音乐播放器复用视频的三段深色渐变与 `ThemeTokens.player`，日间主题下仍是全黑舞台，且布局是普通居中封面 + 底部胶囊按钮，与用户期望的主题绑定和有辨识度的音乐播放器界面差距明显。用户要求不要全黑、跟随主题提供浅色与深色、界面参考 QQ 音乐，同时保留现有功能与交互。

**决定**：

- **独立令牌**：新增 `ThemeTokens.music`（`AppMusicPlayerTokens`），按当前 `ThemeKind` 从色板派生：日间主题为低饱和强调色到页面色的柔和渐变，夜间主题为带强调色倾向的深色渐变（像素深也避免纯黑）；唱机卡片、面板、按钮、进度条、黑胶唱片 / 纹路 / 边缘、唱臂 / 配重、提示条与投影全部走
  token。可选 `music*` 额外颜色键加入 `ThemePalette.extraColors` 白名单，旧主题包缺省时使用派生默认值；`musicPlayed` 缺省跟随主题强调色。视频播放器继续使用固定深色的 `ThemeTokens.player`，不被日/夜间主题改浅。
- **QQ 音乐式布局**：全屏页仍是竖屏锁定、沉浸式舞台，顶部收起 / 正在播放与来源；中心唱机卡片内绘黑胶唱片与固定唱臂，唱片中心圆形嵌封面 / 主题占位；下方大标题、作者与来源 / 时长信息行；进度条上方为倍速 / 队列 / 更多操作行，细进度条、时间与随机 / 上一首 / 大号圆形播放暂停 / 下一首 / 循环在下方；
  底部轻提示区域替代顶部提示（续播、自动跳过等），不显示歌词 / 评论 / 收藏 / 下载 / VIP 等不存在的功能。倍速 / 队列 / 更多仍为底部抽屉面板，跟随浅 / 深主题底色与圆角；「更多 → 关闭播放」保留。
- **动效与边界**：唱片在播放时缓慢旋转、暂停停住、系统或用户减少动画时保持静止；不按封面动态取色；不新增第三方依赖，不引入原生通道。交互逻辑保持不变（收起 / 下滑 / 系统返回继续播放、进度拖动、队列重排 / 下一首播放 / 移除 / 跳转、错误重试、提示与续播规则）。
- **迷你播放条**：改为跟随主题浅 / 深色的圆角卡片，保留封面、标题、提示 / 作者、播放暂停、下一首与底部细进度条；高度随主题字号与控件高度自适应，根级位置、浮层避让与隐藏规则不变。首页下载音频列表保持现有主题组件，不在本次改动范围。
- **测试与文档**：新增 `music_theme_test.dart` 校验日/夜间派生、视频保持深色、`music*` 覆盖与旧包回退；`music_player_page_test.dart` 增加唱片旋转 / 暂停 / 减少动画断言；golden 新增音乐播放器的浅色 / 夜间与迷你播放条的浅色 / 夜间变体（共 33 张），并在像素深下复核；
  同步主题、规则、架构、能力矩阵、测试、兼容性、计划与 AGENTS 文档。

**后果**：音乐播放器在四套内置主题与自定义主题包下都有浅 / 深对应的柔和视觉，与视频播放器的深色沉浸控制层解耦；未来新增歌词、收藏等能力时可继续沿用同一套主题令牌与 QQ 式版式。封面取色、歌词、后台播放等仍留二期。
---

## ADR-0066 音乐播放页布局细化：六操作入口、贴底实心播放键与四态播放模式

**背景**：首版主题化音乐播放页上线后，真机查看发现歌名过大、传输行离底部太远、侧边按钮偏小且播放键是描边圆不够醒目；同时随机与循环分成两个按钮、倍速单独占一个入口，与用户提供的参考布局不一致。用户要求按参考图重排下半部分：六个操作入口（没有的功能先占位）、循环 / 单曲 / 随机合并成一个按钮、队列移到原循环位置、倍速并入「更多」。

**决定**：

- **曲目信息与底部**：曲名从 `display` 降为 `heading`；传输行下方不再预留空提示条高度，轻提示改为不占布局高度的浮层（位于传输行上方），传输行以固定底部内边距贴底。
- **六操作入口**：进度条上方改为六个等宽无底框图标 + 文字入口：收藏 / 已下载 / 评论 / 高音质 / 音效 / 更多。前五项暂无真实功能，常态使用 `music.muted`、不高亮，点击在轻提示浮层显示「暂未支持」并自动消失；只有「更多」打开面板。新增 `favorite` 图标 getter 与 `comment`
  图标（`comment_outlined`），音效复用 `tune`，不伪造收藏 / 评论 / 音质状态。
- **传输行**：左侧四态单按钮（顺序播放 → 列表循环 → 单曲循环 → 随机播放 → 循环），激活态用 `music.played`；队列移到最右；侧键触控区 `buttonHeight + md`、图标 `icon + sm`；播放键改为实心强调色圆盘、`music.playForeground` 图标与 `music.playGlow` 光晕，尺寸
  `buttonHeight * 2`，错误态保留描边重试键。新增 `musicPlayForeground` / `musicPlayGlow` 额外颜色键，默认按 `musicPlayed` 亮度与夜间 / 日间强调色派生。
- **模式与会话**：新增 `MusicPlayMode` 四态视图与会话 `playMode` / `cyclePlayMode()`，底层继续使用 `shuffle` + `repeatMode`（随机档 = `shuffle=true` + `repeatMode=all`）以兼容持久化与既有逻辑。
- **更多面板**：移除独立倍速面板，更多面板改为「播放速度（6 档）」→「曲目信息」→「关闭播放」。
- **进度条**：轨道粗细保持 `metrics.xs`，滑块改为实心强调色并加 `music.playGlow` 光晕。
- **测试**：新增会话四态循环测试与占位提示测试，更新播放页模式 / 倍速测试，重出 3 张音乐播放器 golden（仍为 33 张）；同步架构、主题、能力矩阵、测试、兼容性、计划与 AGENTS 文档。

**后果**：播放页下半部分与参考布局对齐，后续实现收藏 / 评论 / 音效等能力时只需替换占位回调，不需要重排布局；`MusicPlayerPage` 不再有独立倍速面板入口。
---

## ADR-0067 音乐播放页传输行图标放大与圆角变体

**背景**：ADR-0066 重排后传输行位置正确，但对照参考图，四个侧边按钮实际墨迹只有播放圆盘的 15–25%，播放三角形也偏小，且直角细线图标与参考图的圆角饱满风格不一致。

**决定**：

- **尺寸**：播放圆盘保持 `buttonHeight * 2`（72）；侧键触控区从 `buttonHeight + md` 放大到 `actionButtonHeight`（56）；侧键与播放 / 重试图标从 `icon + sm`（24）与 `icon + icon / 2`（27）统一放大到 `buttonHeight + md`（46），全部从
  `metrics` 派生。
- **图标风格**：音乐页改用 Material rounded 变体，通过 `AppIcons` 新增的 `playRounded` / `pauseRounded` / `skipPreviousRounded` / `skipNextRounded` / `repeatRounded` / `repeatOneRounded` /
  `shuffleRounded` / `queueMusicRounded` getter 暴露，并在 `themeIconCatalog` 注册对应名称供主题包替换；视频播放器继续使用原有直角图标 getter。
- **队列图标**：由 `playlist_play` 换成参考图样式的 `queue_music_rounded`，功能与无障碍标签不变。
- **激活态**：播放模式按钮在非「顺序播放」时继续用 `music.played` 高亮，其余图标保持 `music.foreground`，不照搬参考图的全单色。
- **测试与文档**：播放页测试增加图标尺寸与触控区尺寸断言，重出 3 张音乐播放器 golden；同步架构与主题图标文档。

**后果**：传输行图标与参考图比例接近，且仍受 `metrics` 与 `icons` 主题覆盖控制；视频播放器外观不受影响。
---

## ADR-0068 音乐播放页传输行图标回调到适中尺寸

**背景**：ADR-0067 把侧键与播放图标统一放大到 `buttonHeight + md`（46）后，侧键图标实际墨迹达到播放圆盘的 32–50%，线宽随字号等比变粗到约 3.8pt，对照参考图显得又大又粗；同时触控区放大到 56 后外侧按钮被推得比参考图更靠内。

**决定**：

- **侧键缩小**：四个侧键图标名义尺寸从 `buttonHeight + md`（46）回调到 `icon + md + sm`（34），实际墨迹约为循环 24×26、上一 / 下一首 17×16、队列 26×19，相对 72 圆盘约 24–36%，线宽相应降到约 2.8pt。
- **播放键保持**：播放 / 重试图标维持 `buttonHeight + md`（46，实际三角约 24×26）、圆盘维持 `buttonHeight * 2`（72），让播放键继续作为视觉主控件。
- **触控与间距**：侧键触控区保持 `actionButtonHeight`（56）不缩；传输行左右内边距从 `lg`（16）收到 `md`（10），让外侧按钮向屏幕边缘靠拢，更接近参考图的疏密。
- **图标样式**：继续使用 Material rounded 变体与既有 `AppIcons` getter，不引入自绘 SVG；若后续仍不满意形状再考虑内置矢量兜底。
- **测试与文档**：播放页测试区分侧键与播放图标尺寸断言，重出 3 张音乐播放器 golden；同步架构文档。

**后果**：传输行侧键轻重与参考图更接近，同时保留 56 的触控热区；播放圆盘与播放图标不变。
---

## ADR-0069 仿 MusicFree 的音乐首页、本地音乐扫描与最近播放

**背景**：用户希望把首页「音乐」模块从单一「已下载音频列表」改成 MusicFree 安卓端首页的结构：搜索栏、最近播放、四宫格磁贴、「我的 / 收藏」标签与歌单行；同时要求「本地音乐」能扫描手机里全部音乐或指定文件夹。

**决定**：

- **页面结构**：新增 `MusicHomePage`（音乐模块首页），保留 AppShell 顶部模块标签与侧边栏汉堡，不重复画汉堡；全屏播放页与全局迷你播放条保持不变。视觉走 `ThemeTokens.music` 与主题派生，不写死橙色；新增 `music.accentSoft`（`musicAccentSoft`
  可覆盖）作为图标底块与当前曲目高亮；新增 `trophy` / `flame` 图标名。
- **真实内容与占位**：最近播放接入全局会话，成功开始播放才记录，同文件去重前置，最多 100 首，存本机 `music-recent.json`，卡片副标题显示最近一首，最近播放页支持倒序列表、下一首播放与二次确认清空。本地音乐磁贴进入 `LocalMusicPage`；下载管理进入现有 `TasksPage`；榜单、推荐歌单、收藏标签、`+`、`⋮`
  显示「暂未支持」占位；「我的」只展示真实自动入口「已下载音乐」（打开现下载音频列表二级页）。
- **本地音乐能力**：新增 `capabilities/music_library` 与 Android `MusicLibraryChannel`（`chengyu/music_library`）；「全部音乐」走 MediaStore 全部音频且不过滤（用户明确要求），Android 13+ 申请 `READ_MEDIA_AUDIO`、10–12 使用
  `READ_EXTERNAL_STORAGE`；「指定文件夹」用 SAF 目录树选择任意目录、持久只读授权、递归扫描常见音频格式，移除只释放授权；首次进全部音乐自动请求一次权限并记住已请求，之后拒绝显示去授权 / 打开设置；内嵌封面按需读取压缩并内存缓存。
- **缓存、去重与搜索**：模式、文件夹与扫描缓存持久化到 `music-library.json`；先显示缓存再后台刷新；同一文件按规范路径 / URI 去重，`MusicTrack.filePath` 让本地音乐与已下载音频共享 `progressKey`（续播进度与最近播放）；搜索页合并已下载与本地音乐，优先保留已下载条目，匹配标题 / 作者 /
  来源 / 文件夹；本地音乐未授权时不主动弹权限。
- **平台**：Android 真实扫描；其他平台磁贴提示「暂未支持」。
- **测试与文档**：新增音乐首页、搜索、本地音乐、最近播放与本地音乐库 / 通道测试，更新已下载列表与首页集成测试；golden 新增音乐首页（像素深 / 浅色 / 夜间）与本地音乐并更新已下载音乐 golden（共 37 张）；同步架构、主题、能力矩阵、兼容性、测试与 AGENTS 文档。

**后果**：音乐首页具备真实本地筛选、最近播放与本地扫描能力，缺失的在线 / 歌单功能以占位保持诚实；现有全屏播放器与迷你播放条零回归，本地扫描只读且不新增依赖。
---

## ADR-0070 仿汽水竖滑播放器、两种听歌模式与底部「音乐」tab

**背景**：现有音乐播放器是 QQ 音乐式经典唱机皮肤；希望新增仿汽水音乐的竖向滑动换歌播放器，并能在经典模式与仿汽水音乐之间切换，同时把「音乐」提升为底部中间 tab、在侧边栏提供「听歌模式」配置，且避免两套播放器把代码搅乱。

**决定**：

- **目录结构**：先把 `features/music/` 按职责拆成 `pages/`（首页 / 本地 / 最近 / 搜索 / 已下载）、`player/`（模式分发壳 + `shared/` 共享面板与控件 + `classic/` 唱机 + `soda/` 竖滑）、`session/`（会话 / 模型 / 存储 / 本地库控制器 / 听歌模式）与
  `widgets/`（迷你条 / 浮层 / 封面 / 曲目行），先做纯搬家提交再在其上加功能。
- **听歌模式**：`MusicPlayerMode` 经典 / 仿汽水，默认经典；`MusicPlayerModeController` 全局持有并持久化到 `music-player-mode.json`，由 `MusicPlayerModeScope` 注入；侧边栏内置「听歌模式」两个单选项，全屏播放页顶栏提供快捷切换按钮，两处双向同步、
  立即换皮不打断播放。经典与汽水共用 `MusicPlayerStage` 与同一个 `MusicPlaybackSession`，不复制会话逻辑。
- **导航**：底部 5 tab 为 首页 / 书签 / 音乐 / 工具 / 设置（中间音乐用普通 `PixelTabItem`；不支持本地播放时隐藏音乐 tab 与磁贴）。经典模式下「音乐」tab 显示现有仿 MusicFree 音乐首页，仿汽水音乐下直接显示竖滑播放器常驻实例；首页顶部模块条去掉音乐模块，保留音乐磁贴并点击切到音乐 tab。列表点歌、
  搜索、最近播放、已下载、迷你条点击仍统一 push 全屏播放页并按当前模式渲染皮肤；在仿汽水音乐 tab 上隐藏迷你条。
- **仿汽水播放器**：feed 只用当前会话队列，不伪造推荐源；向上滑下一首、向下滑上一首，沿用会话四态模式（单曲循环仍切下一首，顺序模式边界回弹，循环 / 随机模式边界回绕）；取消整页下滑收起，用顶栏收起 + 系统返回；路由锁竖屏，tab 内自适应。顶栏左：tab 内「音乐库」/ 路由内「收起」，右：模式切换（tab 内另有搜索按钮）。
  封面下两行显示真实队列信息与续播 / 跳过提示，不伪造歌词；歌名 + 来源标签、作者；操作行喜欢 / 评论 / 分享为「暂未支持」占位且不显示计数 + 真实「更多」面板；底栏为进度条与时间、播放模式、播放 / 暂停、队列。无歌空态给「本地音乐」「已下载音乐」真实入口。
- **主题**：新增独立 `AppSodaPlayerTokens`（`ThemeTokens.soda`）与 `soda*` 主题包覆盖键，经典 / 仿汽水分别配色；两者都按主题日 / 夜间派生、不按封面动态取色；新增 `share` 图标令牌。
- **测试与文档**：新增听歌模式存储 / 控制器、仿汽水播放器、AppShell 音乐 tab 与侧边栏测试；golden 新增仿汽水（像素深 / 浅色 / 夜间 / 空态）并更新 5 tab、首页模块、侧边栏与经典播放器基线（共 41 张）；同步架构、主题、规则、能力矩阵、兼容性、测试、计划与 AGENTS 文档。

**后果**：两套播放器皮肤共用同一会话与舞台，目录按职责清晰分层；仿汽水音乐具备竖滑切歌、主题 token 化与持久化切换，缺少的歌词 / 推荐 / 互动以占位保持诚实；Web 与不支持本地播放的平台继续隐藏音乐 tab 与磁贴。
---

## ADR-0071 仿汽水音乐局部封面取色、整屏无缝布局与播放器 / 更多面板改版

**背景**：仿汽水音乐播放器第一版把播放模式、队列放在底栏，更多面板复用了经典模式布局；希望名称改为「仿汽水音乐」、播放 / 暂停键覆盖底部音乐 tab、循环与播放列表收进更多面板，并且封面主色驱动播放器所在页面变色、播放器上下滑时整屏背景跟随滑动，同时更多面板里的播放速度与曲目信息只显示标题、点击展开。后续修订：封面取色只作用于仿汽水音乐「音乐」tab
与全屏仿汽水播放页，其它页面回归主题控制；「音乐」tab 整屏铺满、去分割线、底部 tab 栏透明悬浮，PageView 从屏幕顶部到底部整屏滑动。第二阶段修订：播放页整屏渐变方向不再固定，改为按封面网格亮度拟合出的暗→亮方向确定起点 / 终点（纯色回落默认纵向）；渐变明度差压缩为小幅过渡并去掉固定角光晕。第三阶段修订：播放页配色不再用最鲜艳主色 +
日间白底混合，改为整张封面面积平均氛围色，压成低饱和中等偏深底色并统一浅色文字 / 图标（日间 / 夜间播放页都接近汽水式沉浸氛围，其它页面仍由主题控制）。

**决定**：

- **改名**：听歌模式第二项由「仿汽水模式」改为「仿汽水音乐」（内部枚举 / 持久化键仍为 `soda`，`parse` 兼容旧文案）。
- **底栏与 tab 覆盖**：仿汽水音乐播放器底栏只保留进度条与时间；tab 内由 `PixelTabBar.overrides` 在选中仿汽水音乐「音乐」tab 时把中间「音乐」tab 覆盖为播放 / 暂停圆键，其它 tab 恢复普通 tab；push 的全屏页底部居中保留同款播放 / 暂停圆键。播放模式与队列移出底栏。
- **更多面板**：仿汽水音乐更多面板按附图做 5 个圆形按钮（加歌单 / 播放模式 / 定时关闭 / 下载 / 少推荐，只有播放模式真实四态循环，其余「暂未支持」不伪造计数）+ 播放列表卡片（默认 4 首、查看更多展开全部，当前曲目高亮与播放条，点按跳转，保留下一首播放 / 移除 / 拖动排序，右上模式胶囊同步并可选）+ 默认收起、
  点击独立展开的「播放速度」「曲目信息」+ 关闭播放；经典模式更多面板也只保留折叠的播放速度 / 曲目信息 + 关闭播放，经典底栏传输行不变。新增 `thumbDown` 图标令牌。
- **封面取色**：新增 `MusicCoverColorCache`（`features/music/session/music_cover_color.dart`）：本地内嵌封面经 `MusicArtworkCache`、网络封面经带 headers 的 `NetworkImage` + Flutter `ui.Image.toByteData` 取样，
  按饱和度加权量化主色、按面积加权求模糊平均氛围色、并用网格亮度最小二乘拟合明暗方向，结果整体内存缓存；失败 / 无封面返回 null。新增 `ui/theme/cover_tint.dart`：由封面面积平均氛围色通过 `ThemePalette.recolor(kind: night)` 重算完整 `ThemeTokens`（保留字体 / 尺寸 /
  圆角 / 动效 / 图标，重算 `colors` / `patterns` / `player` / `music` / `soda`），氛围色限制饱和度并二分压到目标中等偏深亮度（0.125–0.16 相对亮度），局部统一浅色文字 / 图标与半透明表面，文字与强调色经对比度保护，清空主题包额外颜色覆盖；日间 /
  夜间主题下播放器都呈封面氛围底而非浅底深字。根节点 `main.dart` 不再做全局封面覆盖，始终使用用户主题。新增 `MusicCoverTheme`（`features/music/widgets/music_cover_theme.dart`）在仿汽水音乐「音乐」tab（需选中且当前有歌曲）与全屏仿汽水播放页局部套用
  `coverTintedTheme`，切到其它 tab / 二级页 / 全局弹窗 / 经典模式 / 无封面 / 取色失败时立即恢复主题原色并回退 `ThemeTokens.soda`；页面仍只读 `ThemeTokens`。整屏布局上，仿汽水音乐 tab 的 PageView 与每首歌的封面渐变背景铺满整个屏幕（状态栏到系统导航栏），顶栏 / 进度条 /
  透明无边框的底部 tab 栏固定悬浮，去掉顶栏与底栏的分割线、阴影、面板底色与棋盘格；上下滑时背景与内容从屏幕顶 / 底整屏滑动，tab 栏使用封面派生汽水配色。
- **测试与文档**：新增封面取色缓存 / 量化 / 主题派生、仿汽水音乐更多面板与背景滑动、tab 播放键覆盖测试；golden 新增仿汽水音乐更多面板、封面取色播放器、tab 播放键覆盖并重出仿汽水音乐空态与侧边栏（共 44 张）；同步架构、主题、规则、能力、兼容性、测试、计划与 AGENTS 文档。

**后果**：仿汽水音乐更接近汽水交互（模糊平均氛围底 + 浅色文字、更多面板、tab 播放键、封面氛围色与滑动背景），同时保留可读性与无封面回退；经典模式与其它页面保持用户主题日 / 夜配色，无封面时播放器回退主题 `soda` 令牌。
---

## ADR-0072 仿汽水音乐更多面板宿主、独立倍速 / 曲目信息弹窗与临时倍速

**背景**：仿汽水音乐「音乐」tab 的更多面板渲染在舞台自己的 `Stack` 内，被 `AppShell` 的底部 tab 栏盖住；更多里的播放速度 / 曲目信息仍是折叠区块，倍速只有 6 个固定档位。希望底部面板弹出时能覆盖 tab 栏；播放速度 / 曲目信息点击后先收起更多再各自从底部弹出；倍速改为 0.5x–2.0x、0.1x
步进滑杆并带「应用到全部音乐」。

**决定**：

- **每页进度条**：仿汽水音乐「音乐」tab 内的播放时间进度条（进度条 + 当前时间 / 总时长）从固定底栏移入 `_SodaTrackPage` 所在的每首歌页面，位于底部 tab 栏上方并随整屏 PageView 一起滑动；当前页使用会话实时进度与拖动手势，非当前页只显示该曲 `track.duration` 与 `00:00` 且禁用拖动。
  全屏路由仍是固定底栏（进度条 + 播放键），页面让出固定底栏高度。
- **面板宿主**：`MusicPlayerStage` 用 `OverlayPortal` 把 `MusicPlayerPanelSheet` 挂到最近的 `Overlay`（页面路由之上、`AppShell` tab 栏之上），仍在舞台上下文内构建以沿用封面取景局部主题；遮罩与面板表面盖住底部 tab 栏。仿汽水音乐 tab 内打开面板时加
  `LocalHistoryEntry`，系统返回先关面板；全屏页沿用 `PopScope`。经典模式队列 / 更多面板行为不变。
- **更多 → 独立弹窗**：仿汽水音乐更多面板的「播放速度」「曲目信息」从折叠区块改为入口行（播放速度行右侧显示当前倍速与右箭头）；点击后在同一宿主内切换为独立底部弹窗，更多立即取消。倍速弹窗为大标题 `倍速播放 1.1x` + 胶囊刻度滑杆 + `0.5x / 1.0x / 1.5x / 2.0x` 刻度 + 「应用到全部音乐」勾选；
  曲目信息弹窗沿用标题 / 作者 / 平台 / 文件名 / 时长。滑杆颜色与尺寸全部读取 `ThemeTokens` / `MusicPlayerPalette`，不写死颜色、不新增依赖。
- **倍速模型**：`MusicPlaybackSession` 保留全局持久化倍速 `globalSpeed`（写入会话快照）；新增按 `progressKey` 绑定当前曲目的临时倍速。`setSpeed(value, applyToAll, persist)`：勾选「应用到全部音乐」写全局并清临时；取消勾选后只改当前曲临时值且不写快照，切歌 /
  重新打开其它曲目即回落全局并在打开曲目时应用全局倍速；再次勾选会把当前倍速提升为全局值。滑杆按 0.1 步进吸附并夹在 0.5–2.0（非整步的经典预设仍可显示在刻度之间，拖动时吸附），拖动中实时生效、松手后持久化。经典模式 6 档预设保持默认全局行为。
- **测试与文档**：新增临时倍速 / 切歌回落 / 全局提升与倍速格式化吸附单测；仿汽水更多入口 → 独立弹窗 / 滑杆步进 / 「应用到全部音乐」切换测试；tab 内面板盖住 tab 栏的几何与命中测试、系统返回先关面板测试；更新更多面板 golden，新增倍速弹窗与 tab 更多面板 golden（共 47 张）；同步架构、能力、兼容性、测试、计划与
  AGENTS 文档。

**后果**：仿汽水音乐底部面板、倍速与曲目信息交互更接近汽水音乐；倍速可任意 0.1x 调节且可选全局 / 仅当前曲；经典模式与其它页面行为不变。\n
---

## ADR-0076 默认本地推荐源与顶部居中推荐源切换

**背景**：希望首次安装默认推荐源为本地，后续切换记住并在下次打开软件时自动沿用；仿汽水音乐「音乐」tab 顶部右侧的推荐按钮改为顶部居中的「推荐源」文字按钮，下方显示当前来源，点击可切换。用户确认「本地」为本地音乐库与已下载音频合并去重。

**决定**：

- **来源与默认**：`MusicFeedRegistry` 新增 `local` 描述（名称「本地」，不发起网络请求）；`MediaSettings.musicFeedSource` 默认值改为 `local`，旧版已启用自定义配置继续自动迁移为 `custom`，已有保存的 `soda` / `custom` 保持原值，未知或空值回退 `local`；
  `MediaSettingsStore` 增加 `loaded` 标记，推荐控制器等设置读取完成后再自动加载，避免启动时用默认来源抢跑。
- **本地推荐**：`MusicRecommendationController` 增加 `localTracksLoader`，由 `AppShell` 注入：加载 `MusicLibraryController.items` 与 `MediaTaskStore` 已下载音频，通过 `mergeLocalMusicTracks` 按
  `progressKey` 去重（本地优先）组成普通本地队列，保留进度 / 最近播放 / 会话恢复；无权限或空库时不弹权限、保留空态与本地 / 已下载入口，从本地音乐页授权返回且队列为空时自动刷新。`switchSource` 持久化来源并立即重载；设置页外部修改来源也会触发重载。
- **顶部入口**：移除仿汽水音乐 tab 顶部右侧的推荐按钮，改为顶部居中 `MusicPlayerSourceButton`（上行「推荐源」、下行当前来源名），点击用统一 `showPixelActionSheet` 展示 本地 / 汽水音乐 / 自定义授权音源（当前项标注「当前」）；选择后立即切换并持久化，重复选择当前在线来源即换一批；
  本地空态不显示在线「为你推荐」按钮；全屏仿汽水播放页不新增该入口。
- **设置页与测试**：设置页「在线推荐」加入本地选项、本地时不显示测试连接，清除自定义配置后回到本地。新增本地合并 / 控制器 / 默认来源 / 启动竞态 / 顶部切换与持久化测试；更新仿汽水 tab、推荐流与设置页 golden（共 49 张）；`flutter test` 共 712 个全部通过；同步
  `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：新装默认不联网、直接使用本地音乐与已下载音频；用户可随时从音乐 tab 顶部切换到汽水公开推荐或自定义源，选择会被记住并在下次启动自动加载。
---

## ADR-0077 推荐源目录统一收拢、顶栏文字同色与更多面板推荐源入口

**背景**：顶栏「推荐源」文字使用强调色 / 次要色，会随封面取色变化，和旁边按钮不一致；部分用户不知道它可以点击。同时本地推荐源此前分散在控制器、AppShell 与 `music_sources.dart`，没有像汽水 / 自定义源一样放进独立子目录，后续新增 QQ 音乐、网易云音乐容易混乱。

**决定**：

- **目录统一**：新增 `lib/capabilities/music_feed/sources/local/local_source.dart`（`LocalMusicFeedSource`）负责本地音乐与已下载音频合并去重；`MusicFeedLocalItem` 加入通用 DTO，本地库 / 下载历史通过 `AppShell` 注入回调提供，
  能力层不反向依赖 features；注册表统一登记 `LocalMusicFeedSource.info`。`music_feed/sources/` 下每个推荐源一个子目录（`local/`、`soda/`、`custom/`），以后 QQ / 网易云照此新增并登记。
- **文字颜色**：`MusicPlayerSourceButton` 的「推荐源」与下方当前来源名统一使用 `palette.foreground`，与旁边图标按钮同色，不再随封面取色强调色变化。
- **更多面板入口**：提取共享 `pickMusicFeedSource` / `showMusicFeedSourcePicker`（`player/shared/music_player_source_picker.dart`）；仿汽水「更多」面板圆形操作行第一位新增「推荐源」按钮（`soda-more-source`），点击打开同一来源选择面板，
  选中后关闭更多面板并持久化切换，取消回到更多面板。经典模式折叠更多不变。
- **测试与文档**：更新本地源合并 / 转换 / 控制器测试、顶栏颜色断言、更多面板第一位推荐源切换测试；更新仿汽水 tab / 推荐流 / 更多面板 golden（共 49 张）；`flutter test` 共 714 个全部通过；同步 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / AGENTS 文档。

**后果**：推荐源代码结构清晰，新增来源只需新增 `sources/<id>/` 子目录并登记；「推荐源」在顶栏与更多面板都有明确入口，文字颜色与播放器其它按钮一致。
---

## ADR-0078 本地个性化推荐算法与收藏 / 本地歌单 / 播放统计

**背景**：本地推荐源原本只是把本地音乐与已下载音频按顺序合并，缺少商业音乐 App 那种“根据收藏、歌单、播放次数等因素推荐”的体验；同时喜欢 / 收藏、加歌单、少推荐还是占位按钮，没有真实数据来源。

**决定**：

- **口味数据**：新增 `MusicTasteStore` / `JsonMusicTasteStore` / `MemoryMusicTasteStore`（`<support>/music-taste.json`）与 `MusicTasteController`，保存收藏列表、本地歌单（id / 名称 / 创建时间 / 曲目快照）与按
  `progressKey` 记录的播放次数 / 完播次数 / 跳过次数 / 最近播放 / 最近跳过 / 少推荐；`MusicPlaybackSession` 增加可选 `tasteStore`，在本地 / 已下载曲目真正开始播放时计一次播放（暂停继续不重复），自然播完记完播，播放不到 30% 手动切歌记跳过，远程曲目不记录。
- **推荐算法**：`sources/local/local_recommender.dart` 纯 Dart 实现 `localRecommendationWeight` 与 `recommendLocalTracks`。权重：基础 `1.0`、收藏 `+4.5`、每个歌单 `+1.2`（最多 3 个）、播放次数 `log2(1+n)` 封顶
  `+4.0`、完播率 `+1.5×完播/播放`、跳过率 `-2.0×跳过/(播放+跳过)`、少推荐 `×0.08`、最近播放 6h/24h/7d 分别 `×0.35/0.55/0.8`、从未播放 `+1.2`、超过 30 天未播 `+0.5`，再乘 `0.6–1.4` 随机扰动；按指数竞赛 `-ln(U)/weight` 升序做加权随机排列（无放回）。
  每次打开软件 / 切换来源 / 重新选择本地源都会生成新的加权随机顺序，收藏与常听歌曲更靠前但不固定。
- **收藏与本地歌单 UI**：仿汽水「喜欢」与经典「收藏」对本地 / 已下载曲目真实切换（新增 `favoriteFilled` 图标 token，实心 + 强调色），在线曲目仍占位；仿汽水「更多」面板「加歌单」支持选择已有本地歌单或新建歌单并去重加入，「少推荐」切换负反馈；首页「收藏」标签展示收藏列表并可播放 / 取消收藏，「我的」标签展示本地歌单，
  `+` 新建歌单，点击进入 `MusicPlaylistPage` 查看 / 播放 / 移除歌曲 / 删除歌单。
- **测试与文档**：新增 `local_recommendation_test.dart`（权重、加权随机可复现与倾向性、本地源接入口味）、`music_taste_test.dart`（状态 / JSON 持久化 / 会话统计），更新首页与播放器 widget 测试；更新在线推荐设置页 golden（共 49 张）；`flutter test` 共
  721 个全部通过；同步 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：本地源从“顺序播放本地库”升级为带权重的个性化随机推荐；收藏、歌单、播放次数、完播、跳过、最近播放与少推荐都有真实数据支撑，后续新增推荐因素只需扩展口味信号与权重公式。
---

## ADR-0079 仿汽水推荐流 9 首滑动窗口队列

**背景**：仿汽水推荐流此前把每次拉取（20 首）累积成不断变长的固定队列，已播歌曲不会从当前播放列表移除，向下滑只是把下标往回挪；与汽水音乐「当前播放列表随时变化」的体验不一致。用户确认：首次取 9 首；向上滑切下一首时当前曲移出当前播放列表，下一首顶到第一位，滑到倒数第三首（当前播放列表剩 3 首）时再取 6 首追加到末尾补回 9 首；
向下滑切上一首时把历史歌曲重新插到当前播放列表第一位，数量不设上限；规则应用到仿汽水音乐 tab 的全部推荐源（本地 / 汽水 / 自定义），经典播放器与普通本地队列不变；本地曲库全部出现过后按最新口味重新加权随机循环。

**决定**：

- **会话窗口模型**：`MusicPlaybackSession` 增加 `isFeedQueue` 与 `activeQueue` / `activeQueueStart` / `activeQueueLength`。仿汽水推荐流通过 `playFeedQueue` 启动：完整队列保留历史前缀，当前播放列表是当前曲及之后；向上滑 / 下一首 /
  自然播完使下标前进（当前曲离开当前播放列表），向下滑使下标后退（历史曲目自动回到第一位，列表可超过 9 首且无上限）；不写会话快照。队列条目分配出现序号，`queueEntryKeyAt` 在同一首歌因本地循环同时出现在历史与当前列表时返回唯一键。
- **9 / 6 补歌**：`MusicRecommendationController` 首批请求 `limit: 9`，当前播放列表剩 3 首（倒数第三首）时补 `limit: 6`；在线源维护游标与已见 id，失败保留当前播放并支持在倒数第三首 / 末尾点按重试；`appendToQueue` 在推荐流中只与当前播放列表去重，允许历史保留旧位置，
  自然播完停在末尾时追加后可自动接续。本地源新增 `loadCatalog` / `loadBatch`，按当前播放列表排除后使用最新口味加权随机取 6 首，曲库耗尽后重新生成一轮循环，只有一首歌时允许循环该曲。
- **播放列表与显示**：仿汽水「更多」面板的播放列表卡片与经典队列面板在推荐流中只展示当前播放列表（当前曲 + 后续），不显示已滑走历史；序号按当前播放列表计算，点选跳转与待播操作沿用绝对队列下标。仿汽水竖向 PageView 保留完整队列页，下滑可自然回到历史页，上滑在末页等待补歌；推荐流固定顺序播放，不循环回绕。
- **测试与文档**：新增/扩展 `music_recommendation_test.dart`（9/6 滑动窗口、下滑历史无上限、自然播完补歌）、`local_music_feed_test.dart`（本地 9/6 循环与当前列表去重）、`local_recommendation_test.dart`（分批排除与单曲循环）、
  `soda_recommendation_test.dart`（倒数第三补 6 首、播放列表只显示当前及后续、下滑加回历史）；`flutter test` 共 726 个全部通过；同步更新 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：仿汽水推荐流改为类似商业音乐 App 的滑动窗口播放列表，当前播放列表在纯向上滑时最多 9 首，向下滑可无限回看历史；本地与在线来源共享同一套窗口交互，后续新增推荐源只需实现分批拉取 / 补歌接口。
---

## ADR-0080 仿汽水推荐流不恢复上次会话快照，进入音乐 tab 始终重新生成 9 首

**背景**：1.0.71 把仿汽水推荐流改成 9 首滑动窗口后，用户反馈播放列表仍有上百首本地歌曲。排查发现：1.0.70 本地推荐用普通队列播放并把全量本地歌曲写入 `music-session.json`；1.0.71 启动时 `MusicPlaybackSession.init()` 先恢复了这份旧快照，
`SodaMusicPlayerBody._maybeAutoStart()` 又因 `session.hasTrack == true` 跳过 `startFresh()`；控制器要求 `session.isFeedQueue` 才生效，于是推荐流未启动，更多面板按普通队列展示了全部 100+ 首。用户确认：每次打开 app、点音乐 tab 时都重新生成
9 首推荐流，推荐播放列表不存上一次 app 的播放状态。

**决定**：

- **旧快照不进入推荐流**：`MusicPlaybackSession` 增加 `restoredFromSnapshot`（启动快照恢复时置真，新队列 / 关闭时清除）与队列操作代次 `_queueEpoch`（防止异步读取旧快照晚于新队列操作后恢复旧状态）。仿汽水推荐流继续不写会话快照，`playFeedQueue` 清空旧快照。
- **进入 tab 重新生成**：`AppShell` 将「当前选中音乐 tab 且没有二级页面遮挡」作为 `active` 传给嵌入的 `MusicPlayerStage` / `SodaMusicPlayerBody`。仿汽水 tab 可见且推荐源已读取、已配置时，如果当前无歌或队列来自上次快照恢复，会先 `session.close()` 清空旧队列
  / 取消启动恢复，再 `startFresh()` 重新生成 9 首；不再被 `session.hasTrack` 阻止。未配置完整的自定义源保持原行为（不自动请求，补全配置后等用户点按或重新进入 tab）。
- **边界**：同一轮 app 内切去其它底部 tab 再回来且当前已经是推荐流时保留当前 9 首窗口；本次会话中手动播放的普通队列保持「只换皮不打断播放」；二级页面（本地音乐 / 全屏播放页等）遮挡时不在后台替换队列。
- **测试与文档**：新增 widget 测试覆盖旧 120 首快照进入仿汽水 tab 被丢弃并生成 9 首本地推荐、更多面板不再显示旧队列、tab 不可见不替换、可见后才生成、本次手动普通队列保留；新增 AppShell 集成测试覆盖打开 app 后点音乐 tab 丢弃上次快照并生成 9 首、切走再回保留当前推荐流；扩展本地源不写会话快照与
  `restoredFromSnapshot` 测试；`flutter test` 共 730 个全部通过；同步更新 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：升级后旧的本地全量队列快照不会再出现在仿汽水推荐播放列表；每次打开 app 后进入音乐 tab 都会得到新的 9 首推荐流（本地按当前口味加权随机），不再显示上百首旧队列。
---

## ADR-0081 推荐流播放列表去掉序号与来源，第二行改为「作者 · 专辑」，模式只留顺序 / 单曲循环

**背景**：仿汽水推荐流的更多面板里，播放列表沿用经典队列的行样式：行首有序号，第二行取 `MusicTrack.secondaryLine`（`作者 · 来源`），所以本地曲目会显示「Birdy · 本地音乐」；标题用 L4（行高 1.5）、副标题用 L5（行高 1.6），主题放大字号后两行之间的空白明显偏大。推荐流还把播放模式写死为「顺序播放」且不可点，
用户无法切到单曲循环。

**决定**：

- **推荐流行去掉序号**：`_queueRow` 在 `session.isFeedQueue` 为真时不再渲染序号列，经典队列面板仍保留序号。
- **第二行只显示作者与专辑**：`MusicTrack` 增加可选 `album`；本地音乐扫描的 `LocalMusicItem.album` 经 `MusicFeedLocalItem.album` 带到推荐流，在线歌曲继续用平台专辑（`displayAlbum` 优先 `remote.album`）。推荐流第二行改为
  `artistAlbumLine`（`作者 · 专辑`，无专辑只显示作者），不显示「本地音乐 / 抖音 / 下载音频」等来源；紧凑样式用 L5 的 `micro` 变体并去掉两行间的固定间隔，行高约 57 → 46。
- **模式只留两态**：推荐流新增 `cycleFeedPlayMode()`，只在「顺序播放」（`MusicRepeatMode.off`）与「单曲循环」（`one`）之间切换；播放列表胶囊与更多面板圆形按钮都改为可点，经典模式仍是四态。`playFeedQueue` 保留本次 app 内已选的单曲循环，否则回到顺序播放；推荐流不写会话快照，下次打开
  app 回到默认。
- **边界保护**：推荐流在单曲循环下上下滑到头、PageView 回弹、`skipNext` / `skipPrevious` 与播完回绕都不再跳到整段会话历史（避免列表重新出现上百首）；顺序播放到末尾仍交给滑动窗口继续补歌。
- **测试与文档**：新增推荐流播放列表 golden（`soda_recommend_playlist.png`），扩展 `soda_recommendation_test`（无序号、作者 · 专辑、不显示来源、两态切换）、`music_session_test`（单曲循环重播、上下首不跳历史、重新生成保留模式）、`music_stores_test`
  / `local_music_feed_test`（专辑字段与第二行），`flutter test` 共 732 个全部通过；同步更新 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：推荐流播放列表不再出现序号和推荐来源，第二行只保留作者与专辑，行距明显收紧；播放模式可以在顺序播放与单曲循环之间切换，且不会因为切歌把历史队列重新拉回当前列表。
---

## ADR-0082 仿汽水模式拆分推荐流与普通两个独立播放器，互斥播放并区分状态记忆

**背景**：仿汽水模式下只有一个全局 `MusicPlaybackSession`，从音乐 tab 首页（音乐库）点本地音乐 / 已下载 / 歌单歌曲会直接替换同一会话队列，推荐流播放状态与 9 首窗口随之丢失；返回音乐 tab 又会因为不是推荐流队列重新生成推荐流。用户期望像汽水音乐一样：推荐流播放器独立存在，暂停时记住当前曲与位置；歌单 / 本地 /
已下载等走另一个播放器，点歌进入它的全屏播放页，退出显示迷你条，点迷你条回全屏；两个播放器互斥，推荐流播放时关闭普通播放器并隐藏迷你条，推荐流播放期间任何页面都不显示迷你条；普通播放器在播时仿汽水 tab 底部 tab 栏上方显示它的迷你条；仿汽水模式下普通播放器不保存 / 恢复上次 app 状态；切回经典模式时推荐流暂停并记住状态。

**决定**：

- **双独立会话**：`AppShell` 持有普通播放器 `MusicPlaybackSession`（歌单 / 本地 / 已下载 / 搜索 / 最近 / 收藏 / 任务音频 / 经典模式，负责全屏播放页与迷你条）和推荐流播放器 `MusicPlaybackSession`（只给仿汽水音乐 tab、底部 tab 播放键、封面取色与推荐控制器；
  使用内存会话存储、`snapshotEnabled: false`，暂停后保留队列 / 当前曲 / 位置 / 窗口 / 单曲循环）。`main.dart` 在生产环境创建两个会话并注入，`AppShell` 在独立渲染时自建推荐流会话；测试可注入 `musicFeedSession`。
- **共享存储**：新增共享 `MusicRecentController`（`music_recent_controller.dart`）统一最近播放列表与 `music-recent.json` 写入；两个会话共享同一个口味控制器 `MusicTasteController`、最近播放控制器与逐曲进度 `MusicProgressStore` 实例，
  避免互相覆盖 `music-taste.json` / `music-recent.json` / `music-progress.json`；会话快照仍各自独立。
- **互斥协调**：`AppShell` 监听两个会话：普通播放器 `playing` 时若推荐流在播则 `pause()`（保留状态）；推荐流 `playing` 时若普通播放器有歌则 `close()`（停止、清空队列与快照，迷你条消失）；视频播放暂停两者。`MusicRecommendationController` 增加
  `shouldAutoPlay` 回调与 `startFresh(autoPlay:)`，`playFeedQueue` 增加 `autoPlay` 参数：进入仿汽水 tab 自动加载时若普通播放器有歌只加载暂停态，用户点推荐流播放 / 滑动切歌 / 空态「为你推荐」才播放并关闭普通播放器。
- **全屏页与迷你条**：新增 `playMusicQueue`（`music_navigation.dart`），本地音乐 / 已下载 / 歌单 / 搜索 / 最近 / 收藏点歌在仿汽水模式下播放普通队列后自动打开 `MusicPlayerPage`（仿汽水皮肤）；退出后 `MusicOverlayHost` 显示普通播放器迷你条，点迷你条回全屏。
  迷你条只绑定普通播放器；`AppShell` 在仿汽水 tab 底部透明 tab 栏上方显示普通播放器迷你条，并通过 `bottomOverlayInset` 让推荐流进度条与内容上移让出空间；推荐流播放时普通播放器为空，任何 tab / 二级页都没有迷你条。
- **会话快照策略**：`MusicPlaybackSession` 增加 `snapshotEnabled` 与 `setSnapshotEnabled`；仿汽水模式下普通播放器关闭快照读写并清理旧快照（`init` 不恢复旧队列），经典模式保留原恢复 / 保存行为。`main.dart` 先读取听歌模式再初始化普通会话；`AppShell`
  在模式切换时同步策略：切到经典时暂停推荐流并保留状态，切回仿汽水时停在上次那首与位置等待用户播放。
- **测试与文档**：新增推荐流播放列表 / 仿汽水 tab 迷你条 golden（`soda_music_tab_mini_player.png`，共 51 张），重出受推荐流播放列表行样式影响的 `soda_music_tab_more.png`；新增 widget 集成测试覆盖双播放器互斥、点歌自动进全屏页、退出迷你条与点回全屏、仿汽水 tab
  迷你条位置与进度条避让、普通播放器在播时推荐流加载暂停态、切回经典暂停保留状态；新增会话测试覆盖 `snapshotEnabled`、关闭时 `init` 不恢复旧快照、共享口味 / 最近播放且队列独立；`flutter test` 共 739 个全部通过；同步更新架构 / 能力 / 兼容性 / 测试 / 计划 / 推荐流 / AGENTS 文档。

**后果**：仿汽水模式下推荐流与歌单等播放互不破坏队列；普通播放器被推荐流接管即消失且不记忆；仿汽水模式重启不会恢复上次普通队列；经典模式行为保持不变。
---

## ADR-0086 汽水推荐曲目显示匿名 KRC 歌词

**背景**：仿汽水播放器此前明确不伪造歌词；实际检查发现播放解析已经使用的公开匿名 `h5/seo_track` 响应顶层就带 `lyric.content`（KRC 逐字格式），无需登录、Cookie、签名或第三方歌词源即可拿到汽水推荐曲目的歌词。用户希望先在仿汽水播放器内显示当前歌词行，点按打开全屏歌词面板。

**决定**：

- **歌词来源与解析**：`soda_lyrics.dart` 从 `seo_track`（兼容 `seo_track.lyric` 与普通 LRC 行）解析 KRC 为行级时间轴（起始 / 时长 / 去掉 `<...>` 逐字标签的正文），没有正文返回 null；不引入第三方歌词源。`SodaMusicFeedSource` 实现可选
  `MusicFeedLyricsSource`，并在音源实例内缓存 `seo_track` 结果，让播放解析与 `fetchLyrics` 共享一次匿名请求；`MusicFeedSourceInfo.supportsLyrics` 标记音源是否支持歌词，本地 / 自定义源为 false。
- **控制器状态**：`MusicRecommendationController` 在当前曲目为支持歌词的在线源时自动加载，按 `sourceId:trackId` 在内存会话内缓存 `MusicLyricsState`（idle / loading / ready / empty / error），切歌不重复请求，失败可 `retryLyrics`，
  切换来源 / 重新生成队列清空缓存；歌词不写磁盘、不导出。
- **仿汽水播放页**：`SodaLyricStrip` 在汽水在线曲目封面下方显示当前歌词行（加载中 / 暂无歌词 / 失败点按重试），随播放位置推进；本地 / 自定义曲目和经典模式不显示歌词区。
- **全屏歌词面板**：`SodaLyricsOverlay` 通过 `MusicPlayerStage` 的 OverlayPortal 全屏展示（覆盖底部 tab 栏），复用仿汽水封面氛围色与 `ThemeTokens`；顶部关闭 + 标题 + 歌名 / 歌手，歌词列表当前行高亮并使用更大文字层级、自动滚动到当前行、
  点按行跳到行起始时间（试听曲目超过可播放时长的行不跳转）；关闭按钮与系统返回先关闭面板（tab 内使用局部历史记录）。
- **第一版边界**：只做汽水在线曲目的行级滚动高亮；不做逐字卡拉 OK 动画、翻译歌词、歌词导出、本地 `.lrc` 导入、经典播放器歌词和第三方歌词源兜底。
- **测试与文档**：新增 `soda_lyrics_test.dart`（解析）、`music_lyrics_test.dart`（控制器状态 / 缓存 / 重试）、`soda_lyrics_test.dart`（widget：歌词行、面板、跳转、返回、自动滚动、空态 / 错误重试、非汽水源隐藏），扩展 `soda_source_test.dart` 与
  golden（`soda_recommend_lyrics.png` / `soda_lyrics_overlay.png`）；`flutter test` 共 777 个全部通过、golden 55 张；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.80+81`。

**后果**：汽水推荐曲目在仿汽水播放页有真实行级歌词与全屏歌词面板，歌词数据复用现有匿名播放解析请求，不增加登录 / 签名 / 第三方依赖；后续可在同一数据模型上扩展逐字高亮与翻译。
---

## ADR-0087 仿汽水歌词移到歌名上方并改为两行滚动

**背景**：首版仿汽水歌词在歌名上方只显示一行，且歌名上方还保留「汽水音乐 · 推荐 n」队列信息与临时提示行，与官方 App 的布局不一致。用户要求学习官方 App：歌词放在歌名正上方、显示两行并自动滚动；去掉歌名上方的来源 / 推荐序号文字；试听曲目只标记「试听」。

**决定**：

- **布局**：`SodaLyricStrip` 固定占两行高度，移到歌名正上方；当前行用 `heading` + 前景色，下一句用 `body` + 弱化色。`_SodaTrackPage` 移除 `soda-queue-info`（在线推荐序号与本地队列序号），临时提示 / 推荐预取状态移到歌手下方且仅在有内容时占位；
  队列信息仍可在播放列表与全屏歌词面板查看。
- **两行自动滚动**：`SodaLyricStrip` 改为有状态滚轮，用无界 `AnimationController` 按当前歌词下标驱动两行向上滑动，行样式随位置在两套 token 样式间插值；动画时长 / 曲线取 `ThemeTokens.motion`，`MotionScope` 减少动画或系统关闭动画时直接跳转；大跨度 seek 直接定位。
  无歌词 / 加载中 / 失败状态沿用占位与重试。
- **试听标记**：`preview == true` 时歌名旁标签只显示「试听」，不再拼接「来源 · 试听」；非试听仍显示来源名。全屏歌词面板不变。
- **测试与文档**：更新 `soda_lyrics_test.dart`（两行展示、样式层级、位于歌名上方、无队列文字、向上滚动过渡）、`soda_recommendation_test.dart`（移除队列文字断言、试听标签仅「试听」）；重出受影响的仿汽水 golden 并人工检查；`flutter test` 共 778 个全部通过、golden
  55 张；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.81+82`。

**后果**：仿汽水播放页更接近官方 App：歌词位于歌名上方、两行自动滚动，歌名上方不再出现来源 / 推荐序号；试听曲目用简洁的「试听」标签提示。全屏歌词面板、歌词请求 / 缓存与边界不变。
---

## ADR-0088 仿汽水歌词左对齐、独立字号字重与封面虚化磨砂背景

**背景**：首版两行歌词居中、直接套用 `heading` / `body`，当前行与歌名一样粗，下一句 12sp 偏小，背景只有不透明氛围色渐变，缺少官方 App 的封面虚化与磨砂质感。用户要求两行歌词与歌名左对齐、第一行不要和歌名一样粗、第二行不要太小，歌词可使用不遵循五级文字层级的专属样式，并参考封面虚化背景。

**决定**：

- **左对齐**：`SodaLyricStrip` 两行正文、加载中 / 暂无歌词 / 失败占位全部左对齐，和歌名共用 `t.metrics.xl` 左边距。
- **专属歌词 token**：新增 `AppSodaLyricTokens` 挂在 `AppSodaPlayerTokens.lyric`，不再读取 `t.type.heading` / `body`；默认当前行 16sp / w500、下一句 15sp / w400、行高 1.35、字距 0.2，随主题 `fontScale` / `dense` 缩放；
  颜色从前景 / 次级文字派生（`sodaLyricCurrent` / `sodaLyricNext` / `sodaLyricScrim` 可覆盖），字号 / 行高 / 字距 / 字重 / 模糊半径支持 `metrics` 的 `sodaLyric*` 键覆盖；旧主题缺省回退派生默认值。
- **封面虚化底与磨砂层**：`MusicCoverProfile` 在取色时额外缓存 48px 左右的低清封面 PNG（不落盘）；`_SodaPageBackdrop` 在存在纹理时先铺封面虚化纹理再叠半透明氛围色渐变（`coverBackdropLayerColors`），无纹理保持原不透明三段渐变；`SodaLyricStrip` 背后用局部
  `BackdropFilter` + 径向渐隐的 `lyric.scrim`，无硬边框；歌词颜色继续由封面氛围色派生的局部主题提供。
- **保留边界**：自动向上滚动、减少动画直接切换、全屏歌词面板、歌词请求 / 缓存、试听仅标记「试听」与移除队列文字保持不变。
- **测试与文档**：更新 `soda_lyrics_test.dart`（左对齐、专属字号 / 字重、磨砂层、占位左对齐）、`music_theme_test.dart`（歌词 token 覆盖与旧包回退）、`music_cover_tint_test.dart`（封面 PNG 纹理缓存与蒙层颜色）、新增仿汽水歌词封面虚化
  golden（`soda_recommend_lyrics_cover.png`，浅色基础主题 + 封面取色）；`flutter test` 共 782 个全部通过、golden 56 张；同步更新架构 / 能力 / 兼容性 / 推荐流 / 测试 / 计划 / 主题文档与 AGENTS；版本升 `1.0.82+83`。

**后果**：仿汽水歌词与歌名左边缘对齐、两行字号接近且当前行不再与歌名同粗；封面虚化背景与局部磨砂层让歌词更接近官方 App 的视觉层次，同时仍完全由 token 驱动、可被主题覆盖。
---

## ADR-0089 仿汽水恢复纯色氛围渐变背景并隐藏普通在线曲目来源标签

**背景**：ADR-0088 在仿汽水背景中叠加了 48px 低清封面纹理与半透明氛围色渐变，并在歌词区加了局部 `BackdropFilter` 磨砂层；实际效果会让封面图透出来、背景看起来微透明，与官方 App「封面面积平均色压成纯色模糊底」不一致。同时普通汽水推荐曲目歌名右侧仍显示「汽水音乐」来源标签，用户希望正常在线曲目只显示歌名，
仅在试听片段旁显示「试听」。

**决定**：

- **背景回退**：移除 `MusicCoverProfile.textureBytes`、PNG 纹理生成、`coverBackdropLayerColors` 与 `_SodaPageBackdrop` 的封面纹理 / 半透明叠层，恢复封面面积平均色派生的不透明三段氛围渐变（按封面明暗方向，无封面回退主题 `soda` 背景）。
- **移除歌词磨砂层**：删除 `SodaLyricStrip` 的局部 `BackdropFilter` 与径向渐隐遮罩，以及 `AppSodaLyricTokens.scrim` / `blurSigma`、`sodaLyricScrim`、`sodaLyricBlur`；歌词直接显示在纯色模糊背景上，保留 ADR-0088 的左对齐、专属字号 /
  字重与自动向上滚动。
- **来源标签**：普通在线推荐曲目（汽水 / 自定义在线源）歌名右侧不再显示来源标签；`preview == true` 时只显示「试听」；本地曲目保留原有来源标签（如「抖音」）。
- **测试与文档**：移除封面纹理与蒙层测试及 `soda_recommend_lyrics_cover.png` golden；更新推荐流与歌词测试断言普通在线曲目无 `soda-source-tag`、试听标签仅「试听」；重出受影响的 `soda_recommend_feed.png` / `soda_recommend_lyrics.png`；
  `flutter test` 共 779 个全部通过、golden 55 张；同步更新主题 / 架构 / 能力 / 兼容性 / 推荐流 / 测试 / 计划文档与 AGENTS；版本升 `1.0.83+84`。

**后果**：仿汽水播放页背景恢复为不透明、与封面氛围色关联的纯色渐变，不再透出封面图或出现半透明磨砂层；普通在线曲目歌名右侧保持干净，只有试听片段显示「试听」。
---

## ADR-0107 最近播放与在线缓存（SQLite、后台缓存、设置与离线播放）

**背景**：用户希望在线播放过的歌曲能够离线回听，并在音乐首页「最近播放」下方新增「在线缓存」入口；设置页新增「音乐」配置，可调整最近播放记录上限（默认 500）、在线缓存保存上限（默认 100）与缓存目录（默认 `Download/chengyu/Cache`，支持手动填写 Download 下相对路径自动创建或文件夹选择）。现有最近播放只记录本地 /
已下载曲目、上限写死 100 并存在 `music-recent.json`，在线歌曲只由 `just_audio` 直接流式播放，不落盘。

**决定**：

- **存储**：最近播放与在线缓存使用独立 SQLite `<support>/music.db`（`MusicDatabase`：`music_recent` / `online_cache` / `music_meta`），不复用解析 / 下载历史的 `chengyu.db`，避免共用 `PRAGMA user_version`；首次建库把旧
  `music-recent.json` 一次性导入最近播放表，旧文件保留但不再写入。设置存 `media-settings.json`：`recentLimit`（默认 500）、`onlineCacheLimit`（默认 100）、`cacheFolder`（默认 `chengyu/Cache`），只接受 0–9999 整数，0 表示关闭对应功能；
  调小最近播放上限立即截断最旧记录。
- **最近播放**：`MusicRecentController` 记录所有成功开始播放的曲目（本地 / 已下载 / 在线推荐流 / 账号库在线曲目），按 `progressKey` 去重前置，上限读取设置；在线曲目只保存来源 / 曲目 id / 专辑 / 试听 / 收藏状态，不保存播放直链、过期时间与请求头 / 凭据；
  未缓存在线记录点开时按来源重新解析在线播放，离线时提示「当前离线，该歌曲尚未缓存」。退出登录不清空最近播放与在线缓存；最近播放与在线缓存的上限 / 清空互不影响。
- **在线缓存能力与流程**：新增 `capabilities/music_cache/`（`MusicCacheStorage`，Android IO 实现 / Web stub），在公共 Download 相对目录创建 / 探测目录、流式下载音频、写 / 移 / 删音频 / 封面 / 歌词文件；Android 10 首次写入申请公共存储权限，权限拒绝
  / 目录不可写时不缓存并提示，不静默回退私有目录；Android 11+ 直写 Download；第一版仅 Android 启用，Web 隐藏音乐模块，iOS 留接口后续接。`MusicOnlineCacheController` 只缓存在线曲目（覆盖汽水 / QQ / 网易云 / 自定义源及公开试听并保留「试听」标记），
  在线曲目成功开始播放后边播边后台下载完整音频，同一时间只缓存当前播放的一首；切歌 / 关闭播放取消未完成下载，完整下载后才入索引。已缓存曲目再次播放直接读本地文件、不解析远程地址；文件缺失 / 损坏时自动清理索引并回退在线。音频、封面、歌词同放缓存目录并共用基础名（`作者 - 标题.<ext>` / `.cover.<ext>` / `.lrc`，重名
  / 过长统一追加短 id）；音频完整后先入索引，再主动请求封面与歌词（支持歌词的音源），封面 / 歌词失败不影响音频；下载时使用的请求头 / 凭据不写数据库；只删除数据库记录过的文件，不清空目录中的其他文件。
- **淘汰、目录与提示**：超过上限或调小上限时按最近播放时间 LRU 淘汰最久未播放条目并删除对应文件与数据库记录；在线缓存页按最近播放优先、其次缓存时间倒序，播放后置顶。缓存目录独立于下载目录；手动填写 Download 下相对路径（不存在自动创建）或文件夹选择器（仅 Download 内），拒绝空值 / 绝对路径 / `..` / 非法字符；
  修改目录时移动现有缓存文件失败回滚，正在播放缓存歌曲时拒绝修改并提示先停止播放；外部删除文件在打开缓存页 / 播放时自动清理索引。网络失败 / 磁盘满 / 写入失败不打断播放、不自动重试，仅轻提示一次；缓存成功静默。
- **界面**：音乐首页「最近播放」下方新增「在线缓存」行（显示缓存首数与占用大小），进入 `OnlineCachePage` 查看 / 离线播放 / 单首删除 / 清空全部；设置页新增「音乐」入口进入 `MusicSettingsPage`（两个数值输入框 + 缓存目录 + 恢复默认）；缓存封面通过 `cachefile:` 前缀交给
  `MusicArtwork` / `MusicCoverColorCache` 使用本地文件 provider 渲染，缓存歌词由 `MusicRecommendationController` 优先读取。
- **测试与文档**：新增 `test/media/music_database_test.dart`、`test/media/music_online_cache_test.dart`、`test/widgets/music_cache_ui_test.dart` 与 `test/support/fake_music_cache.dart`，更新最近播放
  / 媒体设置 / 设置页 / 音乐首页 / 推荐测试，重出音乐首页（像素深 / 浅色 / 夜间）与工具页 golden（共 57 张）；`flutter test` 共 876 个测试全部通过；同步推荐流、架构、能力、兼容性、测试、计划文档与 AGENTS；版本升 `1.0.101+102`。

**后果**：在线播放过的歌曲可在后台缓存为本地文件并离线播放，最近播放与在线缓存上限 / 目录可配置；音频 / 封面 / 歌词都落在用户选择的缓存目录，数据库只保存索引与不含凭据的元数据；不引入新的第三方依赖，不绕过登录 / 付费 / DRM，缓存内容仍仅来自平台已允许播放的在线流与试听片段。
---

## ADR-0108 仿汽水全屏播放页接入歌词控制器与普通会话歌词读取

**背景**：在线缓存已保存 `.lrc` 且 `MusicRecommendationController.lyricsFor` 支持读取缓存歌词，但从在线缓存列表点歌在仿汽水模式下没有歌词。排查发现 `playMusicQueue` → `openMusicPlayer` → `MusicPlayerPage` → `MusicPlayerStage`
未传递 `MusicRecommendationController`，仿汽水页 `lyricsCapable = rec?.supportsLyricsFor(item) ?? false` 恒为 false；同时控制器只监听推荐流会话 `_feedSession`，普通会话 `_musicSession` 播放在线缓存 / 账号库曲目不会触发歌词读取，且
`_maybeLoadLyrics` 依赖 `_activeSource` 与曲目 `sourceId` 一致，否则直接返回。

**决定**：

- 新增 `MusicRecommendationScope`（`ValueNotifier<MusicRecommendationController?>` 的 `InheritedNotifier`），由 `ChengyuApp` 在 `MaterialApp.builder` 层提供给 Navigator 之上的所有路由；`AppShell`
  创建控制器后写入注册槽、销毁时清空。`openMusicPlayer` / `openMusicPlayerFromNavigator` / `playMusicQueue` / `MusicPlayerPage` / `MusicOverlayHost` 支持显式 `recommendations` 参数并默认从 scope 解析，
  `MusicPlayerStage` 拿到控制器后恢复歌词区、全屏歌词面板与重试入口。经典模式保持不显示歌词。
- `MusicRecommendationController` 增加可选 `normalSession`，监听普通会话曲目变化；`_maybeLoadLyrics(track)` 支持指定曲目，`retryLyrics` 重试对应曲目。歌词状态优先返回 `onlineCache.cachedLyricsFor`（离线优先），监听
  `onlineCache` 变化在缓存写入歌词后刷新；歌词抓取按 `sourceId` 使用推荐流当前音源或独立的 `_lyricsSources` 缓存，不覆盖 / 不依赖 `_activeSource`，`fetchLyricsFor` 复用同一音源缓存；`dispose` 关闭独立歌词音源。
- **测试与文档**：`test/widgets/music_cache_ui_test.dart` 新增仿汽水模式从在线缓存页点歌进入全屏播放页显示缓存歌词 / 离线打开歌词面板测试；`test/media/music_lyrics_test.dart` 新增普通会话按音源独立读取歌词测试；更新测试、架构、能力、计划文档与 AGENTS；版本升
  `1.0.102+103`。

**后果**：从在线缓存、最近播放、歌单、账号库与迷你播放条进入全屏仿汽水播放页都能显示歌词；已缓存歌词离线可用，普通会话在线曲目可按音源加载歌词；不引入新依赖，不影响经典模式与推荐流队列逻辑。
---

## ADR-0109 在线缓存封面大图下载、缺失封面补抓与公开请求头回退

**背景**：用户缓存的 5 首网易云推荐歌曲中有一首在线缓存列表里没有封面，但在线播放时封面正常。排查发现 `MusicOnlineCacheController._cacheCover` 使用 `MusicFeedTransport` 下载封面，而 `IoMusicFeedTransport` 对所有响应统一限制 2 MB（原本给 JSON 接口使用），
大封面会抛 `BAD_RESPONSE` 并被 `_cacheCover` 吞掉；封面下载失败 / 被切歌取消后，已有条目 `coverFile` 为空且不会重试；同时存库会剥离 `coverHeaders`，网易云封面 CDN 需要浏览器 UA，缺封面文件时回退远程地址也加载失败；另外网易云封面解析对空字符串 `picUrl` 不会继续回退
`blurPicUrl`。

**决定**：

- **响应体上限按请求配置**：`MusicFeedHttpRequest` 增加可选 `maxBodyBytes`，`IoMusicFeedTransport` 默认仍为 2 MB，`_cacheCover` 使用 10 MB 上限下载封面原图。
- **公开封面请求头不落库**：`MusicFeedSourceInfo` 增加公开静态 `coverHeaders`（网易云为浏览器 UA），`_cacheCover` 与 `decorateTrack` 在曲目没有 `coverHeaders` 时按 `sourceId` 回退使用；数据库继续不保存请求头 / 凭据。
- **缺失封面自动补抓**：`MusicOnlineCacheController.refreshMissingCovers` 在启动 `pruneMissing` / 打开在线缓存页 / 播放缺封面缓存曲目时后台运行，按原封面地址补抓并写入 `$基础名.cover.<ext>`，更新数据库 `cover_file` 与内存索引并通知界面；失败静默、
  下次打开重试，跳过正在缓存中的条目并处理补抓期间条目被删除 / 淘汰的情况。
- **网易云封面字段解析**：按 `al.picUrl` → `al.blurPicUrl` → 顶层 `picUrl` → 顶层 `blurPicUrl` 顺序选择第一个非空且合法的 HTTPS 地址。
- **测试与文档**：`test/media/music_feed/music_feed_http_test.dart` 校验默认 2 MB 限制与 `maxBodyBytes` 放宽；`music_online_cache_test.dart` 校验缺失封面补抓、数据库更新、公开 UA 回退与封面请求上限；
  `netease_source_test.dart` 校验空 `picUrl` 回退 `blurPicUrl` / 顶层字段；更新测试、架构、能力、计划文档与 AGENTS；版本升 `1.0.103+104`。

**后果**：大封面可正常缓存，已有缺封面条目升级后自动补齐，缺封面时远程回退也能带公开 UA 正常显示；不引入新依赖，数据库仍不保存任何请求头或凭据。
---

## ADR-0110 在线缓存列表点歌空播放器竞态与失效缓存封面回退

**背景**：用户反馈仿汽水音乐 tab 推荐流播放时，从在线缓存列表点歌，部分歌曲第一次打开显示「还没有可播放的歌曲」，第二次打开没有封面。排查发现两个问题：`AppShell._onFeedSessionChanged` 在推荐流播放中每次通知都检查 `_musicSession.hasTrack` 并关闭普通会话，而普通会话 `playQueue`
先写入队列再异步打开本地音频，此时 `hasTrack=true` 但 `playing=false`；推荐流在加载期间的位置 / 状态通知会误把普通会话清空，随后全屏播放器拿到空队列显示空态。另一个问题是缓存列表曲目会带 `cachefile:` 本地封面路径，缓存封面文件缺失或缓存音频打开失败删除条目后，会话队列仍保留失效 `cachefile:` 路径，
`decorateTrack` 未回退数据库保存的远程封面，播放页只能显示占位图。

**决定**：

- **会话切换竞态**：`AppShell` 记录 `_feedWasPlaying`，`_onFeedSessionChanged` 只在推荐流从暂停变为播放时关闭普通会话；`_onMusicSessionChanged` 在普通会话一建立队列（`hasTrack`）且推荐流仍在播放时立即暂停推荐流，不等 `playing=true`；
  `playMusicQueue` 在仿汽水模式打开全屏播放器前检查 `session.hasTrack`，避免打开空播放器。
- **失效缓存封面回退**：`MusicOnlineCacheController.decorateTrack` 在条目缺失、`coverFile` 为空或曲目仍带 `cachefile:` 时回退 `entry.track.cover` 的远程封面并补公开静态请求头；`cachedAudioPathFor` 同时校验封面文件存在且非空，失效时清空索引
  `cover_file` 并触发补抓；`MusicPlaybackSession._openTrackAudio` 在缓存音频打开失败 / 条目缺失回退在线解析前，保存并恢复数据库曲目的远程封面，清除失效 `cachefile:`。
- **推荐流切歌缓存**：确认推荐流 `_feedSession` 与普通会话共享 `onlineCache`，`skipNext` / `skipPrevious` / `jumpTo` 最终经 `_openTrackAudio` 先查 `cachedAudioPathFor`；新增测试锁定该行为，不请求远程音频。
- **测试与文档**：`test/media/music_online_cache_test.dart` 新增封面缺失 / 缓存音频打开失败回退远程封面测试与推荐流上下滑切歌命中缓存测试；`test/widgets/music_integration_test.dart` 新增推荐流播放中普通会话加载不被清空测试；更新测试、架构、能力、计划文档与
  AGENTS；版本升 `1.0.104+105`。

**后果**：从在线缓存列表点歌不会再出现偶发空播放器；缓存封面缺失或音频打开失败回退在线时仍能显示远程封面；推荐流上下滑切歌稳定优先使用缓存本地文件。
---

## ADR-0111 推荐源面板拆成「推荐源 / 登录可选」两个 tab

**背景**：仿汽水「更多」面板与播放页顶部的「推荐源」选择面板把 5 个来源和 3 个账号入口平铺在同一个动作表里，账号行跟在对应来源下方，信息混杂、扫码入口不突出；来源多时列表也偏长。

**决定**：

- **通用分组动作表**：`lib/ui/components/pixel_dialog.dart` 新增 `PixelSheetTab<T>` 与 `showPixelTabbedActionSheet`，复用同一个 `_PixelSheetRoute`、开合动画与标题样式；`PixelSheetAction` 增加可选
  `trailing`（右侧状态文字，`t.type.caption` + `t.colors.label`）。tab 切换用 `PixelSegmented`，不新增硬编码颜色 / 字号，符合主题化规则；`showPixelActionSheet` 行为与签名不变。
- **面板结构**：`pickMusicFeedSource` 组装两组动作：`推荐源` tab 只列本地 / 汽水音乐 / QQ 音乐 / 网易云音乐 / 自定义授权音源（当前项标「（当前）」）；`登录可选` tab 列三个平台账号行，行名为平台名、右侧显示「未登录」或已登录昵称。默认停在「推荐源」，不记忆上次 tab；切换 tab 不关闭面板，
  点击动作行直接返回并关闭。账号行点击后在面板关闭后再打开扫码弹窗（未登录）或平台登录管理页（已登录），保持原有流程。
- **边界**：没有平台登录控制器或没有可用账号行时不显示「登录可选」tab；不改变推荐源切换、持久化与重复选择当前在线源换一批的行为；不改「更多」面板 5 个圆形按钮与顶部「推荐源」文字按钮的入口。

**后果**：来源与账号入口分开展示，面板更短更清晰；分组动作表可在其它需要「分类动作」的面板复用；无新增依赖，主题仍完全由 `ThemeTokens` 控制。
---

## ADR-0112 分组动作表固定高度与更多面板圆形入口调整

**背景**：推荐源面板拆成两个 tab 后，切到行数较少的「登录可选」时面板会变矮，弹窗高度跳变；仿汽水「更多」面板里「播放速度」「曲目信息」仍是底部链接行，与顶部圆形操作行的入口风格不一致。

**决定**：

- **固定高度**：`_PixelSheetBody` 在多 tab 时把动作区从 `Column` 换成 `IndexedStack`，所有 tab 都参与布局但只绘制当前 tab，面板按最高一组定高，切换 tab 高度不变；外层 `ConstrainedBox` 限高为屏高 80%，每个 tab 内部可滚动，避免大字号溢出。`IndexedStack`
  本身排除非选中项的命中测试、焦点与读屏语义。单 tab / 无 tab 的 `showPixelActionSheet` 仍按内容自适应。
- **更多面板圆形入口**：圆形操作行顺序改为推荐源 / 加歌单 / 播放速度 / 曲目信息 / 播放模式 / 定时关闭 / 下载 / 少推荐（横向可滑动），倍速按钮文字直接显示当前倍速；底部删除播放速度 / 曲目信息链接行，只保留「关闭播放」，`_SodaLinkRow` 一并移除。播放速度 / 曲目信息沿用原有 key
  `soda-more-speed` / `soda-more-info`，点击在同一面板宿主内切到独立弹窗；推荐源 / 加歌单 / 播放模式 / 少推荐仍在关闭更多面板后执行。经典模式的更多面板不变。
- **测试**：`design_system_test` 增加切换 tab 后高度一致的断言，隐藏 tab 的断言改用 `.hitTestable()`；`soda_music_player_test` 断言圆形行包含两个新按钮、倍速按钮显示当前值、底部不再有播放速度 / 曲目信息链接行；重出 `soda_more_sheet`、
  `soda_music_tab_more` 与两张推荐源面板 golden。

**后果**：推荐源面板切 tab 不再跳高度；更多面板入口风格统一，倍速与曲目信息在首屏可见（占位按钮排到后面需要横滑）；无新增依赖与主题 token。
---

## ADR-0130 平台 tab 改为可横向滑动的独立标签，不再压缩文字塞进一屏

**背景**：推荐歌单与榜单两页都是 5 个平台（汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube），原先用 `PixelSegmented`：`Row` + `Expanded` + `FittedBox(scaleDown)`，永远把 5 项塞进一屏，代价是**文字被等比缩小**，390dp 屏上已小到低于 `caption` 级，
既挤又违反 `docs/typography.md`（字号只允许五级）。`PixelChoiceChip`（独立标签、图标 + 文字、选中 `shade` + `accent` 描边）当时已在设计系统里但零使用。

**决定**：

- 新增 `lib/ui/primitives/pixel_chip_tabs.dart` 的 `PixelChipTabs`：横向 `SingleChildScrollView` + 独立 `PixelChoiceChip`，每项按内容宽度展开；选中切换回放 `MotionTriggerKind.selectionChange`，主题动画照旧生效。
- **只保证选中项完整可见**：恢复上次 tab（`music-playlists-tab.json` / `music-charts-tab.json`）或程序化切换时，用 `RenderAbstractViewport.getOffsetToReveal` 算出最小滚动量并 `jumpTo`；用户点按引发的切换不滚动（点得到就说明够用）。
- **布局**：tab 条移出标题 / 搜索行的横向内边距，自身铺满宽度，左右留白改由内容内边距（`contentPadding` = `pagePadding` 左右）提供，因此滚动中下一项会露在屏幕边缘提示可继续滑；左端仍内缩，避开 Android 边缘返回手势。
- `PixelSegmented` 保持原样：它是 18 处 2~4 个短选项的「一眼看全」分段控件，改成可滚动反而破坏这些页面。

**后果**：5 个平台不再被压字，390dp 上一屏看到 4 个 + 半个 YouTube；代价是不能一眼看全所有平台，需要滑一下，且两份 golden（推荐歌单 / 榜单）随之更新。新增 `test/widgets/pixel_chip_tabs_test.dart` 覆盖「可滑动到最后一个 / 挂载时滚进视野 / 点按不滚动」，页面测试改为按 tab
key 断言固定顶栏仍可点击。
---

## ADR-0131 本地音乐页收成一行，中文按拼音排序并加右侧字母索引

**背景**：本地音乐页顶部原有三行：分段控件 / 搜索框 + 排序 / 总数 + 播放全部。三个问题：① 总数与播放全部各占一整行，833 首的列表里白白占掉一行高度；② 「播放全部」与「点列表任意一行」等价（两者都是 `playMusicQueue(visible, startIndex)`），它的实际作用更多是误触一次入队 833 首；③ 排序用
`toLowerCase().compareTo()`，中文按 Unicode 码位排，既不符合直觉，也没法做字母索引。

**决定**：

- 删除「播放全部」按钮；「共 N 首音频」移到 `PixelPageHeader.subtitle`；顶部只留「搜索框 + 排序」一行。
- 新增 `pinyin 3.3.0`（纯 Dart 字典表，源包 1.3 MB、零传递依赖）：按名称 / 按作者的排序键改为「分组桶 → 拼音串 → 身份」；排序键去掉空格与标点（`A 示例曲目` 不能排在 `安静` 前面）。
- 新增 `lib/features/music/session/local_music_index.dart`（纯函数，页面只做组合）：分组桶 `0-9 / A–Z / #`，中文取首字拼音首字母，开头标点会被跳过（《七里香》归 Q）；搜索保留原有关键词包含，另支持拼音（含前缀）与首字母缩写；每条的拼音与桶在页面生命周期内缓存一次。
- 新增 `lib/ui/primitives/pixel_index_bar.dart`（`PixelIndexBar`）：右侧竖排字母，`onPanDown` 立即回调（点按不延迟）、拖动逐格回调；页面用「实测首行高度 × 行数」把分组换算成准确滚动位置，点按走 `t.motion.fast` 动画、拖动直接跳；索引条宽度进
  `AppMetrics.indexBarWidth`（主题可覆盖）。
- 显示条件：按名称 / 按作者 + 无搜索关键词 + 条目 ≥ 30；其余情况（时长 / 最近修改 / 搜索结果）保持普通列表。

**后果**：顶部少一行、少一个误触按钮；「按名称 / 按作者」的中文顺序从码位序变成拼音序（可见行为变化，多音字首字母偶有不准）。索引条依赖行高一致来换算位置——曲目行本来就等高（`maxLines: 1`），首帧后实测一次即可，文字放大时也跟着实测值走，不写死数字。新增 `local_music_index_test.dart` /
`pixel_index_bar_test.dart` 与 `local_music_indexed.png` golden。
---

## ADR-0132 索引条加轻震与屏幕居中的大字母提示

**背景**：ADR-0131 的字母索引条只有颜色高亮，手指压在条上时既没有触感反馈，也看不清当前停在哪个字母——字母本身只有 `micro` 大小，拖动时手指还会盖住索引条。

**决定**：

- 每跨过一格调一次 `HapticFeedback.selectionClick()`（系统级轻震），同一格反复移动不重复震，松手不额外震；不做 App 内开关，跟随系统「触摸振动」设置，Web / 桌面自动无效。
- 新增 `PixelIndexBubble`（与索引条同文件）：`PixelPanel` 风格方块 + `t.type.display` 大字母，`IgnorePointer` + `ExcludeSemantics`（不挡手势、不被读屏重复播报）。
- 位置固定在**页面垂直正中**、索引条左侧一个手指宽处；不跟手指上下移动，只随字母变化。宽度 / 间距进 `AppMetrics.indexBubbleSize`（72）/ `indexBubbleGap`（44），主题可覆盖。
- 松手后停留 `t.motion.base`（200ms）再以 `t.motion.fast`（120ms）淡出，让点按也能看清跳到哪一组；按住时立即出现。
- 索引条消失（切到时长 / 最近修改、开始搜索）时一并清掉按压状态与气泡。

**后果**：滑动时有明确的触感与大字反馈，代价是多了两条位置 token 与两个定时器；震动强度由系统决定，部分 Android 定制系统关闭触感时表现为无振动（符合预期，不作为故障处理）。
---

## ADR-0133 本地音乐拆出艺术家 / 专辑视图，各自记住来源

**背景**：本地音乐只有「全部音乐 / 指定文件夹」两种来源和一张曲目表，833 首里想按人听或按专辑听只能靠搜索。把它们塞进同一个来源记忆里会互相干扰：歌曲列表切到文件夹，艺术家视图跟着变，用户并不知道为什么。

**决定**：

- 顶部一行改为四个可滑动标签：`全部音乐 / 指定文件夹 / 艺术家 / 专辑`。前两个是歌曲列表的两种来源（沿用 `mode`），后两个是独立视图。
- 艺术家 / 专辑视图**各自**持久化来源（`music-library.json` 的 `artistSource` / `albumSource`），并在视图内用两格 `PixelSegmented` 切换，互不影响歌曲列表。
- 控制器新增 `itemsFor(source)` 与 `refreshSource(source)`：只扫某一路来源、只更新那一路缓存，`refresh()` 仍跟随 `mode`；进入视图时如果还没扫过就自动扫一次（未授权显示授权卡）。
- 分组：艺术家按 trim + 忽略大小写归并，缺名字 → 「未知作者」；专辑按 (专辑名, 艺术家) 拆分，缺专辑名 → 「未知专辑」；两者缺标签都落 `#`（排在字母之后），避免「未知专辑」把 W 段塞满。
- 艺术家行 = 封面 + 名字 + 首数 + 右侧 chevron；专辑 = 2 列方形封面 + 名字 + 「艺术家 · N 首」。专辑网格**不插字母小节头**：分组内两两一行会让只有一张专辑的字母留出半个空格，整行填满更重要；索引条仍按「该组第一张所在行」精确跳转。
- 点开进入 `LocalMusicGroupPage`：艺术家给曲目列表，专辑额外有封面头图；两者都有「播放全部」与行内「下一首播放」。
- 新增 `t.icons.album`（默认 `Icons.album`，主题可覆盖）。

**后果**：三个独立的来源记忆（歌曲 / 艺术家 / 专辑）需要每个视图都显示当前来源，否则会被误以为是全局设置——这是视图内两格控件存在的理由。缺点是完整扫描同一份库最多要看三次（每路来源一次），换来的是一处来源变化不会悄悄影响另一处。
---

## ADR-0134 本地音乐艺术家 / 专辑的来源改成列表选择

**背景**：ADR-0133 给艺术家 / 专辑两个视图各配了一个 `PixelSegmented`，只有「全部 / 文件夹」两格。它只能表达「全部音乐」和「所有已添加文件夹的合集」，一旦加过两个以上文件夹，就**选不到单个文件夹**——想只看 `Music/周杰伦` 做不到。两格控件还把「浏览来源」和「当前视图」混在一行里，读起来像视图切换的第三、第四格。

**决定**：

- 两格控件换成搜索框下方一个 `PixelChoiceChip`（`来源 ｜ ♪ 全部音乐 ⌄`）：图标随来源变（`music` / `folder`），文案就是当前来源，尾部 `expandMore` 表示可下拉。点开走现成的 `showPixelChoiceDialog`（和排序弹窗同一个组件）：第一项 `全部音乐`，后面是每个已添加文件夹；
  该路缓存已经扫过时在 `detail` 显示「N 首」（不会为了显示数字额外扫盘）。
- 数据模型从「来源模式」换成「来源文件夹」：`music-library.json` 的 `artistSource` / `albumSource` 改为 `artistFolder` / `albumFolder`（存 folder uri，`null` = 全部音乐）。旧文件里的未知键自然忽略，旧值回落成全部音乐。
- 扫描仍然只有两路：选了文件夹就走文件夹那一路（`refreshSource(folders)`，依旧一把扫完全部已添加文件夹），之后**在同一路缓存里按 `item.folder` 前缀过滤**（`itemsInFolder(uri)`）。切换文件夹瞬时完成、不重复扫盘，也不用给 Android 通道加字段。
- 前缀匹配按路径段：`folder == 根名 || folder.startsWith('根名/')`，`Music` 不会误伤 `Music2`。已知限制：两个**显示名相同**的根目录会被合并（SAF 扫描结果只带显示名，不带树 id）；写在这里而不是为它加通道字段。
- 文件夹被移除、或载入时已不在授权列表里 → 该视图回落「全部音乐」。空文件夹的空态文案与「整库没有艺术家 / 专辑」区分开。
- 歌曲列表不动：`mode` / `items` / `refresh()` 语义保持原样（首页本地推荐流读的就是 `items`，不能让视图来源悄悄改窄它）。歌曲列表仍用顶部 `全部音乐 / 指定文件夹` 两个标签。
- `PixelChoiceChip` 增加可选 `trailing`：宽度被父级限住时文案单行省略，无限宽（靠内容撑开）时行为与原来一致，避免破坏既有调用。

**后果**：艺术家 / 专辑的来源从「两种状态」变成「N+1 个选项」，代价是切来源多一次点按；换来的是单个文件夹可选、每个来源能带首数、三个视图的来源控件不再互相冒充。缺标签仍然落 `#`，字母索引与居中气泡不受影响。

---

## ADR-0157 仿汽水音乐底部播放圆键与进度条对标汽水音乐

**背景**：仿汽水音乐「音乐」tab 底部播放圆键的圆环沿用全局 `metrics.border`（在浅色 / 像素主题偏细）、图标 28dp，观感不够清晰；进度条已播放段与滑块默认取封面取色派生的强调色，在同类中亮度背景上对比不足；时间显示在进度条下方，进度条与底栏间距偏大。另需明确播放圆键白色 / 深色两种样式的来源。

**决定**：

- 播放圆键颜色继续取 `soda.foreground` 自动适配：封面取色成功或深色主题为白色，浅色主题无封面 / 取色失败回退深色，不写死白色；仍使用 `ThemeTokens.icons` + `PixelIcon`。
- 新增仿汽水播放圆键专属令牌 `AppSodaPlayerTokens.tabPlaySize`（52）、`tabPlayStroke`（2.5）、`tabPlayIconSize`（30），可用 `metrics` 的 `sodaTabPlaySize` / `sodaTabPlayStroke` / `sodaTabPlayIconSize` 覆盖；`_SodaTabPlayButton` 改读这些令牌，不再使用 `metrics.border` 与 `icon + md`。
- 新增仿汽水进度条专属颜色 `progressTrack` / `progressPlayed` / `progressThumb` / `progressThumbGlow`：默认分别为前景色 28% 透明、前景色、前景色与透明，可用 `sodaProgress*` 覆盖；`MusicPlayerProgressBar` 经 `MusicPlayerPalette` 读取，经典模式继续使用 `music` 的 `track / played / thumb / playGlow`，仿汽水的选中态强调色 `soda.played` 等其它用法不变。
- 仿汽水进度条时间行移到进度条上方（时间行 + `xs` 间距 + 进度条），tab 内与全屏仿汽水页面一致；tab 内底部预留去掉旧底栏 `border` 占位，进度条距底栏删除描边后约 20dp 视觉间距，迷你播放条避让与安全区保留。
- 更新 token / 布局单测与受影响仿汽水 golden，补充文档。

**后果**：仿汽水底部圆键更粗壮清晰、进度条已播放段与滑块在封面氛围底上高对比；时间位于进度条上方、进度条更贴近底栏；经典音乐播放器与其它强调色位置不受影响。

---

## ADR-0158 仿汽水音乐操作行去文字、左三右一与高对比实心图标

**背景**：仿汽水音乐「音乐」tab 操作行原为 4 等分「图标 + 文案」（喜欢 / 评论 / 分享 / 更多），图标偏小且用描边 / 次级色，不够接近汽水音乐的实心大图标布局；进度条时间行到进度条细线的视觉空白仍偏大。

**决定**：

- 操作行去掉文字标签，保留 `Semantics` 无障碍标签；布局改为左三右一：左侧依次喜欢 / 评论 / 分享，右侧单独放「更多」。
- 新增令牌 `AppSodaPlayerTokens.actionIconSize`（默认 32）/ `actionButtonSize`（48）/ `actionGap`（20），`metrics` 可用 `sodaActionIconSize` / `sodaActionButtonSize` / `sodaActionGap` 覆盖；每个按钮为方形触控区，图标居中。
- 图标统一走 `ThemeTokens.icons` + `PixelIcon`：喜欢未选中 `favorite` 描边、已喜欢 `favoriteFilled` 实心；评论新增目录项 `comment_filled`（`Icons.comment`）与 getter `commentFilled`；分享用 `shareFilled`；更多用 `more`。颜色与主题关联：喜欢已选中用 `palette.played`（主题强调色 / 封面取色局部强调色），其余图标用 `palette.foreground`，更多用 `palette.muted`。不显示数量（目前无真实计数数据）。
- 新增 `AppSodaPlayerTokens.progressTouchHeight`（默认 26，`sodaProgressTouchHeight` 可覆盖），`MusicPlayerProgressBar` 支持自定义触控高度；仿汽水进度条时间行与进度条间距由 `xs` 收为 `xs / 2`，时间紧贴进度条，全屏页同步调整底部预留。
- 更新主题 / 布局单测与受影响仿汽水 golden，补充文档。

**后果**：操作行更接近汽水音乐的实心大图标与左三右一布局，且颜色、图标与尺寸仍全部受主题 / 封面取色控制；时间行紧贴进度条，进度条与底部播放圆键间距保持紧凑。

---

## ADR-0159 仿汽水操作行改为内置实心圆角矢量图标并与封面边框对齐

**背景**：仿汽水音乐操作行的图标仍然偏小且样式不统一（Material 评论气泡 / 三点连线分享图标观感差）；收藏图标左边缘因 48dp 触控区居中出现 8dp 缩进、更多图标字形过小且没有与封面右边框对齐；收藏在描边 / 实心之间切换，与汽水 / 抖音同款实心风格不一致。

**决定**：

- 新增设计系统内置矢量图标（SVG 数据内嵌 `theme_icons.dart`，沿用 `ThemeIcon` / `PixelIcon` 着色，不新增依赖）：`sodaFavorite` 实心圆角心形、`sodaComment` 圆角实心气泡内镂空三点、`sodaShare` 粗圆角弯箭头、`sodaMore` 三个大圆点；左侧图标路径按视觉边界紧贴视口左边界，更多三点在图标框内水平居中。
- 主题覆盖优先级：主题包为 `soda_favorite` / `soda_comment` / `soda_share` / `soda_more` 提供 `icons` 名称映射或 SVG / 位图时优先使用主题图标，否则使用内置矢量；新增可映射目录项 `favorite_rounded` / `comment_rounded` / `forward_rounded`（`more_vert` 已有）。
- `MusicPlayerActionButton` 支持 `iconAlignment`：仿汽水左侧三个图标在 48dp 触控区内左对齐、更多图标框在触控区内右对齐（三点居中，与封面右边框保留约半个图标框留白）；收藏始终实心心形，未收藏 `palette.foreground`、已收藏 `palette.played`，不再切换描边 / 实心；四个图标统一使用 `actionIconSize = 32dp`，更多三点高度与心形视觉一致。
- 补充主题图标覆盖与布局 / 对齐测试，更新仿汽水 golden 与文档。

**后果**：操作行图标风格统一为汽水 / 抖音同款实心圆角矢量，清晰度与视觉重量一致；收藏图标框左边缘与封面左边框对齐、更多图标框右边缘与封面右边框对齐（三点居中于图标框，视觉上不贴边）；颜色、尺寸、图标仍完全受主题与封面取色控制。

---

## ADR-0160 仿汽水推荐流播放时底栏音乐缩略图均衡器

**背景**：汽水音乐 APP 在推荐页播放歌曲并切到其它底部 tab 时，「音乐」tab 的封面缩略图中央会叠加三条随播放跳动的音轨竖条；本地音乐、收藏、歌单、榜单点播的普通播放器与经典模式没有这个效果。

**决定**：

- `AppShell` 只在仿汽水模式、不在「音乐」tab、普通播放器未在播放且推荐流会话 `_feedSession` 正在播放且是推荐流队列（`isFeedQueue`）并匹配当前来源（`musicRecommendations.active`）时，向 `MusicTabCover` 传 `feedPlaying: true`；普通播放器走 `_musicSession`，不会触发。
- `MusicTabCover` 在封面圆角范围内叠加轻暗色遮罩与居中三条圆角竖条（`_MusicTabEqualizer`），错开相位按周期起伏；暂停 / 切回音乐 tab 时组件移除并停止 ticker，减少动画时停在固定形态，不参与语义。
- 新增 `AppSodaPlayerTokens` 令牌：`tabEqualizerBarWidth`（2）/ `tabEqualizerGap`（2）/ `tabEqualizerMinHeight`（4）/ `tabEqualizerMaxHeight`（11）/ `tabEqualizerPeriod`（1100ms）/ `tabEqualizerColor`（白色）/ `tabEqualizerScrim`（35% 黑）；`metrics` 可用 `sodaTabEqualizer*` 覆盖，`extraColors` 可用 `sodaTabEqualizer` / `sodaTabEqualizerScrim` 覆盖。
- 新增 `music_tab_cover_test.dart` 与 `AppShell` 集成断言，增加确定性均衡器 golden `soda_tab_equalizer.png`，更新主题 / 音乐 / 测试文档与主题规则。

**后果**：底栏缩略图获得汽水音乐同款推荐流播放提示，同时严格限定在推荐流会话；颜色 / 尺寸 / 周期仍受主题令牌控制，普通播放器与经典模式不受影响。

---

## ADR-0161 移除仿汽水 / 经典更多面板的关闭播放并将仿汽水顶部操作改为两行

**背景**：仿汽水与经典模式的「更多」底部都有「关闭播放」，点击后只清空会话并回到无歌空态页，实际作用有限且占空间；仿汽水顶部圆形操作按钮原本单行横向滚动，8 个入口只能看到前 5 个。

**决定**：

- 删除 `MusicPlayerPanelSheet` 的 `onClosePlayback`、`_closePlaybackRow` 与 `MusicPlayerStage._closePlayback`；仿汽水与经典「更多」底部都不再提供「关闭播放」，不会通过 UI 清空当前会话或触发空态页。`MusicPlaybackSession.close()` 保留给会话互斥 / 模式切换等内部流程。
- 仿汽水「更多」顶部操作区由横向滚动单行改为 4 列 × 2 行网格（第一行推荐源 / 加歌单 / 倍速 / 曲目信息，第二行播放模式 / 定时关闭 / 下载 / 少推荐）；`_SodaRoundAction` 撑满列宽、居中对齐，缺失可选按钮时后续项自动前移；沿用 `metrics.sm` / `metrics.md` 间距与现有按钮样式，不新增令牌。
- 无歌兜底页保留：仅用于首次进入仿汽水 tab、本地推荐源为空等真正无歌的场景，仍提供本地音乐 / 已下载入口；不再由关闭播放触发。
- 更新仿汽水 / 经典更多面板测试、受影响仿汽水更多 golden 与文档。

**后果**：两种听歌模式的更多面板都更精简，不会误清空播放会话；仿汽水顶部 8 个操作入口一屏两行完整可见，不需要横向滑动。

---

## ADR-0162 统一音乐页：顶部五 tab、我的与音乐库内嵌、推荐迷你条与模式切换不暂停

**背景**：经典模式的「音乐首页」与仿汽水模式的内嵌竖滑播放器是两套入口：经典首页有搜索、最近播放、在线缓存、已下载、推荐歌单、榜单、本地音乐与平台账号库多层层级，用户要点进去才能切歌单 / 榜单；仿汽水模式顶栏另有「音乐库」按钮进入二级页。两种模式的音乐 tab 结构不一致，歌单 / 榜单 / 本地音乐入口分散，且在仿汽水模式下点歌会自动弹全屏、切回经典会暂停推荐流，打断听歌。

**决定**：

- **统一入口**：底部「音乐」tab 在经典与仿汽水模式下统一显示 `MusicTabPage`，顶部固定 `PixelTopTabs` 五个 tab「推荐 / 歌单 / 榜单 / 我的 / 音乐库」（强调色下划线、窄屏可横滑），固定置顶，只点按切换、不做左右滑动；默认停在「推荐」并在本次运行内记住，冷启动回推荐；系统返回与再次点击底栏「音乐」从其它顶部 tab 切回推荐（仿汽水底栏音乐位为播放圆键，系统返回仍生效）。
- **懒加载与状态保留**：每个顶部 tab 首次进入才构建，之后通过 `IndexedStack` 保留数据、平台选择与滚动位置；切换 tab 不重建推荐控制器或重置列表。
- **主题作用域**：顶部 tab 栏与歌单 / 榜单 / 我的 / 音乐库使用外层 App 主题；只有「推荐」tab 内容沿用封面取色（`MusicCoverTheme` 新增 `applySystemOverlay`，内嵌时由外层主题控制系统栏）。`MusicPlayerStage.forceSoda = true` 让推荐 tab 在两种听歌模式下统一渲染仿汽水竖滑推荐流，去掉顶栏「音乐库」按钮（`onOpenLibrary` 可选），无歌兜底页保留，「本地音乐」切到音乐库 tab，「已下载音乐」打开现有已下载音乐页。
- **内嵌页面**：`RecommendedPlaylistsPage(embedded: true)` / `ChartsPage(embedded: true)` 去掉原标题与返回键，保留平台标签、歌单搜索 / 换一批，点具体歌单 / 榜单仍进现有详情页；`LocalMusicPage(embedded: true)` 内嵌本地音乐完整内容（分组 / 排序 / 搜索 / 点歌 / 刷新 / 文件夹管理），去掉原标题与返回键，不支持平台在 tab 内显示说明。
- **「我的」tab**：`MusicMineTab` 纵向四行卡片入口（最近播放 / 在线缓存 / 已下载音乐 / 下载管理，点进现有二级页）+ 平台歌单标签（收藏 / 汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube，未登录保留登录提示）；「收藏」先展示本机自建歌单（支持新建 / 查看 / 移除 / 删除）再展示收藏歌曲；已下载音乐 0 首摘要显示「还没有已下载音乐」。
- **播放与底栏 / 迷你条**：推荐流在经典 ↔ 仿汽水切换时继续播放，不暂停、保留曲目与进度，只切换全屏播放器皮肤；在歌单 / 榜单 / 我的 / 音乐库点歌，两种模式都留在当前 tab 并显示普通迷你条（`playMusicQueue` 不再自动打开全屏），点迷你条进全屏播放页。音乐 tab 改为非 immersive，底部留白由 `AppShell` 按 `_MiniBar { none, normal, feed }` 统一预留；普通会话优先占迷你条，仅当无普通曲目、在音乐 tab 且顶部 tab ≠ 推荐时显示推荐流迷你条（点按回推荐 tab）；其它底部 tab 推荐流播放不显示迷你条，由底栏音乐缩略图均衡器提示；音乐 tab 内非推荐顶部 tab 不显示均衡器；仿汽水选中音乐 tab 的底栏音乐位仍被播放 / 暂停圆键覆盖（通过 `PixelTabBar.overrides`，不再用 `overlay: true`），经典模式底栏保持普通样式。
- **清理与测试**：删除旧 `MusicHomePage`、仿汽水顶栏「音乐库」按钮与 `_MusicLibraryRoutePage`；视频 tab 不动；无新增依赖与视觉令牌。新增 `music_mine_tab_test.dart` 替代 `music_home_page_test.dart`，补齐内嵌模式与统一音乐页集成测试，更新受影响 golden 并新增 `music_tab_mine.png`。

**后果**：两种听歌模式共用同一音乐入口与顶部导航，歌单 / 榜单 / 本地音乐 / 账号库在一层内直达；推荐流与普通播放器的切换不再中断播放或强制弹全屏；旧音乐首页与二级音乐库路由移除，后续音乐入口统一扩展顶部 tab 或「我的」卡片。

---

## ADR-0163 音乐 tab 顶行菜单 / 搜索与推荐居中，推荐页按听歌模式渲染并恢复经典播放器

**背景**：上一轮统一音乐页把「推荐」放在顶部 tab 行首位，并把搜索与听歌模式切换放在推荐页内的播放器顶栏；用户希望顶行左侧是三横线菜单、右侧是搜索，中间五 tab「歌单 / 榜单 / 推荐 / 我的 / 音乐库」且「推荐」位于正中；推荐页内的「推荐源」标题文字与模式切换按钮移除，只保留可点击的当前来源。同时 `MusicTabPage` 给推荐 tab 传了 `forceSoda: true`，导致切到经典模式后推荐页仍显示仿汽水竖滑播放器，经典唱机播放器在音乐 tab 里消失。

**决定**：

- **顶行布局**：`MusicTabPage` 顶部一行改为 `Row`：左侧由 `AppShell` 注入与首页共用抽屉动画的三横线 `PixelMenuButton`（打开现有侧边栏），中间 `PixelTopTabs`（新增 `centered` / `dense`：五 tab 等宽居中、收窄左右内边距，窄屏仍可横向滚动），右侧 `PixelIconButton` 搜索（打开现有音乐搜索页）；五 tab 顺序改为「歌单 / 榜单 / 推荐 / 我的 / 音乐库」，「推荐」为索引 2 且默认选中，`AppShell` 的 `_musicTopTab`、迷你条条件、系统返回与再次点击底栏「音乐」统一改用 `MusicTabPage.recommendTabIndex` 回到推荐；该顶行在五个顶部 tab 下常驻。
- **推荐页顶部**：删除推荐页内的搜索、听歌模式切换与「推荐源」标题；`MusicPlayerStage` 在嵌入推荐 tab 时统一渲染居中来源胶囊（`MusicPlayerSourceButton` 改为仅显示来源名 + `chipRadius` 胶囊底 + 细描边 + 下拉箭头，Semantics 说明点按切换），点击仍打开原推荐源选择面板；听歌模式通过左侧侧边栏切换。
- **修复经典模式**：删除 `MusicPlayerStage.forceSoda`；`MusicTabPage` 监听 `MusicPlayerModeController`，仅仿汽水模式启用 `MusicCoverTheme`（经典模式使用外层主题）；推荐 tab 按当前模式渲染 `ClassicMusicPlayerBody` 或 `SodaMusicPlayerBody`，两者共享同一个推荐流 `feedSession`，切换模式继续播放、保留曲目与进度。内嵌推荐 tab 时两个主体都隐藏各自顶栏并预留统一头部高度，经典主体不再显示无用的收起按钮；经典模式无歌时复用推荐空态兜底（本地音乐切到音乐库 tab、已下载音乐打开二级页）。
- **自动加载提权**：把推荐流 `_maybeAutoStart` / 首次生成 9 首逻辑从 `SodaMusicPlayerBody` 提到 `MusicPlayerStage`，并按覆盖替换策略只改变 `forceSoda` 与内嵌顶栏；经典 / 仿汽水两种推荐页首次进入都会按保存来源自动生成推荐流，普通播放器有歌时仍只加载暂停态。
- **测试与文档**：音乐集成测试补齐顶行菜单 / 搜索与居中几何、推荐居中、经典模式默认自动加载与经典唱机显示、通过侧边栏切换模式不暂停、来源胶囊无「推荐源」标题且带边框 / 箭头；`soda_recommendation_test.dart` 同步；新增 `music_tab_classic.png` 并更新 `soda_music_tab*.png` / `soda_recommend*.png` / `music_tab_mine.png` 等 golden；更新架构、音乐播放器、能力、状态与测试文档。无新增依赖与视觉令牌。

**后果**：音乐 tab 顶行在五个分区里保持统一菜单与搜索入口，推荐 tab 在经典模式下恢复经典唱机播放器，仿汽水模式保留竖滑与封面取色；推荐源仍是唯一留在推荐页内的顶部控制，且胶囊样式明确提示可点击。

---

## ADR-0164 音乐页顶行对齐与推荐源按钮去胶囊化

**背景**：音乐 tab 顶行上一版用等宽固定 tab 宽度且 `dense` 未真正收紧内边距，三字「音乐库」与选中加大的「推荐」被裁字；tab 用「文字 + 间距 + 下划线」整列居中导致文字中心高于左右菜单 / 搜索图标；搜索使用带底框的 `PixelIconButton` 与左侧三横线风格不统一。推荐页「本地」来源胶囊底 + 描边过重。用户要求参考抖音 APP：顶行简单干净、左右图标无框同色且与 tab 文字同线，推荐源只留文字和小箭头。

**决定**：

- `PixelTopTabs` 居中模式（音乐页使用）改为每 tab `Stack`：文字在行高内垂直居中并套 `FittedBox(fit: BoxFit.scaleDown)` 防止任何字号 / 字体缩放下裁字，下划线独立定位在文字下方不参与居中；`dense` 实际收紧左右内边距为 `metrics.xs`；未选中文字使用次级色 `colors.muted`，选中保持主文字色加粗 + 主题强调色下划线；非居中模式保持原有排版不影响首页 / 设置等页面。
- 音乐页右侧搜索改为 `PixelIconButton(transparent: true, accent: false)` 无底框纯图标，新增可选 `color` / `iconSize` 覆盖，使用与三横线一致的主文字色、`metrics.icon + metrics.xs` 图标尺寸；左侧菜单与右侧搜索同高触控区、图标中心与五个 tab 文字中心在同一水平线。
- `MusicPlayerSourceButton` 去掉胶囊底 / 描边 / 容器装饰，只保留当前来源文字 + 右侧 `expandMore` 小箭头（箭头用 `palette.muted`），保留最小触控高度与语义标签，点击仍打开推荐源选择面板。
- 更新 `music_integration_test.dart`（完整标签、菜单 / 搜索 / 文字中心同高、无底框纯图标）与 `soda_recommendation_test.dart`（无 Container 装饰 + 箭头），重出受影响灰色 / 彩色 golden 并人工检查；更新架构、播放器、能力、状态、兼容性与测试文档。无新增依赖与视觉令牌。

**后果**：音乐页顶行视觉接近抖音参考：图标无框同色、文字完整居中、中心线一致；推荐源控件更轻量，仍保留可点击提示与无障碍说明。

---

## ADR-0165 音乐页顶栏搜索图标放大到与三横线视觉等大

**背景**：ADR-0164 顶栏对齐后搜索仍使用 `metrics.icon + metrics.xs`（22）图标框；Material `search` 字形在图标框内留白较多，实际可见字形只有约 14，明显小于左侧宽度 20 的三横线，与抖音参考相比搜索偏小偏细。

**决定**：

- 音乐页顶栏 `PixelIconButton` 的 `iconSize` 改为 `metrics.buttonHeight - metrics.xs`（32），触控区域仍保持 `metrics.buttonHeight`（36），无底框同色与中心对齐不变；视觉字形约 21，宽度与三横线匹配、高度略高于三横线。
- 更新音乐集成测试中的图标尺寸断言并重出 `music_tab_*.png` / `soda_music_tab*.png` golden，人工检查对齐与比例；无新增依赖与视觉令牌。

**后果**：顶栏左右图标视觉体量接近抖音参考，搜索不再显小。

---

## ADR-0166 音乐页顶栏搜索改用内置大圆短柄矢量图标

**背景**：Material `search` 字形圆圈偏小、斜柄偏长，即使用 32 图标框放大后仍与抖音参考的「圆圈大、柄短」比例有差别，且斜柄占据较多宽度。

**决定**：

- 在 `theme_icons.dart` 增加内置 SVG 图标 `music_search`（24×24 视口：圆心 `(10.2,10.2)` 半径 `7.2`、45° 短斜柄到 `(21,21)`、2.2 圆头描边），新增 `ThemeTokens.icons.musicSearch` 与 `themeIconCatalog` 的 `'music_search'` 映射；主题包可用 `icons` 名称或 `icons/music_search.svg` / 位图覆盖（内置矢量仅作默认回退）。
- 音乐页顶栏搜索改用 `t.icons.musicSearch`，`iconSize` 调整为 `metrics.buttonHeight - metrics.sm * 2`（24），无底框同色、36 触控区与中心线对齐保持不变；可见字形约 20 宽，与左侧三横线宽度 20 匹配，高度略高于三横线，接近抖音参考比例。
- 更新音乐集成测试（图标 token 与尺寸）、`music_theme_test.dart`（`musicSearch` 内置 SVG 存在）与 5 张音乐页 golden，人工检查搜索图标圆圈 / 斜柄比例与顶栏对齐；同步主题包 / 主题文档。无新增依赖。

**后果**：音乐页顶栏搜索图标与三横线视觉体量匹配，圆圈更大、斜柄更短，同时保留主题包覆盖能力。

---

## ADR-0167 推荐源改为居中交互色文字按钮

**背景**：推荐页顶部的来源控件带上右侧箭头后，居中按「文字 + 间距 + 箭头」整行计算，使「本地」文字中心偏离上方居中的「推荐」；用户希望两行文字中心对齐，并希望去掉箭头同时仍能看出可点击。

**决定**：

- `MusicPlayerSourceButton` 去掉 `expandMore` 箭头与横向 `Row`，只渲染居中的当前来源文字，使「本地」文字中心与上方「推荐」严格同线；共享组件同时用于内嵌推荐 tab 与全屏仿汽水顶部来源（如启用）。
- 文字颜色由 `palette.foreground` 改为播放器交互色 `palette.played`（缺省跟随主题强调色 / 封面取色强调色，可由主题包 `musicPlayed` / `sodaPlayed` 覆盖），保留无胶囊、无描边、无下划线。
- 改为 `StatefulWidget`：按下时切换 `MotionPress` 按压态 + `palette.accentSoft` 圆角底（松开或取消恢复），点击触发 `HapticFeedback.selectionClick()`；触控区高度为 `metrics.buttonHeight + metrics.xs * 2`（头部高度 52dp）、水平 `metrics.lg` 内边距，保留 `Semantics` 标签「推荐源，当前…，点按切换」。
- 更新 `soda_recommendation_test.dart`（无箭头 / 无图标、交互色、按压态切换）与 `music_integration_test.dart`（来源文字与「推荐」中心同线、交互色、无箭头）；重出受影响音乐 golden 并人工查看；更新架构、播放器、能力、状态、兼容性、计划与测试文档。无新增依赖与视觉令牌。

**后果**：推荐源文字与「推荐」严格居中，控件更轻量；通过主题交互色 + 按压态 + 触觉反馈保留可点击提示。
