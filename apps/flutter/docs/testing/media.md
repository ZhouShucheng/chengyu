# 媒体与视频测试

返回 [`../testing.md`](../testing.md)。这里记录下载、解析、任务、媒体查看器与视频播放器的测试覆盖；固定样本与本地 `HttpServer` 解耦，不访问真实平台。

## 下载、任务与历史

- 下载器与 `IoParseTransport` 单测用本地 `HttpServer`（支持 Range / 重定向 / Set-Cookie），不依赖平台

- `MediaTaskStore` 单测用假 runner、内存历史与内存任务落盘，覆盖成功 / 失败 / 取消 / 暂停与恢复 / 队列并发 1 / JSON 往返 / 重启后恢复为暂停；清理路径通过 `DownloadStorage` 注入假 iOS 实现

- 历史 SQLite：`test/media/history_storage_test.dart` 在宿主机用 `sqflite_common_ffi` 校验首次建库导入旧 JSON（字段 / 顺序保留）、跨页查询、更新与清空、重启不重复导入、版本 1 / 2 历史库升级到版本 3（新增 `playables` 与头部快照列、保留旧记录、不重导旧
  JSON）、可播放条目与 `author` / `durationMs` / `cover` / `coverHeaders` 往返，以及数据库不可用时退回 JSON sink；`test/media/history_store_test.dart` 校验解析 / 下载历史每页 50 条、加载更多、解析去重置顶、删除与清空；
  `test/media/task_store_test.dart` 校验任务 / 历史里可播放位置与头部快照 JSON 往返、任务完成时写入实际文件数与快照、损坏条目忽略与旧记录兼容；`test/media/task_runner_test.dart` 校验单个成品与文件夹任务按实际成品数统计 `savedFiles` /
  `downloadedFileCount`（一个视频 / 音频 / 图片各算一个文件）

- `DefaultMediaTaskRunner` 单测覆盖选中资源、抽轨跳过、封面、保存失败降级、暂停保留分块、取消清理、>2 项同名文件夹、同批成品重名去重与发布失败回退；也跑在假 iOS 存储与无工作区桩上；实现 `PlayableDownloadStorage` 时记录单个成品与文件夹成品的视频 / 音频 / 图片位置（顺序与文件名）

- 下载：分块 `.tmp` 断点续传、取消清理下载器临时文件与任务目录、暂停保留分块且不误切换备用地址、主地址网络异常时回退备用地址、主地址卡住时错峰探测立即改用备用地址且全部失败统一抛 `DownloadFailure`、只选视频时 DASH 自动按音频选择器所选音轨（旧任务取最高码率）临时下载并合流且不另存音频、勾选音频下载项时 DASH
  所选音轨合流并另存独立文件、音频下载项默认不勾选、多档位 / 仅勾选音频 / DASH 仅音频、未勾选视频时按所选视频档位临时抽轨、DASH 合流 / 保存完成前进度不会提前到 100%；`test/media/app_files_download_test.dart` 用临时目录与模拟原生通道校验公共下载子目录准备（默认 / 嵌套 / 根目录）、
  成品同目录改名不复制、同名自动加 ` (1)`、同名文件夹内重名追加 `_2`、文件名路径分隔符不逃逸、首次下载前申请 Android 10 旧存储权限、拒绝后同会话不重复弹窗、清理任务隐藏目录 / 启动孤儿目录、不能直写时回退 `MediaStore` 复制并带子目录；`test/media/task_runner_test.dart`
  校验任务按提交时的下载文件夹在隐藏任务子目录工作并发布、假 iOS 存储在 App Documents 工作区下载并发布到「文件」App 路径、无工作区平台明确报 `DOWNLOAD_FAILED`；`test/media/task_store_test.dart` 校验下载目录随任务落盘并用假 iOS 存储验证启动孤儿清理与取消任务清理；
  `test/media/media_settings_test.dart` 与 `settings_page_test.dart` 校验下载目录默认值（`chengyu`）、自定义、恢复默认与防止路径逃逸，以及假 iOS 存储展示「文件」App 路径并隐藏「选择文件夹」按钮；`test/support/fake_ios_files.dart`
  是不支持文件夹选择器、没有公共 Download 直写的假 iOS `AppFiles + DownloadStorage`

## 分段下载与媒体结果卡

