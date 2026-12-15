/// 可选能力：在用户真正开始下载前申请直写公共目录所需的访问权限。
///
/// Android 11+ 不需要权限；Android 10 才需要一次旧存储授权。未实现时按不能直写处理。
abstract interface class DirectDownloadsAccess {
  Future<bool> ensureDirectDownloads();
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
