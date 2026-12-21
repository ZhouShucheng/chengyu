# Flutter 执行计划

> 状态：Phase 0 / 2 / 3 已完成（Android 优先），Phase 4 基本完成。Phase 2 已落地通知 + 前台服务、任务持久化、解析设置、B 站 DASH 配置入口；Phase 3 已落地书签树 / 回收站 / HTML 导入导出（文件多选与 Android HTML 分享导入）/ 搜索 / 拖拽排序 / 批量操作、JSON 工具；Phase 4 已落地浅色 / 深色 / 像素深 / 浅 4 套内置主题（浅色、深色仿 DeepSeek，分别为默认日间 / 夜间主题）、UI 设计系统（组件 + 令牌 + 插槽，规则见 `theme-rules.md`；文字五级层级见 `typography.md`）、主题四层能力（系统层 / 资源层 / 动效层 / 细粒度层：Material 明暗与系统栏、字体 / 背景 / 预览 / 图标（位图与 SVG）、motion、backgroundMotion、metrics / radii / icons / extends）、主题色预设（只读「主题默认」主题内置配色 + 三套强调色与字体色组合内置预设（暖霞 / 青岚 / 暮紫）+ 自定义全局预设、旧版本地覆盖自动迁移、按主题绑定、草稿编辑实时预览、HSV 取色、自动派生与对比度保护、导出保持作者原色）、可插拔 UI 动画配方（`motionEffects`：26 个事件全部接入、事件驱动类型与效果白名单、效果库含撕开 / 粉碎 / 溶解 / 抖动 / 进度填充 / 小人跑 / 分段填充 / 按压 / 压扁 / 下沉 / 抬起 / 倾斜 / 上浮 / 星点 / 雨滴 / 光点 / 回弹、档位与白名单参数、步进帧数、动画开关（跟随系统 / 开启 / 关闭）、两个通用内置预设（轻简 / 灵动）、首个虚拟预设「主题默认」、一预设一文件的自定义预设与五套主题内置动画、特殊位置动画库（统一「应用位置」列表：默认卡片打开 / 单卡覆盖 / 三横线侧边栏 / 解析中卡片 / 按钮按下，卡片打开包含卡片按下动作与页面进入、解析中卡片内置呼吸（整卡明暗 + 边框流光）/ 边框流光 / 流光扫过 / 扫描线循环成品，各两套以上内置拼装、新建拼装复制调参与白名单效果拼装、主题 / 预设持久化），见 `motion.md`）、解析页解析中轮廓卡持续循环动画、Dart 解析器（五平台移植，无本地 JS 运行时）、下载并发与下载目录设置、只下载其中一段（视频 / 音频片段：Dart 本机 Range 代理按需读取 + ffmpeg 无损复制；不支持 Range 回退完整下载后裁剪；Web 隐藏入口）、`.tooltheme` 导入 / 导出 / 删除、账号与书签 / Cookie 同步 / 删除账号与级联清理、设置页全量、公共沉浸式视频播放器（浮层自动隐藏 / 手势 / 倍速 / 画面比例 / 方向自适应 / 锁屏 / 队列 / 自动下一项 / 本地续播）与独立本地视频库（Android 系统媒体库 / 2 列网格搜索排序 / 只读文件信息 / 权限态）、公共音乐播放器（应用内全局会话 / 经典唱机与仿汽水竖滑两种听歌模式，侧边栏与播放页顶栏双向切换并持久化 / 竖屏全屏播放页跟随主题浅色与夜间 / 全局圆角迷你播放条 / 队列 / 循环随机 / 倍速 / 续播 / 最近播放 / 会话恢复 / 音频焦点与视频联动暂停）与仿 MusicFree 的音乐首页（合并搜索 / 最近播放 / 本地音乐 MediaStore 全量音频与 SAF 指定文件夹扫描 / 下载管理 / 已下载音乐 / 占位磁贴），以及底部 5 tab（首页 / 书签 / 音乐 / 工具 / 设置）与侧边栏「听歌模式」（经典模式 / 仿汽水音乐）；仿汽水音乐支持仅在「音乐」tab 与全屏仿汽水播放页局部封面氛围色（面积平均低饱和深底 + 浅色文字，日 / 夜间播放页统一；其它页面跟随主题）、按封面明暗分布决定渐变方向且幅度收窄、整屏无分割线与透明悬浮 tab 栏、播放器整页背景与 tab 内每首歌的播放时间进度条随滑动整屏切换（全屏路由保持固定底部进度条与播放键）、底部音乐 tab 覆盖播放 / 暂停键、更多面板圆形操作 + 播放列表 + 播放速度 / 曲目信息独立弹窗（点按收起更多后从底部弹出；倍速 0.5x–2.0x / 0.1x 步进滑杆与「应用到全部音乐」，取消勾选仅当前曲临时生效；面板盖住底部 tab 栏），经典更多仍为折叠播放速度 / 曲目信息；推荐源默认本地（本地音乐库 + 已下载音频合并去重，按收藏 / 歌单 / 播放次数 / 完播 / 跳过 / 最近播放 / 新歌探索加权随机推荐，本地收藏 / 歌单 / 播放统计存 `music-taste.json`，喜欢 / 收藏、加歌单、少推荐真实生效，首页收藏与本地歌单可查看播放；顶部居中「推荐源」文字按钮 + 下方当前来源，点击面板切换并持久化，启动后进入仿汽水音乐 tab 始终按保存来源重新生成 9 首推荐流，旧会话快照 / 旧全量队列丢弃清空，推荐流不保存恢复上次 app 队列状态）；仿汽水推荐流（本地 / 汽水 / 自定义共用）采用滑动窗口队列：首次 9 首，向上滑移走当前曲并在倒数第三首（剩 3 首）补 6 首回 9 首，向下滑把历史曲目加回第一位且数量无上限，播放列表只显示当前及后续（推荐流无序号，每行上行歌名、下行「作者 · 专辑」），本地曲库耗尽后重新加权随机循环；可选内置 Dart 汽水公开推荐（公开热歌榜 + 推荐歌单，免费歌曲完整流、会员歌曲仅试听片段并标记，无需服务器 / Token / Cookie，不移植签名器 / VIP 整曲 / 解密；音源按 `capabilities/music_feed/sources/<platform>/` 分目录并登记注册表，后续 QQ / 网易云按此扩展）或自定义授权音源（HTTPS 地址 + Token 仅本机保险库、测试连接 / 清除）；仿汽水 tab 自动加载 / 重复选择当前在线源换一批 / 上下滑切歌 / 倒数第三补 6 首 / 失败点按重试，播放时解析 / 刷新地址，在线推荐流只有顺序播放 / 单曲循环两态且不写本地历史，自定义源未配置完整时保留本地空态（契约见 `music-recommendation.md`）。Phase 7 Web 核心能力已实现（同源 `/api/direct`、浏览器虚拟文件、BrowserDownloader、同源 Cookie 账号同步、自定义 PWA Service Worker / 部署工作流）。剩余：真机回归、iOS Phase 6、Web 真机（Android Chrome / iOS Safari）实测；解析后端保留在同仓 `apps/services/media-resolver`，按目录、构建与部署隔离。
> 相关：`architecture.md`（怎么搭）、`capabilities.md`（三端差异）、`theming.md`（主题降级）、`decisions.md`（为什么这么选）。

