# 测试与 CI

## 1. 层次

| 层          | 工具                                        | 覆盖                                                                |
| ----------- | ------------------------------------------- | ------------------------------------------------------------------- |
| 纯逻辑单测  | `dart test`                                 | 书签树、回收站、JSON、格式化、文件名模板、错误映射、任务队列 / 历史 |
| 解析内核    | `flutter test` + 设备自检                   | 五平台固定样本、直链探测、命名 / 计划映射、状态快照                 |
| Widget 测试 | `flutter test`                              | 交互、表单、降级分支                                                |
| 原生纯逻辑  | JUnit（`./gradlew :app:testDebugUnitTest`） | 路径策略、`..` 拒绝、SAF 树 ID 解析、MIME 映射                      |
| Golden      | `flutter test --update-goldens`             | 当前 57 张；新页面 / 主题按需增加                                   |
| 集成        | 真机 / CI APK（计划 `integration_test`）    | 解析 → 下载 → 合流 → 保存                                           |
| 体积        | CI 脚本                                     | APK / Web 产物体积预算                                              |

当前 `flutter test` 共 864 个测试；Android JVM 单测 6 个；服务端 `pnpm -C apps/services/media-resolver test` 共 215 个测试（共享包另含 `packages/media-core` 12 个与 `packages/contract` 6 个）。

## 2. Golden 基线

- 音乐播放器 3 张 golden 使用 0.1% 像素容差（`_TolerantGoldenComparator`）：黑胶唱片 / 唱臂 / 渐变光晕由 `CustomPainter` 绘制，arm64 本机与 x64 CI 的抗锯齿边缘会有极少量取整差异；mini 与其它页面仍逐像素比较。
- 当前：57 张（书签 / 设置 / 工具 / 首页 / 首页编辑态 / 侧边栏（含错峰折叠）/ 占位页 / 解析 / 解析结果视频版 / 解析结果图文版 / 解析结果可裁剪视频 / 选择视频画质弹层 / 只下载其中一段弹窗 / 解析结果轮廓 / 下载任务 / 解析历史 / 媒体查看器 / 音乐播放器（像素深 / 浅色 / 夜间）/ 音乐播放器·仿汽水音乐（像素深 / 浅色 / 夜间 / 空态 / 更多面板 / 倍速弹窗 / 推荐流 / 推荐流播放列表 / 封面取色与明暗方向渐变 / 日间主题封面氛围底）与仿汽水音乐 tab 播放键覆盖、tab 内更多面板盖住底栏、仿汽水 tab 普通播放器迷你条/ 在线推荐设置页 / 平台登录管理（全部 / 解析） / 仿汽水歌词与全屏歌词面板 / 迷你播放条（像素深 / 浅色 / 夜间）/ 音乐首页（像素深 / 浅色 / 夜间，含「汽水音乐」第三个 tab、「QQ 音乐」第四个 tab 与「网易云音乐」第五个 tab）与 QQ 音乐 / 网易云音乐账号 tab/ 本地音乐 / 已下载音乐列表 / 视频播放器（竖屏）/ 视频播放器（横屏）/ 本地视频库 / 自定义动画 / 特殊位置动画 / 拼装编辑页 / 主题色面板 / 轻提示原子组件），在 `test/golden/goldens/`
- 4 套内置主题已落地；页面 golden 仍以像素（深）为主，音乐播放器（经典 + 仿汽水）、迷你播放条与音乐首页额外覆盖浅色 / 夜间；浅色 / 深色 golden 在测试里把 FusionPixel 同时注册为 `sans-serif` 以检查布局与配色，真机仍用系统字体
- 字体必须用 `FontLoader` 显式加载，否则图标和点阵字都会退化成方框
- 本机没有 GPU，headless Chromium 跑 Flutter Web 会丢 WebGL 上下文并回退 CPU 渲染，只用于 Playwright 功能冒烟，不用于像素对比；视觉基线一律走 golden
- 页面 golden 固定 `390×844`（视频播放器横屏用 `844×390`）；主题色面板用 `390×2400` 展示全部分级行；`devicePixelRatio: 1`，固定字体加载完成后再截；统一包在 `MotionScope(reduceMotion: true)` 下只拍静态帧，不锁动画中间帧
- 对比阈值：像素差异 ≤ 0.1% 视为抗锯齿噪声
- 更新流程：`flutter test --update-goldens` → **人工看图** → 提交

## 3. 测试与真实平台解耦

- 下载器与 `IoParseTransport` 单测用本地 `HttpServer`（支持 Range / 重定向 / Set-Cookie），不依赖平台
- `MediaTaskStore` 单测用假 runner、内存历史与内存任务落盘，覆盖成功 / 失败 / 取消 / 暂停与恢复 / 队列并发 1 / JSON 往返 / 重启后恢复为暂停；清理路径通过 `DownloadStorage` 注入假 iOS 实现
- 历史 SQLite：`test/media/history_storage_test.dart` 在宿主机用 `sqflite_common_ffi` 校验首次建库导入旧 JSON（字段 / 顺序保留）、跨页查询、更新与清空、重启不重复导入、版本 1 / 2 历史库升级到版本 3（新增 `playables` 与头部快照列、保留旧记录、不重导旧 JSON）、可播放条目与 `author` / `durationMs` / `cover` / `coverHeaders` 往返，以及数据库不可用时退回 JSON sink；`test/media/history_store_test.dart` 校验解析 / 下载历史每页 50 条、加载更多、解析去重置顶、删除与清空；`test/media/task_store_test.dart` 校验任务 / 历史里可播放位置与头部快照 JSON 往返、任务完成时写入实际文件数与快照、损坏条目忽略与旧记录兼容；`test/media/task_runner_test.dart` 校验单个成品与文件夹任务按实际成品数统计 `savedFiles` / `downloadedFileCount`（一个视频 / 音频 / 图片各算一个文件）
- 首页导航与磁贴：`test/home/home_layout_test.dart` 校验 4×4 单位网格自动排布、旧尺寸名迁移、16 种尺寸 / 形状解析与容错；`test/home/home_layout_store_test.dart` 校验 `home-layout.json` 往返（含编辑入口）、损坏 / 未知值回退、新模块合并、尺寸 / 形状 / 拖拽排序 / 重置、入口多选与最后一项不可取消；`test/widgets/home_hub_test.dart` 校验顶部模块顺序与点击 / 左右滑动切页、解析页与占位页切换、默认仅显示透明底铅笔、长按默认不进入 / 开启后进入并选中、下拉默认关闭 / 开启后隐藏铅笔且短内容可下拉超过阈值进入、编辑态完成按钮始终存在并禁用滑动、尺寸与形状四列选项、重置、拖拽排序、侧边栏插槽；`test/media/home_theme_test.dart` 校验首页 token、旧主题包缺省 `homeShapes`、非法数组拒绝与 `extends` 继承；`test/widgets/theme_render_test.dart` 在四套内置主题下渲染首页、编辑态、解析模块、占位页与侧边栏
- `DefaultMediaTaskRunner` 单测覆盖选中资源、抽轨跳过、封面、保存失败降级、暂停保留分块、取消清理、>2 项同名文件夹、同批成品重名去重与发布失败回退；也跑在假 iOS 存储与无工作区桩上；实现 `PlayableDownloadStorage` 时记录单个成品与文件夹成品的视频 / 音频 / 图片位置（顺序与文件名）
- 设计系统护栏：`test/widgets/design_system_test.dart` 静态扫描 `features` 与
  `ui/motion`、`ui/primitives`、`ui/components`、`ui/slots`（`ui/theme` 除外），禁止写死颜色 /
  字号 / 间距 / 动效时长 / `Icons.x`，禁止页面自拼 `Scaffold`；同时校验 UI 分层
  依赖方向，功能层只能从 `ui/ui.dart` 导入设计系统；
  同时覆盖插槽注入、文字输入对话框、底部动作表、半选复选框
