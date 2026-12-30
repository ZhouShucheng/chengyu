# ADR · 解析历史、下载、分段、结果卡与历史回放

返回 [`../decisions.md`](../decisions.md) 索引。

## ADR-0029 解析 / 下载历史迁移到本地 SQLite

**背景**：解析历史与下载历史原本各自写入 `<support>/parse-history.json` / `media-history.json`，每次变更整份重写且最多保留 50 条；后续还要增加音乐下载、记账等会持续增长并需要筛选、汇总、分页的结构化数据，JSON 全量读写与固定条数上限不再合适。

**决定**：

- 新增平台能力 `LocalDatabase`（`lib/capabilities/storage/`），Android / iOS 用 `sqflite` 系统 SQLite，数据库文件 `<support>/chengyu.db`；Web 没有本地 SQLite，工厂返回 null 并退回原 JSON sink
- 表结构由 `PRAGMA user_version` 管理；当前 schema v1 建 `parse_history`（`input` 主键 + 索引）、`media_history`（自增 id + 索引）
- 首次建库在事务内导入旧版 `parse-history.json` / `media-history.json`（保留字段与顺序），旧 JSON 留作备份但不删除；版本号只升一次，清空历史后重启也不会重新导入
- 移除 50 条硬限制：两个 store 每次读取 50 条，列表底部「加载更多」按 offset 继续取；解析历史按 input 去重后置顶，下载历史追加在前
- 数据库后续操作失败或不可用时，解析 / 下载历史 sink 继续使用 JSON 文件兜底；设置、主题、书签、账号与 `tasks.json` 仍保持 JSON，凭据继续走 Keystore / Keychain vault
- `sqflite_common_ffi` 仅作 `dev_dependencies` 在宿主机单测中跑真实 SQLite；记账 / 音乐等新功能后续在同一数据库按功能建表

**后果**：解析 / 下载历史可无限保留并分页查看，旧数据首次启动自动迁移且不丢失；APK 增加 `sqflite` 插件（使用系统 SQLite，不打包额外 native 库）；Web 端仍为无持久化的会话行为，待 Phase 7 处理。
---

## ADR-0056 只下载其中一段：Dart 本机 Range 代理 + 原生无损裁剪

**背景**：用户希望在解析结果卡上只下载视频 / 音频的一段时间，并尽量只读取片段字节，而不是先把完整视频下载到设备再裁剪；同时要求尽量用一套 Dart 代码覆盖 Android / iOS，Web 不引入 `ffmpeg.wasm`，暂停 / 重启恢复和已有合流 / 抽轨流程不能退化。

**决定**：

- **入口与模型**：结果卡把「开始下载」改为「下载」，在「全选」与「下载」之间加剪刀按钮（`AppIcons.cut`）；仅当平台支持分段、非实况动图且已勾选视频 / 音频项时显示并可用。点击打开「只下载其中一段」弹窗：总时长、开始 / 结束的时 / 分 / 秒输入、`将下载 m:ss ~ m:ss，共 m:ss` 摘要、画质不变 /
  开头可能提前几秒的提示、校验顺序与总时长 / 分秒范围、`取消` / `下载这一段`。新增纯 Dart `MediaClip`（`startMs` / `endMs`）、`clipClock*` 与 `clipFileName`；任务持久化可选 `clip`，文件名在扩展名前插入 `_片段_<start>-<end>`（如
  `_片段_1m23s-2m05s`），任务卡显示片段范围。只作用于视频 / 音频下载项，图片与封面完整下载，实况动图暂不参与。
- **共享 Dart 网络层**：新增 `capabilities/clip/` 的 `ClipRangeProxy` / `ClipProxySession` / `ClipSource` 与 `IoClipRangeProxy`。先用 `Range: bytes=0-0` + `Content-Range` 探测主地址与备用地址是否支持 Range
  并取得总大小；再在 `127.0.0.1` 随机端口启动一次性 32 位 hex 路径令牌的本机 HTTP Range 代理，将 ffmpeg / AVFoundation 的 Range 请求按需转发到已解析的媒体地址并透传平台请求头，支持 `Accept-Ranges` / `HEAD` / `416`、容量上限、取消与已转发字节进度。上游按 256
  KB（测试可调小）分块请求，完整读完块后把连接还给 `HttpClient` 复用，提前断开时销毁上游 socket；只监听回环地址，令牌路径不匹配返回 404，不代理任意 URL，也不经服务端中转媒体字节。Web / stub 返回 `supported = false`。