## 1. 目标

- 用一套 Flutter 代码交付 Android、iOS、Web，Android 为主战场
- 解析能力：Flutter 内用 Dart 维护五平台解析器（抖音 / 快手 / B 站 / 百度 / 微博，`lib/capabilities/parse/src/`），语义与 `media-resolver` 的 TypeScript 适配器对齐，固定样本测试两边保持一致
- 保留现有产品能力：解析、完整下载、合流、抽音频、封面、历史、书签、JSON、主题包、账号与同步
- 体积可观察：不设 APK 硬上限，CI 每次报告；单次明显变胖要说明原因

## 2. 非目标

- 不重写服务端的 Node / TypeScript 适配器；Flutter 客户端维护同语义 Dart 移植，平台改版时两侧同步
- 不改造 Node 服务的部署形态；接口只做向后兼容的小增补（例如可选的 `coverFileName`）
- 不做桌面端（只保留能力层结构）
- 不为了重写而冻结用户明确要求的新功能；新功能只落在 `apps/flutter`，旧 Vue Web 已移除，不再维护第二套页面
- 不追求「三端能力完全一致」：Web 天然没有后台下载与本地合流

## 3. 不可协商的约束

| 约束             | 落地方式                                             |
| ---------------- | ---------------------------------------------------- |
| 不用 WebView     | 解析走 Dart 解析器；Web 因 CORS 走同源 `/api/direct` |
| 依赖按体积决策   | ≤2 MB 直接用；>2 MB 先确认；体积以 CI 实测为准       |
| 平台差异隔离     | 只在 `lib/capabilities/`，`features` 禁止平台判断    |
| 不引用旧工程代码 | 独立目录、零 import；旧 Android 客户端已移除         |
| 媒体不中转       | 只消费 CDN 直链                                      |

