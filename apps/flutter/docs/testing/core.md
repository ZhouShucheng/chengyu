# 通用、主题与系统测试

返回 [`../testing.md`](../testing.md)。这里记录首页、设计系统、主题、动画、书签 / JSON、账号 / Web、原生通道与测试基础设施的覆盖。

## 首页、设计系统与文案

- 首页导航与磁贴：`test/home/home_layout_test.dart` 校验 4×4 单位网格自动排布、旧尺寸名迁移、16 种尺寸 / 形状解析与容错；`test/home/home_layout_store_test.dart` 校验 `home-layout.json` 往返（含编辑入口）、损坏 / 未知值回退、新模块合并、尺寸 / 形状
  / 拖拽排序 / 重置、入口多选与最后一项不可取消；`test/widgets/home_hub_test.dart` 校验顶部模块顺序与点击 / 左右滑动切页、解析页与占位页切换、默认仅显示透明底铅笔、长按默认不进入 / 开启后进入并选中、下拉默认关闭 / 开启后隐藏铅笔且短内容可下拉超过阈值进入、编辑态完成按钮始终存在并禁用滑动、尺寸与形状四列选项、
  重置、拖拽排序、侧边栏插槽；`test/media/home_theme_test.dart` 校验首页 token、旧主题包缺省 `homeShapes`、非法数组拒绝与 `extends` 继承；`test/widgets/theme_render_test.dart` 在四套内置主题下渲染首页、编辑态、解析模块、占位页与侧边栏

- 设计系统护栏：`test/widgets/design_system_test.dart` 静态扫描 `features` 与
  `ui/motion`、`ui/primitives`、`ui/components`、`ui/slots`（`ui/theme` 除外），禁止写死颜色 /
  字号 / 间距 / 动效时长 / `Icons.x`，禁止页面自拼 `Scaffold`；同时校验 UI 分层
  依赖方向，功能层只能从 `ui/ui.dart` 导入设计系统；
  同时覆盖插槽注入、文字输入对话框、底部动作表、半选复选框

- 文案：`test/widgets/pixel_help_test.dart` 校验原位帮助不是弹窗；
  `test/widgets/media_settings_copy_test.dart` 校验解析设置保留「默认画质」与第三方兜底且平台 Cookie 已移出、只在帮助里保留用法提示；
  `test/media/account_format_test.dart` 校验大陆手机号规范化、11 位校验与邮箱 / 电话遮罩；
  `test/widgets/settings_page_test.dart` 校验账号入口（未登录弹窗 / 登录后子页 / 逐项资料修改 / 改密入口 / 退出）、同步与备份子页、设置页图标强调色跟随触控行、导航行左对齐、账号信息 L3 标题与箭头同列、UI 动画小节位置与动画开关（跟随系统 / 开启 / 关闭）、动画预览试播、首页编辑三项多选 / 全选
  / 不可全部取消、解析子页跳转、音乐设置子页入口、有 `VideoScope` 时播放器入口（进入 `VideoSettingsPage`）与无作用域时隐藏

- SVG：`test/widgets/pixel_icon_test.dart` 校验安全校验、SVG 渲染与 tint；
  `test/widgets/pixel_pattern_test.dart` 校验 SVG 背景铺满页面、星点动效层、持续请求新帧与关闭动画时的静态回退；
  非法脚本 / 外部引用 / DOCTYPE 整包拒绝

- 主题系统层：`test/widgets/material_theme_test.dart` 校验 Material 明暗 /
  ColorScheme 映射、`onAccent` 对比度、状态栏 / 导航栏样式与键盘明暗

- 文字层级：`test/widgets/typography_test.dart` 锁住五级字号顺序、L3 / L4 字重、
  L1–L3 `text` / L4 `label` / L5 `muted`、对比度递减与 `fontScale` 整体缩放，以及底部标签栏
  `tabBar` 选中加粗放大、未选中次级色与按主题整体缩放
- 底部标签栏：`test/widgets/pixel_tab_bar_test.dart` 校验汽水式 5 列等宽纯文字、内容高 52dp + 安全区、
  无图标、选中 / 未选中字号字重与颜色、普通底栏透明无面板底色 / 底纹 / 顶边 / 阴影、「音乐」tab
  前置小封面与整列点击、选中视频 / 仿汽水音乐时 `overrides` 播放键覆盖、悬浮模式颜色与排版