- 分段下载：`test/media/clip_test.dart` 校验片段范围 JSON、时间格式化与文件名片段后缀；`test/capabilities/clip_proxy_test.dart` 校验本机 Range 代理探测 `Content-Range`、仅监听回环与一次性令牌、按请求 Range 转发并透传字节 / 请求头、服务器不支持
  Range、主地址失败切换备用地址与取消等待中的探测；`test/capabilities/clip_ffmpeg_test.dart` 在存在本机 ffmpeg 时生成 60 秒样本并经代理从 45 秒起裁剪 1.5 秒，断言真实 ffmpeg 用 `-recv_buffer_size 65536` 跳转到片段附近 Range、
  总读取字节小于文件一半且产物非空（无 ffmpeg 的环境自动跳过）；`test/media/task_runner_test.dart` 校验代理裁剪不触发完整下载、代理失败回退完整下载后裁剪并记警告、DASH 视频 / 音频同范围裁剪后合流、抽轨从裁剪后视频提取、片段文件名后缀与隐藏临时输出、多档位抽轨跟随所选视频、
  未勾选视频时按视频画质选择器所选档位抽轨、旧任务仅音频抽轨退回最高档临时源、DASH 多音轨按所选音轨合流并另存、未勾选音频时 DASH 合流仍用音频格式选择器所选音轨、旧任务取最高码率音轨、仅音频直接保存所选音轨、恢复时源视频已完成仍补抽轨；`test/widgets/media_clip_dialog_test.dart` 校验默认覆盖总时长、
  起止秒校验、超总时长 / 分秒 0–59 校验、动态摘要与超过一小时 / 时长未知时显示小时输入；`test/widgets/media_result_card_test.dart` 校验「下载」文案、顶部无全选按钮、「视频画质 / 音频格式」单选弹窗（不含仅音频）、选择器只改类型不改变勾选、视频与音频下载项独立勾选、图片整组全选与单图勾选、
  剪刀位于下载左侧且仅已选视频 / 音频且平台支持非实况时可用、未勾选 / 平台不支持 / 实况隐藏；`test/media/task_store_test.dart` 校验任务 `clip` 与视频画质 / 音频格式选择字段 JSON 往返、旧任务缺字段兼容

- `media_format` 单测覆盖一行式下载项、图文音频项、封面复用图片尺寸 / 大小、默认勾选视频与图片（音频下载项默认不勾选但默认指向最佳格式）、默认视频档位（设置上限、同分辨率编码优先、全部高于上限选最低档）、Web 抽轨音频不可选、同批输出重名追加序号与同名文件夹阈值；
  `test/widgets/media_result_card_test.dart` 覆盖封面点按放大预览并从弹窗下载、图文图片长按放大预览且不切换勾选、顶部无全选但保留图片整组全选 / 单图勾选、选择器列表 / 回调且只改类型不改勾选、视频与音频下载项独立勾选、剪刀按钮顺序 / 禁用 / 隐藏与「下载」文案；
  `test/widgets/media_page_test.dart` 校验设置默认画质只决定初始视频档位、卡片改选只改类型并记住未勾选格式、视频与音频下载项独立勾选、取消全部下载项后下载按钮禁用，以及解析后自动下载验证

- `CoverProbe` 单测用合成文件头覆盖 PNG / JPEG / GIF / WebP 宽高解析；同名文件夹的直写移动、重名加序号与原生回退有单测覆盖；`createZip` 作为通用归档工具保留单测

## 解析器与解析页

- 解析器：`test/capabilities/parse/` 覆盖共享的模板 / 命名 / 计划映射 / 画质 / 编码 / 封面 / 直链探测 / 第三方回退（含超长标题按扩展名与封面后缀预留预算、保留图片序号不重名、自定义模板缺少序号时自动去重、视频 / 抽轨音频后缀保留），`DartParseEngine` 固定样本与错误码，抖音 / 快手 / B
  站 / 百度 / 微博 URL、分享页 / 状态接口 / 组件接口、实况签名、buvid 412 重试、五平台完整解析链路与全部档位 / 音轨：抖音 1080 / 720 / 540 三档、快手 manifest 全部 representation、B 站渐进式 720 / 480 / 360 与 DASH `qn=120` 全部视频 / 音频（含
  E-AC-3 / FLAC 音轨，`timelength × bandwidth` 体积）、百度全部清晰度 + `play_url` 与竖屏分辨率 / 动态与资讯图文无水印原图 / 直链探测、微博按分辨率去重全列视频与抽轨 / 图文最大原图 / Referer 请求头 / 短链展开，以及 MediaPlan 宽高 / codec / bitrate 映射

