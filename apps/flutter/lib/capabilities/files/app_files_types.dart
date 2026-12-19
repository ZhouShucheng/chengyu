/// 媒体下载的默认目录（存储内的相对文件夹名）。
const String defaultDownloadFolder = 'chengyu';

/// 规范化存储内相对文件夹路径：去掉空段 / `.`，拒绝 `..` 并回退默认目录。
String normalizeDownloadFolder(String raw) {
  final cleaned = raw.trim().replaceAll('\\', '/');
  final parts = <String>[];
  for (final part in cleaned.split('/')) {
    final segment = part.trim();
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') return defaultDownloadFolder;
    parts.add(segment);
  }
  return parts.join('/');
}

/// 单个任务在存储工作区里的隐藏目录名；完成或取消后删除。
String taskWorkDirName(String taskId) => '.tbx-$taskId';

/// 平台中立的下载存储：准备任务工作区、发布成品、清理临时目录，并按平台
/// 习惯展示下载路径。
///
/// `folder` 是存储内的相对文件夹名（空串表示存储根，默认 `chengyu`），由
/// [normalizeDownloadFolder] 规范化；共享层不假设它位于某个系统公共目录。
abstract interface class DownloadStorage {
  /// 是否支持让用户选择不同的下载文件夹。
  bool get supportsFolderPicker;

  /// 给用户看的目录路径，如 Android 的 `Download/chengyu/` 或 iOS 的
  /// `「文件」App/chengyu/`。
  String displayPath(String folder);

  /// 调起系统文件夹选择器；返回相对文件夹名（`''` 表示根），取消或不支持返回 null。
  Future<String?> pickFolder();

  /// 准备该目录下可写的任务工作区根目录；任务会在其下建 `.tbx-<taskId>/`。
  /// 平台没有可用存储（例如 Web）时返回 null。
  Future<String?> prepareWorkspace(String folder);

  /// 把工作区里的成品发布到下载目录，返回展示路径。
  Future<String> publish(String sourcePath, String fileName, String folder);

  /// 删除某个任务在该目录下的工作子目录。
  Future<void> cleanupTaskWork(String folder, String taskId);

  /// 清理该目录下不属于 [keepIds] 的任务工作子目录。
  Future<void> cleanupOrphans(String folder, Set<String> keepIds);
}

/// 放进同名下载文件夹里的一个成品文件。
class FolderDownloadFile {
  const FolderDownloadFile({required this.path, required this.fileName});

  final String path;
  final String fileName;
}

/// 已发布到下载目录的媒体位置：应用可读的文件路径，或 Android MediaStore URI。
enum DownloadLocationKind { file, contentUri }

class DownloadLocation {
  const DownloadLocation.file(this.value) : kind = DownloadLocationKind.file;

  const DownloadLocation.contentUri(this.value)
    : kind = DownloadLocationKind.contentUri;

  const DownloadLocation({required this.kind, required this.value});

  final DownloadLocationKind kind;
  final String value;

  bool get isContentUri => kind == DownloadLocationKind.contentUri;

  Map<String, dynamic> toJson() => {'kind': kind.name, 'value': value};

  factory DownloadLocation.fromJson(Map<String, dynamic> json) {
    final value = json['value'];
    if (value is! String || value.isEmpty) {
      throw const FormatException('缺少文件位置');
    }
    final kind = switch (json['kind']) {
      'file' => DownloadLocationKind.file,
      'contentUri' => DownloadLocationKind.contentUri,
      final other => throw FormatException('未知的文件位置类型: $other'),
    };
    return DownloadLocation(kind: kind, value: value);
  }
}

/// 已发布文件的实际名称与可播放位置。
class SavedDownloadFile {
  const SavedDownloadFile({required this.fileName, required this.location});

  final String fileName;
  final DownloadLocation location;
}

/// 一次发布的结果：展示用路径 + 每个成品可访问的位置（顺序与传入一致）。
class SavedDownload {
  const SavedDownload({required this.displayPath, this.files = const []});

  final String displayPath;
  final List<SavedDownloadFile> files;
}

/// 可选能力：发布成品时同时返回可播放位置（文件路径 / MediaStore URI）。
///
/// 不实现该接口的存储仍可正常下载，只是历史记录里不会保存播放位置。
abstract interface class PlayableDownloadStorage {
  Future<SavedDownload> publishPlayable(
    String sourcePath,
    String fileName,
    String folder,
  );

  Future<SavedDownload?> publishPlayableFolder({
    required String folder,
    required String folderName,
    required List<FolderDownloadFile> files,
  });
}

/// 可选的下载存储能力：把多个成品一次放进下载目录里的同名文件夹。
abstract interface class FolderDownloadStorage {
  /// 在 `<folder>/<folderName>/` 下创建文件夹并放入全部文件，返回展示路径；
  /// 失败或平台不支持时返回 null，由调用方退回逐个文件保存。
  Future<String?> publishFolder({
    required String folder,
    required String folderName,
    required List<FolderDownloadFile> files,
  });
}

/// 一次文件选择或分享读取到的一个文件。
///
/// [bytes] 与 [error] 二选一：读取失败的文件保留 [name] 供导入结果展示。
class PickedFile {
  const PickedFile({required this.name, this.bytes, this.error});

  final String name;
  final List<int>? bytes;
  final String? error;
}

/// 文件选择 / 分享读取被拒绝（例如一次选择的文件数量超过上限）。
class PickedFilesException implements Exception {
  const PickedFilesException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 可选能力：让系统文件选择器一次返回多个文件；不支持时退回 [AppFiles.pickFile]。
abstract interface class MultiFilePicker {
  Future<List<PickedFile>> pickFiles();
}

/// 可选能力：消费其他 App 分享进来的文件（Android 为 HTML 分享目标）。
///
/// 每次调用只返回尚未处理的一批文件；没有待处理分享时返回空列表。
abstract interface class SharedFileSource {
  Future<List<PickedFile>> takeSharedFiles();
}

/// 应用文件系统的最小接口：只暴露任务需要的四个操作。
///
/// `features` 不直接碰 `dart:io`；目录来自 `path_provider`，写入走临时文件 + rename。
abstract interface class AppFiles {
  Future<String> supportDir();
  Future<String> downloadsDir();
  Future<String?> readText(String path);
  Future<void> writeText(String path, String content);

  /// 写二进制文件（主题包导出、字体等）。
  Future<void> writeBytes(String path, List<int> bytes);

  /// 让系统文件选择器返回一个文件的字节；取消或不支持时返回 null。
  Future<List<int>?> pickFile();

  /// 把应用目录里的文件保存到平台对外位置（书签 HTML / 主题包等），返回展示路径。
  /// 平台没有实现时退回源路径。
  Future<String> saveToDownloads(String sourcePath, String fileName);

  Future<void> deleteFile(String path);

  /// 把多个文件写进一个 ZIP（`source path -> 归档内文件名`）。
  /// 平台不支持时抛出 `UnsupportedError`，调用方退回逐个文件保存。
  Future<void> createZip(String zipPath, Map<String, String> entries);

  /// 文件大小；不存在时返回 null。
  Future<int?> fileSize(String path);

  /// 列出目录下的直接子目录名；目录不存在时返回空。
  Future<List<String>> listSubdirs(String path);

  /// 递归删除目录；目录不存在时静默返回。
  Future<void> deleteDir(String path);
}