- 强调色状态：`test/widgets/design_system_test.dart` 校验 `PixelPanel` 状态描边、`PixelSegmented` 选中描边与端头圆角、`PixelSectionTitle` 强调图标、`PixelSelect` 激活态、分组动作表默认第一组与切换 tab 返回对应动作；页面 golden 覆盖设置 /
  书签 / 任务页

- 轻提示：`test/widgets/pixel_toast_test.dart` 校验原子组件默认 token 样式与样式覆盖、浮层轻提示不继承 MaterialApp 的调试文本样式（无黄色双下划线）、有锚点时在操作行下方居中、底部不足翻到上方、边缘夹取、无锚点回落底部与居中落点（优先于锚点）、自定义动画配方 / 停留时长与减少动画保持可见；
  `test/media/theme_settings_page_test.dart` 校验删除内置主题的提示出现在操作按钮行下方；golden 覆盖像素主题下的默认与自定义轻提示

- 页面滚动留白：`test/widgets/page_scroll_test.dart` 校验内置 / 兜底主题 `pagePadding.bottom` 为 24、内容略高于视口时 `PixelPageList` 不产生额外可滚动空白、首页内容不足时不会因快捷按钮产生滚动、标签页恢复普通底部边距

- 快捷主题按钮：`test/widgets/quick_button_test.dart` 校验按钮悬浮显示、点击循环主题、长按拖动到目标位置、松手保存并在新控制器中恢复、越界拖动仍完整留在安全内容区

- 主题色 UI：`test/widgets/pixel_color_picker_test.dart` 校验十六进制、拖动取色与对话框返回值；
  `test/media/theme_settings_page_test.dart` 校验默认关闭、预设选择、字体色自动调整、恢复默认与按主题切换

## 主题、主题色与轻提示

- 主题：切换持久化、导出再导入、内置 id 冲突改为自定义、删除、损坏状态回退（播放器 token `AppPlayerTokens` 由视频与音乐共用，图标 token 增加随机 / 循环 / 单曲循环 / 上一首 / 下一首）；
  日间 / 夜间主题默认浅色 / 深色、修改后按跟随系统与固定日 / 夜模式和明暗解析、无效绑定回落、删除绑定主题清理、旧状态缺省默认；
  自定义主题按一个主题一个 `.tooltheme` 文件落盘与导入恢复、旧 v7 内嵌 custom 自动迁移、主题格式标识统一写为 `chengyu-theme`、
  仓库 `themes/` 下内置主题包文件可独立导入；
  `extends` 局部覆盖、`metrics` / `radii` / `motion` / `motionEffects` / `backgroundMotion` / `icons` / `iconTint` 覆盖、
  主题包资源（图标 / 背景 / 预览，位图与 SVG）导入、导出与重启恢复；
  主题色预设：三套组合内置（暖霞 / 青岚 / 暮紫）的强调色与动态字体色解析与对比度、按主题绑定与切换恢复、自定义预设（含七级分级色）文件保存 / 重启恢复 / 删除清理 / 名称校验、导出主题包保持作者原色、损坏文件与失效绑定回落；
  `themes.json` v11 去掉 `overrides`，旧版 `overrides` / v5 `text` / v4 `accents` 启动时迁移为自定义预设并绑定；v10 增加 `quickButtonX` / `quickButtonY`，v9 增加 `dayTheme` / `nightTheme`，v8 去掉内嵌 custom，v7
  增加 `reduceMotion`（null 跟随系统）；
  `test/media/theme_ai_prompt_test.dart` 校验问 AI 提示词包含必填颜色、样式约束、27 个事件及各自效果与参数白名单，`test/media/theme_settings_page_test.dart` 校验主题设置页日间 / 夜间主题行与选择、当前主题、删除自定义主题二次确认、内置主题不可删除、「问
  AI」复制提示词并提示，主题默认只读无编辑控件，以及主题色预设胶囊、暖霞 / 青岚 / 暮紫三套组合内置按主题绑定切换、自定义草稿新建 / 复制当前配色 / 选快捷色 / 低对比自动调整 / 分级色 / 保存 / 编辑取消 / 重命名 / 删除、新建或修改草稿取消与退出页面弹保存确认（继续编辑 / 不保存 / 保存、未修改直接退出），
  `theme_controller_test.dart` 校验从含说明文字的 json 代码块或正文中提取主题 JSON 导入、三套组合内置的强调色与动态字体色解析 / 按主题绑定与切换恢复 / 旧版本地主题色覆盖迁移 / 自定义预设文件保存与重启恢复 / 名称校验 / 删除清理 / 损坏文件与失效绑定回落 / 主题导入覆盖删除清理绑定