## 4. 阶段

### Phase 0 · 可行性验证（3–5 天）· 决策点

| 任务         | 内容                                                                   | 通过标准                                                                  |
| ------------ | ---------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| 0.1          | 安装 Flutter（固定版本），`flutter create --platforms=android,ios,web` | `flutter doctor` 无阻塞项；`flutter run -d web-server` 能在手机浏览器打开 |
| 0.2 Spike A  | Dart 解析器跑五平台固定样本                                            | 输出与 Node 侧固定样本逐字段一致                                          |
| 0.3 Spike A2 | `ParseHost` + `ParseTransport` 本地固定样本与真实请求                  | 拿到真实响应；错误码与取消 / 超时正确                                     |
| 0.4 Spike B  | MethodChannel 调 `jniLibs` 里的 ffmpeg 合流一个样本                    | 产物可播放，时长与轨道正确                                                |
| 0.5 Spike C  | Dart 复刻「设置页 + 工具页」                                           | 字体、间距、描边、抖动纹理达到可接受水平                                  |
| 0.6          | 把结论写进 `docs/compatibility.md`                                     | 记录 shim 清单、坑、版本号                                                |

**Gate**：0.2 / 0.3 / 0.4 / 0.5 任一不过就停下来找用户，**不许换回 WebView 或引入本地 JS 引擎**。解析器保持纯 Dart + 注入宿主，后续如需把解析放后台 isolate 只换执行位置。

### Phase 1 · 骨架与设计系统（部分完成，主题扩到后续阶段）

- 目录骨架、路由、四 tab Shell（`IndexedStack` 保活）已完成
- `ThemeTokens`（colors / type / metrics / patterns / motion）已完成；Phase 4 内置浅色、深色（仿 DeepSeek）、像素（深）、像素（浅）四套主题
- 通用组件：按钮、输入框、面板、复选框、分段控件、背景纹理已落地；弹窗 / Toast / 空状态 / 加载态按页面需要补
- `lib/capabilities/` 接口与 Android 实现已落地（download / merge / files / parse / playback / probe）；Web 实现已落地（web AppFiles / DirectApiParseEngine / BrowserDownloader / CookieSyncApi 与降级 stub，playback 不支持），iOS 实现按 Phase 6 补
- 存储层：JSON 文件读写、目录规划、原子写已完成；本地 SQLite 能力 `LocalDatabase`（`sqflite`）已接入解析 / 下载历史
- 主题包模型与 `.tooltheme` 导入 / 导出已在 Phase 4 完成

**退出标准（调整后）**：四个页面可切换；像素主题 golden 通过；`flutter build web` 在 CI 绿。主题改由 Phase 4 验收（最终保留像素深 / 浅两套）。

### Phase 2 · 解析与下载（2–3 周）· 价值核心

