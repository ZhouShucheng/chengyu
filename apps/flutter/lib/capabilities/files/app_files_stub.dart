import 'app_files_types.dart';
import 'binary_files.dart';

/// Web 端没有应用目录：任务与历史只在当前会话内可见，应用内下载不可用。
class StubAppFiles
    implements
        AppFiles,
        BinaryAppFiles,
        DownloadStorage,
        MultiFilePicker,
        SharedFileSource {
  @override
  bool get supportsFolderPicker => false;

  @override
  String displayPath(String folder) {
    final normalized = normalizeDownloadFolder(folder);
    return normalized.isEmpty ? '/' : '$normalized/';
  }

  @override
  Future<String?> pickFolder() async => null;

  @override
  Future<String?> prepareWorkspace(String folder) async => null;

  @override
  Future<String> publish(
    String sourcePath,
    String fileName,
    String folder,
  ) async => sourcePath;

  @override
  Future<void> cleanupTaskWork(String folder, String taskId) async {}

  @override
  Future<void> cleanupOrphans(String folder, Set<String> keepIds) async {}

  @override
  Future<String> supportDir() async => '';

  @override
  Future<String> downloadsDir() async => '';

  @override
  Future<String?> readText(String path) async => null;

  @override
  Future<void> writeText(String path, String content) async {}

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}

  @override
  Future<List<int>?> readBytes(String path) async => null;

  @override
  Future<List<String>> listFiles(String path) async => const [];

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<List<PickedFile>> pickFiles() async => const [];

  @override
  Future<List<PickedFile>> takeSharedFiles() async => const [];

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {}

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async =>
      throw UnsupportedError('当前平台不支持 ZIP 打包');

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}
}

AppFiles createAppFiles() => StubAppFiles();

DownloadStorage createDownloadStorage() => StubAppFiles();