- **平台裁剪能力**：`MediaMerger` 增加 `trim({input, output, startMs, endMs})`。Android 通过现有 `chengyu/ffmpeg` 执行
  `-ss <start> -i <input> -t <duration> -map 0:v:0? -map 0:a:0? -sn -dn -c copy -avoid_negative_ts make_zero -movflags +faststart`（无损复制，不转码）；iOS Phase 6 用 AVFoundation 实现同一接口，Dart
  代理 / 模型 / 任务 / 弹窗直接复用。`third_party/ffmpeg/configure.args` 移除 `--disable-network`，FFmpeg 构建保留默认组件与回环 HTTP 协议（不启用 TLS / 外部地址）；`FfmpegChannel.kt` 只放行匹配
  `http://127.0.0.1:<port>/clip/<32位hex>/input.<ext>` 的 URL。`trim` 对 HTTP(S) 输入传 `-recv_buffer_size 65536`：设备默认 TCP 接收缓冲（实测可达数 MB）会让 ffmpeg 把片段前的 seek 当作顺序读取并丢弃，缩小接收缓冲后 ffmpeg 直接发起
  Range 跳转。`-recv_buffer_size` 只对 HTTP 输入添加，本地文件回退裁剪不传，避免不识别该协议选项。
- **任务编排与回退**：`MediaTaskRunner` 新增 `supportsClip`。视频 / 音频经本机代理交给 `trim`，裁剪结果先写隐藏临时名 `.trim-<index>-<fileName>`，避免进程中断遗留半截文件被恢复逻辑当作完整下载项复用；DASH 视频 / 音频分别裁同一范围后合流，抽轨音频从裁剪后的源视频提取，封面 /
  图片仍走普通下载。代理探测失败、服务器不支持 Range、ffmpeg 读代理失败或裁剪失败时，自动回退为完整下载后用同一 `trim` 在本地裁剪并记任务警告；取消 / 暂停明确抛出 `CanceledException`，不误触发回退。任务进度包含代理转发字节（按计划时长与体积估算片段大小并夹取 0.95），完成 / 保存步骤与既有流程一致。
- **Web 与测试**：Web 不引入 `ffmpeg.wasm`，结果卡隐藏剪刀；不新增 Dart 依赖。新增 `clip_test` / `clip_proxy_test` / `clip_ffmpeg_test`（真实 ffmpeg + 本机代理：生成 60 秒样本、从 45 秒起裁 1.5 秒，
  断言上游请求范围跳到片段附近且总请求字节小于文件一半）/ `media_clip_dialog_test`，任务执行器测试覆盖直接裁剪、回退与 DASH / 抽轨同范围，结果卡测试覆盖按钮位置与禁用 / 隐藏；golden 增加「解析结果（可裁剪视频）」与「只下载其中一段弹窗」并更新结果卡文案基线。

**后果**：支持的服务器上片段下载只读取头部与目标 Range 附近字节（FFmpeg 短距离 seek 受接收缓冲与分块预读影响会有少量额外字节，最坏回退为完整下载后裁剪），所有网络、进度、取消与 UI 逻辑留在共享 Dart；Android 仅增加 ffmpeg 裁剪调用与网络编入，iOS 以后只需实现 `trim` 平台能力。FFmpeg
重新编译后的原生库体积变化由 CI `apk` job 报告，不引入额外运行库；Web 入口按能力隐藏。
---

## ADR-0057 结果卡展示全部视频画质与音频格式并默认随视频保存音频

> 结果卡的下载项结构、默认音频勾选与「仅音频」选项已由 ADR-0058 修正。