- Dart 版解析客户端：`MediaPlan` 反序列化、错误码映射、超时与取消
- 解析宿主：`ParseHost` / `ParseTransport` 注入网络、状态与凭据；平台解析器（现覆盖抖音 / 快手 / B 站 / 百度 / 微博）迁为纯 Dart，固定样本与服务端对齐
- ~~任务状态机（含暂停 / 恢复）~~、并发 1 的分块下载、`.part` 清理、内容类型校验
- `MediaMerger` 接口 + ffmpeg 实现（合流 / 抽轨；封面与分辨率用 `MediaMetadataRetriever`）。ffmpeg 保留默认组件，不再逐个裁剪 API
- 解析结果选择面板：展示平台返回的全部视频画质与音频格式（视频画质 / 音频格式两个单选弹窗只控制视频 / 音频下载项的类型，不控制是否下载），下方保留视频与音频独立下载项复选框，只有勾选才会下载；默认按设置档位勾选视频、音频下载项默认不勾选，勾选视频时自动保证视频带音轨；图片分组全选 + 单图勾选（顶部无全选按钮）；超过 2 个下载项放进下载目录里的同名文件夹
- Android 原生层：保存到 Downloads、前台服务、通知进度与完成通知已完成；通道按 `channels/` 拆分，`PathPolicy` 有 JVM 单测，Dart 通道契约测试已接 CI
- 历史记录：解析 / 下载历史已迁到本地 SQLite（`chengyu.db`，首次建库导入旧 JSON，按 50 条分页 +「加载更多」；`media_history` v3 保存可回放位置与作品头部快照，已完成记录按类型进入公共视频播放器 / 公共音乐播放器 / 图片查看器，旧记录与 Web 不提供），进行中 / 暂停任务继续用 `tasks.json` 持久化

**Phase 2 已落地**：

1. 下载通知 + Android 前台服务（`DownloadService`，完成通知可点开系统「下载」）
2. 进行中 / 已暂停任务落盘到 `<support>/tasks.json`，重启后转暂停、可继续；启动时清理孤立任务目录；分块下载保留 `.tmp`，暂停后从断点继续
   2.1 下载并发可调（默认 2，范围 1–4），ffmpeg 步骤串行
3. 解析设置：默认画质（仅决定默认选中，卡片改选优先；全部档位高于上限时选最低可用档）、文件名模板、平台 Cookie（Keystore）、第三方兜底；设置页与解析页共享
4. 全部画质 / 音频格式选择与视频 / 音频独立下载项勾选（DASH 按所选音轨合流，音频下载项勾选时另存音频）、同名文件夹、封面命名、抽轨、合流、只下载其中一段（结果卡剪刀 + 时间范围弹窗；视频 / 音频片段按需 Range 读取并 `-c copy` 无损裁剪，失败回退完整下载后裁剪；片段名后缀 / 任务持久化 / 任务卡范围；Web 隐藏入口）、下载历史点击回放（已完成且有保存位置的任务可看图片 / 视频 / 音频，平台播放插件 + 自绘界面）、任务卡与解析结果共用头部，已完成卡用纯文本显示实际文件统计，类型按钮只打开对应类型内容（查看器无跨类型选项，同类型多条可切换）、公共沉浸式视频播放器（浮层自动隐藏 / 手势 / 倍速 / 画面比例 / 方向自适应 / 锁屏 / 队列 / 自动下一项 / 续播）、独立本地视频库（Android 系统媒体库 / 2 列网格搜索排序 / 只读文件信息 / 权限态）、公共音乐播放器（全局会话 / 经典唱机与仿汽水竖滑两种听歌模式并跟随主题浅色与夜间 / 圆角迷你播放条 / 队列 / 循环随机 / 倍速 / 续播 / 会话恢复 / 音频焦点与视频联动暂停）与仿 MusicFree 的音乐首页（最近播放 / 合并搜索 / 本地音乐扫描 / 已下载音乐 / 占位磁贴）、底部 5 tab 与侧边栏听歌模式、单元测试与 golden
5. 固定签名 APK，可覆盖安装

**Phase 2 剩余**：五个平台真实链接的真机回归（含配置 `SESSDATA` 的 B 站 DASH、百度视频 / 图文、微博视频 / 图文）。

**退出标准（Android）**：Android 上视频 / 图文 / 实况都能完整下载；音频抽轨可用；杀进程后任务可恢复、临时文件能清理；后台下载有通知；`MediaMerger` 的 iOS 实现留空且接口稳定。

### Phase 3 · 书签 / JSON / 工具（已完成）

- 书签树 / 回收站 / JSON 纯函数移植到 Dart（`lib/core/bookmarks`、`lib/core/json`）
- 文件夹导航、新建 / 重命名 / 移动 / 删除、搜索、三种排序与每种排序的显式顺序、拖拽排序
- 批量选择 / 移动 / 删除、回收站恢复 / 永久删除 / 清空 / 到期清理
- 浏览器 Netscape HTML 导入（单个 / 多选文件、粘贴、Android 分享 HTML 到成屿）、同名文件夹合并、重复书签跳过；导出 HTML 到系统「下载」
- JSON 校验 / 格式化 / 压缩 / 键排序 / 文件导入 / 剪贴板 / 本机草稿
- 云同步客户端由 Phase 4 的 `AccountStore` 接入

