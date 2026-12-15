/// 媒体下载的默认子目录（相对公共「下载」目录）。
const String defaultDownloadFolder = '工具箱';

/// 规范化相对公共「下载」目录的子目录路径：去掉空段 / `.`，拒绝 `..` 并回退默认目录。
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

/// 给用户看的下载目录，如 `Download/工具箱/`；空目录表示公共 Download 根目录。
String downloadFolderPath(String folder) {
  final normalized = normalizeDownloadFolder(folder);
  return normalized.isEmpty ? 'Download/' : 'Download/$normalized/';
}

/// 单个任务在下载目录里的隐藏工作目录名；完成或取消后删除。
String taskWorkDirName(String taskId) => '.tbx-$taskId';

/// 可选能力：在用户真正开始下载前申请直写公共目录所需的访问权限，并负责
/// 下载目录解析、成品改名与临时目录清理。
///
/// Android 11+ 不需要权限；Android 10 才需要一次旧存储授权。未实现时按不能直写处理。
abstract interface class DirectDownloadsAccess {
  Future<bool> ensureDirectDownloads();

  /// 确保公共 Download 下的相对子目录可写并返回绝对路径；不可直写返回 null。
  Future<String?> prepareDownloadFolder(String folder);

  /// 把工作目录里的成品发布到下载目录（同目录改名优先，失败回退 MediaStore 复制）。
  Future<String> publishDownload(
    String sourcePath,
    String fileName,
    String folder,
  );

  /// 删除某个任务在下载目录里的隐藏工作目录。
  Future<void> cleanupTaskWork(String folder, String taskId);

  /// 清理下载目录里不属于 [keepIds] 的隐藏任务工作目录。
  Future<void> cleanupOrphanTaskWork(String folder, Set<String> keepIds);
}

/// 可选能力：用系统文件夹选择器选择公共 Download 下的子文件夹。
abstract interface class DownloadFolderPicker {
  /// 返回相对公共 Download 的路径（`''` 表示 Download 根目录）；取消返回 null。
  Future<String?> pickDownloadFolder();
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

  /// 把应用目录里的文件写入系统「下载」，返回展示用路径（如 `Download/xxx.mp4`）。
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