**背景**：解析服务与 Dart 解析器此前每个视频作品只返回一个按画质上限选出的视频项和一条音频项，设置里的「画质上限」一旦保存就会过滤掉更高档位；结果卡顶部用「全选 / 全不选」控制所有资源，音频还需用户手动勾选。用户希望看到平台实际返回的全部视频画质和全部音频格式（不做转码或伪造格式），在卡片上直接改选；视频每次都要同时保存一份音频，并可选「仅音频」；
分辨率设置只做默认选中；去掉顶部「全选 / 全不选」，但必须保留图片区「图片 N 张」整组全选与单张图片勾选。

**决定**：

- **契约与模型**：`MediaAsset` 增加可选 `bitrate`（bps），视频 / 音频候选统一填充 `width` / `height` / `codec` / `bitrate`；同步 `packages/contract` schema、`packages/media-core` 类型、TS `src/plan.ts` /
  `src/direct.ts`、Dart `plan.dart` / 解析器模型与 `/api/plan`、`/api/direct` 字段。`/api/direct` 与 `/api/plan` 返回平台实际可用的全部视频档位与音频流，`maxHeight` 不再裁剪候选，`/api/direct` 与 `/api/plan` 的请求枚举补充
  `480`；`/api/resolve` 的 `selectForJob` 与旧下载逻辑同规则只选默认档位，全部高于上限时选最低可用档，不再抛 `QUALITY_NOT_AVAILABLE`。
- **解析器枚举全部档位（TS / Dart 同步）**：抖音直链 / 计划模式探测 `1080p / 720p / 540p` 并全部列出，探测失败仍保留播放地址；快手列出 manifest 全部 representation（分辨率 / 编码 / 大小），无 manifest 回退主地址；B 站直链枚举匿名渐进式 `qn=64/32/16`，带凭据
  DASH 请求 `qn=120` 列出 `dash.video` 全部档位与 `dash.audio`、`dash.dolby.audio`、`dash.flac.audio` 全部音轨（AAC / E-AC-3 / FLAC），无凭据或 DASH 失败回退渐进式；百度列出 `clarityArr` 全部清晰度 + `play_url`，微博列出
  `urls` / `stream_url` 全部不同分辨率（按 `template` 去重）；音频按平台提供直链（快手 `soundTrack`、B 站 DASH）或无损抽轨项，文件名跟随首个视频模板主体。
- **结果卡与设置**：非实况视频计划的结果卡顶部不再放「全选 / 全不选」，操作行改为两个 `PixelSelect`：「视频画质」（全部视频档位 + `仅音频`）与「音频格式」（全部可选音频格式），点开复用新增的 `showPixelChoiceDialog` 单选列表弹窗，选项显示编码 / 码率 / 大小 / 容器；图片区保留「图片 N
  张」整组复选框与单张勾选，实况保持逐项勾选。设置里的默认画质只决定初始默认选中：选不超过上限的最高档，同分辨率编码优先 AVC > HEVC > AV1 > VP9 > VP8，再比码率 / 大小；全部高于上限时选最低可用档；默认音频选最佳格式（可直链优先，其次码率 / 大小）；卡片改选或选中「仅音频」后优先于设置，不再被设置变更覆盖。
- **任务编排**：视频默认总是同时保存所选音频。DASH 用所选音频合流为视频并另存一份独立音频文件；仅音频时不下载视频直接保存所选音轨。渐进式抽轨跟随所选视频档位，仅音频时临时用最高可用视频提取且不保存视频；DASH 多音轨默认取最高码率、旧任务只有视频时临时取最高码率音轨合流且不另存（兼容旧 JSON）。恢复任务时若源视频已保存而抽轨未完成，
  会临时重取源视频补抽音频（不重复计入完成项）。Web 没有 ffmpeg：隐藏抽轨音频 / 合并提示 / 仅音频，只列浏览器可直接保存或打开的渐进式视频档位。
- **测试与交付**：更新 TS / Dart 固定样本与契约测试，新增多档位 / 多音轨 / 仅音频 / 设置默认与卡片覆盖 / 恢复抽轨 / 回退逻辑测试；golden 新增「选择视频画质弹层」，更新结果卡基线并人工检查；同步文档。提交后按固定流程只推送开发分支 `feat/flutter-rewrite`、等 CI 构建并只更新交付的 arm64 APK。

