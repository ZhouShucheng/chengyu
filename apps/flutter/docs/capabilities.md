# 平台能力矩阵

一份 UI 代码，但**不是一份能力**。差异全部收敛到 `lib/capabilities/`，`features` 只调接口。

**Android 最低 API 29（Android 10）**：Android 11+ 直接写所选公共下载目录（默认 `Download/chengyu/`）里的隐藏任务子目录 `.tbx-<taskId>/`（FUSE），完成时改名到下载目录；Android 10 首次下载时申请旧存储权限，不可直写时回退 `MediaStore` 复制；下载目录可用系统文件夹选择器改为 Download 内的其他文件夹；通知渠道（26+）天然存在。

媒体下载存储通过平台中立的 `DownloadStorage` 接入：Android 使用公共 Download 直写 / `MediaStore` 回退，iOS 计划使用 App Documents（可暴露到「文件」App），Web 不支持应用内下载。共享层只保存相对文件夹名，不拼接 `Download/...` 路径或写 Android 文案。

## 1. 矩阵

Android 的 Phase 2–4 能力已落地；iOS / Web 的「计划」项按 Phase 6 / 7 补。

| 能力              | Android                                                      | iOS                                | Web                       | 降级行为                       |
| ----------------- | ------------------------------------------------------------ | ---------------------------------- | ------------------------- | ------------------------------ |
| 解析              | 已实现：本地 Dart 解析器                                     | 计划：同一份 Dart 解析器           | 计划：同源 `/api/direct`  | Web 解析 Phase 7 才接入        |
| HTTP              | 已实现：`dart:io HttpClient`                                 | 计划：同                           | 计划：编译为 fetch        | 无                             |
| 后台下载          | 已实现：分块 / 断点 + 前台服务                               | 计划：URLSession 后台              | 不支持                    | 只做前台单流；离开页面即停     |
| 断点续传          | 已实现                                                       | 计划                               | 不支持                    | 隐藏续传入口                   |
| 合流 / 抽轨       | 已实现：ffmpeg（默认组件）                                   | 计划：AVFoundation                 | 不支持                    | 隐藏「下载并合并」，引导新标签 |
| 保存到相册/下载   | 已实现：公共 Download 直写 / MediaStore 回退                 | 计划：App Documents（「文件」App） | 计划：浏览器下载          | 平台原生行为                   |
| 下载目录选择      | 已实现：系统文件夹选择器，仅 Download 内目录                 | 不支持（隐藏按钮）                 | 不支持                    | 保留「恢复默认」               |
| 通知              | 已实现：前台服务 + 进度 / 完成                               | 计划                               | 不支持                    | 无通知，界面内提示             |
| 凭据              | 已实现：AndroidKeyStore AES-GCM                              | 计划：Keychain                     | 不提供                    | 提示「凭据仅本机保存」         |
| 本地 SQLite       | 已实现：sqflite（系统 SQLite），历史库 `toolbox.db`          | 计划：sqflite                      | 不提供                    | 历史退回 JSON 存储 / 空列表    |
| 文件选择          | 已实现：SAF（单选 / 多选 / 文件夹）+ HTML 分享目标           | 计划：UIDocumentPicker             | 计划：`<input type=file>` | 取消时返回空                   |
| 账号 / 同步       | 已实现：Bearer + 书签 / Cookie                               | 计划：Bearer                       | 计划：同源 Cookie         | Web 同步在 Phase 7             |
| 主题包字体        | 主题色板 + 系统 / 内置像素字体                               | 计划                               | 计划                      | 会话内有效                     |
| 剪贴板            | 已实现                                                       | 计划                               | 计划：Clipboard API       | 无                             |
| 系统返回 / 回桌面 | 已实现：书签目录逐级回退 + 根页面二次确认后 `moveTaskToBack` | 计划：保持系统默认                 | 保持浏览器后退            | 不支持平台不拦截               |

## 2. 接口

