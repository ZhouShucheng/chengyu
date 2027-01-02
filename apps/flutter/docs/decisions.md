# 决策记录（ADR）

记录关键取舍、背景与后果。这里只做索引；全文在 [`decisions/`](decisions/) 下按领域拆分：

- [`decisions/00-foundation.md`](decisions/00-foundation.md)：项目、依赖、解析方向、命名与文档
- [`decisions/10-ui-theme-motion.md`](decisions/10-ui-theme-motion.md)：主题、设计系统、首页、动画与交互
- [`decisions/20-media-download.md`](decisions/20-media-download.md)：解析历史、下载、分段、结果卡与历史回放
- [`decisions/30-music-player.md`](decisions/30-music-player.md)：音乐播放器、音乐首页、本地音乐、歌词、缓存与推荐流交互
- [`decisions/31-music-accounts.md`](decisions/31-music-accounts.md)：平台登录、音乐账号库与收藏 / 歌单同步
- [`decisions/32-music-sources.md`](decisions/32-music-sources.md)：音乐公开推荐源、发现页、自定义音源、歌单与榜单
- [`decisions/33-music-network-youtube.md`](decisions/33-music-network-youtube.md)：音乐网络、播放失败处理、YouTube 播放与签名服务
- [`decisions/40-video.md`](decisions/40-video.md)：公共视频播放器、视频 tab、推荐流与整剧播放器
- [`decisions/41-ass-effects-spike.md`](decisions/41-ass-effects-spike.md)：完整 ASS 特效 Spike 评估（libass 方案对比与延后结论）

**状态说明**：默认是现行决策；标为「已被 / 部分被取代」的条目只保留历史背景，具体规则以取代它的 ADR 和现行领域文档为准。新增 ADR 时沿用顺序编号，写到对应领域文件并在下表登记。