**后果**：用户可在卡片看到并改选平台实际提供的所有视频档位与音频格式，不再因设置上限丢弃候选或遇到低上限报错；每次下载视频都会同时保留一份音频，B 站 DASH 可按所选音轨合流。解析请求数量增加（B 站多档渐进式 / 抖音三档探测、DASH 多音轨），但不新增依赖、不转码；旧任务 JSON 与旧服务端计划继续兼容。
---

## ADR-0058 结果卡恢复视频 / 音频下载项独立勾选，选择器只控制类型

**背景**：ADR-0057 把非实况视频计划原来的「视频」「音频」两个下载项合并进了「视频画质 / 音频格式」选择器，并让音频强制随视频保存、在视频画质里提供「仅音频」。这与「下载项控制是否下载、选择器控制下载类型」的交互模型不符：用户希望恢复原来两个独立勾选的下载项，并明确视频画质选择器中不应有「仅音频」。

**决定**：

- **结果卡**：非实况视频计划保留上方的「视频画质」「音频格式」两个 `PixelSelect`，下方恢复「视频」「音频」两个带独立复选框的下载项（分别显示当前所选类型的标签与大小）；只有勾选的下载项才会下载。选择器只改对应下载项的类型：对应项已勾选时替换所选资源索引并保持勾选，未勾选时只记住选择、不自动勾选；改画质不会自动勾选音频，
  改音频格式不会自动勾选视频。视频画质弹窗移除「仅音频」，只列平台视频档位；顶部仍无「全选 / 全不选」，图片整组全选 / 单图勾选、封面独立勾选与实况逐项勾选保持不变。
- **默认状态与音轨**：解析完成默认勾选视频（设置默认画质只决定初始视频档位，规则不变）与图片；音频下载项默认不勾选，但音频格式选择器默认指向最佳格式（可直链优先，其次码率 / 大小）。只要勾选视频，视频必须带音轨：渐进式自带音轨，B 站 DASH 自动把音频格式选择器当前选中的音轨临时合入视频（音频下载项未勾选时不另存独立音频）；
  勾选音频下载项后才额外保存所选音频格式。视频未勾选只勾音频时：直链音频直接保存；抽轨平台按视频画质选择器当前档位（缺失时退回最高档）临时下载提取，不保存视频。
- **任务与兼容**：`MediaTask` 增加可选 `videoVariantIndex` / `audioVariantIndex` 并随任务 JSON 持久化，记录结果卡选择器当前指向的资源下标；`MediaTaskStore.submit` 与 `MediaPage` 提交时传入。`DefaultMediaTaskRunner` 的 DASH
  合流优先使用已勾选音频，其次任务记录的音频选择，旧任务缺失时取最高码率直链音轨；抽轨源视频优先已勾选视频，其次任务记录的视频选择，缺失时退回最高可用视频。只有 `selectedIndices` 内的资源会输出成品，DASH 合流 / 抽轨的临时音视频源不保存；暂停恢复、片段裁剪与进度统计沿用原逻辑。Web 无 ffmpeg：抽轨音频不可选，隐藏对应项，
  只列可直接保存 / 打开的渐进式档位与直链音频。
- **测试与交付**：更新 `media_format`、结果卡 / 解析页 widget、任务执行器与任务存储测试，覆盖选择器不改勾选、视频 / 音频独立勾选、默认音频不勾选、DASH 未勾选音频仍按所选音轨合流、旧任务最高码率回退、未勾选视频按所选档位抽轨；更新结果卡与画质弹窗 golden 并人工检查；同步修正文档。服务端、`MediaPlan`
  契约与解析器无需改动，不新增依赖；提交后按固定流程只推送开发分支 `feat/flutter-rewrite`、等 CI 构建并只更新交付 arm64 APK。

**后果**：下载与否重新由下载项复选框决定，类型选择不再隐式改变下载状态；视频始终带音轨，音频可按需额外保存或单独保存；旧任务 JSON 与旧 / 新服务端计划继续兼容。
---

## ADR-0059 文件名截断保留模板后缀，文件夹发布对重名成品去重