- 文案：`test/widgets/pixel_help_test.dart` 校验原位帮助不是弹窗；
  `test/widgets/media_settings_copy_test.dart` 校验解析设置保留「默认画质」与第三方兜底且平台 Cookie 已移出、只在帮助里保留用法提示；
  `test/media/account_format_test.dart` 校验大陆手机号规范化、11 位校验与邮箱 / 电话遮罩；
  `test/widgets/settings_page_test.dart` 校验账号入口（未登录弹窗 / 登录后子页 / 逐项资料修改 / 改密入口 / 退出）、同步与备份子页、设置页图标强调色跟随触控行、导航行左对齐、账号信息 L3 标题与箭头同列、UI 动画小节位置与动画开关（跟随系统 / 开启 / 关闭）、动画预览试播、首页编辑三项多选 / 全选 / 不可全部取消、解析子页跳转
- SVG：`test/widgets/pixel_icon_test.dart` 校验安全校验、SVG 渲染与 tint；
  `test/widgets/pixel_pattern_test.dart` 校验 SVG 背景铺满页面、星点动效层、持续请求新帧与关闭动画时的静态回退；
  非法脚本 / 外部引用 / DOCTYPE 整包拒绝
- 主题系统层：`test/widgets/material_theme_test.dart` 校验 Material 明暗 /
  ColorScheme 映射、`onAccent` 对比度、状态栏 / 导航栏样式与键盘明暗
- 分段下载：`test/media/clip_test.dart` 校验片段范围 JSON、时间格式化与文件名片段后缀；`test/capabilities/clip_proxy_test.dart` 校验本机 Range 代理探测 `Content-Range`、仅监听回环与一次性令牌、按请求 Range 转发并透传字节 / 请求头、服务器不支持 Range、主地址失败切换备用地址与取消等待中的探测；`test/capabilities/clip_ffmpeg_test.dart` 在存在本机 ffmpeg 时生成 60 秒样本并经代理从 45 秒起裁剪 1.5 秒，断言真实 ffmpeg 用 `-recv_buffer_size 65536` 跳转到片段附近 Range、总读取字节小于文件一半且产物非空（无 ffmpeg 的环境自动跳过）；`test/media/task_runner_test.dart` 校验代理裁剪不触发完整下载、代理失败回退完整下载后裁剪并记警告、DASH 视频 / 音频同范围裁剪后合流、抽轨从裁剪后视频提取、片段文件名后缀与隐藏临时输出、多档位抽轨跟随所选视频、未勾选视频时按视频画质选择器所选档位抽轨、旧任务仅音频抽轨退回最高档临时源、DASH 多音轨按所选音轨合流并另存、未勾选音频时 DASH 合流仍用音频格式选择器所选音轨、旧任务取最高码率音轨、仅音频直接保存所选音轨、恢复时源视频已完成仍补抽轨；`test/widgets/media_clip_dialog_test.dart` 校验默认覆盖总时长、起止秒校验、超总时长 / 分秒 0–59 校验、动态摘要与超过一小时 / 时长未知时显示小时输入；`test/widgets/media_result_card_test.dart` 校验「下载」文案、顶部无全选按钮、「视频画质 / 音频格式」单选弹窗（不含仅音频）、选择器只改类型不改变勾选、视频与音频下载项独立勾选、图片整组全选与单图勾选、剪刀位于下载左侧且仅已选视频 / 音频且平台支持非实况时可用、未勾选 / 平台不支持 / 实况隐藏；`test/media/task_store_test.dart` 校验任务 `clip` 与视频画质 / 音频格式选择字段 JSON 往返、旧任务缺字段兼容
- 下载：分块 `.tmp` 断点续传、取消清理下载器临时文件与任务目录、暂停保留分块且不误切换备用地址、主地址网络异常时回退备用地址、主地址卡住时错峰探测立即改用备用地址且全部失败统一抛 `DownloadFailure`、只选视频时 DASH 自动按音频选择器所选音轨（旧任务取最高码率）临时下载并合流且不另存音频、勾选音频下载项时 DASH 所选音轨合流并另存独立文件、音频下载项默认不勾选、多档位 / 仅勾选音频 / DASH 仅音频、未勾选视频时按所选视频档位临时抽轨、DASH 合流 / 保存完成前进度不会提前到 100%；`test/media/app_files_download_test.dart` 用临时目录与模拟原生通道校验公共下载子目录准备（默认 / 嵌套 / 根目录）、成品同目录改名不复制、同名自动加 ` (1)`、同名文件夹内重名追加 `_2`、文件名路径分隔符不逃逸、首次下载前申请 Android 10 旧存储权限、拒绝后同会话不重复弹窗、清理任务隐藏目录 / 启动孤儿目录、不能直写时回退 `MediaStore` 复制并带子目录；`test/media/task_runner_test.dart` 校验任务按提交时的下载文件夹在隐藏任务子目录工作并发布、假 iOS 存储在 App Documents 工作区下载并发布到「文件」App 路径、无工作区平台明确报 `DOWNLOAD_FAILED`；`test/media/task_store_test.dart` 校验下载目录随任务落盘并用假 iOS 存储验证启动孤儿清理与取消任务清理；`test/media/media_settings_test.dart` 与 `settings_page_test.dart` 校验下载目录默认值（`chengyu`）、自定义、恢复默认与防止路径逃逸，以及假 iOS 存储展示「文件」App 路径并隐藏「选择文件夹」按钮；`test/support/fake_ios_files.dart` 是不支持文件夹选择器、没有公共 Download 直写的假 iOS `AppFiles + DownloadStorage`
- 书签：HTML 嵌套导入、同名合并、重复跳过、批量多文件汇总新增 / 跨文件去重 / 读取或识别失败文件、导出往返、搜索、移动守卫、回收站恢复 / 过期、显式顺序与自然排序、JSON 往返；`test/widgets/bookmarks_import_test.dart` 校验多选导入结果弹窗与失败文件名、多文件全部失败弹导入失败、取消不弹结果、超限提示、单文件保留页内提示，以及 `AppShell` 消费分享 HTML 后切到书签页（冷启动、回到前台再次分享、无法识别时导入失败弹窗）；`test/widgets/bookmarks_menu_test.dart` 校验顶部「更多」、导入来源选择与单条书签「更多操作」都以锚定菜单贴着对应按钮弹出（底部条目自动向上翻转）、点外部关闭，并且回收站 / 重命名动作正常执行；`test/widgets/app_system_back_test.dart` 校验系统返回在书签页按浮层 / 搜索 / 批量管理 / 上级目录的优先级回退，四个底部标签根页面第一次在屏幕中间提示「再返回一次回到桌面」、第二次回到桌面，以及触碰屏幕立即收起提示并取消本次确认、超时重置、切换标签重置、抽屉先关闭
- JSON：格式化 / 压缩 / 键排序 / 行列号 / 未闭合 / 非法转义 / Unicode / 数字校验
- 主题：切换持久化、导出再导入、内置 id 冲突改为自定义、删除、损坏状态回退（播放器 token `AppPlayerTokens` 由视频与音乐共用，图标 token 增加随机 / 循环 / 单曲循环 / 上一首 / 下一首）；
  日间 / 夜间主题默认浅色 / 深色、修改后按跟随系统与固定日 / 夜模式和明暗解析、无效绑定回落、删除绑定主题清理、旧状态缺省默认；
  自定义主题按一个主题一个 `.tooltheme` 文件落盘与导入恢复、旧 v7 内嵌 custom 自动迁移、主题格式标识统一写为 `chengyu-theme`、
  仓库 `themes/` 下内置主题包文件可独立导入；
  `extends` 局部覆盖、`metrics` / `radii` / `motion` / `motionEffects` / `backgroundMotion` / `icons` / `iconTint` 覆盖、
  主题包资源（图标 / 背景 / 预览，位图与 SVG）导入、导出与重启恢复；
  主题色预设：三套组合内置（暖霞 / 青岚 / 暮紫）的强调色与动态字体色解析与对比度、按主题绑定与切换恢复、自定义预设（含七级分级色）文件保存 / 重启恢复 / 删除清理 / 名称校验、导出主题包保持作者原色、损坏文件与失效绑定回落；
  `themes.json` v11 去掉 `overrides`，旧版 `overrides` / v5 `text` / v4 `accents` 启动时迁移为自定义预设并绑定；v10 增加 `quickButtonX` / `quickButtonY`，v9 增加 `dayTheme` / `nightTheme`，v8 去掉内嵌 custom，v7 增加 `reduceMotion`（null 跟随系统）；
  `test/media/theme_ai_prompt_test.dart` 校验问 AI 提示词包含必填颜色、样式约束、26 个事件及各自效果与参数白名单，`test/media/theme_settings_page_test.dart` 校验主题设置页日间 / 夜间主题行与选择、当前主题、删除自定义主题二次确认、内置主题不可删除、「问 AI」复制提示词并提示，主题默认只读无编辑控件，以及主题色预设胶囊、暖霞 / 青岚 / 暮紫三套组合内置按主题绑定切换、自定义草稿新建 / 复制当前配色 / 选快捷色 / 低对比自动调整 / 分级色 / 保存 / 编辑取消 / 重命名 / 删除、新建或修改草稿取消与退出页面弹保存确认（继续编辑 / 不保存 / 保存、未修改直接退出），`theme_controller_test.dart` 校验从含说明文字的 json 代码块或正文中提取主题 JSON 导入、三套组合内置的强调色与动态字体色解析 / 按主题绑定与切换恢复 / 旧版本地主题色覆盖迁移 / 自定义预设文件保存与重启恢复 / 名称校验 / 删除清理 / 损坏文件与失效绑定回落 / 主题导入覆盖删除清理绑定