```dart
abstract interface class Downloader {
  Future<DownloadResult> download(
    DownloadRequest request, {
    DownloadProgress? onProgress,
    CancelToken? cancel,
  });
  Future<void> cleanup(String targetPath);
}

abstract interface class DownloadStorage {
  bool get supportsFolderPicker;
  String displayPath(String folder);
  Future<String?> pickFolder();
  Future<String?> prepareWorkspace(String folder);
  Future<String> publish(String sourcePath, String fileName, String folder);
  Future<void> cleanupTaskWork(String folder, String taskId);
  Future<void> cleanupOrphans(String folder, Set<String> keepIds);
}

abstract interface class MediaMerger {
  bool get supported;
  Future<void> merge({
    required String video,
    required String audio,
    required String output,
  });
  Future<void> extractAudio({required String video, required String output});
  Future<String> version();
}

abstract interface class TaskNotifier {
  Future<void> requestPermission();
  Future<void> start({
    required String title,
    required String text,
    required double progress,
    int? color,
  });
  Future<void> update({
    required String title,
    required String text,
    required double progress,
    int? color,
  });
  Future<void> finish({
    required String title,
    required String text,
    required bool ok,
    int? color,
  });
  Future<void> stop();
  Future<void> openDownloads();
}

abstract interface class CredentialVault {
  bool get supported;
  Future<Map<String, String>> loadAll();
  Future<void> save(String platform, String value);
  Future<void> remove(String platform);
}

abstract interface class AppFiles {
  Future<String> supportDir();
  Future<String> downloadsDir();
  Future<String?> readText(String path);
  Future<void> writeText(String path, String content);
  Future<void> writeBytes(String path, List<int> bytes);
  Future<List<int>?> pickFile();
  Future<String> saveToDownloads(String sourcePath, String fileName);
  Future<void> deleteFile(String path);
  Future<void> createZip(String zipPath, Map<String, String> entries);
  Future<int?> fileSize(String path);
  Future<List<String>> listSubdirs(String path);
  Future<void> deleteDir(String path);
}

class PickedFile {
  final String name;
  final List<int>? bytes;
  final String? error;
}

abstract interface class MultiFilePicker {
  Future<List<PickedFile>> pickFiles();
}

abstract interface class SharedFileSource {
  Future<List<PickedFile>> takeSharedFiles();
}

abstract interface class SystemNavigation {
  bool get supportsDoubleBackToHome;
  Future<void> moveToBackground();
}

abstract interface class SqlExecutor {
  Future<void> execute(String sql, [List<Object?> arguments = const []]);
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> arguments = const [],
  ]);
}

abstract interface class LocalDatabase implements SqlExecutor {
  Future<T> transaction<T>(Future<T> Function(SqlExecutor txn) action);
  Future<void> close();
}

abstract interface class CoverProbe {
  Future<CoverInfo?> probe(String url, {Map<String, String> headers = const {}});
}

abstract interface class ParseEngine {
  Future<MediaPlan> resolve(String input, {
    ParseOptions options = const ParseOptions(),
    CancelToken? cancel,
  });
  Future<void> close();
}

abstract interface class ParseTransport {
  Future<ParseHttpResponse> send(ParseHttpRequest request);
  Future<void> close();
}

abstract interface class ParseStateStore {
  Map<String, dynamic> snapshot();   // 解析前注入
  void update(Map<String, dynamic> state);  // 解析后回写
}
```

下载的暂停 / 取消都由 `CancelToken` 表达：`pause()` 保留 `.part` 分块，`cancel()` 在任务结束时清理。

`CoverProbe` 在解析完成后异步读封面开头 64 KB：总大小来自 `Content-Range` / `Content-Length`，宽高从 JPEG / PNG / GIF / WebP 文件头解析；失败返回 null，界面只显示已有字段。Web 端图片没有 CORS，使用 stub 不探测。

`AppFiles` 覆盖应用目录、文本原子写、单文件选择、保存到平台对外位置（书签 HTML / 主题包等）与通用 `createZip`。可选能力 `MultiFilePicker` 让系统文件选择器一次返回多个文件，`SharedFileSource` 消费其他 App 分享进来的 HTML 文件（Android 由 `MainActivity` 接收 `SEND` / `SEND_MULTIPLE`，按次消费不落盘）；两者都返回带文件名与读取错误的 `PickedFile`，不支持时分别退回 `pickFile` / 空列表。`LocalDatabase` 是本地 SQLite 能力：Android / iOS 用 `sqflite` 系统 SQLite，数据库文件 `<support>/toolbox.db`，功能层只写 SQL 并自行用 `PRAGMA user_version` 做迁移；Web 工厂返回 null，解析 / 下载历史退回 JSON sink，设置 / 主题 / 书签 / 账号 / 未完成任务仍用 JSON 文件。`DownloadStorage` 单独描述媒体下载存储：`folder` 是相对文件夹名（空串表示存储根，默认 `chengyu`），由共享层 `normalizeDownloadFolder` 规范化；`displayPath`、`supportsFolderPicker`、工作区准备、成品发布与清理都由能力层决定。可选的 `FolderDownloadStorage.publishFolder` 把多个成品放进 `<folder>/<同名文件夹>/`（Android 直写移动，失败或私有工作区时由 `saveFolderToDownloads` 走 MediaStore 回退），不支持的能力层可退回逐个 `publish`。Web 没有应用目录，`prepareWorkspace` 返回 null。

## 3. 降级规则

UI **不按平台分叉**，按能力分叉：