- 主题色派生：`test/media/theme_color_test.dart` 校验字体色向页面靠拢、label / muted / disabled 层级、对比度保护、自动调整与高对比 / 柔和预设

- 主题色自定义与分级颜色：`test/media/theme_controller_test.dart` 校验自定义预设保存七级分级色与图标色、派生层级、不覆盖成功 / 危险色、重启恢复和可选 `colors.icon`；`test/media/theme_settings_page_test.dart` 校验草稿低对比自动调整与分级色只改对应级别；
  `test/widgets/pixel_color_picker_test.dart` 校验浮层贴锚点、页面仍可见与实时回传；浮层含渐变不在 golden 中锁像素，避免跨机器抗锯齿差异

- 原生通道契约：`test/capabilities/native_channel_contract_test.dart` 用模拟通道锁定 `chengyu/files`（含 `pickFiles` / `takeSharedFiles` 返回结构与 `TOO_MANY_FILES` 映射）/ `chengyu/notify` /
  `chengyu/app`（`moveToBackground`）/ `chengyu/vault` / `chengyu/ffmpeg` / `chengyu/player_system`（亮度 / 音量 / 画中画与 `pipChanged` 回调）/ `chengyu/media3_player`（播放器创建、轮询、控制、音轨 / 字幕 / 外挂字幕 / cueDetails / chapters、扩展滤镜、均衡器、解码器与错误映射）/ `chengyu/video_frames` / `chengyu/background_playback` / `chengyu/text_codec` / `chengyu/video_library` / `chengyu/network_proxy` 的方法名、参数键与错误映射，对应 Kotlin 各通道的
  `CHANNEL` / `METHOD_*` / `ARG_*` 常量，避免两端字符串漂移

## 动画与动画预设

- UI 动画：`test/media/motion_recipe_test.dart` 校验 27 个事件默认配方与白名单完整性、四个内置主题各自的主题动画效果、事件白名单与驱动能力匹配、进出 / 反馈白名单收紧、白名单外效果回落、配方字段解析（含旧 `preset` 兼容并导出为 `tier`）、语义事件 `none` 拒绝、装饰事件 `none` 允许、
  全部效果档位与参数夹取、烟花 / 飘雪档位参数与默认时长（700 / 900ms）、动画库/主题 `screenTap` 白名单、动作表 `dy=1` 默认参数、step 量化、`extends` 按事件合并、内置主题保持平滑与降级目标；`test/widgets/motion_screen_tap_test.dart` 校验全局屏幕点击默认在点击位置播放一次烟花并自动移除、拖动 / 长按不触发、主题可改为飘雪或关闭、减少动画不播放、点击覆盖新路由与弹层、特殊位置推荐源点击默认飘雪并消费该次点击不叠加全局烟花、粒子覆盖层不被顶部 ClipRect 裁切、特殊位置可配置烟花回弹 / 无动效；`test/widgets/motion_runtime_test.dart` 校验 `pixelRoute` 读取进出配方与时长、减少动画归零、`PixelMotionExit` 退场与立即完成、
  `MotionReplay` 重播、动作表读取 `sheetOpen` / `sheetClose` 配方、全部效果渲染、撕开 / 粉碎方向、轻提示进入与自动消失、进度条按 `progressUpdate` 配方过渡与减少动画跳转、按钮按压 `buttonPress` 配方、勾选 `selectionToggle` 回弹、环境背景雨滴 / 光点、倍速换算；
  `test/widgets/motion_preview_test.dart` 校验预览页「当前主题 / 动画库」两个选项、顶部固定只有列表滚动、示例卡片上下留白一致、慢速复选框下方留出滚动间距、删除提示文案、事件行无左图标且箭头随展开切换、档位在效果上方且三档同行、效果一行两个、主题覆盖标记、动画库按事件白名单展开效果与档位试播、进度条不能选撕开、屏幕点击事件只展示烟花 / 飘雪及粒子参数与默认时长、
  减少动画降级；`test/widgets/bookmarks_motion_test.dart` 校验书签加入 `itemAdded` 入场、删除 `itemRemoved` 退场与回收站永久删除退场、拖拽落下 `reorderSettle` 包装

