# 系统与平台能力

系统集成、权限、Web 能力、存储选择与原生通道协议。矩阵概览见 [`../capabilities.md`](../capabilities.md)，接口签名见 [`interfaces.md`](interfaces.md)。

## 系统能力明细

### 播放器系统手势、画中画与后台播放

已实现：`chengyu/player_system` 窗口亮度、系统媒体音量与画中画（`isPictureInPictureSupported` / `enterPictureInPicture`，原生 `onPictureInPictureModeChanged` 经 `pipChanged` 回调 Dart）；`PlayerSystem` 另提供锁竖屏 / 锁横屏 / 恢复默认朝向 / 沉浸式系统栏（仅能力层调用 `SystemChrome`，页面不直接碰）。画中画仅 Android 8+ 且设备支持时显示入口。Android `MediaPlaybackService`（`foregroundServiceType=mediaPlayback`）与 `chengyu/background_playback` 提供后台播放保活与常驻通知（播放 / 暂停 / 停止），通知动作同进程回传 `action` 给 Dart 会话；服务不持有播放器，开关默认关闭并持久化，通知需 Android 13+ `POST_NOTIFICATIONS`，无权限时静默降级。

### 字幕编码与视频抽帧

已实现：`chengyu/text_codec` 使用 Android 内置字符集解码 GB18030 / Big5 外挂字幕（Base64 字节 + 编码名 → 文本，失败回 `.error`）；`chengyu/video_frames` 用 `MediaMetadataRetriever` 提供进度条预览帧 `loadFrame` 与精确截图 `captureFrame`（后者应用滤镜色彩矩阵 / 伽马 / 锐化并输出 JPEG 95），只读本地文件 / MediaStore URI，失败返回 null。

### 下载目录选择

- **Android**：已实现：系统文件夹选择器，仅 Download 内目录
- **iOS**：不支持（隐藏按钮）
- **Web**：不支持
- **降级 / 备注**：隐藏目录与并发设置，保留直接保存说明

### 通知

- **Android**：已实现：前台服务 + 进度 / 完成
- **iOS**：计划
- **Web**：不支持
- **降级 / 备注**：无通知，界面内提示

### 本地 SQLite

- **Android**：已实现：sqflite（系统 SQLite），历史库 `chengyu.db`
- **iOS**：计划：sqflite
- **Web**：不提供
- **降级 / 备注**：虚拟文件层持久化 JSON 历史

### 文件选择

- **Android**：已实现：SAF（单选 / 多选 / 文件夹）+ HTML 分享目标
- **iOS**：计划：UIDocumentPicker
- **Web**：已实现：`<input type=file>`（多选 ≤20）
- **降级 / 备注**：取消时返回空；不支持分享来源

### 主题包字体

- **Android**：主题色板 + 系统 / 内置像素字体
- **iOS**：计划
- **Web**：已实现：虚拟文件层 + FontLoader
- **降级 / 备注**：存储不可用时降级为会话内有效

### 剪贴板

- **Android**：已实现
- **iOS**：计划
- **Web**：已实现：Clipboard API
- **降级 / 备注**：无权限时手动粘贴

### 系统返回 / 回桌面

- **Android**：已实现：书签目录逐级回退 + 根页面二次确认后 `moveTaskToBack`
- **iOS**：计划：保持系统默认
- **Web**：保持浏览器后退
- **降级 / 备注**：不支持平台不拦截

## Web 细节（已实现）

- 解析：同源 `POST /api/direct`，请求带同源 Cookie；`DirectApiParseEngine` 把 `DirectResult` 映射为 `MediaPlan`，保留错误码、超时与取消及全部视频档位 / 宽高 / 编码 / 码率（音频抽轨项在 Web 不可选）；不加载本地 Dart 解析器或本地 JS 引擎
- 持久化：`WebAppFiles` 把 `/app/...` 虚拟路径映射到 OPFS（不可用时 IndexedDB，再不行会话内存），保存设置、书签 / 回收站、JSON 草稿、主题状态 / `.tooltheme` / 字体背景、任务与历史；历史里的可回放位置不写入，查看器入口在 Web 不可用（`playback_stub` 不支持）；
  首页「音乐」模块与磁贴随 `PlaybackEngine.supported == false` 隐藏