```dart
if (!capabilities.merge.supported) {
  // 只显示「在新标签打开」，并说明原因
}
if (!capabilities.downloader.background) {
  // 提示「离开页面会中断，建议保持前台」
}
```

规则：

- 能力不可用时**隐藏或置灰**入口，不弹错误
- 降级必须给一句话原因，不能静默少一个按钮
- 同一页面在三端不能出现结构差异，只能出现入口差异

## 4. Web 细节（Phase 7 计划）

- 下载用 Blob + `<a download>`；> 64 MB 直接新标签打开，不进内存
- 没有合流：B 站 DASH 只选视频时无法合入音轨，会保存无声视频并提示；音频仍作为独立下载项提供
- 主题包字体存 OPFS；不可用时降级为会话内 `FontLoader`
- 浏览器不能直连平台接口（无 CORS），解析走同源 `/api/direct`，不加载本地 Dart 解析器
- 首屏预算 2 MB gzip，超了就砍功能而不是加包

## 5. 权限

| 能力     | Android                                                                                                                                          | iOS            |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------ | -------------- |
| 通知     | `POST_NOTIFICATIONS`（13+）                                                                                                                      | 请求授权       |
| 前台服务 | `FOREGROUND_SERVICE_DATA_SYNC`                                                                                                                   | 不需要         |
| 保存文件 | Android 11+ 不需要；Android 10 首次下载时申请 `WRITE_EXTERNAL_STORAGE`（`maxSdkVersion=29`）；选择下载文件夹走系统选择器，仅支持 Download 内目录 | 不需要（分享） |
| 分享导入 | 不新增权限：`text/html` / `application/xhtml+xml` 的 `SEND` / `SEND_MULTIPLE` 只接收 `content://` 临时授权 URI                                   | 不需要         |

权限申请只在**用户触发对应动作**时发起，不在启动时批量弹窗。

## 6. 下载存储行为矩阵

共享层只认识 `DownloadStorage` 与相对文件夹名。各平台实现必须满足下表，业务层（任务队列、任务执行器、设置页）不按平台分支。

| 行为                         | Android（已实现）                                                                                                                                                               | iOS（计划）                                                                       | Web（当前桩）                       |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- | ----------------------------------- |
| 存储根                       | 公共 `Download/`；默认文件夹 `chengyu`                                                                                                                                          | App Documents（通过「文件」App 可见）；默认文件夹 `chengyu`                       | 无应用目录                          |
| `supportsFolderPicker`       | `true`                                                                                                                                                                          | `false`（设置页隐藏「选择文件夹」按钮）                                           | `false`                             |
| `displayPath(folder)`        | 根 `Download/`；默认 `Download/chengyu/`；自定义 `Download/<folder>/`                                                                                                           | 根 `「文件」App/`；默认 `「文件」App/chengyu/`                                    | 根 `/`；文件夹 `<folder>/`          |
| `pickFolder()`               | `toolbox/files.pickDownloadFolder`；只接受 Download 内的 primary 目录，取消返回 null                                                                                            | 返回 null                                                                         | 返回 null                           |
| `prepareWorkspace(folder)`   | 优先 `Download/<folder>`（Android 11+ FUSE；Android 10 首次申请 `WRITE_EXTERNAL_STORAGE`）；不可直写时回退 `<support>/downloads`                                                | `Documents/<folder>`（空文件夹为 Documents 根）；无权限弹窗                       | 返回 null；任务报 `DOWNLOAD_FAILED` |
| 任务工作目录                 | `<workspace>/.tbx-<taskId>/`；旧版应用私有 `<support>/downloads/<taskId>/` 仅兼容清理                                                                                           | `<workspace>/.tbx-<taskId>/`                                                      | 无                                  |
| `publish(...)`               | 工作区在 `Download/<folder>` 时同目录改名并自动加 ` (1)`；否则回退 `toolbox/files.saveToDownloads` 写 `MediaStore.Downloads` 并带 `RELATIVE_PATH`；返回 `Download/...` 展示路径 | 同目录改名到 `Documents/<folder>/<文件名>`，同名加 ` (1)`，返回 `「文件」App/...` | 返回源路径                          |
| `cleanupTaskWork`            | 删除公共目录与私有目录里的 `.tbx-<taskId>/`，并兼容删除旧私有 `<taskId>/`                                                                                                       | 删除 `Documents/<folder>/.tbx-<taskId>/`                                          | 空操作                              |
| `cleanupOrphans`             | 清理公共目录隐藏 `.tbx-*`（仅默认文件夹时顺带删旧 `Download/.toolbox/`）与私有目录孤儿（含旧 `<taskId>/`）                                                                      | 清理 Documents 下的孤儿 `.tbx-*`                                                  | 空操作                              |
| `TaskNotifier.openDownloads` | 打开系统「下载」界面                                                                                                                                                            | no-op                                                                             | no-op                               |