**退出标准**：核心逻辑有固定样本单测；书签页与 JSON 页可独立使用。

### Phase 4 · 设置 / 主题包 / 账号（基本完成）

- 设置页全量：账号入口（账号名 / 绑定邮箱 / 绑定电话逐项修改、修改密码 / 切换登录 / 退出 / 删除账号）、UI 动画（动画开关：跟随系统 / 开启 / 关闭；自定义动画预设：新建 / 编辑 / 重命名 / 删除；动画预览 / 事件配方试播）、外观与主题列表、首页编辑（显示图标 / 下拉编辑 / 长按编辑，多选至少一项，默认仅显示图标）、下载并发与下载目录（平台中立的 `DownloadStorage`，展示路径与文件夹选择器由能力层决定）、解析子页（画质 / 文件名模板 / 平台 Cookie / 第三方兜底）、同步与备份子页（书签 / 平台 Cookie）、诊断自检；设置页小节图标强调色跟随当前触控行
- 4 套内置主题：浅色 / 深色 / 像素（深）/ 像素（浅）；浅色、深色分别是默认日间 / 夜间主题；右下角快捷按钮循环切换
- 系统层：Material `ColorScheme` 明暗、状态栏 / 导航栏、键盘明暗、通知颜色跟随主题；新增 UI 的主题化强制规则在 `docs/theme-rules.md`
- 资源层：主题包可带字体 / 页面背景 / 预览图 / 图标（位图或安全 SVG）；图标通过 `ThemeIcons` 全量 token 化
- 动效层：`motion` 控制页面 / 对话框 / 提示节奏，`backgroundMotion` 控制背景星点闪烁与漂移
- 文字层级：`AppType` 固定五级（display / heading / label / body / caption）+ button / micro 变体；设置项用 L3、正文 / 值 / 列表标题用 L4、注释用 L5，规则见 `typography.md`
- 主题色：每个主题独立的强调色 / 字体色覆盖（默认关闭、HSV 取色 + 预设、整体色派生 label / muted / disabled 并带对比度保护；页面标题 / 区块标题 / 控件标题 / 正文 / 注释 / 图标 / micro 七级可分别覆盖；取色器贴按钮弹出并实时预览；强调色位置用组件变体表达，任务卡按状态描边、分段选中项带强调描边、主面板标题图标可强调；导出保持作者原色），状态只存本机
- 动效层：`AppMotion` 可被 `theme.json` 的 `motion` 覆盖；页面路由 / 对话框 / 动作表 / 按钮 / 进度条 / toast 统一读 token
- 细粒度层：`metrics` / `radii` / `icons` 覆盖、`extends` 局部继承、额外颜色角色、对比度提示
- `.tooltheme` 导入（文件或 JSON）/ 覆盖 / 导出为 zip / 删除；只接受 token 与受控资源，不执行任意样式
- 首页导航改版：底部为 首页 / 书签 / 音乐 / 工具 / 设置（不支持本地播放时隐藏音乐）；首页顶部为三横线菜单 + 模块标题栏（笔记 / 首页 / 解析 / 本地视频 / 记账，点击与左右滑动切页；音乐由底部 tab 承载，首页磁贴跳转音乐 tab），解析页嵌入首页模块，笔记 / 记账为占位页；首页磁贴支持 4×4 单位网格的 1×1–4×4 尺寸 / 主题可用形状 / 拖拽排序 / 重置，布局与编辑入口存 `home-layout.json`；设置页「首页编辑」多选显示图标 / 下拉编辑 / 长按编辑（默认仅显示图标、至少一项）；侧边栏内置「听歌模式」（经典 / 仿汽水）并保留 header / body / footer 插槽
- 账号：服务地址、登录 / 注册 / 退出；删除账号（当前密码确认，云端会话 / 同步数据级联清理，本机书签 / 设置 / 平台 Cookie 保留）；书签整份 `rev` 同步与冲突方向选择；平台 Cookie 上传 / 拉取 / 删除云端副本
- 凭据与账号 Token 进 Android Keystore；普通设置与 rev 写应用私有文件