## 视频播放器、本地视频库与图片查看器

- 公共视频播放器、本地视频库与任务卡：
  - `test/widgets/video_feed_player_test.dart` 校验推荐流顶部两行来源按钮（本地 / 打开面板）、点标题进整剧、竖屏画面止于 App 底部栏上沿（底部圆角、进度条满宽无时间并贴底、顶部信息与「上滑看下一个」都在进度条上方）且横屏片在竖屏页保持完整不裁切、长剧名单行省略并避让右侧操作栏、横屏与竖屏不显示倍速快捷按钮、
    进度条三段式（浅弱轨道 / `playerBuffered` 已缓冲段 / 主题强调色已播放段与长按目标区间）、缓冲指示替代整集百分比、3 列卡片式工具菜单（播放 / 画面 / 字幕 / 工具四页签、网格区固定为最高分类页高度且不超过半屏、切页签不跳动、标题旁小字显示当前可用项数、在线视频加载中与加载完成后项数 / 页签一致且字幕页可先挂载外挂字幕、切换页签后关闭重开仍停在原页签、首行三张等宽同高卡片、倍速 / 清晰度 / 画面比例在卡片上方弹出锚定气泡并可点另一张卡切换、气泡选倍数含 `3x`、固定清晰度档位本地单档降透明度不可选、点外部 / 返回先关气泡再关弹窗、重面板下钻返回网格、HUD 快捷槽直达工具面板并返回网格）、播放器浮层使用系统无衬线纯白字与纯白实心按钮（收藏实心心形 / 分享实心箭头 / 中央纯白播放三角）、暂停显示播放三角且播完显示环形重播（重播后再暂停不再卡在重播图标）、控件常驻与单击暂停 / 继续、上滑换剧、单集无选集条与多集入口、
    工具菜单不重复清屏、竖屏片隐藏横屏全屏、横屏片显示横屏全屏卡片并可进入横屏、水平拖与双击 seek、进度条点击跳转并播放 / 直接拖动跟手且松手提交 / 长按只预览当前播放位置不跳到手指落点、未滑动不提交并恢复播放态、左右滑动按相对位移调整目标且原本暂停停在目标帧、全屏观看自定义竖屏手机 + 小横屏图标、横屏退出返回箭头与横屏进度条点击、横屏内上下滑禁用、控件播放中 3 秒自动隐藏与点击显隐；工具菜单锁定屏蔽画面手势 / 换页 / 双击与横拖并可用解锁胶囊恢复、静音写偏好并作用到播放器音量、镜像翻转画面内容、氛围模式显示模糊背景层并在关闭后移除、双指缩放 / 缩放后单指拖动 / 双击复位（缩放态禁用换页）、播放标记添加当前进度 / 进度条标记点 / 列表重命名 / 跳转 / 删除、文件信息扩展清晰度 / 编码 / 码率 / 流格式 / 播放速度 / 画面设置；
    第二阶段的音轨 / 字幕 / 滤镜 / 均衡器 / 解码器工具卡与气泡 / 下钻面板（音轨气泡自动 / 手动切换、字幕气泡轨道选择与外挂字幕挂载 / 编码、从气泡入口下钻字幕样式与校准、滤镜 / 均衡器下钻面板与预设 / 并排按钮 / 滑杆、竖屏 50% / 横屏 85% 高度上限、返回网格、解码器气泡偏好与实际解码器名）、字幕浮层显示 / 三档字号 / 描边与底块样式 / 关闭隐藏、画中画进入后隐藏控件 / 小窗期间不暂停 / 退出恢复与不支持时隐藏入口。
  - 播放器第三阶段（手势 / HUD / 播放模式 / 章节 / 截图 / 后台播放 / 字幕与预设 / 备份）：
    `test/media/video_prefs_test.dart` 校验 v3 偏好写入、v1 / v2 迁移、HUD 四槽自动补全 / 去重、手势与预设往返、更多页签默认 / 持久化 / 未知值回退及控制器 getter / setter；`test/media/video_subtitle_timeline_test.dart` 校验 SRT / VTT（含省略小时的 `mm:ss.mmm`）/ ASS 时间轴、延迟与速度换算、颜色与粗斜体映射、UTF-8 / UTF-16 BOM / 无 BOM UTF-16 探测、平台代码页解码与保存；`test/media/video_settings_backup_test.dart` 校验导出 / 解析往返、非法 schema / 版本 / 枚举 / 数值 / 预设与密钥字段拒绝、文件导入导出且损坏不改当前设置；`test/media/video_online_subtitles_test.dart` 校验用户主动查询、OpenSubtitles 与自定义源搜索 / 下载、Bearer Token、语言 / 季集 / 年份 / 片源排序、HTTPS / 同源 / 重定向拒绝；`test/media/video_font_library_test.dart` 校验字体导入、列出、加载、删除、非法文件拒绝与降级；`test/media/video_feed_session_test.dart` 扩展覆盖控制器未就绪时按引擎能力声明轨道 / 均衡器（在线加载期入口不闪变）、临时倍速恢复、顺序 / 列表循环 / 单集循环 / 随机不连续重复、A-B 循环校验与清空、章节 / 跳转、外挂字幕时间轴与样式、截图保存与在线提示、后台服务动作。
    `test/widgets/video_feed_player_test.dart` 增加双击左 / 中 / 右动作与秒数、缩放态双击复位、长按横向无级变速与松手恢复、HUD 快捷槽与编排、播放模式 / A-B 循环 / 章节面板 / 截图 / 后台播放开关与生命周期、扩展字幕样式 / 滤镜色相伽马锐化 / 自定义滤镜与均衡器预设保存删除；`test/widgets/video_series_player_test.dart` 回归共用扩展与既有完整 / 精简 / 全屏清屏；`test/widgets/video_settings_page_test.dart` 覆盖播放器设置页（模式 / 后台播放 / 手势设置 / HUD 编排 / 恢复默认）、在线字幕 HTTPS 校验与密钥写入保险库 / 清除、设置备份导出 / 导入 / 重置，以及在线字幕面板用户点击后才联网、搜索下载并挂载到会话；`test/widgets/settings_page_test.dart` 校验有 `VideoScope` 时显示「播放器」入口并进入子页、无作用域时不显示。
    `test/widgets/media_viewer_page_test.dart` 原有媒体查看器行为不变；`test/support/video_fakes.dart` 增加章节 / 字幕样式 cue / 截图 / 字体 / 后台播放假实现；`test/golden/pages_golden_test.dart` 更新 `video_more_panel` / `video_series_more_panel` / `video_filter_panel` 并新增 `video_more_tools_tab` / `video_more_popover` / `video_settings` / `video_hud_editor` golden。
  - `test/widgets/video_series_player_test.dart` 校验默认锁竖屏 + 沉浸式、完整 / 精简级视频只铺到进度条视觉区域最下沿（含滑块外沿）且顶栏整块拦截视频手势、竖屏顶栏多集只显示「第 N 集」而单集留空且不显示剧名、长剧名单行省略并避让右侧操作栏、竖屏与横屏均不显示倍速快捷按钮、竖屏工具菜单清晰度与清屏
    `完整 / 精简 / 全屏` 三档联动、44dp 紧凑底栏（选集小胶囊 + 清屏图标）、全屏级立即隐藏控件并铺满整屏、原本暂停时中央保留播放键、点画面切换控件显隐、播放中 3 秒自动隐藏而暂停保持、控件显示时顶栏拦截手势、中央暂停 / 播放键、退出全屏回完整级并再次经历精简级（三级闭环）、系统返回仍一键退出整剧页、清屏按钮两态使用不同递进图标、
    竖屏与横屏进度条点击 / 长按不跳转 / 相对滑动提交（未滑动不 seek）、等级 1/2 单击暂停、竖屏上下滑切集保留等级与播放 / 暂停态且首尾不跨剧、横屏片不自动旋转、横屏控件自动隐藏（暂停保持）、横屏切集只显示约 1 秒集数提示且不展开控件、退出横屏回原集原等级、横屏返回只退出横屏；整剧顶栏锁定拦截返回键并恢复、定时关闭「播完本集」阻止自动接下一集并提示、工具菜单复位双指缩放。
  - `test/widgets/video_library_page_test.dart` 校验权限拒绝提示与授权后加载、2 列网格缩略图与时长、搜索 / 排序 / 刷新、长按文件信息、点击视频打开默认竖屏整剧播放器（只播选中这一部）并在返回后重新扫描、不支持平台空态。
  - `test/media/video_progress_store_test.dart` 校验播放位置按来源 key 持久化到 `video-progress.json`、重开读取、清除，以及损坏 JSON 的降级；`test/media/video_bookmarks_test.dart` 校验播放标记按时间排序、重命名 / 删除 / 空标签回退、写回存储后重新载入恢复与非法记录忽略；`test/media/video_prefs_test.dart` 校验画幅默认铺满 / v3 写入与 v1 / v2 兼容、旧 v1
    默认「适应」迁移为「铺满」且其它偏好保留、v2 手动「适应」与「拉伸」保留、静音 / 镜像 / 氛围模式默认关闭并随偏好持久化；`test/media/music_theme_test.dart` 额外断言日 / 夜主题下视频播放器前景、进度与按钮均为纯白且使用系统无衬线字体阴影，长按预览目标 / 总时间样式、紧凑底栏高度、推荐流底部圆角、`playerSeekRange` / `playerSeekBookmark` / `playerAmbientScrim` 覆盖与新增工具图标映射；
    `test/media/video_feed_session_test.dart` 覆盖竖滑 / 整剧会话（打开 / 切页释放旧控制器 / 续播恢复与播完清除 / 播完后 seek 或重播清掉 completed 且暂停不残留重播状态 / 追加去重 / 收藏 / 倍速画幅 / 失败提示 / 切集按旧集落盘并保留暂停态 / 多集播完自动下一集 / 静音应用到控制器并在切集后续用 / 播放标记按剧集分开保存并支持重命名删除跳转 / 播完本集结束后不再自动接下一集并消费触发标记 / 滤镜均衡器解码器偏好打开时应用并在换页后续用 / 音轨字幕轨切换、外挂字幕挂载与字幕内容透传）；`test/media/video_subtitles_test.dart` 校验扩展名 MIME 映射、选择有效字幕写入 `<support>/video-subtitles/`、跳过失败 / 不支持文件及取消 / 异常返回 null；
    `test/media/video_feed_controller_test.dart` 覆盖首批 9 部、剩 3 补 6、按已出现去重、无更多时停止、未接通来源提示与空来源；`test/media/video_collection_store_test.dart` 覆盖收藏落盘 / 重新载入、最近播放去重置顶与 200 条上限、进度更新与移除清空；
    `test/media/local_video_source_test.dart` 覆盖本地来源的洗牌 / 排除 / 加权去重 / 搜索 / 播放位置；`test/media/hongguo_video_source_test.dart` 覆盖红果推荐 / 搜索 / 分集 / 编码去重 / 清晰度选择与流式打开；
    `test/media/video_remote_stream_test.dart` 用合成 CENC 单文件 / fMP4 样本与本地 `HttpServer` 覆盖 AES-128-CTR 标准向量、按需明文输出、20 秒前向缓冲与 ≤5 秒续拉、暂停停止样本拉取与恢复、跳转与短距离 `seek` 后旧长连接立即停止并从目标样本重拉、预取 4 秒前缀、取消令牌、主地址失败回退备用地址、长片独立音轨生成 DASH 清单与按需解密，以及密文块磁盘缓存命中（重开零 CDN 请求）、默认 3 GB / LRU 淘汰与手动清理；
    `test/media/video_remote_session_test.dart` 覆盖在线分集补齐选集 / 清晰度与切档续播、回环流透出 `bufferedRanges` 并同步播放态、续播与缓冲中（`isPlaying=false`）仍向流控报告播放意图不发生缓冲死锁、剩余 15 秒预取下一集 4 秒并切集复用、暂停取消预取、预取失败不重复请求且不预取队列下一部剧、离开释放流与在线收藏恢复。
  - `test/widgets/video_home_page_test.dart` 校验首页搜索 / 最近播放 / 四磁贴 / 解析引导 / 本地与在线搜索分页，以及「视频缓存」页展示已缓存分集与占满 / 删除单条 / 清空确认；`test/widgets/video_settings_page_test.dart` 覆盖播放器设置页在线视频缓存预设 / 自定义上限（MB）与手动清理；`test/media/video_settings_backup_test.dart` 覆盖 `videoCacheLimitMb` 备份往返与非法范围拦截；`test/widgets/video_feed_player_test.dart` 增加空态与推荐失败保留顶栏及重试测试；`test/media/music_theme_test.dart` 覆盖 `playerBuffered` 默认值与主题包覆盖。
  - `test/widgets/media_viewer_page_test.dart` 校验音频 / 视频项不再由媒体查看器播放并提示使用对应播放器、多图左右滑动同步页码、图片缺失占位；`test/widgets/tasks_page_test.dart` 校验任务卡共享解析结果头部、统计为不带边框 / 底色的 L5 小字、`图片` / `音频` /
    `视频` 类型按钮只按已下载类型显示（顺序 图片 / 音频 / 视频）且按钮组贴卡片右边缘、点击类型按钮只把该类型成品传给对应播放器（视频进默认竖屏整剧播放器 `VideoSeriesPlayer`，音频用任务内全部音频替换会话队列并打开 `MusicPlayerPage`，图片进 `MediaViewerPage`）、视频开始播放时暂停音乐、
    卡片空白区域打开默认类型、12 张图片计入 12 个文件、文件夹任务按实际成品数显示、旧记录与失败 / 取消记录无类型按钮、进行中 / 已暂停卡片保留进度与暂停 / 继续 / 取消。
  - `test/capabilities/native_channel_contract_test.dart` 覆盖 `chengyu/player_system`（亮度 / 音量 / 画中画能力与 `pipChanged` 回调；朝向与沉浸式走能力层 `SystemChrome`）、`chengyu/media3_player`（create / getState / 播放控制 / 音轨字幕 / 外挂字幕 / 扩展滤镜参数 hue / gamma / sharpen / 均衡器 / 解码器 / cueDetails / chapters / dispose 与错误映射）、`chengyu/video_frames`（loadFrame / captureFrame 滤镜参数与字节返回）、`chengyu/background_playback`（start / update / stop 与 action 回调）与 `chengyu/text_codec`（Base64 + 编码名解码）以及原有 files / notify /
    vault / ffmpeg 通道与 `chengyu/network_proxy` 系统代理决定；`test/golden/pages_golden_test.dart` 覆盖媒体查看器、音乐播放器（经典 + 仿汽水）/ 迷你播放条 / 统一音乐页的像素深 / 浅色 / 夜间变体与仿汽水空态 / 仿汽水 tab 普通播放器迷你条、本地音乐、
    已下载音乐列表、视频播放器竖屏 / 横屏 / 字幕浮层（大字号底块）/ 滤镜面板、本地视频库、首页新模块与下载任务页 golden；`test/media/app_files_download_test.dart` 覆盖直写真实路径、同名文件实际文件名、MediaStore content URI、文件夹去重名与逐文件 URI
  - Android JVM 单测 `android/app/src/test/kotlin/com/chengyu/app/media3/Media3TuningTest.kt` 覆盖解码器偏好解析、滤镜范围夹紧与身份判定（含 hue / gamma / sharpen）、视频显示 / 滤镜输出尺寸与旋转换算（不重复交换 `VideoSize`、滤镜态不叠加旋转）与均衡器频段映射 / 增益换算；`ChapterParserTest.kt` 用固定合成字节覆盖 MP4 `chpl` + `mvhd` 时长、MKV EBML `Chapters` 标题与起止、空 / 损坏 / 不支持输入返回空；`PathPolicyTest.kt` 继续覆盖路径策略与 MIME