| 编号                                              | 决策                                                                                        | 状态                        |
| ------------------------------------------------- | ------------------------------------------------------------------------------------------- | --------------------------- |
| [ADR-0001](decisions/00-foundation.md)            | 独立 Flutter 工程，不引用旧实现                                                             | 现行                        |
| [ADR-0002](decisions/00-foundation.md)            | 解析用 flutter_js，不用 WebView                                                             | 已被 ADR-0028 取代          |
| [ADR-0003](decisions/00-foundation.md)            | 不做桌面端，但保留能力层结构                                                                | 现行                        |
| [ADR-0004](decisions/00-foundation.md)            | 依赖按体积决策，默认不手写平台代码                                                          | 现行                        |
| [ADR-0005](decisions/00-foundation.md)            | 侧载包固定使用仓库内调试 key 签名                                                           | 现行                        |
| [ADR-0006](decisions/00-foundation.md)            | 任务用 JSON 落盘 + 原生前台服务，不引通知插件                                               | 现行                        |
| [ADR-0028](decisions/00-foundation.md)            | 客户端解析器从 JS 迁移为 Dart                                                               | 现行                        |
| [ADR-0046](decisions/00-foundation.md)            | 书签多选与 HTML 分享导入                                                                    | 现行                        |
| [ADR-0047](decisions/00-foundation.md)            | 书签「更多」菜单改为锚定浮层                                                                | 现行                        |
| [ADR-0048](decisions/00-foundation.md)            | 书签目录返回与全局二次返回回桌面                                                            | 现行                        |
| [ADR-0049](decisions/00-foundation.md)            | 应用显示名改为「成屿」，默认下载目录改为拼音 `chengyu`                                      | 部分被 ADR-0054 取代        |
| [ADR-0050](decisions/00-foundation.md)            | 应用图标改为「小岛播放键」                                                                  | 现行                        |
| [ADR-0051](decisions/00-foundation.md)            | 清理旧内部命名并迁移到 `chengyu` 根目录                                                     | 部分被 ADR-0054 取代        |
| [ADR-0052](decisions/00-foundation.md)            | 用 Flutter Web 重写旧 Vue Web，客户端收敛为纯 Flutter                                       | 部分被 ADR-0054 / 0055 取代 |
| [ADR-0053](decisions/00-foundation.md)            | 迁移 Cloudflare Pages 到 chengyu 并移除旧 Vue Web                                           | 部分被 ADR-0054 / 0055 取代 |
| [ADR-0054](decisions/00-foundation.md)            | 全面改用「成屿」/ `chengyu` 命名并移除旧命名兼容                                            | 现行                        |
| [ADR-0055](decisions/00-foundation.md)            | 保留单仓，不拆分后端仓库                                                                    | 现行                        |
| [ADR-0147](decisions/00-foundation.md)            | 文档分层与超长文件拆分                                                                      | 现行                        |
| [ADR-0007](decisions/10-ui-theme-motion.md)       | 主题包只接受受控 token 与资源，不执行样式                                                   | 现行                        |
| [ADR-0008](decisions/10-ui-theme-motion.md)       | 账号 / 同步走条件导入的 `SyncApi`，Token 进保险库                                           | 现行                        |
| [ADR-0009](decisions/10-ui-theme-motion.md)       | 主题按「组件化 + 令牌化 + 插槽」落地                                                        | 现行                        |
| [ADR-0010](decisions/10-ui-theme-motion.md)       | 主题色是运行时用户覆盖，不写入主题包                                                        | 已被 ADR-0044 取代          |
| [ADR-0011](decisions/10-ui-theme-motion.md)       | 字体色采用受控派生，不开放独立文字角色                                                      | 已被 ADR-0044 取代          |
| [ADR-0012](decisions/10-ui-theme-motion.md)       | 文字收成五级结构角色                                                                        | 现行                        |
| [ADR-0013](decisions/10-ui-theme-motion.md)       | 字体色按级覆盖，图标色独立成 token                                                          | 已被 ADR-0044 取代          |
| [ADR-0014](decisions/10-ui-theme-motion.md)       | 取色器改为锚定浮层并实时预览                                                                | 现行                        |
| [ADR-0015](decisions/10-ui-theme-motion.md)       | 强调色位置用组件变体表达，不做位置表                                                        | 现行                        |
| [ADR-0016](decisions/10-ui-theme-motion.md)       | 强调色用于状态边与选中态                                                                    | 现行                        |
| [ADR-0017](decisions/10-ui-theme-motion.md)       | 设置页图标强调色跟随当前触控行                                                              | 现行                        |
| [ADR-0018](decisions/10-ui-theme-motion.md)       | UI 动画走可插拔配方，主题不能注入动画代码                                                   | 现行                        |
| [ADR-0019](decisions/10-ui-theme-motion.md)       | 动画第二批次：全事件接入与新效果库                                                          | 现行                        |
| [ADR-0020](decisions/10-ui-theme-motion.md)       | 统一动效目录、事件驱动类型与效果白名单                                                      | 现行                        |
| [ADR-0021](decisions/10-ui-theme-motion.md)       | 动画配方字段 preset 更名为 tier，预览页顶部固定                                             | 现行                        |
| [ADR-0022](decisions/10-ui-theme-motion.md)       | 淡入效果区分、白名单收紧与事件 / 效果扩展                                                   | 现行                        |
| [ADR-0023](decisions/10-ui-theme-motion.md)       | 像素主题改回平滑动画，预览页收紧布局                                                        | 现行                        |
| [ADR-0024](decisions/10-ui-theme-motion.md)       | 一个主题对应一个 .tooltheme 文件                                                            | 现行                        |
| [ADR-0025](decisions/10-ui-theme-motion.md)       | UI 动画设置改为三段动画开关                                                                 | 现行                        |
| [ADR-0026](decisions/10-ui-theme-motion.md)       | 全局自定义动画预设                                                                          | 现行                        |
| [ADR-0027](decisions/10-ui-theme-motion.md)       | 动画预设一预设一文件、通用内置预设与主题内置动画                                            | 现行                        |
| [ADR-0030](decisions/10-ui-theme-motion.md)       | 首页模块容器与可编辑磁贴                                                                    | 现行                        |
| [ADR-0031](decisions/10-ui-theme-motion.md)       | 首页卡片与三横线侧边栏动画                                                                  | 现行                        |
| [ADR-0032](decisions/10-ui-theme-motion.md)       | 整体动画成品与自定义拼装（历史概念，已并入统一动画模型）                                  | 已被 ADR-0169 取代          |
| [ADR-0033](decisions/10-ui-theme-motion.md)       | 统一「应用位置」与卡片打开整体动画（历史概念）                                            | 已被 ADR-0169 取代          |
| [ADR-0034](decisions/10-ui-theme-motion.md)       | 合并新建拼装、必选多选组合与就近选择浮层（历史概念）                                      | 已被 ADR-0169 取代          |
| [ADR-0035](decisions/10-ui-theme-motion.md)       | 「特殊位置动画」与「新建拼装」命名统一（历史概念）                                        | 已被 ADR-0169 取代          |
| [ADR-0036](decisions/10-ui-theme-motion.md)       | 动画预设按主题独立绑定                                                                      | 现行                        |
| [ADR-0037](decisions/10-ui-theme-motion.md)       | 可配置日间 / 夜间主题与删除确认                                                             | 现行                        |
| [ADR-0038](decisions/10-ui-theme-motion.md)       | 轻提示原子组件与就近锚点提示                                                                | 现行                        |
| [ADR-0039](decisions/10-ui-theme-motion.md)       | 移除默认页面底部大留白并按需避让悬浮快捷按钮                                                | 部分被 ADR-0040 取代        |
| [ADR-0040](decisions/10-ui-theme-motion.md)       | 快捷主题按钮改为真正悬浮并支持拖动                                                          | 现行                        |
| [ADR-0041](decisions/10-ui-theme-motion.md)       | 首页编辑入口与 4×4 单位磁贴网格                                                             | 现行                        |
| [ADR-0042](decisions/10-ui-theme-motion.md)       | 首页透明底编辑按钮与多选首页编辑入口                                                        | 现行                        |
| [ADR-0043](decisions/10-ui-theme-motion.md)       | 解析页提示上移、轮廓卡与「解析中卡片」持续循环动画                                          | 现行                        |
| [ADR-0044](decisions/10-ui-theme-motion.md)       | 动画预设改名「主题默认」与主题色预设                                                        | 现行                        |
| [ADR-0045](decisions/10-ui-theme-motion.md)       | 预设草稿取消与退出页面确认保存                                                              | 现行                        |
| [ADR-0029](decisions/20-media-download.md)        | 解析 / 下载历史迁移到本地 SQLite                                                            | 现行                        |
| [ADR-0056](decisions/20-media-download.md)        | 只下载其中一段：Dart 本机 Range 代理 + 原生无损裁剪                                         | 现行                        |
| [ADR-0057](decisions/20-media-download.md)        | 结果卡展示全部视频画质与音频格式并默认随视频保存音频                                        | 现行                        |
| [ADR-0058](decisions/20-media-download.md)        | 结果卡恢复视频 / 音频下载项独立勾选，选择器只控制类型                                       | 现行                        |
| [ADR-0059](decisions/20-media-download.md)        | 文件名截断保留模板后缀，文件夹发布对重名成品去重                                            | 现行                        |
| [ADR-0060](decisions/20-media-download.md)        | 下载历史点击回放：平台播放插件 + 历史保存位置                                               | 现行                        |
| [ADR-0061](decisions/20-media-download.md)        | 下载任务卡统一解析结果头部并按已下载类型显示按钮                                            | 现行                        |
| [ADR-0062](decisions/20-media-download.md)        | 任务卡统计改为纯文本，播放页按类型单一展示                                                  | 现行                        |
| [ADR-0064](decisions/30-music-player.md)          | 公共音乐播放器与下载音频列表                                                                | 现行                        |
| [ADR-0065](decisions/30-music-player.md)          | 音乐播放器主题化与 QQ 音乐式视觉改版                                                        | 现行                        |
| [ADR-0066](decisions/30-music-player.md)          | 音乐播放页布局细化：六操作入口、贴底实心播放键与四态播放模式                                | 现行                        |
| [ADR-0067](decisions/30-music-player.md)          | 音乐播放页传输行图标放大与圆角变体                                                          | 现行                        |
| [ADR-0068](decisions/30-music-player.md)          | 音乐播放页传输行图标回调到适中尺寸                                                          | 现行                        |
| [ADR-0069](decisions/30-music-player.md)          | 仿 MusicFree 的音乐首页、本地音乐扫描与最近播放                                             | 现行                        |
| [ADR-0070](decisions/30-music-player.md)          | 仿汽水竖滑播放器、两种听歌模式与底部「音乐」tab                                             | 现行                        |
| [ADR-0071](decisions/30-music-player.md)          | 仿汽水音乐局部封面取色、整屏无缝布局与播放器 / 更多面板改版                                 | 现行                        |
| [ADR-0072](decisions/30-music-player.md)          | 仿汽水音乐更多面板宿主、独立倍速 / 曲目信息弹窗与临时倍速                                   | 现行                        |
| [ADR-0076](decisions/30-music-player.md)          | 默认本地推荐源与顶部居中推荐源切换                                                          | 现行                        |
| [ADR-0077](decisions/30-music-player.md)          | 推荐源目录统一收拢、顶栏文字同色与更多面板推荐源入口                                        | 现行                        |
| [ADR-0078](decisions/30-music-player.md)          | 本地个性化推荐算法与收藏 / 本地歌单 / 播放统计                                              | 现行                        |
| [ADR-0079](decisions/30-music-player.md)          | 仿汽水推荐流 9 首滑动窗口队列                                                               | 现行                        |
| [ADR-0080](decisions/30-music-player.md)          | 仿汽水推荐流不恢复上次会话快照，进入音乐 tab 始终重新生成 9 首                              | 现行                        |
| [ADR-0081](decisions/30-music-player.md)          | 推荐流播放列表去掉序号与来源，第二行改为「作者 · 专辑」，模式只留顺序 / 单曲循环            | 现行                        |
| [ADR-0082](decisions/30-music-player.md)          | 仿汽水模式拆分推荐流与普通两个独立播放器，互斥播放并区分状态记忆                            | 现行                        |
| [ADR-0086](decisions/30-music-player.md)          | 汽水推荐曲目显示匿名 KRC 歌词                                                               | 现行                        |
| [ADR-0087](decisions/30-music-player.md)          | 仿汽水歌词移到歌名上方并改为两行滚动                                                        | 现行                        |
| [ADR-0088](decisions/30-music-player.md)          | 仿汽水歌词左对齐、独立字号字重与封面虚化磨砂背景                                            | 现行                        |
| [ADR-0089](decisions/30-music-player.md)          | 仿汽水恢复纯色氛围渐变背景并隐藏普通在线曲目来源标签                                        | 现行                        |
| [ADR-0107](decisions/30-music-player.md)          | 最近播放与在线缓存（SQLite、后台缓存、设置与离线播放）                                      | 现行                        |
| [ADR-0108](decisions/30-music-player.md)          | 仿汽水全屏播放页接入歌词控制器与普通会话歌词读取                                            | 现行                        |
| [ADR-0109](decisions/30-music-player.md)          | 在线缓存封面大图下载、缺失封面补抓与公开请求头回退                                          | 现行                        |
| [ADR-0110](decisions/30-music-player.md)          | 在线缓存列表点歌空播放器竞态与失效缓存封面回退                                              | 现行                        |
| [ADR-0111](decisions/30-music-player.md)          | 推荐源面板拆成「推荐源 / 登录可选」两个 tab                                                 | 现行                        |
| [ADR-0112](decisions/30-music-player.md)          | 分组动作表固定高度与更多面板圆形入口调整                                                    | 现行                        |
| [ADR-0130](decisions/30-music-player.md)          | 平台 tab 改为可横向滑动的独立标签，不再压缩文字塞进一屏                                     | 现行                        |
| [ADR-0131](decisions/30-music-player.md)          | 本地音乐页收成一行，中文按拼音排序并加右侧字母索引                                          | 现行                        |
| [ADR-0132](decisions/30-music-player.md)          | 索引条加轻震与屏幕居中的大字母提示                                                          | 现行                        |
| [ADR-0133](decisions/30-music-player.md)          | 本地音乐拆出艺术家 / 专辑视图，各自记住来源                                                 | 现行                        |
| [ADR-0134](decisions/30-music-player.md)          | 本地音乐艺术家 / 专辑的来源改成列表选择                                                     | 现行                        |
| [ADR-0084](decisions/31-music-accounts.md)        | 公共平台登录能力与汽水音乐车机 OAuth 扫码登录                                               | 现行                        |
| [ADR-0085](decisions/31-music-accounts.md)        | 平台登录管理按全部 / 解析 / 音乐分类并迁入平台 Cookie                                       | 现行                        |
| [ADR-0090](decisions/31-music-accounts.md)        | 汽水音乐·车机版官方账号库接入音乐首页与播放页收藏 / 歌单同步                                | 现行                        |
| [ADR-0091](decisions/31-music-accounts.md)        | 修复汽水账号库收藏加载闪烁与收藏不同步                                                      | 现行                        |
| [ADR-0092](decisions/31-music-accounts.md)        | 汽水账号库歌单曲目改用公开 client_token 读取                                                | 现行                        |
| [ADR-0093](decisions/31-music-accounts.md)        | 汽水账号库系统歌单只读与移除官方新建歌单入口                                                | 现行                        |
| [ADR-0094](decisions/31-music-accounts.md)        | 修正汽水自建歌单类型判定                                                                    | 现行                        |
| [ADR-0095](decisions/31-music-accounts.md)        | 修复汽水账号库歌单歌曲数量不正确                                                            | 现行                        |
| [ADR-0096](decisions/31-music-accounts.md)        | 仿汽水更多面板主题化与统一汽水音乐名称                                                      | 现行                        |
| [ADR-0099](decisions/31-music-accounts.md)        | QQ 音乐扫码登录改用官方 xui 通道                                                            | 现行                        |
| [ADR-0100](decisions/31-music-accounts.md)        | QQ 音乐收藏写接口改用 `u.y.qq.com` 签名网关                                                 | 现行                        |
| [ADR-0104](decisions/31-music-accounts.md)        | 网易云音乐扫码登录、账号库与 weapi 边界                                                     | 现行                        |
| [ADR-0105](decisions/31-music-accounts.md)        | 网易云扫码登录切换新版 eapi 协议与粘贴 Cookie 兜底                                          | 现行                        |
| [ADR-0106](decisions/31-music-accounts.md)        | 网易云账号写接口对齐现代网页目标与 Web 身份                                                 | 现行                        |
| [ADR-0073](decisions/32-music-sources.md)         | 授权在线推荐音源与仿汽水推荐流                                                              | 现行                        |
| [ADR-0074](decisions/32-music-sources.md)         | 内置无服务器汽水公开推荐与多平台音源目录                                                    | 现行                        |
| [ADR-0075](decisions/32-music-sources.md)         | 在线音频关闭本机明文代理，直接由平台播放器发送请求头                                        | 后续由 ADR-0124 取代        |
| [ADR-0083](decisions/32-music-sources.md)         | 汽水公开推荐改用发现页电台 + 电台歌曲流，并持久化匿名设备参数与轮换                         | 现行                        |
| [ADR-0097](decisions/32-music-sources.md)         | 新增 QQ 音乐推荐源、QQ 登录与账号库                                                         | 现行                        |
| [ADR-0098](decisions/32-music-sources.md)         | QQ 音乐匿名播放免费歌曲与公开试听片段                                                       | 现行                        |
| [ADR-0101](decisions/32-music-sources.md)         | QQ 音乐登录后猜你喜欢按多批取歌并持续补货                                                   | 现行                        |
| [ADR-0102](decisions/32-music-sources.md)         | 新增网易云音乐匿名推荐源                                                                    | 现行                        |
| [ADR-0103](decisions/32-music-sources.md)         | 音乐封面改用可覆盖请求头的图片 provider                                                     | 现行                        |
| [ADR-0113](decisions/32-music-sources.md)         | 音乐首页推荐歌单：三平台公开匿名推荐 + 只读歌单详情                                         | 现行                        |
| [ADR-0114](decisions/32-music-sources.md)         | 推荐歌单封面修复：道次请求头与 QQ 封面来源                                                  | 现行                        |
| [ADR-0115](decisions/32-music-sources.md)         | 推荐歌单查看更多、平台歌单搜索与固定顶栏                                                    | 现行                        |
| [ADR-0116](decisions/32-music-sources.md)         | 音乐首页榜单：全量目录分批展示、平台差异与名次详情                                          | 现行                        |
| [ADR-0117](decisions/32-music-sources.md)         | 音乐在线平台接入 B 站：视频当歌曲、纯音频流与收藏夹账号库                                   | 现行                        |
| [ADR-0118](decisions/32-music-sources.md)         | 音乐在线平台接入 YouTube：公开 InnerTube、主题搜索与 Cookie 账号库                          | 现行                        |
| [ADR-0119](decisions/33-music-network-youtube.md) | 修复 YouTube 播放客户端链、visitorData 与账号歌单入口                                       | 现行                        |
| [ADR-0120](decisions/33-music-network-youtube.md) | 修复 YouTube 登录态播放会话、SABR-only 回退与机器人校验处理                                 | 现行                        |
| [ADR-0121](decisions/33-music-network-youtube.md) | 修正 YouTube embed 页会话参数、补充 TVHTML5 Cookie 回退与会话缓存键                         | 现行                        |
| [ADR-0122](decisions/33-music-network-youtube.md) | 播放地址预检、DRM 过滤与播放器异步失败重试                                                  | 现行                        |
| [ADR-0123](decisions/33-music-network-youtube.md) | 所有 Dart 网络请求按 Android 系统代理路由，细化播放失败诊断                                 | 现行                        |
| [ADR-0124](decisions/33-music-network-youtube.md) | 在线音频经本机回环网关统一网络与错误，YouTube 补齐 WEB_CREATOR 并预检 HLS 真实分片          | 现行                        |
| [ADR-0125](decisions/33-music-network-youtube.md) | YouTube 播放诊断与失败时转入浏览器的兜底                                                    | 现行                        |
| [ADR-0126](decisions/33-music-network-youtube.md) | 用「签名服务」解开 YouTube 音频 403，客户端保持纯 Dart                                      | 现行                        |
| [ADR-0127](decisions/33-music-network-youtube.md) | YouTube 会话 STS 与签名服务覆盖 `signatureCipher`                                           | 现行                        |
| [ADR-0128](decisions/33-music-network-youtube.md) | 在线音频与缓存改走有界分段，绕开 googlevideo 整段流限速                                     | 现行                        |
| [ADR-0129](decisions/33-music-network-youtube.md) | 签名求解串行化与客户端重试，避免 512 MB 实例被 OOM 杀掉                                     | 现行                        |
| [ADR-0063](decisions/40-video.md)                 | 公共沉浸式视频播放器与独立本地视频库                                                        | 部分被 ADR-0138 / 0139 取代 |
| [ADR-0135](decisions/40-video.md)                 | 底部「书签」tab 换成「视频」，书签降级为磁贴与工具卡                                        | 现行                        |
| [ADR-0136](decisions/40-video.md)                 | 视频 = 竖滑剧集流，本地视频按「单集剧」处理                                                 | 现行                        |
| [ADR-0137](decisions/40-video.md)                 | 红果短剧先只留占位：需要用户自建网关，App 不做签名与解密                                    | 被 ADR-0149 取代            |
| [ADR-0138](decisions/40-video.md)                 | 视频只留一套播放器：删掉旧的 `VideoPlayerPage`                                              | 现行                        |
| [ADR-0139](decisions/40-video.md)                 | 视频播放器：推荐流与整剧分离，竖屏三级清屏 + 显式横屏                                       | 现行                        |
| [ADR-0140](decisions/40-video.md)                 | 视频 tab 永远直接落在推荐流，视频首页改为二级页                                             | 现行                        |
| [ADR-0141](decisions/40-video.md)                 | 视频播放器参考红果：竖屏铺满 + 系统无衬线纯白浮层                                           | 现行                        |
| [ADR-0142](decisions/40-video.md)                 | 视频播放器图标修正与可交互进度条（长按预览）                                                | 现行                        |
| [ADR-0143](decisions/40-video.md)                 | 竖屏整剧画面裁切、全屏级改版与长按进度条相对滑动                                            | 现行                        |
| [ADR-0144](decisions/40-video.md)                 | 推荐流画面止于底部栏、满宽无时间进度条与清屏闭环修正                                        | 现行                        |
| [ADR-0145](decisions/40-video.md)                 | 播放器更多面板选项化、清晰度骨架与进度条强调色                                              | 现行                        |
| [ADR-0146](decisions/40-video.md)                 | 播放页信息收敛与全屏观看图标重画                                                            | 现行                        |
| [ADR-0149](decisions/40-video.md)                 | 接入 `openhongguo` 与本机解密缓存，Android 开放红果短剧在线来源                             | 部分被 ADR-0150 取代        |
| [ADR-0150](decisions/40-video.md)                 | 在线分集改本机回环渐进解密，视频进度条三段式并预取下一集                                    | 现行                        |
| [ADR-0151](decisions/40-video.md)                 | Android 自建 Media3 ExoPlayer 视频控制层：音轨 / 字幕 / 滤镜 / 均衡器 / 解码器 / 画中画     | 现行                        |
| [ADR-0152](decisions/40-video.md)                 | 播放器第三阶段增强：手势 / HUD / 播放模式 / 章节 / 截图 / 后台播放 / 在线字幕 / 预设 / 备份 | 现行                        |
| [ADR-0153](decisions/40-video.md)                 | 完整 ASS 特效暂不引入 native libass（spike 结论）                                           | 现行                        |
| [ADR-0154](decisions/40-video.md)                 | 播放器更多面板分类页签 + 记住上次页签，轻量工具气泡与重面板下钻                             | 现行                        |
| [ADR-0155](decisions/10-ui-theme-motion.md)       | 底部标签栏改为汽水式纯文字 5 列等宽与「音乐」小封面                                         | 现行                        |
| [ADR-0156](decisions/10-ui-theme-motion.md)       | 普通底部标签栏改为透明融入页面背景                                                          | 现行                        |
| [ADR-0157](decisions/30-music-player.md)          | 仿汽水音乐底部播放圆键与进度条对标汽水音乐                                                  | 现行                        |
| [ADR-0158](decisions/30-music-player.md)          | 仿汽水音乐操作行去文字、左三右一与高对比实心图标                                            | 现行                        |
| [ADR-0159](decisions/30-music-player.md)          | 仿汽水操作行改为内置实心圆角矢量图标并与封面边框对齐                                        | 现行                        |
| [ADR-0160](decisions/30-music-player.md)          | 仿汽水推荐流播放时底栏音乐缩略图均衡器                                                      | 现行                        |
| [ADR-0161](decisions/30-music-player.md)          | 移除两种模式更多面板的关闭播放并将仿汽水顶部操作改为两行                                    | 现行                        |
| [ADR-0162](decisions/30-music-player.md)          | 统一音乐页顶部五 tab、我的与音乐库内嵌、推荐迷你条与模式切换不暂停                          | 部分被 ADR-0163 取代        |
| [ADR-0163](decisions/30-music-player.md)          | 音乐 tab 顶行菜单 / 搜索、推荐居中与推荐页恢复经典播放器                                    | 现行                        |
| [ADR-0164](decisions/30-music-player.md)          | 音乐页顶行对齐与推荐源按钮去胶囊化                                                          | 现行                        |
| [ADR-0165](decisions/30-music-player.md)          | 音乐页顶栏搜索图标放大到与三横线视觉等大                                                    | 现行                        |
| [ADR-0166](decisions/30-music-player.md)          | 音乐页顶栏搜索改用内置大圆短柄矢量图标                                                      | 现行                        |
| [ADR-0167](decisions/30-music-player.md)          | 推荐源改为居中交互色文字按钮                                                                | 部分被 ADR-0168 取代        |
| [ADR-0168](decisions/10-ui-theme-motion.md)       | 屏幕点击事件、一次性粒子效果与推荐源点击特殊位置（事件 vs 特殊位置分层）                    | 已被 ADR-0169 取代          |
| [ADR-0148](decisions/00-foundation.md)            | 拆分 ADR、音乐推荐与主题包文档                                                              | 现行                        |
| [ADR-0169](decisions/10-ui-theme-motion.md)       | 统一交互动画模型：Trigger → Target/Scope → Program → Binding → Driver → Renderer       | 部分被 ADR-0170 取代        |
| [ADR-0170](decisions/10-ui-theme-motion.md)       | 交互动画收成目录成品 + 事件白名单，用户只选成品；主题保留高级写法                    | 现行                        |
| [ADR-0171](decisions/10-ui-theme-motion.md)       | 交互动画由共享入口统一触发并加静态护栏，禁止页面绕过；规范写入 AGENTS / motion / 检查清单 | 现行                        |
| [ADR-0172](decisions/10-ui-theme-motion.md)       | 交互动画手感升级：M3 Expressive spring + 可拖拽底部面板；记录后续页面 / 选择器 / 列表路线 | 现行                        |
| [ADR-0173](decisions/10-ui-theme-motion.md)       | 页面转场 Shared Axis 与封面共享元素 Hero：横向推进、旧页错位淡出、歌单 / 榜单封面飞行 | 现行                        |
| [ADR-0174](decisions/10-ui-theme-motion.md)       | 选择器滑动指示器、列表首屏错峰入场与删除退场空位收拢 | 现行                        |
| [ADR-0175](decisions/10-ui-theme-motion.md)       | 共享轴去双层淡出与共享封面关闭图片入场，修复页面与封面闪烁 | 现行                        |
| [ADR-0176](decisions/10-ui-theme-motion.md)       | 共享封面缓存统一、路由内迷你条与全屏音乐页保持系统栏 | 现行                        |
| [ADR-0177](decisions/10-ui-theme-motion.md)       | 空状态视觉动效归入统一事件与目录成品：`empty.reveal` / `emptyMusic` / `MotionVisualKind` | 现行                        |
| [ADR-0178](decisions/10-ui-theme-motion.md)       | 底部面板滚动协调与可选 `snapPoints`，补齐高频列表首屏错峰 | 现行                        |