- UI 动画：`test/media/motion_recipe_test.dart` 校验 26 个事件默认配方与白名单完整性、四个内置主题各自的主题动画效果、事件白名单与驱动能力匹配、进出 / 反馈白名单收紧、白名单外效果回落、配方字段解析（含旧 `preset` 兼容并导出为 `tier`）、语义事件 `none` 拒绝、装饰事件 `none` 允许、全部效果档位与参数夹取、动作表 `dy=1` 默认参数、step 量化、`extends` 按事件合并、内置主题保持平滑与降级目标；`test/widgets/motion_runtime_test.dart` 校验 `pixelRoute` 读取进出配方与时长、减少动画归零、`PixelMotionExit` 退场与立即完成、`MotionReplay` 重播、动作表读取 `sheetOpen` / `sheetClose` 配方、全部效果渲染、撕开 / 粉碎方向、轻提示进入与自动消失、进度条按 `progressUpdate` 配方过渡与减少动画跳转、按钮按压 `buttonPress` 配方、勾选 `selectionToggle` 回弹、环境背景雨滴 / 光点、倍速换算；`test/widgets/motion_preview_test.dart` 校验预览页「当前主题 / 动画库」两个选项、顶部固定只有列表滚动、示例卡片上下留白一致、慢速复选框下方留出滚动间距、删除提示文案、事件行无左图标且箭头随展开切换、档位在效果上方且三档同行、效果一行两个、主题覆盖标记、动画库按事件白名单展开效果与档位试播、进度条不能选撕开、减少动画降级；`test/widgets/bookmarks_motion_test.dart` 校验书签加入 `itemAdded` 入场、删除 `itemRemoved` 退场与回收站永久删除退场、拖拽落下 `reorderSettle` 包装
- 文字层级：`test/widgets/typography_test.dart` 锁住五级字号顺序、L3 / L4 字重、
  L1–L3 `text` / L4 `label` / L5 `muted`、对比度递减与 `fontScale` 整体缩放
- 主题色派生：`test/media/theme_color_test.dart` 校验字体色向页面靠拢、label / muted / disabled 层级、对比度保护、自动调整与高对比 / 柔和预设
- 主题色自定义与分级颜色：`test/media/theme_controller_test.dart` 校验自定义预设保存七级分级色与图标色、派生层级、不覆盖成功 / 危险色、重启恢复和可选 `colors.icon`；`test/media/theme_settings_page_test.dart` 校验草稿低对比自动调整与分级色只改对应级别；`test/widgets/pixel_color_picker_test.dart` 校验浮层贴锚点、页面仍可见与实时回传；浮层含渐变不在 golden 中锁像素，避免跨机器抗锯齿差异
- 强调色状态：`test/widgets/design_system_test.dart` 校验 `PixelPanel` 状态描边、`PixelSegmented` 选中描边与端头圆角、`PixelSectionTitle` 强调图标、`PixelSelect` 激活态；页面 golden 覆盖设置 / 书签 / 任务页
- 轻提示：`test/widgets/pixel_toast_test.dart` 校验原子组件默认 token 样式与样式覆盖、浮层轻提示不继承 MaterialApp 的调试文本样式（无黄色双下划线）、有锚点时在操作行下方居中、底部不足翻到上方、边缘夹取、无锚点回落底部与居中落点（优先于锚点）、自定义动画配方 / 停留时长与减少动画保持可见；`test/media/theme_settings_page_test.dart` 校验删除内置主题的提示出现在操作按钮行下方；golden 覆盖像素主题下的默认与自定义轻提示
- 页面滚动留白：`test/widgets/page_scroll_test.dart` 校验内置 / 兜底主题 `pagePadding.bottom` 为 24、内容略高于视口时 `PixelPageList` 不产生额外可滚动空白、首页内容不足时不会因快捷按钮产生滚动、标签页恢复普通底部边距
- 快捷主题按钮：`test/widgets/quick_button_test.dart` 校验按钮悬浮显示、点击循环主题、长按拖动到目标位置、松手保存并在新控制器中恢复、越界拖动仍完整留在安全内容区
- 主题色 UI：`test/widgets/pixel_color_picker_test.dart` 校验十六进制、拖动取色与对话框返回值；
  `test/media/theme_settings_page_test.dart` 校验默认关闭、预设选择、字体色自动调整、恢复默认与按主题切换