**仍未做**：真机回归。下载存储契约已中立化并有假 iOS 测试（`test/support/fake_ios_files.dart`），真实 iOS App Documents 实现留待 Phase 6；原生通道协议见 `capabilities.md` 第 7 节。

**退出标准（已满足代码层）**：导入 → 覆盖 → 导出 → 删除往返通过；设置与账号流程有固定样本单测。

### Phase 5 · 数据迁移 + Android 验收（1 周）· 发布点

- 迁移输入：历史旧 Web 导出的书签 / JSON / 设置文件（只读兼容，不依赖旧运行时代码）
- parity 清单逐项打勾（见第 8 节）
- 重出 golden 基线
- CI 出 `--split-per-abi` APK，固定 `android/app/debug.keystore` 签名以支持覆盖安装，并复制到 `/storage/emulated/0/Download/OpenCode/`

**退出标准**：覆盖安装成功、可迁移的数据不丢、视觉与设计系统一致、体积达标；旧 Vue Web 已移除。

### Phase 6 · iOS（2–3 周，需 macOS runner）

- 复用同一份 Dart 解析器与 `ParseHost` / `ParseTransport`，不需要 JS 运行时或桥
- `MediaMerger` 的 AVFoundation 实现（合流 / 抽轨 / 片段裁剪 `trim` / 封面）；分段下载的 Dart 代理、模型、任务编排与弹窗直接复用 Android 实现
- 后台下载（URLSession）、通知、Keychain
- TestFlight 内测

### Phase 7 · Web（核心已实现，待真机验收与收口）

**已落地**：

- 以 Android Flutter 页面、交互与主题为唯一基准构建 Flutter Web；平台差异全部收在 `lib/capabilities/` 条件导出实现
- 解析：`DirectApiParseEngine` 调同源 `/api/direct`，`direct_plan.dart` 映射为 `MediaPlan`，带同源 Cookie；不加载本地 Dart 解析器、不使用 WebView / 本地 JS 引擎
- 持久化：`WebAppFiles` 把 `/app/...` 映射到 OPFS → IndexedDB → 会话内存，承载设置、书签 / 回收站、JSON 草稿、主题包与资源、任务与 JSON 历史
- 下载：`BrowserDownloader` 直接保存（可跨域 `fetchUrl` 且 ≤64 MB 用 Blob + `<a download>`；大文件 / 只有 `url` 新标签 `noreferrer` 打开；抖音 play 地址走同源 `/api/edge-redirect`；多图可打包 ZIP）；Web 隐藏后台任务入口，结果卡标注「将打开链接」与不可保存原因，保存时禁用按钮；分段下载在 Web 隐藏剪刀（不引入 ffmpeg.wasm）；设置页隐藏并发与下载目录并说明直接保存；没有合流 / 抽轨 / 通知 / 断点续传
- 账号：`CookieSyncApi` 使用同源 HttpOnly Cookie，`AccountStore` 支持 Cookie 会话恢复不落盘 Token，登录框在 Cookie 平台隐藏服务地址；平台 Cookie / 第三方录入隐藏，Cookie 同步仅保留 App
- PWA：自定义 `web/sw.js`（首次安装即预缓存入口、`main.dart.js`、本地 CanvasKit 与字体等离线关键资源；入口网络优先、静态 SWR、旧缓存清理）+ `web/flutter_bootstrap.js`（不注册 Flutter 已废弃的默认 SW，沿用旧 `/sw.js` 路径）+ `web/index.html` / `manifest.json` / `_headers` / `_worker.js`；构建用 `--no-web-resources-cdn` 本地携带 CanvasKit
- 部署：`.github/workflows/deploy-web.yml` 构建 Flutter Web 并首次自动创建 Cloudflare Pages 项目 `chengyu` 后部署；CI 构建使用本地 CanvasKit 并报告体积

**本地浏览器冒烟（已通过）**：