- 全局自定义动画：`test/media/motion_preset_controller_test.dart` 校验复制当前主题全部事件、白名单编辑、草稿不落盘与保存、复制已有预设、重命名 / 删除 / 重启恢复、一预设一文件与 v1 迁移、两个通用内置预设不可编辑与持久化、名称唯一性与旧同名迁移（含「主题默认」保留名）、缺省事件回落与损坏文件回退，
  以及按主题分别绑定 / 切换主题恢复 / 选回「主题默认」解除绑定、v2 `selected` 升级绑定当前生效主题、删除预设与主题清理绑定、导入 / 覆盖主题回到「主题默认」；`test/widgets/motion_preset_page_test.dart` 校验「主题默认」只读、自定义按钮 / `+` / 「更多」入口的「新建动画预设」弹窗、
  创建草稿与保存 / 取消、新建 / 编辑草稿取消与退出页面保存确认（继续编辑 / 不保存 / 保存、未修改直接取消）、编辑态事件修改与重命名、编辑中切换与放弃确认、通用内置预设只读与编辑时禁用、删除、超过两行的「更多」胶囊、重名拦截、全局配方覆盖、关闭动画优先级与背景兜底

- 特殊位置动画与拼装：`test/media/motion_clip_test.dart` 校验内置卡片打开两套 / 解析中卡片四套循环成品（呼吸含边框流光）/ 侧边栏两套 / 按钮按下三套 / 推荐源点击五套（飘雪 / 烟花 / 飘雪回弹 / 烟花回弹 / 无动效）、解析中卡片无卡片动作且仅接受循环效果、拒绝旧 `resultCard`、成品 JSON 往返（含 `cardLayers`）与旧 `enter` 兼容、白名单 / 参数
  / 强度（含 `tapFeedback` 作用域与 `none`）、主题包 `motionClips` / `motionAssignments` / `motionBindings`、预设持久化与复制继承、旧预设兼容；`test/widgets/motion_clip_page_test.dart` 校验统一「应用位置」只读与贴按钮选择浮层（连续选项不关闭、顶部预览即时更新、点外部关闭）、默认卡片 /
  单卡覆盖 / 侧边栏 / 解析中卡片 / 推荐源点击 / 按钮选择持久化、解析中卡片四套内置循环动画选择与保存、推荐源点击可选内置烟花 / 飘雪 / 回弹组合与无动效并保存、从推荐源点击新建拼装叠加飘雪与回弹、从解析中卡片新建拼装并组合循环效果、编辑页顶部预览随草稿更新并可重播、新建拼装复制当前动画调整卡片动作与页面效果、效果组合至少保留一个且只选一个时不能取消、旧卡片成品补齐按压、从白名单拼装按钮动画并绑定、重名校验与删除回落；
  `test/widgets/motion_clip_runtime_test.dart` 校验卡片 / 侧边栏 / 解析中卡片 / 推荐源点击 / 按钮解析、单卡覆盖、解析中卡片默认呼吸（含边框流光）与切换流光扫过、推荐源点击默认飘雪且不随 `screenTap` 事件变化并可指定烟花 / 无动效、旧 `parseResult` 选择安全回落、主题覆盖、`MotionPress` 锚点与 `any.button` 回落、卡片按下 +
  目标页进入与侧边栏整体播放；Golden 覆盖特殊位置动画页、拼装编辑页与错峰折叠侧边栏

## 书签、JSON 与系统返回

