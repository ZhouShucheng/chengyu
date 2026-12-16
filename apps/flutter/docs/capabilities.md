# 平台能力矩阵

一份 UI 代码，但**不是一份能力**。差异全部收敛到 `lib/capabilities/`，`features` 只调接口。

**Android 最低 API 29（Android 10）**：Android 11+ 直接写所选公共下载目录（默认 `Download/工具箱/`）里的隐藏任务子目录 `.tbx-<taskId>/`（FUSE），完成时改名到下载目录；Android 10 首次下载时申请旧存储权限，不可直写时回退 `MediaStore` 复制；下载目录可用系统文件夹选择器改为 Download 内的其他文件夹；通知渠道（26+）天然存在。

## 1. 矩阵

Android 的 Phase 2–4 能力已落地；iOS / Web 的「计划」项按 Phase 6 / 7 补。

| 能力            | Android                                            | iOS                      | Web                       | 降级行为                       |
| --------------- | -------------------------------------------------- | ------------------------ | ------------------------- | ------------------------------ |
| 解析            | 已实现：本地 Dart 解析器                           | 计划：同一份 Dart 解析器 | 计划：同源 `/api/direct`  | Web 解析 Phase 7 才接入        |
| HTTP            | 已实现：`dart:io HttpClient`                       | 计划：同                 | 计划：编译为 fetch        | 无                             |
| 后台下载        | 已实现：分块 / 断点 + 前台服务                     | 计划：URLSession 后台    | 不支持                    | 只做前台单流；离开页面即停     |
| 断点续传        | 已实现                                             | 计划                     | 不支持                    | 隐藏续传入口                   |
| 合流 / 抽轨     | 已实现：ffmpeg（默认组件）                         | 计划：AVFoundation       | 不支持                    | 隐藏「下载并合并」，引导新标签 |
| 保存到相册/下载 | 已实现：公共 Download 直写 / MediaStore 回退       | 计划：分享 / 照片库      | 计划：浏览器下载          | 平台原生行为                   |
| 通知            | 已实现：前台服务 + 进度 / 完成                     | 计划                     | 不支持                    | 无通知，界面内提示             |
| 凭据            | 已实现：AndroidKeyStore AES-GCM                    | 计划：Keychain           | 不提供                    | 提示「凭据仅本机保存」         |
| 文件选择        | 已实现：SAF（`ACTION_OPEN_DOCUMENT` / 文件夹选择） | 计划：UIDocumentPicker   | 计划：`<input type=file>` | 取消时返回 null                |
| 账号 / 同步     | 已实现：Bearer + 书签 / Cookie                     | 计划：Bearer             | 计划：同源 Cookie         | Web 同步在 Phase 7             |
| 主题包字体      | 主题色板 + 系统 / 内置像素字体                     | 计划                     | 计划                      | 会话内有效                     |
| 剪贴板          | 已实现                                             | 计划                     | 计划：Clipboard API       | 无                             |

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

abstract interface class MediaMerger {
  bool get supported;
  Future<void> merge({
    required String video,
    required String audio,
    required String output,
  });
  Future<void> extractAudio({
    required String video,
    required String output,
  });
  Future<String> version();
}

abstract interface class Notifier {
  bool get supported;
  Future<void> showProgress(String id, String title, int percent);
  Future<void> showDone(String id, String title, String path);
  Future<void> showFailed(String id, String title, String reason);
  Future<void> cancel(String id);
}

abstract interface class Vault {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

abstract interface class AppFiles {
  Future<String> supportDir();
  Future<String> downloadsDir();
  Future<String?> readText(String path);
  Future<void> writeText(String path, String content);
  Future<String> saveToDownloads(String sourcePath, String fileName);
  Future<void> deleteFile(String path);
  Future<void> createZip(String zipPath, Map<String, String> entries);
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

`AppFiles` 覆盖应用目录、文本原子写、`downloadsDir`（应用私有回退工作目录）、`saveToDownloads` 与 `createZip`（`archive`，条目直接存储）。可选能力 `DirectDownloadsAccess` 负责下载前申请 Android 10 旧存储权限、准备公共下载子目录（默认 `Download/工具箱/`）、同目录改名发布成品（失败回退带 `RELATIVE_PATH` 的 `MediaStore.Downloads` 复制）与清理隐藏任务子目录 `.tbx-<taskId>/`；`DownloadFolderPicker` 通过系统文件夹选择器选择公共 Download 内的子文件夹。Web 没有应用目录，`createZip` 抛 `UnsupportedError`，任务退回逐个文件；SAF 文件选择、相册分类保存与 iOS 实现后续接入，接口不变。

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

权限申请只在**用户触发对应动作**时发起，不在启动时批量弹窗。