- Playwright MCP headless Chromium + 本地 stub 服务验证：首次打开后断网重载可离线启动应用壳（修复 `sw.js` 首次安装未预缓存 `main.dart.js` / CanvasKit / 字体的问题）、OPFS 持久化、禁用 OPFS 后 IndexedDB 回退、禁用 OPFS + IndexedDB 后内存回退
- 同源 `/api/direct` 解析（验证同源登录 Cookie）、1 KB 资源 Blob 保存、70 MB 资源新标签打开、HttpOnly `chengyu_sid` 登录后重载经 `/api/auth/me` 恢复
- 新增 `test/capabilities/pwa_shell_test.dart` 锁定首次安装预缓存关键资源与自定义 bootstrap 不注册 Flutter 默认 SW

**待完成**：

- 在 Android Chrome、iOS Safari 与桌面设备实测安装 PWA、离线打开、真实平台 `/api/direct` 解析、下载 / 打开链接、账号同步与持久化
- 保持单仓结构：`media-resolver` 保留在 `apps/services/media-resolver`，与 Flutter 客户端按目录、构建与部署隔离（不拆独立仓库，见 ADR-0055）
- 若后续历史数据需要 SQL 分页性能，再单独决策接入 `sqflite_common_ffi_web`

**退出标准**：PWA 可安装、离线可打开应用壳、直链可复制 / 保存；浏览器实测通过；Flutter 引擎使首屏 gzip 高于此前 2 MB 观察线，需在 CI 体积报告中持续观察并说明原因。

## 5. 里程碑

| 里程碑    | 时间点       | 判定              |
| --------- | ------------ | ----------------- |
| M0 立项   | Phase 0 结束 | 4 个 Spike 全过   |
| M1 可看   | Phase 1 结束 | 主题切换 + 四页面 |
| M2 可用   | Phase 2 结束 | 五个平台能下能合  |
| M3 可迁移 | Phase 4 结束 | 数据与主题可搬    |
| M4 可发布 | Phase 5 结束 | 覆盖安装验收      |
| M5 双端   | Phase 6 结束 | iOS 内测          |
| M6 三端   | Phase 7 结束 | Web 上线          |

## 6. 变更控制

- **客户端边界**：`apps/flutter` 是唯一客户端；旧 Vue Web 已移除，不恢复第二套前端
- **单点决策**：Phase 0 未过不进入 Phase 1；Phase 5 未过不发布
- **依赖变更**：≤2 MB 直接用并在提交说明写用途；>2 MB 先确认；同步更新 `docs/decisions.md`
- **计划变更**：只改本文件，并在 `decisions.md` 追加一条 ADR

## 7. 风险

| 风险                            | 影响            | 对策                                        |
| ------------------------------- | --------------- | ------------------------------------------- |
| TS 服务端与 Dart 客户端解析漂移 | 解析结果不一致  | 共用固定样本 / 错误码测试；平台改版两侧同步 |
| Dart 移植遗漏平台特例           | 个别作品失败    | 五平台固定样本 + 真机回归清单               |
| 手机跑 Gradle                   | 构建不可用      | APK 全部交 CI                               |
| APK 包体积约 17 MB              | 体验退化        | split-per-abi、图标 tree-shaking、字体子集  |
| 旧主题包无法完整迁移            | 主题效果缩水    | 只接受色板；导入时给明确提示                |
| iOS 不能带 ffmpeg               | 与 Android 分叉 | `MediaMerger` 从 Phase 2 就是接口           |

## 8. Parity 验收清单（Phase 5 目标，当前未全部完成）

- 解析：3 平台 × 视频 / 图文 / 实况（含 Cookie 增强路径与匿名降级）
- 下载：单流 + 分块、断点清理、并发 1、流式写盘不整包进内存
- 媒体：合流、抽音频（含抽轨降级）、封面三级候选、实况音频、实测分辨率命名
- 数据：书签树 / 回收站 / 排序记忆 / 导入导出 / 搜索 / 批量操作
- 工具：JSON 校验 / 格式化 / 压缩 / 草稿
- 主题：浅色 / 深色 / 像素深 / 浅 4 套内置、模式（跟随系统 / 日间 / 夜间）、导入→覆盖→导出→卸载、字体随包、重名序号、AI 提示词
- 系统：账号、书签同步、Cookie 同步、通知、保存到 Downloads

## 9. 每阶段收尾

```text
dart format --output=none --set-exit-if-changed .
flutter analyze
dart test
flutter test
flutter build web
```

改 UI 追加 golden 对比与真机验证。文档在本阶段收尾统一更新一次。