- 账号：登录、书签 push / pull、冲突方向、Cookie 上传 / 拉取 / 清理、退出不删本机数据；Web Cookie 会话测试覆盖登录不落盘 Token、重启从 `restoreSession` 恢复、登录态与 Cookie 同步能力分离
- Web 能力与降级：`test/capabilities/parse/direct_plan_test.dart` 覆盖 `/api/direct` 结果映射（视频 / 图文 / 实况、`fetchUrl` / `url` / 原因 / 提示 / 封面字段）、请求参数、错误体 / 非法响应 / 网络错误 / 超时 / 取消；`test/widgets/media_page_test.dart` 覆盖浏览器模式隐藏下载任务入口并直接保存或打开资源；`test/widgets/media_result_card_test.dart` 覆盖「将打开链接」提示与保存中禁用；`test/widgets/media_settings_copy_test.dart` 覆盖不支持安全存储时隐藏 Cookie / 第三方录入；`settings_page_test.dart` 覆盖 Web 隐藏后台并发与下载目录设置；`test/capabilities/pwa_shell_test.dart` 锁定 `web/sw.js` 首次安装预缓存 `main.dart.js` / CanvasKit / 字体等离线关键资源，以及自定义 `flutter_bootstrap.js` 不注册 Flutter 默认 SW。另用 Playwright MCP headless Chromium + 本地 stub 服务做过运行时冒烟：首次打开后离线重载可启动应用壳、OPFS 持久化、禁用 OPFS 后 IndexedDB 回退、禁用 OPFS + IndexedDB 后内存回退、同源 `/api/direct`（登录 Cookie）、1 KB Blob 保存、70 MB 新标签打开、HttpOnly `chengyu_sid` 登录与重载恢复；Android Chrome / iOS Safari 真机与真实平台链接仍待上线前实测
- `media_format` 单测覆盖一行式下载项、图文音频项、封面复用图片尺寸 / 大小、默认勾选视频与图片（音频下载项默认不勾选但默认指向最佳格式）、默认视频档位（设置上限、同分辨率编码优先、全部高于上限选最低档）、Web 抽轨音频不可选、同批输出重名追加序号与同名文件夹阈值；`test/widgets/media_result_card_test.dart` 覆盖封面点按放大预览并从弹窗下载、图文图片长按放大预览且不切换勾选、顶部无全选但保留图片整组全选 / 单图勾选、选择器列表 / 回调且只改类型不改勾选、视频与音频下载项独立勾选、剪刀按钮顺序 / 禁用 / 隐藏与「下载」文案；`test/widgets/media_page_test.dart` 校验设置默认画质只决定初始视频档位、卡片改选只改类型并记住未勾选格式、视频与音频下载项独立勾选、取消全部下载项后下载按钮禁用，以及解析后自动下载验证
- 公共视频播放器、本地视频库与任务卡：
  - `test/widgets/video_player_page_test.dart` 校验打开自动播放、播放中 3 秒自动隐藏 / 点击显隐、暂停保持控件、进度条拖动、双击左右 ±10 秒、锁定与解锁、倍速面板、长按临时 2x、画面比例面板、左右滑调进度、左右半屏上下滑调亮度 / 音量、续播提示、播完自动下一项、更多面板文件信息 / 屏幕方向 / 播放队列与队列切换、文件缺失重试与切后台暂停。
  - `test/widgets/video_library_page_test.dart` 校验权限拒绝提示与授权后加载、2 列网格缩略图与时长、搜索 / 排序 / 刷新、长按文件信息、点击视频把当前列表作为队列传给 `VideoPlayerPage` 并在返回后重新扫描、不支持平台空态。
  - `test/media/video_progress_store_test.dart` 校验播放位置按来源 key 持久化到 `video-progress.json`、重开读取、清除，以及损坏 JSON / 缺字段条目容错。
  - `test/widgets/media_viewer_page_test.dart` 校验音频 / 视频项不再由媒体查看器播放并提示使用对应播放器、多图左右滑动同步页码、图片缺失占位；`test/widgets/tasks_page_test.dart` 校验任务卡共享解析结果头部、统计为不带边框 / 底色的 L5 小字、`图片` / `音频` / `视频` 类型按钮只按已下载类型显示（顺序 图片 / 音频 / 视频）且按钮组贴卡片右边缘、点击类型按钮只把该类型成品传给对应播放器（视频进 `VideoPlayerPage`，音频用任务内全部音频替换会话队列并打开 `MusicPlayerPage`，图片进 `MediaViewerPage`）、视频开始播放时暂停音乐、卡片空白区域打开默认类型、12 张图片计入 12 个文件、文件夹任务按实际成品数显示、旧记录与失败 / 取消记录无类型按钮、进行中 / 已暂停卡片保留进度与暂停 / 继续 / 取消。
  - `test/capabilities/native_channel_contract_test.dart` 覆盖 `chengyu/player_system`（亮度 / 音量）与 `chengyu/video_library`（权限 / 扫描 / 缩略图）以及原有 files / notify / vault / ffmpeg 通道；`test/golden/pages_golden_test.dart` 覆盖媒体查看器、音乐播放器（经典 + 仿汽水）/ 迷你播放条 / 音乐首页的像素深 / 浅色 / 夜间变体与仿汽水空态 / 仿汽水 tab 普通播放器迷你条、本地音乐、已下载音乐列表、视频播放器竖屏 / 横屏、本地视频库、首页新模块与下载任务页 golden；`test/media/app_files_download_test.dart` 覆盖直写真实路径、同名文件实际文件名、MediaStore content URI、文件夹去重名与逐文件 URI