**背景**：抖音图文作品常有很长的标题（实测某条作品标题约 2215 字节），而默认图片文件名模板以 `_{resolution}_{index}` 结尾。原实现先生成最多 200 字节的文件名主体，再按扩展名整体截到 196 字节，第二次截断从末尾砍掉了分辨率和序号后缀，导致多张同分辨率图片重名；多张图片放进同名文件夹时依次改名到相同目标路径，
后一张覆盖前一张，看起来只下载了一张。封面名、抽轨音频名也有类似的末尾后缀被截掉问题，自定义模板缺少 `{index}` 或旧任务带重复文件名时文件夹发布也会覆盖。

**决定**：

- **标题截断预算**：Dart 与 TS 文件名渲染函数支持传入最大字节数；生成媒体文件名时直接按 `MAX_FILE_BASE_BYTES - 扩展名字节数` 计算预算，标题过长只在预算内截断标题，保留日期、分辨率、序号、`_liveN` 等后缀，不再生成后从末尾盲截。封面名预留 `_封面` 与扩展名，抽轨音频名预留 `_音频` 与扩展名。服务端
  `/api/resolve` 最终改名也按相同预算处理，保持两侧命名语义一致。
- **计划内重名去重**：`nameMediaAssets`（Dart / TS）在生成计划资源文件名时记录已用名称；若自定义模板导致重名（例如图片模板缺少 `{index}` 或多视频档位同分辨率），自动在扩展名前追加 `_2`、`_3`，封面若重名也按同规则处理。
- **文件夹发布兜底**：Flutter 任务执行器在 `publishFolder` 前对同批输出文件名去重（`uniqueOutputFileNames`）；`IoAppFiles.publishFolder` 与原生回退入口也防御性去重，兼容旧任务或外部传入的重复文件名，不再覆盖。
- **测试与交付**：Dart 与 TS 各补超长标题、同分辨率多图、封面 / 音频后缀、自定义模板去重测试；Flutter 补同批输出重名与存储层同名文件夹去重测试。无 UI / golden 变化，不新增依赖、不改契约；提交后按固定流程只推送开发分支 `feat/flutter-rewrite`、等 CI 并只更新 arm64 APK。

**后果**：超长标题作品的多张图片会保留各自的 `_{resolution}_{index}` 后缀并能全部下载；即使自定义文件名模板或旧任务产生重名成品，也不会互相覆盖。文件名仍控制在 200 字节以内，标题优先截断，模板其余字段尽量完整保留。
---

## ADR-0060 下载历史点击回放：平台播放插件 + 历史保存位置

**背景**：下载历史此前只记录标题、平台、文件数与大小，任务里的“已保存路径”也只是展示文案；用户点击已完成记录无法打开对应的视频、图片或音频。需要在应用内提供回放，同时遵守禁止 WebView、平台差异只进能力层与插件体积规则；用户选择应用内插件播放，而不是调起系统外部播放器或内置 libmpv 等大引擎。

**决定**：

- **播放能力**：新增 `capabilities/playback/`（`PlaybackEngine` / `MediaPlaybackController`，按 `playback_io.dart` / `playback_stub.dart` 条件导出）。视频用 `video_player`（Android Media3 / ExoPlayer，
  iOS AVPlayer），音频用 `just_audio`；图片直接用 Flutter 本地解码，Android MediaStore 图片经 `chengyu/files.readMediaBytes` 读取字节。页面不 import 插件，播放器 UI、进度条与视频画面容器由 Flutter 自绘；不使用 ffmpeg、WebView 或本地 JS
  引擎做播放，不引入 `media_kit` / libmpv。Web 的 `playback_stub` 返回不支持。
- **保存位置**：新增可选能力 `PlayableDownloadStorage.publishPlayable` / `publishPlayableFolder` 与 `DownloadLocation`（真实文件路径或 Android MediaStore `content://` URI）。`IoAppFiles`
  直写成功时返回改名后的真实绝对路径与实际文件名；回退 `MediaStore` 时通过新增原生方法 `saveToDownloadsDetailed` / `saveFolderToDownloadsDetailed` 返回每个成品的 `content://` URI；文件夹成品按输出顺序记录。`MediaTask.playables` 随任务落盘，
  完成时写入 `MediaHistoryEntry.playables`；SQLite `media_history` 升到 schema v2，新增可空 `playables` 列，版本 1 库用 `ALTER TABLE` 迁移且不重新导入旧 JSON；旧记录 / 反序列化失败条目忽略。