- 历史：Web 的 `LocalDatabase` 返回 null，解析 / 下载历史继续用 JSON sink；暂不引入 `sqflite_common_ffi_web`
- 下载：Web 直接保存模式，`BrowserDownloader` 对可跨域 `fetchUrl` 且 ≤64 MB 的资源 fetch 成 Blob 后用 `<a download>` 保存；已知 / 实际超过 64 MB 或只有 `url` 的资源新标签打开（`rel=noreferrer noopener`）；抖音 play 地址可经同源
  `/api/edge-redirect` 跟 302；多张可跨域图片支持打包 ZIP；结果卡标注「将打开链接」与不可保存原因。没有后台任务、暂停续传、合流 / 抽轨或通知；大文件不进内存
- 账号：同源 HttpOnly Cookie 会话（`chengyu_sid`），`CookieSyncApi` 的请求带 `credentials: include`，不把 Token 写入浏览器存储；平台 Cookie 与第三方兜底录入隐藏，Cookie 同步按钮禁用
- 主题：主题包字体与资源存虚拟文件；不可用时降级为会话内 `FontLoader`
- PWA：自定义 `web/sw.js` 预缓存应用壳、入口网络优先、静态资源 stale-while-revalidate、激活时清理旧缓存；自定义 `web/flutter_bootstrap.js` 不注册 Flutter 已废弃的默认 SW（使用 `/sw.js` 路径）；`web/_worker.js` 负责同源 `/api/*` 代理与
  `/api/edge-redirect`；`web/_headers` 让入口文件 `no-cache`
- 构建：`flutter build web --release --no-web-resources-cdn` 把 CanvasKit 放本地以支持离线；CI 报告 Web 体积。Flutter 引擎（JS + 本地 CanvasKit wasm）使首屏 gzip 高于此前 2 MB 观察线，需要持续观察并在改动时报告原因

## 权限

| 能力           | Android                                                                                                                                                                                                                     | iOS                                            |
| -------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------- |
| 通知           | `POST_NOTIFICATIONS`（13+）                                                                                                                                                                                                 | 请求授权                                       |
| 前台服务       | `FOREGROUND_SERVICE_DATA_SYNC`（下载）、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`（后台播放）                                                                                                                                     | 不需要                                         |
| 保存文件       | Android 11+ 不需要；Android 10 首次下载时申请 `WRITE_EXTERNAL_STORAGE`（`maxSdkVersion=29`）；选择下载文件夹走系统选择器，仅支持 Download 内目录                                                                            | 不需要（分享）                                 |
| 下载历史回放   | 不新增权限：只读本应用保存到下载目录的文件（自有路径或 MediaStore URI）；文件被移动 / 删除时提示                                                                                                                            | 计划：读取 App Documents 自有文件              |
| 视频播放增强   | `MODIFY_AUDIO_SETTINGS`（均衡器挂载音频会话）；画中画使用 `android.software.picture_in_picture` 可选特性（Android 8+，无运行时权限）；后台播放通知使用 `POST_NOTIFICATIONS`（Android 13+，可选）与 `mediaPlayback` 前台服务 | 计划：AVPlayer 能力待评估                      |
| 公共音乐播放器 | 不新增权限：播放下载历史与本地音乐；音频焦点由系统媒体会话承担；切后台暂停                                                                                                                                                  | 计划：同一音频能力接 AVPlayer / AVAudioSession |
| 本地音乐库     | 全部音乐模式：Android 13+ `READ_MEDIA_AUDIO`，Android 10–12 `READ_EXTERNAL_STORAGE`；指定文件夹模式用系统 SAF 文件夹选择器，不需要音频权限                                                                                  | 计划：系统音乐库 / 文件选择授权                |
| 分享导入       | 不新增权限：`text/html` / `application/xhtml+xml` 的 `SEND` / `SEND_MULTIPLE` 只接收 `content://` 临时授权 URI                                                                                                              | 不需要                                         |