- 公共音乐播放器、音乐首页、本地音乐、下载音频列表与音频焦点：
  - `test/media/music_stores_test.dart` 校验 `music-progress.json` 按来源 key 读写 / 清除与损坏文件容错、`music-session.json` 保存队列 / 位置 / 模式 / 随机前顺序并可恢复、`MusicTrack` 文件名回退与未知作者、专辑字段与推荐流第二行「作者 · 专辑」、JSON 往返。
  - `test/media/music_session_test.dart` 校验打开自动播放 / 续播提示 / 播完自动下一首并清除进度、上一首 3 秒规则、顺序 / 列表循环 / 单曲循环 / 播完重播、随机保留当前曲与关闭恢复顺序、队列下一首播放 / 移除 / 重排 / 跳转、倍速与暂停进度落盘 / 冷启动恢复为暂停态 / 关闭播放清理会话但保留进度、缺失曲目主动报错重试与自动连播跳过提示、音频焦点临时暂停恢复 / duck 压低恢复 / 永久丢失 / 拔出耳机 / 切后台暂停、空队列下一首播放、推荐流只有顺序播放 / 单曲循环两态（单曲循环重播当前曲，上下首不跳整段历史，重新生成推荐流保留本次选择）、会话快照开关（关闭时清理且不保存 / 开启保存当前队列 / 关闭时 init 不恢复旧快照）、两个会话共享口味与最近播放但队列与播放状态彼此独立。
  - `test/media/music_recent_store_test.dart` 校验最近播放 JSON 往返 / 损坏容错、仅成功开始播放才记录、同文件去重前置、最多 100 首、暂停恢复不重复、清空与 `init` 恢复；`test/media/music_library_controller_test.dart` 校验 `music-library.json` 配置与缓存往返、全部音乐按权限扫描 / 去重 / 缓存、首次请求权限标记、指定文件夹添加 / 忽略重复 / 移除释放授权、模式切换只刷新对应来源、扫描失败保留缓存，以及本地音乐与已下载音频共享播放身份；`test/media/music_library_channel_test.dart` 校验 `chengyu/music_library` 通道权限 / 音频列表 / 文件夹扫描 / 选择 / 释放 / 内嵌封面与不支持平台不调用通道。
  - 网易云音乐测试：`test/media/music_feed/netease_source_test.dart` 覆盖每日推荐 + 推荐新歌 + 轮换榜单混合去重、过滤付费专辑、匿名无 Cookie、轮换切换榜单并旋转推荐池、单个子接口失败降级 / 全部失败提示、免费歌曲完整播放、会员歌曲试听 `preview`、付费专辑无地址提示、非法地址与空标识拒绝、歌词 LRC 解析 / 缓存 / 空歌词 / 失败重试、封面请求头、登录后播放携带账号 Cookie 完整播放与无地址回退匿名试听、登录后每日推荐携带账号 Cookie 与失败回退匿名；`test/media/music_feed/netease_crypto_test.dart` 覆盖 weapi AES-128-CBC + RSA 与 eapi AES-128-ECB + MD5 digest 固定向量、随机 secretKey；`test/media/music_feed/netease_login_provider_test.dart` 覆盖新版 PC 协议 eapi `type=5` 请求、`scanlogin` 二维码内容与 `chainId`、本地 PNG、轮询 801/802/803/800、Cookie 规范化与缺少 `__csrf` 补生成、账号资料 / 会员解析、风控码 8821 提示与停止轮询、粘贴完整 Cookie / `MUSIC_U` 登录与无效凭据、失效凭据；`test/widgets/platform_login_test.dart` 覆盖网易云扫码弹窗粘贴 Cookie 兜底失败重试与成功保存；`test/media/music_feed/netease_account_api_test.dart` 覆盖歌单分页 / 喜欢歌单识别 / `trackIds` 分批取歌曲详情 / 红心集合、现代网页目标（`/weapi/song/like`、`/weapi/v1/playlist/manipulate/tracks`）与固定 secretKey 加密 payload、`os=web` Web 身份 Cookie / 稳定 deviceId、红心 / 歌单增删 / 512 重试 / 502 已存在 / 新建歌单、`-460` 映射 `RISK_CONTROL` 且不自动重试与错误映射；`test/media/netease_account_library_test.dart` 覆盖登录加载、收藏乐观回滚、歌单增删与计数、新建歌单、退出清空与写操作失效不自动重试；`test/widgets/netease_account_test.dart` 覆盖音乐首页第五个 tab 未登录 / 登录收藏与歌单详情、推荐流登录播放 / 歌词 / 收藏与加歌单同步；`test/media/music_recommendation_test.dart` 覆盖网易云推荐流首批 9 首与倒数第三首自动补 6 首及封面请求头透传；`test/media/music_artwork_image_test.dart` 用本地 `HttpServer` 验证封面图片 provider 覆盖默认 Dart UA 后可加载、未覆盖时被拒绝；`test/widgets/music_recommendation_settings_page_test.dart` 覆盖网易云无需登录测试连接与账号区块；`test/golden/pages_golden_test.dart` 新增 `netease_account_tab.png` 并更新 `music_home*.png` / `platform_login_all.png` 等 golden。
  - QQ 音乐测试：`test/media/music_feed/qq_source_test.dart` 覆盖匿名推荐歌单 + 新歌混合分页 / 轮换 / 热歌榜兜底 / 登录后猜你喜欢每批 5 首多批去重持续补歌 / 重复批次有界回退公开池 / 匿名免费歌曲完整播放 / 匿名会员歌曲回退 RS02 公开试听 / 匿名无可用地址 / 登录后 vkey 普通与试听 / 无权益回退试听 / 歌词主接口与旧 CGI 兜底 / zzc 与 ag-1 固定向量；`test/media/music_feed/qq_account_api_test.dart` 覆盖账号歌单 / 收藏歌单 / 我喜欢 / 歌单曲目 / 收藏状态读取、红心走 `u.y.qq.com` 签名 `musics.fcg`、自建歌单增删走登录态 `musicu.fcg` 与失败错误映射；`test/media/music_feed/qq_login_provider_test.dart` 覆盖官方 `xlogin` 会话 → `xui /ssl/ptqrshow` / `/ssl/ptqrlogin` → `check_sig` → `login_jump` → `authorize` → `QQLogin` → 资料全链路、过期 / 取消与缺少会话参数 / 无效凭据；`test/widgets/qq_account_test.dart` 覆盖音乐首页第四个 tab 未登录空态、登录后收藏 / 歌单 / 歌单详情与收藏 / 加歌单控制器；`test/widgets/qq_recommendation_test.dart` 覆盖 QQ 推荐流播放 / 歌词 / 收藏 / 加歌单与未登录免费播放 / 试听 / 无可用地址提示；`test/widgets/qq_settings_test.dart` 覆盖推荐源面板 QQ 账号入口、在线推荐设置页 QQ 账号区块与平台登录管理 QQ 音乐卡；`test/golden/pages_golden_test.dart` 新增 `qq_account_tab.png` 并更新 `platform_login_all.png` 等 golden。
  - `test/media/music_theme_test.dart` 校验经典音乐播放器与音乐首页 token、仿汽水播放器 `ThemeTokens.soda` 独立派生配色（与经典模式分开）按日间 / 夜间主题派生背景渐变与配色（含实心播放键前景 / 光晕、强调色浅底 `accentSoft`）、视频保持固定深色、主题包 `music*` / `soda*` 额外键覆盖与旧主题包缺省回退；`test/media/music_player_mode_test.dart` 校验听歌模式默认经典、切换后写入 `music-player-mode.json` 并可重新读取、损坏文件回落经典、toggle 双向切换与通知、模式名称解析（仿汽水音乐）；`test/media/music_cover_tint_test.dart` 校验封面主色提取缓存与量化、失败回落、封面面积平均氛围色（不被高饱和主色带偏并压成低饱和中等偏深底色）、封面网格亮度拟合出的暗→亮方向（右下暗 / 左上亮、反向、左右方向与纯色回落默认纵向）、`coverBackdropColors` 起止 `Alignment` 与收窄后的明度差、`coverTintedTheme` 保留原主题排版并把日 / 夜间统一重算为浅色文字深色氛围色板与文字对比度；`test/media/music_session_test.dart` 覆盖四档播放模式循环、倍速格式化与 0.1 步进吸附、临时倍速只改当前曲 / 切歌回落全局 / 提升为全局并落盘；`test/media/music_feed/custom_contract_source_test.dart` 覆盖自定义授权音源地址校验（仅 HTTPS / 本机 localhost）、Bearer Token 与游标请求体、响应解析与非法字段拒绝、可选 streamUrl 延迟取流、播放地址刷新与 preview、401 / 非 JSON / 非法媒体地址 / 非法请求头错误映射；`test/media/music_feed/soda_lyrics_test.dart` 覆盖 `seo_track` 顶层 / 嵌套 KRC 歌词解析、无歌词 / 空正文、普通 LRC 兼容、忽略元数据 / 空行 / 非法行与按时间排序；`test/media/music_feed/soda_source_test.dart` 用 `test/fixtures/music_feed/soda/` 固定样本覆盖汽水公开源默认读取车机推荐流（公开 `client_token`、登录后 `user_id`、`28001008` 刷新重试、播放解析保持匿名）、歌词复用 `seo_track` 匿名请求且与播放解析共享一次请求 / 无歌词返回 null / 失败抛错、车机推荐流不可用时回退发现页电台 + 推荐歌单混合分页、电台 / 歌单轮换换一批、匿名身份与 19 位车机设备标识持久化、PC 兜底复用稳定设备参数、excludeIds / recentTrackIds 过滤、不带 Cookie / 签名头、免费完整地址、VIP 试听 preview、拒绝 PlayAuth 解密流、SEO 失败回退公开 Web track_v2、App 发现页 / 歌单 / 电台失败逐级降级与全部失败提示；`test/media/music_feed/soda_account_api_test.dart` 用 `test/fixtures/music_feed/soda/car_account_*.json` 固定样本覆盖车机账号接口读取我的歌单（ticket-guard 头与车机参数、喜欢歌单 / 自建类型 2 / 3 / 11 / 系统歌单只读 / 分页）、收藏歌单解析并跳过非歌单、歌单曲目使用公开 `client_token` 解析与收藏状态 / 分页、喜欢歌单空游标 / 默认已收藏、公开令牌过期刷新重试与重试后失败不误报登录失效、收藏 / 取消收藏 / 加入歌单 / 移出歌单请求结构、账号接口登录失效与不支持错误映射；`test/media/soda_account_library_test.dart` 覆盖登录后加载官方歌单与收藏歌单、懒加载收藏歌曲、收藏乐观更新失败回滚、加入 / 移出歌单并更新数量与缓存、系统歌单只读不可加入或移除且不发写请求、写操作登录失效不自动换票重放、退出登录清空与未登录操作提示、写操作无 `data` 成功、收藏后未加载列表也能看到新歌曲、收藏 / 歌单曲目加载失败不自动重试且显式刷新恢复、并发 `ensureLoaded` 等待进行中刷新、列表缺歌曲数 / 返回 0 时通过详情补齐与刷新保持、加歌从正确总数递增与重复加歌不增加；`test/widgets/soda_account_test.dart` 覆盖音乐首页收藏右侧第三个「汽水音乐」tab 未登录空态与扫码登录、登录后收藏 / 歌单展示（含系统歌单只读分组、汽水 tab 无新建按钮）与歌单详情播放、收藏加载失败停留错误态不自动重试并可手动重试、仿汽水播放页收藏后进入 tab 可见、仿汽水播放页收藏同步官方账号、更多面板加歌单只列出「我喜欢的音乐」与自建歌单且不提供新建入口；`test/media/soda_car_crypto_test.dart` 校验 P-256 密钥生成、ECDSA SHA-256 签名验证、PKCS#10 CSR 结构与 ticket-guard 请求头；`test/media/platform_login_test.dart` 覆盖车机 OAuth 二维码创建与状态映射、确认后 access_code → CSR 换票 → guard 签名读取账号资料、临近过期自动刷新换票、错误映射、`PlatformLoginController` 保存 / 恢复 / 刷新 / 退出与旧版 Cookie 凭据清理、`platform_login:*` 不混入解析 Cookie 与不支持安全存储的平台拒绝保存；`test/widgets/platform_login_test.dart` 覆盖平台登录管理页顶部「全部 / 解析 / 音乐」Tab 过滤（汽水音乐在全部与音乐、平台 Cookie 在全部与解析）、车机 OAuth 扫码弹窗显示二维码、2 秒轮询只查状态不重新创建二维码、过期不自动刷新且手动刷新才重新获取、已登录账号刷新资料与退出（按钮同一行）、解析 Tab 平台 Cookie 保存 / 覆盖 / 清除与不支持安全存储提示、在线推荐设置页汽水音乐账号区块与推荐源面板账号入口打开扫码弹窗；`test/media/media_settings_test.dart` 覆盖推荐来源默认本地 / 持久化切换 / 旧版自定义配置迁移、设置已加载标记、自定义开关与地址写设置 JSON、Token 只进保险库不混入平台 Cookie、留空保留 Token 与清除配置；`test/media/local_music_feed_test.dart` 覆盖 `LocalMusicFeedSource` 合并去重、本地音乐 / 已下载转换为本地条目并保留位置、控制器默认本地加载 / 切换来源持久化并重载、设置未加载不自动启动、本地空结果不报错、本地滑动窗口初始 9 首 / 倒数第三补 6 首 / 曲库耗尽后循环补歌且当前播放列表不重复、推荐流不写会话快照；`test/media/music_session_test.dart` 覆盖会话快照恢复标记 `restoredFromSnapshot` 与关闭 / 新队列清除；`test/media/local_recommendation_test.dart` 覆盖收藏 / 歌单 / 播放次数 / 完播 / 跳过 / 少推荐 / 最近播放 / 新歌探索权重、加权随机可复现与收藏更靠前 / 少推荐更靠后、本地源接入口味信号生成顺序、分批补歌排除当前播放列表与单曲循环；`test/media/music_taste_test.dart` 覆盖收藏 / 歌单 / 统计状态与推荐信号、`music-taste.json` 持久化恢复、会话播放次数（暂停继续不重复）/ 完播 / 跳过统计与远程曲目不记录；`test/media/music_recommendation_test.dart` 覆盖远程曲目过期前刷新与打开失败重试、推荐不写会话快照 / 最近播放 / 进度、控制器分页游标 / 排除 id / 预取追加不打断当前曲 / 失败重试 / 自然播完接续 / 切回本地后停用、未配置与空结果提示、仿汽水滑动窗口初始 9 首 / 倒数第三补 6 首 / 上滑移除当前曲 / 下滑加回历史且数量无上限 / 自然播完按上滑处理；`test/widgets/music_recommendation_settings_page_test.dart` 覆盖设置页默认本地、切换汽水公开源走车机推荐流测试连接、切换自定义源后保存 / 测试 / 清除并回到本地、拒绝非 HTTPS 与鉴权失败提示；`test/widgets/soda_recommendation_test.dart` 覆盖仿汽水 tab 自动加载推荐流 / 上下滑切歌 / 预取下一页 / 远程曲目信息弹窗、滑动窗口倒数第三补 6 首 / 播放列表卡片只显示当前及后续 / 下滑加回历史、推荐流播放列表无序号且第二行为「作者 · 专辑」（不显示推荐来源）/ 模式按钮只在顺序播放与单曲循环间切换、旧会话快照进入仿汽水 tab 丢弃并重新生成 9 首（播放列表不再出现上百首）/ tab 不可见时不替换旧快照 / 本次 app 手动普通队列保持只换皮不打断；`test/widgets/music_integration_test.dart` 覆盖仿汽水模式下推荐流与普通播放器独立互斥（普通播放暂停推荐流并记住位置 / 推荐流播放关闭普通播放器并隐藏迷你条 / 推荐流播放时切 tab 与二级页无迷你条）、从音乐首页点本地音乐自动进全屏播放页、退出显示迷你条并点回全屏、普通播放器在播时仿汽水 tab 底部 tab 栏上方显示迷你条且推荐流进度条在迷你条上方、普通播放器在播时进入仿汽水 tab 推荐流只加载暂停态不抢播、切回经典模式推荐流暂停保留状态并切回仿汽水停在上次位置、仿汽水模式启动不恢复普通播放器旧会话快照并重新生成 9 首本地推荐流、同一轮 app 切去其它 tab 再回来保留当前推荐流；顶部居中「推荐源 / 当前来源」颜色与旁边按钮一致、点击面板切换并持久化、更多面板第一位「推荐源」切换并关闭面板、默认本地合并队列自动加载、本地空态不显示在线推荐按钮、启动等待设置读取完成再按上次来源加载、选择汽水公开源无需配置与播放时取地址 / 试听标记、自定义源未配置空态进配置页与鉴权失败提示、预取失败末页点按重试、歌名上方不显示队列文字、普通在线曲目无来源标签且试听曲目仅标记「试听」；`test/widgets/settings_page_test.dart` 覆盖设置页「在线推荐」与「平台登录管理」入口（打开后显示全部 / 解析 / 音乐 Tab 与 Cookie 卡）并适配新增行后的同步与备份入口；`test/widgets/music_player_page_test.dart` 校验经典全屏页曲目信息（标题用 `heading`）/ 进度拖动 / 暂停播放 / 上下首、传输行图标与触控区尺寸、六个操作入口与占位提示「暂未支持」自动消失、黑胶唱片播放旋转 / 暂停停住 / 减少动画静止、四态播放模式单按钮切换、更多面板内播放速度 / 曲目信息默认只显示标题、点击独立展开与收起、倍速选择、队列面板完整队列 / 当前不可移除 / 待播拖动 / 下一首播放 / 移除 / 点击跳转、关闭播放、续播提示 / 缺失错误态重试、收起与系统返回 / 下滑收起并继续播放；`test/media/music_lyrics_test.dart` 覆盖歌词行下标推进、控制器自动加载 / loading / error 重试 / 按曲目缓存 / 切歌不重复请求 / 自定义源不请求 / 重新生成队列清空缓存；`test/widgets/soda_lyrics_test.dart` 覆盖汽水曲目在歌名上方显示左对齐两行歌词（专属字号 / 字重、与歌名同左边距、无队列文字、普通在线曲目无来源标签）、播放推进时向上滚动过渡与结束位置、点按打开全屏歌词面板、当前行高亮、点按行跳转、关闭与系统返回、无歌词 / 加载失败重试（占位左对齐）、全屏自动滚动跟随、本地 / 自定义音源不显示歌词区；`test/media/music_theme_test.dart` 覆盖仿汽水歌词专属样式 token 与 `sodaLyric*` 颜色 / 字号 / 字重覆盖及旧主题缺省回退；`test/widgets/soda_music_player_test.dart` 校验经典顶栏切换仿汽水音乐只换皮不打断播放并可切回、全屏仿汽水页仅局部套用封面取色且切回经典立即恢复主题、日间主题下仿汽水页改用深色氛围底与浅色文字且切经典恢复日间主题、仿汽水音乐竖向滑动上一首 / 下一首 / 边界回弹 / 列表循环回绕 / 单曲循环仍切下一首、底栏只保留进度与居中播放键、5 个圆形按钮（仅播放模式真实其余占位）、播放列表默认 4 首 + 查看更多展开 / 点按跳转 / 下一首播放 / 移除 / 排序、播放速度与曲目信息入口行点按后收起更多并弹出独立弹窗、倍速滑杆 0.1 步进与「应用到全部音乐」切换（取消时仅当前曲临时生效、切歌恢复全局）、曲目信息弹窗、关闭播放、错误态重试与进度拖动、路由内空态不显示本地 / 已下载按钮、每首歌背景按封面主色与明暗方向绘制（渐变起止方向 / 颜色随曲目变化）并随滑动切换、更多面板与弹出动作面板跟随外层主题且顶部圆形操作按钮自动关闭更多面板；本地曲目喜欢 / 加歌单（含新建与重复提示）/ 少推荐真实生效、经典收藏真实切换、首页收藏列表与本地歌单新建 / 查看 / 移除 / 删除。
  - `test/widgets/music_home_page_test.dart` 校验音乐首页搜索栏 / 最近播放卡片与副标题 / 四磁贴 / 我的与收藏标签 / 占位提示 / 已下载音乐入口与数量，以及跳转最近播放（清空确认）、搜索、本地音乐与已下载音乐页和不支持平台提示；`test/widgets/music_search_page_test.dart` 校验合并搜索已下载与本地音乐 / 同文件去重优先已下载 / 已下载排前 / 标题作者来源文件夹匹配 / 文件夹名匹配 / 点击以结果列表为队列 / 下一首播放 / 无结果与清空 / 未授权不弹权限；`test/widgets/local_music_page_test.dart` 校验首次自动请求一次权限并记住、拒绝后去授权 / 打开设置、来源切换、指定文件夹不依赖系统权限、空态添加与菜单移除释放授权、搜索 / 排序 / 播放全部 / 点击播放 / 下一首播放、内嵌封面按需加载与不支持占位；`test/widgets/music_artwork_test.dart` 校验内嵌封面在父组件频繁重建 / 播放进度刷新时保持图片且只加载一次、已缓存封面在新组件首帧同步显示不闪占位、无封面曲目只查询一次并保持主题占位；`test/widgets/downloaded_music_page_test.dart` 校验已下载音乐列表顺序 / 历史快照元数据 / 未知作者 / 旧与失败记录忽略、点击以当前列表为队列播放并留在列表、行尾「⋮」下一首播放、空态；`test/widgets/mini_music_player_test.dart` 校验迷你条提示 / 播放暂停 / 下一首 / 点击展开、根级浮层在二级页显示（不继承 MaterialApp 的调试文本样式）并在全屏播放器与弹窗时隐藏、`AppShell` 底部导航上方常驻迷你条并可打开全屏播放器；`test/widgets/music_integration_test.dart` 校验底部 5 tab 与首页音乐磁贴切到音乐 tab、顶部模块条不再有音乐、不支持平台隐藏音乐 tab 与磁贴、侧边栏听歌模式（选项「仿汽水音乐」）切到仿汽水音乐后音乐 tab 变竖滑播放器且隐藏迷你条、底部中间音乐 tab 被播放 / 暂停键覆盖并可点按暂停恢复 / 其它 tab 恢复音乐 tab 与迷你条并可点开仿汽水音乐全屏页、封面取色仅在仿汽水音乐 tab 与全屏页局部生效（切其它 tab / 二级页恢复主题，无封面回退主题）、仿汽水音乐 tab 整屏铺满且底部 tab 透明悬浮（进度不压 tab 栏）、空态本地音乐与已下载入口及顶栏音乐库 / 搜索、仿汽水音乐 tab 内更多面板盖住底部 tab 栏（命中测试）且系统返回先关面板、tab 内每首歌的进度条属于各自页面并随页面拖动上移（相邻页显示自己的时长与 0 进度）；`test/support/fake_music_playback.dart` 提供可控播放控制器 / 引擎与音频焦点假实现，`test/support/fake_music_library.dart` 提供可控本地音乐库假实现。