- **查看器**：下载历史里已完成且 `canPlay`（`playables` 非空）的行可点击进入 `MediaViewerPage`，行尾显示播放图标；旧记录、失败记录与 Web 保持不可点。查看器支持多图 `PageView` 左右滑动与双指缩放、视频播放 / 暂停 / 拖动 / 全屏（沉浸式系统栏）、音频播放 / 暂停 / 拖动，多成品时顶部用
  `PixelChoiceChip` 切换；同一时间只保留一个播放控制器，离开页面或切后台暂停并释放，文件被移动 / 删除时显示“文件已不存在或无法打开”并可重试。新增 `PixelSlider` 与 `PixelChoiceChip` 原子组件、`pause` / `fullscreen` / `fullscreenExit` 主题图标，均走 token。

- **测试与交付**：新增查看器 widget 测试、媒体查看器 golden、存储与原生通道可播放位置测试、任务 / 历史 JSON 往返与 SQLite v1→v2 迁移测试；新增依赖 `video_player` 与 `just_audio`，APK / Web 体积变化由 CI 报告。Android 不新增存储权限；文件位置只在安装期内由本应用读取。

**后果**：升级后新完成的下载任务可从历史直接回放视频、图片与独立音频，旧记录因没有保存位置仍不可回放，Web 不提供回放入口；若用户在文件管理器移动或删除成品，查看器会提示缺失而不是崩溃。APK 体积因 Media3 / ExoPlayer 库有所增加（CI 实测），但解码复用系统 / 平台播放器，不额外打包 libmpv 或转码器。
---

## ADR-0061 下载任务卡统一解析结果头部并按已下载类型显示按钮

**背景**：下载任务页的进行中 / 已暂停卡片只有标题、平台等文字与进度条，已结束历史是面板内的紧凑列表行；解析结果卡已有封面、类型 / 平台 / 时长徽标、标题与作者的完整头部。用户希望所有下载任务卡统一使用解析结果的头部，底部左侧显示下载文件数与总体积，底部右侧只显示已下载的 `图片` / `音频` / `视频` 按钮；并明确一个视频 / 音频 /
图片各算一个文件，几张图片算几个文件。历史记录此前没有保存封面、作者、时长，文件夹任务的历史文件数也只记录了文件夹路径（显示 1 个文件）。

**决定**：

- **共享头部**：把 `MediaResultCard` 的头部抽成 `MediaSummaryHeader`（`PixelThumb` 封面、`PixelBadge` 类型 / 平台 / 时长、标题、作者），解析结果卡、进行中 / 已暂停任务卡、已完成 / 失败 / 取消历史卡共用；封面尺寸、徽标、标题层级与作者样式全部沿用主题 token。
- **历史快照与迁移**：`MediaHistoryEntry` 增加可选 `author` / `durationMs` / `cover` / `coverHeaders`，任务完成时从 `task.plan` 与 `imageHeadersFor(plan)` 快照；SQLite `media_history` 升到 schema v3，新增可空
  `author` / `duration_ms` / `cover` / `cover_headers` 列，v1 / v2 库 `ALTER TABLE` 迁移且不重导旧 JSON；旧记录缺字段时以占位封面、无作者 / 时长兜底，仍用现有标题 / 平台 / 类型展示。
- **文件计数**：新增 `MediaTask.savedFiles`（随任务 JSON 持久化）并在单个发布加 1、文件夹发布加实际成品数；`downloadedFileCount` 与历史 `downloadedFileCount` 优先使用实际成品数（旧记录有 `playables` 时按 `playables.length`，否则回退
  `files`），保证视频 + 音频 + 封面显示 3 个文件、多张图片按张计数，而不是文件夹只显示 1 个文件。