- 解析页：`test/widgets/media_page_test.dart` 校验列表顶部内边距收窄到 `sm`、解析中显示通用轮廓卡并按 `anchor:parsingCard` 的 `loading.loop` 程序持续循环（整卡呼吸幅度更明显且跨周期持续、边框流光画家持续重绘、可选择流光扫过 / 扫描线并持续移动）、减少动画时保持静态、解析成功替换为正式结果卡并停止循环且无结果卡入场动画、解析失败移除轮廓；
  golden 覆盖 `media.png` 与 `media_result_skeleton.png`；`test/media/border_perimeter_test.dart` 校验圆角矩形周长、四角坐标、等高亮采样在直边 / 圆角 / 循环接缝处的连续性与均匀步长
  - 视频 tab：`test/widgets/video_home_page_test.dart` 校验首页搜索 / 最近播放 / 四磁贴 / 解析空态 / 搜索过滤；`test/widgets/video_feed_player_test.dart` 与 `test/widgets/video_series_player_test.dart`
    覆盖推荐流与默认竖屏整剧播放器；`test/widgets/home_hub_test.dart` 覆盖首页书签胶囊磁贴打开书签页；`test/widgets/app_system_back_test.dart` 覆盖视频画面止于底部栏上沿（底部栏独立显示）、推荐流打开视频首页二级页（暂停 / 返回或「开始刷剧」/ 返回键恢复播放并保留控制器，旧
    `video-feed.json` 的 `surface: home` 仍直接进推荐流）、推荐流根返回确认、推荐流进整剧再返回（播放状态与控制器保留）、推荐流横屏隐藏 tab 栏且返回只退出横屏，以及书签页作为二级页的返回层级。
