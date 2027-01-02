# Flutter 文档索引

先读根级 [`AGENTS.md`](../AGENTS.md) 了解硬约束与收尾流程；本文件回答「改什么、先读哪份、写到哪」。

文档只记录**当前状态与现行规则**，不写变更日志；历史原因去 `decisions.md` 查 ADR。

## 文档地图

| 文档                                                                 | 什么时候读 / 写什么                                                           |
| -------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| [`AGENTS.md`](../AGENTS.md)                                          | 每次任务必读入口：硬约束、平台边界、依赖、结构、命令、交付流程                |
| [`status.md`](status.md)                                             | 当前已实现能力与待做事项；只写状态，不写实现细节                              |
| [`plan.md`](plan.md)                                                 | 阶段拆解、验收标准、里程碑、风险与变更控制                                    |
| [`architecture.md`](architecture.md)                                 | 分层、数据流、解析链路、状态、错误模型、存储布局                              |
| [`video.md`](video.md)                                               | 视频 tab、推荐流、整剧播放器、清屏、横屏、进度条与视频相关数据文件            |
| [`video-online.md`](video-online.md)                                 | 红果短剧在线来源、渐进播放、缓冲策略与平台限制                                |
| [`music/README.md`](music/README.md)                                 | 音乐推荐与播放索引：推荐源、播放器、账号与平台文档入口                        |
| [`music/recommendation.md`](music/recommendation.md)                 | 推荐源目录约定、本地与自定义音源、统一音乐页推荐歌单与榜单                    |
| [`music/player.md`](music/player.md)                                 | 全部推荐源共用的播放器行为、最近播放与在线缓存                                |
| [`music/accounts.md`](music/accounts.md)                             | 平台登录管理公共约定                                                          |
| [`music/platforms/`](music/platforms/)                               | 汽水 / QQ / 网易云 / B 站 / YouTube 推荐源与账号库细节                        |
| [`capabilities.md`](capabilities.md)                                 | 平台能力精简矩阵；详细说明在 [`capabilities/`](capabilities/)                 |
| [`capabilities/media.md`](capabilities/media.md)                     | 解析、HTTP、下载、分段、合流、回放、本地视频库与下载存储行为                  |
| [`capabilities/music.md`](capabilities/music.md)                     | 音乐播放器、在线缓存、推荐源、歌词、歌单 / 榜单、封面取色、本地音乐与音频焦点 |
| [`capabilities/music-platforms.md`](capabilities/music-platforms.md) | 汽水 / QQ / 网易云 / B 站 / YouTube 的推荐源与官方账号库能力                  |
| [`capabilities/account.md`](capabilities/account.md)                 | 平台登录管理、账号 / 同步与凭据保存                                           |
| [`capabilities/system.md`](capabilities/system.md)                   | Web 细节、权限、原生通道、通知、存储、SQLite、文件、剪贴板、系统返回等        |
| [`capabilities/interfaces.md`](capabilities/interfaces.md)           | `lib/capabilities/` 的 Dart 接口签名与公共契约说明                            |
| [`testing.md`](testing.md)                                           | 测试层次、Golden 规则、CI、体积检查、真机验收                                 |
| [`testing/core.md`](testing/core.md)                                 | 首页 / 设计系统 / 主题 / 动画 / 设置 / 账号 / Web / 原生等测试清单            |
| [`testing/media.md`](testing/media.md)                               | 解析、下载、任务、媒体卡片、视频播放器与视频库测试清单                        |
| [`testing/music.md`](testing/music.md)                               | 公共音乐播放器、本地音乐与统一音乐页测试清单                                  |
| [`testing/music-sources.md`](testing/music-sources.md)               | 在线推荐源（汽水 / QQ / 网易云）、歌词与音乐主题测试清单                      |
| [`testing/music-accounts.md`](testing/music-accounts.md)             | 音乐推荐歌单 / 榜单、B 站 / YouTube 与平台账号库测试清单                      |
| [`theming.md`](theming.md)                                           | 主题分层、令牌、组件清单、插槽、动效 token、系统层与页面 / 组件检查清单       |
| [`theme-pack.md`](theme-pack.md)                                     | 内置主题与切换、主题色预设、色板与图标、`.tooltheme` 导入导出与新增主题检查   |
| [`theme-format.md`](theme-format.md)                                 | `.tooltheme` zip / `theme.json` 格式与主题 AI 提示词                          |
| [`theme-rules.md`](theme-rules.md)                                   | 新增 / 修改 UI 样式前必读的主题化强制规则                                     |
| [`motion.md`](motion.md)                                             | 动画目录 / 事件白名单 / 选择表、事件接入契约、M3 弹簧与面板拖拽、共享轴转场与共享封面、滑动指示器、列表错峰与删除让位、主题高级程序、效果词表与测试   |
| [`typography.md`](typography.md)                                     | 文字层级、五级字号与对比度                                                    |
| [`ui-copy.md`](ui-copy.md)                                           | 界面文案、提示、帮助与副标题规范                                              |
| [`compatibility.md`](compatibility.md)                               | Phase 0 兼容性结论、已验证项与已知环境约束                                    |
| [`decisions.md`](decisions.md)                                       | 关键决策记录（ADR）；旧决策以当前规则为准，过时项按索引标注处理               |
| [`third_party/ffmpeg/README.md`](../third_party/ffmpeg/README.md)    | ffmpeg 组件、构建、体积与许可                                                 |

## 更新位置

| 改动内容                          | 更新到                                                                                                                                                    |
| --------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 功能行为、交互、布局、数据文件    | 对应领域文档（视频 → `video.md`，音乐 → `music/` 对应文档、`capabilities/music.md` 或 `capabilities/music-platforms.md`，其余能力 → `capabilities/*.md`） |
| 当前做到哪、哪些待做              | `status.md`，只保留短句，不把实现细节写回 `AGENTS.md`                                                                                                     |
| 分层、状态、错误模型、存储布局    | `architecture.md`                                                                                                                                         |
| 平台能力 / 降级 / 权限 / 原生通道 | `capabilities.md` 的矩阵 + `capabilities/` 对应文件                                                                                                       |
| 测试覆盖、Golden 基线、CI         | `testing.md` + `testing/*.md`                                                                                                                             |
| 长期架构决策                      | `decisions.md` 新增 ADR；被取代的旧 ADR 要标注取代关系                                                                                                    |
| 文档入口或新增文档                | 本文件                                                                                                                                                    |

## 写作规则

- **单一事实来源**：同一规则只写一处，其它文档用链接引用；不要同时在 `AGENTS.md`、`capabilities.md` 和 `status.md` 铺开同一段细节。
- **入口保持精简**：`AGENTS.md` 只保留硬约束、平台边界、依赖、结构、命令、交付与文档入口，不堆功能清单。
- **按主题拆文件**：单个普通文档建议控制在 25 KB 以内；超过时按领域拆到子目录，并在本文件登记。
- **禁止超长单行**：一个 bullet 只讲一件事；表格单元格只写结论，详细说明放在表格下方的小节或详情文档。不要把整篇功能清单写成一个 bullet 或一个表格单元格。
- **标题稳定**：新增内容放到对应章节，不把新功能追加成一整段总状态；链接使用相对路径。
- **只写现行规则**：状态更新替换旧描述，不写 changelog；历史取舍留在 ADR。
- **代码标识用反引号**：文件名、类名、命令、配置键、错误码统一用 `` `code` ``。