权限申请只在**用户触发对应动作**时发起，不在启动时批量弹窗。

## 原生通道协议

方法名与参数键在 Kotlin 各通道的 `CHANNEL` / `METHOD_*` / `ARG_*` 常量里定义；Dart 侧由 `test/capabilities/native_channel_contract_test.dart` 锁定。Swift 以后实现同名通道时按此表遵守参数名、返回值和错误码（不影响业务层）。

### `chengyu/files`

| 方法                            | 参数                                                                | 返回                                                                                   | 错误码                                      |
| ------------------------------- | ------------------------------------------------------------------- | -------------------------------------------------------------------------------------- | ------------------------------------------- |
| `publicDownloadsDir`            | 无                                                                  | `String`：公共 Download 绝对路径                                                       | 无                                          |
| `requestPublicDownloadsAccess`  | 无                                                                  | `bool`：是否已获得直写权限                                                             | 无（内部异常按失败处理；Android 10 弹权限） |
| `pickDownloadFolder`            | 无                                                                  | `String?`：相对 Download 文件夹（`""` 为根）；取消 `null`                              | `BUSY`、`PICK_FAILED`、`UNSUPPORTED_DIR`    |
| `saveToDownloads`               | `path: String`、`fileName: String`、`folder?: String`               | `String`：保存后的展示路径（如 `Download/<folder>/<name>`）                            | `BAD_ARGS`、`SAVE_FAILED`                   |
| `saveToDownloadsDetailed`       | 同 `saveToDownloads`                                                | `Map`：`{displayPath, files: [{fileName, uri}]}`；`uri` 为 MediaStore `content://` URI | `BAD_ARGS`、`SAVE_FAILED`                   |
| `saveFolderToDownloads`         | `folder: String`、`folderName: String`、`files: [{path, fileName}]` | `String`：同名文件夹展示路径                                                           | `BAD_ARGS`、`SAVE_FAILED`                   |
| `saveFolderToDownloadsDetailed` | 同 `saveFolderToDownloads`                                          | `Map`：`{displayPath, files: [{fileName, uri}]}`，按传入顺序返回实际文件名与 URI       | `BAD_ARGS`、`SAVE_FAILED`                   |
| `readMediaBytes`                | `uri: String`（仅 `content://media/...`）                           | `Uint8List`：读取媒体字节（图片回放用），上限 64 MB                                    | `BAD_ARGS`、`READ_FAILED`                   |
| `pickFile`                      | 无                                                                  | `String?`：Base64 文件内容；取消 `null`；上限 32 MB                                    | `BUSY`、`PICK_FAILED`                       |
| `pickFiles`                     | 无                                                                  | `List<Map>`：`{name, data(Base64) / error}`；取消空列表；最多 20 个、批量合计 16 MB    | `BUSY`、`PICK_FAILED`、`TOO_MANY_FILES`     |
| `takeSharedFiles`               | 无                                                                  | 同 `pickFiles`；只返回并清空尚未消费的分享 `content://` URI                            | `TOO_MANY_FILES`（超过 20 个时整批拒绝）    |

### `chengyu/app`

| 方法               | 参数 | 返回 | 备注                                                |
| ------------------ | ---- | ---- | --------------------------------------------------- |
| `moveToBackground` | 无   | 无   | Android `Activity.moveTaskToBack(true)`；不结束进程 |

### `chengyu/notify`