- `PixelButton` 单测覆盖禁用态（无回调时变暗）
- `CoverProbe` 单测用合成文件头覆盖 PNG / JPEG / GIF / WebP 宽高解析；同名文件夹的直写移动、重名加序号与原生回退有单测覆盖；`createZip` 作为通用归档工具保留单测
- 原生通道契约：`test/capabilities/native_channel_contract_test.dart` 用模拟通道锁定 `chengyu/files`（含 `pickFiles` / `takeSharedFiles` 返回结构与 `TOO_MANY_FILES` 映射）/ `chengyu/notify` / `chengyu/app`（`moveToBackground`）/ `chengyu/vault` / `chengyu/ffmpeg` / `chengyu/player_system` / `chengyu/video_library` 的方法名、参数键与错误映射，对应 Kotlin 各通道的 `CHANNEL` / `METHOD_*` / `ARG_*` 常量，避免两端字符串漂移
- Android 原生纯逻辑：`android/app/src/test/kotlin/.../storage/PathPolicyTest.kt` 覆盖相对目录规范化与 `..` 拒绝、`.tbx-` 公共任务目录判定、允许路径策略、SAF authority + tree documentId 解析（不依赖 Android `Uri`）、MIME 映射；`MainActivity` 只做生命周期与回调转发，通道与策略拆在 `channels/`、`storage/`
- 单测只用固定 HTML / JSON 样本
- 解析器：`test/capabilities/parse/` 覆盖共享的模板 / 命名 / 计划映射 / 画质 / 编码 / 封面 / 直链探测 / 第三方回退（含超长标题按扩展名与封面后缀预留预算、保留图片序号不重名、自定义模板缺少序号时自动去重、视频 / 抽轨音频后缀保留），`DartParseEngine` 固定样本与错误码，抖音 / 快手 / B 站 / 百度 / 微博 URL、分享页 / 状态接口 / 组件接口、实况签名、buvid 412 重试、五平台完整解析链路与全部档位 / 音轨：抖音 1080 / 720 / 540 三档、快手 manifest 全部 representation、B 站渐进式 720 / 480 / 360 与 DASH `qn=120` 全部视频 / 音频（含 E-AC-3 / FLAC 音轨，`timelength × bandwidth` 体积）、百度全部清晰度 + `play_url` 与竖屏分辨率 / 动态与资讯图文无水印原图 / 直链探测、微博按分辨率去重全列视频与抽轨 / 图文最大原图 / Referer 请求头 / 短链展开，以及 MediaPlan 宽高 / codec / bitrate 映射
- 全局自定义动画：`test/media/motion_preset_controller_test.dart` 校验复制当前主题全部事件、白名单编辑、草稿不落盘与保存、复制已有预设、重命名 / 删除 / 重启恢复、一预设一文件与 v1 迁移、两个通用内置预设不可编辑与持久化、名称唯一性与旧同名迁移（含「主题默认」保留名）、缺省事件回落与损坏文件回退，以及按主题分别绑定 / 切换主题恢复 / 选回「主题默认」解除绑定、v2 `selected` 升级绑定当前生效主题、删除预设与主题清理绑定、导入 / 覆盖主题回到「主题默认」；`test/widgets/motion_preset_page_test.dart` 校验「主题默认」只读、自定义按钮 / `+` / 「更多」入口的「新建动画预设」弹窗、创建草稿与保存 / 取消、新建 / 编辑草稿取消与退出页面保存确认（继续编辑 / 不保存 / 保存、未修改直接取消）、编辑态事件修改与重命名、编辑中切换与放弃确认、通用内置预设只读与编辑时禁用、删除、超过两行的「更多」胶囊、重名拦截、全局配方覆盖、关闭动画优先级与背景兜底
- 解析页：`test/widgets/media_page_test.dart` 校验列表顶部内边距收窄到 `sm`、解析中显示通用轮廓卡并按特殊位置动画持续循环（整卡呼吸幅度更明显且跨周期持续、边框流光画家持续重绘、可选择流光扫过 / 扫描线并持续移动）、减少动画时保持静态、解析成功替换为正式结果卡并停止循环且无结果卡入场动画、解析失败移除轮廓；golden 覆盖 `media.png` 与 `media_result_skeleton.png`；`test/media/border_perimeter_test.dart` 校验圆角矩形周长、四角坐标、等高亮采样在直边 / 圆角 / 循环接缝处的连续性与均匀步长
- 特殊位置动画与拼装：`test/media/motion_clip_test.dart` 校验内置卡片打开两套 / 解析中卡片四套循环成品（呼吸含边框流光）/ 侧边栏两套 / 按钮按下、解析中卡片无卡片动作且仅接受循环效果、拒绝旧 `resultCard`、成品 JSON 往返（含 `cardLayers`）与旧 `enter` 兼容、白名单 / 参数 / 强度、主题包 `motionClips` / `motionAssignments` / `motionBindings`、预设持久化与复制继承、旧预设兼容；`test/widgets/motion_clip_page_test.dart` 校验统一「应用位置」只读与贴按钮选择浮层（连续选项不关闭、顶部预览即时更新、点外部关闭）、默认卡片 / 单卡覆盖 / 侧边栏 / 解析中卡片 / 按钮选择持久化、解析中卡片四套内置循环动画选择与保存、从解析中卡片新建拼装并组合循环效果、编辑页顶部预览随草稿更新并可重播、新建拼装复制当前动画调整卡片动作与页面效果、效果组合至少保留一个且只选一个时不能取消、旧卡片成品补齐按压、从白名单拼装按钮动画并绑定、重名校验与删除回落；`test/widgets/motion_clip_runtime_test.dart` 校验卡片 / 侧边栏 / 解析中卡片 / 按钮解析、单卡覆盖、解析中卡片默认呼吸（含边框流光）与切换流光扫过、旧 `parseResult` 选择安全回落、主题覆盖、`MotionPress` 锚点与 `any.button` 回落、卡片按下 + 目标页进入与侧边栏整体播放；Golden 覆盖特殊位置动画页、拼装编辑页与错峰折叠侧边栏
- 设置页「运行解析自检」在设备上跑三段：Dart 解析器 / 命名 / md5，固定样本解析链路（`ParseTransport` 注入，不访问外网），以及 ffmpeg 原生执行（`-version`）
- 真实链接验证手工做，不进常规测试