iOS 尚未实现真实存储；`test/support/fake_ios_files.dart` 用 App Documents 根、无文件夹选择器、无公共 Download 直写的假实现，跑任务队列、取消清理、任务执行器与设置页测试，保证共享层不混入 Android 假设。iOS Swift / Dart 实现只需满足同一 `DownloadStorage` 契约，不修改 `features/` 业务。

## 7. 原生通道协议

方法名与参数键在 Kotlin 各通道的 `CHANNEL` / `METHOD_*` / `ARG_*` 常量里定义；Dart 侧由 `test/capabilities/native_channel_contract_test.dart` 锁定。Swift 以后实现同名通道时按此表遵守参数名、返回值和错误码（不影响业务层）。

### `toolbox/files`

| 方法                           | 参数                                                  | 返回                                                                                | 错误码                                      |
| ------------------------------ | ----------------------------------------------------- | ----------------------------------------------------------------------------------- | ------------------------------------------- |
| `publicDownloadsDir`           | 无                                                    | `String`：公共 Download 绝对路径                                                    | 无                                          |
| `requestPublicDownloadsAccess` | 无                                                    | `bool`：是否已获得直写权限                                                          | 无（内部异常按失败处理；Android 10 弹权限） |
| `pickDownloadFolder`           | 无                                                    | `String?`：相对 Download 文件夹（`""` 为根）；取消 `null`                           | `BUSY`、`PICK_FAILED`、`UNSUPPORTED_DIR`    |
| `saveToDownloads`              | `path: String`、`fileName: String`、`folder?: String` | `String`：保存后的展示路径（如 `Download/<folder>/<name>`）                         | `BAD_ARGS`、`SAVE_FAILED`                   |
| `pickFile`                     | 无                                                    | `String?`：Base64 文件内容；取消 `null`；上限 32 MB                                 | `BUSY`、`PICK_FAILED`                       |
| `pickFiles`                    | 无                                                    | `List<Map>`：`{name, data(Base64) / error}`；取消空列表；最多 20 个、批量合计 16 MB | `BUSY`、`PICK_FAILED`、`TOO_MANY_FILES`     |
| `takeSharedFiles`              | 无                                                    | 同 `pickFiles`；只返回并清空尚未消费的分享 `content://` URI                         | `TOO_MANY_FILES`（超过 20 个时整批拒绝）    |

### `toolbox/app`

| 方法               | 参数 | 返回 | 备注                                                |
| ------------------ | ---- | ---- | --------------------------------------------------- |
| `moveToBackground` | 无   | 无   | Android `Activity.moveTaskToBack(true)`；不结束进程 |

### `toolbox/notify`

| 方法                | 参数                                                               | 返回 | 备注 / 错误码                     |
| ------------------- | ------------------------------------------------------------------ | ---- | --------------------------------- |
| `requestPermission` | 无                                                                 | 无   | Android 13+ 申请通知权限          |
| `start`             | `title: String`、`text: String`、`progress: double`、`color?: int` | 无   | 启动前台服务；无错误返回          |
| `update`            | 同 `start`                                                         | 无   | 更新进行中通知                    |
| `finish`            | `title: String`、`text: String`、`ok: bool`、`color?: int`         | 无   | 完成 / 失败通知并停止前台服务     |
| `stop`              | 无                                                                 | 无   | 停止前台服务                      |
| `openDownloads`     | 无                                                                 | 无   | 打开系统下载界面；iOS / Web no-op |

### `toolbox/vault`

| 方法      | 参数                                | 返回                  | 错误码                                    |
| --------- | ----------------------------------- | --------------------- | ----------------------------------------- |
| `loadAll` | 无                                  | `Map<String, String>` | `VAULT_FAILED`（Dart 侧按空处理）         |
| `save`    | `platform: String`、`value: String` | 无                    | `BAD_ARGS`、`VAULT_FAILED`                |
| `remove`  | `platform: String`                  | 无                    | `BAD_ARGS`、`VAULT_FAILED`（Dart 侧忽略） |

### `toolbox/ffmpeg`

| 方法  | 参数                 | 返回                          | 错误码                                                                     |
| ----- | -------------------- | ----------------------------- | -------------------------------------------------------------------------- |
| `run` | `args: List<String>` | `{code: int, output: String}` | `BAD_ARGS`、`FFMPEG_FAILED`（Dart 映射为 `MergeFailure('FFMPEG_FAILED')`） |

Android 实现还会在 `toolbox/ffmpeg.run` 中拒绝任何参数里指向允许路径（应用私有目录 / 公共 Download 隐藏任务目录）之外的绝对路径；新平台实现必须保留同等边界检查。