- 书签：HTML 嵌套导入、同名合并、重复跳过、批量多文件汇总新增 / 跨文件去重 / 读取或识别失败文件、导出往返、搜索、移动守卫、回收站恢复 / 过期、显式顺序与自然排序、JSON 往返；`test/widgets/bookmarks_import_test.dart` 校验多选导入结果弹窗与失败文件名、多文件全部失败弹导入失败、取消不弹结果、超限提示、
  单文件保留页内提示，以及 `AppShell` 消费分享 HTML 后切到书签页（冷启动、回到前台再次分享、无法识别时导入失败弹窗）；`test/widgets/bookmarks_menu_test.dart` 校验顶部「更多」、导入来源选择与单条书签「更多操作」都以锚定菜单贴着对应按钮弹出（底部条目自动向上翻转）、点外部关闭，并且回收站 /
  重命名动作正常执行；`test/widgets/app_system_back_test.dart` 校验系统返回在书签页按浮层 / 搜索 / 批量管理 / 上级目录的优先级回退，四个底部标签根页面第一次在屏幕中间提示「再返回一次回到桌面」、第二次回到桌面，以及触碰屏幕立即收起提示并取消本次确认、超时重置、切换标签重置、抽屉先关闭

- JSON：格式化 / 压缩 / 键排序 / 行列号 / 未闭合 / 非法转义 / Unicode / 数字校验

- 账号：登录、书签 push / pull、冲突方向、Cookie 上传 / 拉取 / 清理、退出不删本机数据；Web Cookie 会话测试覆盖登录不落盘 Token、重启从 `restoreSession` 恢复、登录态与 Cookie 同步能力分离

## Web 能力与降级

- Web 能力与降级：`test/capabilities/parse/direct_plan_test.dart` 覆盖 `/api/direct` 结果映射（视频 / 图文 / 实况、`fetchUrl` / `url` / 原因 / 提示 / 封面字段）、请求参数、错误体 / 非法响应 / 网络错误 / 超时 / 取消；
  `test/widgets/media_page_test.dart` 覆盖浏览器模式隐藏下载任务入口并直接保存或打开资源；`test/widgets/media_result_card_test.dart` 覆盖「将打开链接」提示与保存中禁用；`test/widgets/media_settings_copy_test.dart`
  覆盖不支持安全存储时隐藏 Cookie / 第三方录入；`settings_page_test.dart` 覆盖 Web 隐藏后台并发与下载目录设置；`test/capabilities/pwa_shell_test.dart` 锁定 `web/sw.js` 首次安装预缓存 `main.dart.js` / CanvasKit / 字体等离线关键资源，
  以及自定义 `flutter_bootstrap.js` 不注册 Flutter 默认 SW。另用 Playwright MCP headless Chromium + 本地 stub 服务做过运行时冒烟：首次打开后离线重载可启动应用壳、OPFS 持久化、禁用 OPFS 后 IndexedDB 回退、禁用 OPFS + IndexedDB 后内存回退、
  同源 `/api/direct`（登录 Cookie）、1 KB Blob 保存、70 MB 新标签打开、HttpOnly `chengyu_sid` 登录与重载恢复；Android Chrome / iOS Safari 真机与真实平台链接仍待上线前实测

## 原生通道、测试基础设施与自检

- Android 原生纯逻辑：`android/app/src/test/kotlin/.../storage/PathPolicyTest.kt` 覆盖相对目录规范化与 `..` 拒绝、`.tbx-` 公共任务目录判定、允许路径策略、SAF authority + tree documentId 解析（不依赖 Android `Uri`）、MIME 映射；
  `android/app/src/test/kotlin/.../media3/Media3TuningTest.kt` 覆盖解码器偏好解析、滤镜范围夹紧与身份判定（含 hue / gamma / sharpen）、视频显示 / 滤镜输出尺寸与旋转换算以及均衡器频段映射 / 增益换算；`media3/ChapterParserTest.kt` 覆盖 MP4 `chpl` + `mvhd` 与 MKV `Chapters` 固定样本及损坏输入；`MainActivity` 只做生命周期、画中画回调与通道转发，通道与策略拆在 `channels/`、`media3/`、`storage/`

- 单测只用固定 HTML / JSON 样本

- 设置页「运行解析自检」在设备上跑三段：Dart 解析器 / 命名 / md5，固定样本解析链路（`ParseTransport` 注入，不访问外网），以及 ffmpeg 原生执行（`-version`）

- 真实链接验证手工做，不进常规测试

- `PixelButton` 单测覆盖禁用态（无回调时变暗）