## 4. CI

`.github/workflows/flutter.yml`，三个 job：

| Job       | Runner | 内容                                                                                                                                                                                    |
| --------- | ------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `quality` | Linux  | `dart format --set-exit-if-changed`、`flutter analyze`、`flutter test`、`flutter build web --release --no-web-resources-cdn`（共享层护栏 + 本地 CanvasKit）                             |
| `ffmpeg`  | Linux  | NDK 交叉编译 ffmpeg（默认组件），按 `version.txt + configure.args + build.sh` 哈希缓存，上传产物                                                                                        |
| `apk`     | Linux  | 依赖 `ffmpeg`，JDK 17 + Android SDK，`flutter build apk --release --split-per-abi` 后跑 `./gradlew :app:testDebugUnitTest`（Flutter 构建会补齐未入库的 gradle wrapper），打印并上传 APK |

Trigger：push 到 `main` / `feat/flutter-rewrite`，以及改了 `apps/flutter`、`media-resolver`、`contract` 的 PR。

要点：

- Flutter 客户端解析器是纯 Dart，解析测试直接跑在 `flutter test` 与设备自检里，不需要 JS 引擎或 bundle 同步步骤
- Android 原生 JVM 单测在 `apk` job 里跑，只加 `testImplementation`（JUnit），不增加 APK 体积；涉及 Android 框架的通道流程仍靠真机验收
- iOS 构建需要 macOS runner，等 Phase 6 再加，不跑每次提交