- **任务卡布局**：
  - 进行中 / 已暂停：共享头部 + 进度条 + 状态 / 片段范围 / 警告 + 已有文件统计（如有）+ 暂停 / 继续 / 取消，不再显示逐个文件路径。
  - 已完成历史卡改为独立 `PixelPanel`（不再是单面板内的 `PixelListRow`）：头部下方左侧 `PixelWell` 显示 `N 个文件 · X MB`，右侧按截图顺序只显示已下载类型的紧凑 `PixelButton`（`图片` / `音频` / `视频`，通过 `PixelButton.compact` 收窄水平内边距）；
    点击类型按钮打开 `MediaViewerPage` 的新增 `initialIndex` 定位到该类型第一个成品，点击卡片其他区域打开默认首个成品；无 `playables` 的旧记录只显示统计、不显示类型按钮也不可点。
  - 失败 / 取消：同头部并显示 `失败` / `已取消` 状态文案，已有统计保留，不显示类型按钮。
- **测试与文档**：新增 `tasks_page_test.dart` 覆盖头部 / 统计 / 类型按钮顺序与过滤 / 按类型打开 / 文件夹计数 / 旧记录 / 失败取消 / 进行中卡片；更新 SQLite v1→v3、v2→v3 迁移与历史 / 任务 JSON 往返测试；更新 `docs/testing.md`、架构、兼容性与 golden（更新
  `tasks.png` 并人工确认）。

**后果**：下载任务页视觉与解析结果卡一致，完成卡可直接看到文件数与体积并通过类型按钮直达对应播放器；文件夹任务的显示文件数修正为实际成品数，旧记录通过占位信息自然降级。新增字段均为可选列 / 字段，旧数据库与旧 JSON 兼容，不新增依赖。

> 后续调整：ADR-0062 把底部统计改为纯文本小字，并让类型按钮只传入对应类型、移除播放页的跨类型选项。

---

## ADR-0062 任务卡统计改为纯文本，播放页按类型单一展示

**背景**：ADR-0061 把下载任务卡底部统计做成 `PixelWell`（有边框和底色，视觉上像按钮），并使用 `t.type.body`，与右侧紧凑按钮字号相同；用户希望统计只是说明文字，字号比按钮小一级，不要做成按钮图样。同时，类型按钮打开查看器时仍传入完整 `playables` 列表，播放页顶部显示跨类型的 `视频` / `音频` /
`图片` 选项；用户希望点击哪个类型按钮就只看该类型内容，播放页不再出现跨类型选项。

**决定**：

- **底部统计**：`_DownloadFooter` 去掉 `PixelWell`，只保留一个左对齐 `Text`；样式用 `t.type.caption`（按钮 `t.type.button` 的下一级 L5），颜色用 `t.colors.label`，单行显示 `N 个文件 · X MB`，不加边框、底色或按钮内边距。进行中 / 已完成 / 失败 /
  取消卡片共用。有类型按钮时统计占左侧剩余宽度，按钮组整体贴卡片右边缘（`视频` 靠最右，`音频` / `图片` 依次向左），不再紧跟统计文字。
- **类型过滤**：任务卡点击 `图片` / `音频` / `视频` 按钮时，先按 `kind` 筛选 `playables`，只把同类型成品传给 `MediaViewerPage`；卡片空白区域仍打开默认首项所属类型。`MediaViewerPage` 移除 `initialIndex`，不再依赖完整列表定位。
- **查看器**：删除顶部跨类型 `PixelChoiceChip` 切换条；多图继续用 `PageView` 左右滑动 + 双指缩放，同一类型有多个视频 / 音频时显示紧凑的「上一项 / 下一项」和 `1 / N` 计数。查看器只接收单一类型列表，旧记录 / 失败 / 取消仍不提供入口。
- **测试与文档**：更新 `tasks_page_test.dart` 与 `media_viewer_page_test.dart`，覆盖统计纯文本 / 字号、类型过滤、无跨类型选项、同类型多视频切换与多图翻页；更新 `tasks.png` / `media_viewer.png` golden，并同步架构、测试、兼容性、计划与 AGENTS 文档。

**后果**：底部统计回到辅助信息层级，不再与右侧按钮争夺视觉重量；类型按钮的语义变成“只看这一类”，查看器不再出现混合类型切换。同类型多视频 / 音频仍可逐项切换，多图仍可滑动，不新增依赖或存储字段。