| 方法                | 参数                                                               | 返回 | 备注 / 错误码                     |
| ------------------- | ------------------------------------------------------------------ | ---- | --------------------------------- |
| `requestPermission` | 无                                                                 | 无   | Android 13+ 申请通知权限          |
| `start`             | `title: String`、`text: String`、`progress: double`、`color?: int` | 无   | 启动前台服务；无错误返回          |
| `update`            | 同 `start`                                                         | 无   | 更新进行中通知                    |
| `finish`            | `title: String`、`text: String`、`ok: bool`、`color?: int`         | 无   | 完成 / 失败通知并停止前台服务     |
| `stop`              | 无                                                                 | 无   | 停止前台服务                      |
| `openDownloads`     | 无                                                                 | 无   | 打开系统下载界面；iOS / Web no-op |

### `chengyu/vault`

| 方法      | 参数                                | 返回                  | 错误码                                    |
| --------- | ----------------------------------- | --------------------- | ----------------------------------------- |
| `loadAll` | 无                                  | `Map<String, String>` | `VAULT_FAILED`（Dart 侧按空处理）         |
| `save`    | `platform: String`、`value: String` | 无                    | `BAD_ARGS`、`VAULT_FAILED`                |
| `remove`  | `platform: String`                  | 无                    | `BAD_ARGS`、`VAULT_FAILED`（Dart 侧忽略） |

### `chengyu/ffmpeg`

| 方法  | 参数                 | 返回                          | 错误码                                                                     |
| ----- | -------------------- | ----------------------------- | -------------------------------------------------------------------------- |
| `run` | `args: List<String>` | `{code: int, output: String}` | `BAD_ARGS`、`FFMPEG_FAILED`（Dart 映射为 `MergeFailure('FFMPEG_FAILED')`） |

Android 实现还会在 `chengyu/ffmpeg.run` 中拒绝任何参数里指向允许路径（应用私有目录 / 公共 Download 隐藏任务目录）之外的绝对路径；新平台实现必须保留同等边界检查。

### `chengyu/player_system`

| 方法                          | 参数                   | 返回                 | 错误码       |
| ----------------------------- | ---------------------- | -------------------- | ------------ |
| `getBrightness`               | 无                     | `double`（0.05–1）   | 无           |
| `setBrightness`               | `value: double`        | 无                   | `BAD_ARGS`   |
| `resetBrightness`             | 无                     | 无                   | 无           |
| `getVolume`                   | 无                     | `double`（0–1）      | 无           |
| `setVolume`                   | `value: double`        | 无                   | `BAD_ARGS`   |
| `isPictureInPictureSupported` | 无                     | `bool`               | 无           |
| `enterPictureInPicture`       | `aspectRatio?: double` | `bool`：是否成功进入 | `PIP_FAILED` |

原生回调 `pipChanged {active: bool}` 在 `MainActivity.onPictureInPictureModeChanged` 时触发，Dart 侧映射为 `PlayerSystem.pictureInPictureChanges`。

### `chengyu/media3_player`