本机不跑 Gradle。APK 从 CI 下载；签名固定为仓库内 `android/app/debug.keystore`，后续版本可直接覆盖安装。

Web 发布工作流 `.github/workflows/deploy-web.yml` 在 push `main` 且改动 `apps/flutter/**` 或手动触发时跑 format / analyze / test / `flutter build web --release --no-web-resources-cdn`，打印 `main.dart.js` 与 `canvaskit.wasm` 的 gzip 体积后首次自动创建并部署到 Cloudflare Pages 项目 `chengyu`；同源 `/api/*` 与 `/api/edge-redirect` 由 `apps/flutter/web/_worker.js` 提供。

## 5. 体积检查

```text
apk  各 ABI  每次报告；不设硬上限，单次 +5 MB 或较上一版 +20% 要说明原因
web  gzip   ≤ 2 MB（首屏观察线）
```

Web 超预算仍视为问题：先砍功能，不靠加包解决。当前为支持离线 PWA 使用本地 CanvasKit，Flutter 引擎基线（`main.dart.js` + `canvaskit.wasm`）的 gzip 体积高于 2 MB 观察线，CI 会打印实测值，改动 Web 依赖或渲染配置时需说明变化原因。

## 6. 真机验收

每个 Phase 收尾在 Android 真机走一遍：

- 覆盖安装，数据保留
- 设置 → 诊断 → 「运行解析自检」三段都通过（Dart 解析器、固定样本解析链路、ffmpeg）
- 五个平台各一条视频链接与图文链接：解析 → 下载 → 合流 / 抽轨 → 保存
- 下载时切后台 / 锁屏，通知仍更新；暂停后杀进程，重开能继续
- 解析设置：默认画质（只决定初始视频档位，结果卡可改选；视频 / 音频下载项各自勾选，音频下载项默认不勾选但勾选视频时带音轨）、文件名模板、B 站 Cookie（验证 DASH 合流与多音轨 / 多档位）、第三方兜底开关
- 书签：单选 / 多选文件导入、从文件管理器分享 HTML 到成屿（冷启动与已运行切回）、顶部「更多」/ 导入来源 / 单条「更多操作」就近弹出、系统返回逐级回退目录、搜索、批量移动 / 删除、回收站恢复、拖拽排序
- 系统返回：首页 / 书签 / 工具 / 设置根页面第一次返回提示、第二次滑回桌面（任务切后台且状态保留），浮层 / 对话框 / 设置子页保持正常单次返回，切换标签后重新确认
- 解析结果卡：剪刀打开「只下载其中一段」→ 输入起止时间 → 下载这一段；确认只下载片段字节（任务卡显示片段范围、文件名带 `_片段_` 后缀），服务器不支持 Range 时观察回退完整下载后裁剪的警告，图片 / 封面不受影响
- 主题：导入 `.tooltheme` → 覆盖 → 导出 → 删除；像素深 / 浅切换
- 账号：登录、书签同步、冲突方向、Cookie 上传 / 拉取
- 原生通道回归：
  - `chengyu/files`：SAF 文件夹选择器选 Download 内目录 / 选 Download 外目录 / 取消；文件选择器选 JSON / HTML / 主题包，书签支持一次多选多个 HTML；取消返回空；其他 App 分享 HTML 到成屿可消费一次；下载历史回放：已完成的视频、独立音频、多图与封面任务点击进入查看器，验证播放 / 暂停 / 拖动 / 全屏 / 切后台暂停 / 图片翻页缩放，删除或移动已保存文件后提示可重试，旧历史记录不显示播放入口，Android 10 回退 MediaStore 时可正常回放 content URI
  - 存储：Android 10 首次下载权限弹窗（允许 / 拒绝各一次）、legacy 模式写入、Android 11+ FUSE 直写并在同目录把 `.tbx-<taskId>/` 成品改名发布、MediaStore 带子目录回退复制、启动清理孤儿 `.tbx-` 目录
  - `chengyu/notify`：通知权限、后台上传通知进度、完成 / 失败通知、点开系统「下载」、停止前台服务
  - `chengyu/app`：Android 根页面首次系统返回提示、第二次回到桌面且进程与页面状态保留
  - `chengyu/vault`：保存平台 Cookie → 杀进程重开仍可读取 → 删除；卸载 / 清除数据后按空处理
  - `chengyu/ffmpeg`：设置页自检 `-version`、DASH 合流、无损抽轨、只下载其中一段（代理 Range 读取 + `-c copy` 裁剪、不支持 Range 时回退完整下载后裁剪、非回环 URL 被拒绝）

## 7. 文档

每个 Phase 结束更新一次本文与 `plan.md` 的阶段状态，记录当前能力，不写变更日志。