| 方法                   | 参数                                                                                         | 返回                                                                                                                                                                                                                                                          | 错误码                      |
| ---------------------- | -------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------- |
| `create`               | `uri: String`、`contentType: String`（`file` / `content` / `remote*`）                       | `{playerId: int, textureId: int}`                                                                                                                                                                                                                             | `BAD_ARGS`、`PLAYER_ERROR`  |
| `getState`             | `playerId`                                                                                   | `Map`：`initialized / playing / buffering / completed / positionMs / durationMs / bufferedEndMs / speed / volume / width / height / rotationDegrees / decoderName / equalizerSupported / audioTracks / subtitleTracks / cues / cueDetails / chapters / error` | `NO_PLAYER`、`PLAYER_ERROR` |
| `play` / `pause`       | `playerId`                                                                                   | 无                                                                                                                                                                                                                                                            | `NO_PLAYER`、`PLAYER_ERROR` |
| `seek`                 | `playerId`、`positionMs: int`                                                                | 无                                                                                                                                                                                                                                                            | `BAD_ARGS`、`NO_PLAYER`     |
| `setSpeed`             | `playerId`、`speed: double`                                                                  | 无                                                                                                                                                                                                                                                            | `BAD_ARGS`、`NO_PLAYER`     |
| `setVolume`            | `playerId`、`volume: double`                                                                 | 无                                                                                                                                                                                                                                                            | `BAD_ARGS`、`NO_PLAYER`     |
| `selectAudioTrack`     | `playerId`、`trackId: String?`（`null` 恢复自动）                                            | 无                                                                                                                                                                                                                                                            | `NO_PLAYER`                 |
| `selectSubtitleTrack`  | `playerId`、`trackId: String?`（`null` 关闭字幕）                                            | 无                                                                                                                                                                                                                                                            | `NO_PLAYER`                 |
| `addSubtitle`          | `playerId`、`path: String`、`label?`、`language?`、`mimeType?`                               | `{id: String}`                                                                                                                                                                                                                                                | `BAD_ARGS`、`NO_PLAYER`     |
| `setVideoFilter`       | `playerId`、`brightness`、`contrast`、`saturation`、`hue`、`gamma`、`sharpen`（均 `[-1,1]`） | 无                                                                                                                                                                                                                                                            | `NO_PLAYER`                 |
| `setEqualizer`         | `playerId`、`enabled: bool`、`bands: List<double>`（5 段）                                   | 无                                                                                                                                                                                                                                                            | `NO_PLAYER`                 |
| `setDecoderPreference` | `playerId`、`preference: auto / hardware / software`                                         | 无                                                                                                                                                                                                                                                            | `NO_PLAYER`                 |
| `dispose`              | `playerId`                                                                                   | 无                                                                                                                                                                                                                                                            | `NO_PLAYER`                 |

`getState` 中音轨项为 `{id, label, language, codec, channels, selected}`，字幕轨项为 `{id, label, language, external, selected}`，`cues` 为当前字幕文本数组，`cueDetails` 为 `{text, foregroundColor?, backgroundColor?, bold?, italic?, underline?}` 数组，`chapters` 为 `{title, startMs, endMs}` 数组（仅本地文件解析），`error` 为 `{code, message}`（Dart 侧经 `MediaPlaybackFailure.fromCode` 归类）。

### `chengyu/video_frames`

| 方法           | 参数                                                                                                                              | 返回                                    | 错误码 |
| -------------- | --------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------- | ------ |
| `loadFrame`    | `location: String`、`contentUri: bool`、`timeMs: int`、`width: int`、`height: int`                                                | `Uint8List?`：JPEG 预览帧；失败 `null`  | 无     |
| `captureFrame` | 同 `loadFrame` 的 `location / contentUri / timeMs`，另带 `brightness / contrast / saturation / hue / gamma / sharpen`（`[-1,1]`） | `Uint8List?`：JPEG 95 截图；失败 `null` | 无     |

### `chengyu/background_playback`

| 方法     | 参数                                             | 返回 | 备注                                           |
| -------- | ------------------------------------------------ | ---- | ---------------------------------------------- |
| `start`  | `title: String`、`text: String`、`playing: bool` | 无   | 启动 `MediaPlaybackService` 前台服务并展示通知 |
| `update` | 同 `start`                                       | 无   | 更新标题 / 集数 / 播放态                       |
| `stop`   | 无                                               | 无   | 停止前台服务与通知                             |

原生回调 `action {String: play|pause|stop}` 由 `MediaPlaybackActionReceiver` 经 `PlaybackNotificationBridge` 同进程发给 Flutter，Dart 侧映射为 `BackgroundPlaybackAction`。

### `chengyu/text_codec`

| 方法     | 参数                                                                   | 返回               | 错误码                                        |
| -------- | ---------------------------------------------------------------------- | ------------------ | --------------------------------------------- |
| `decode` | `bytes: String`（Base64）、`encoding: String`（如 `gb18030` / `big5`） | `String`：解码文本 | `DECODE_FAILED`（Dart 侧回退纯 Dart Latin-1） |
