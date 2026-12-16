import 'dart:convert';

import 'package:toolbox_app/capabilities/files/app_files.dart';

/// 假 iOS 存储：下载根在 App Documents（可暴露到「文件」App），没有公共
/// Download 直写，也没有文件夹选择器。用来提前跑共享层对 Android 的隐含假设。
class FakeIosFiles implements AppFiles, DownloadStorage {
  FakeIosFiles({this.failPublish = false});

  final Map<String, String> files = {};
  final List<int> _binary = [];
  final List<String> preparedFolders = [];
  final List<({String source, String name, String folder})> published = [];
  final List<(String, String)> cleanedTasks = [];
  final List<(String, Set<String>)> cleanedOrphans = [];
  bool failPublish;

  @override
  bool get supportsFolderPicker => false;

  @override
  String displayPath(String folder) {
    final normalized = normalizeDownloadFolder(folder);
    return normalized.isEmpty ? '「文件」App/' : '「文件」App/$normalized/';
  }

  @override
  Future<String?> pickFolder() async => null;

  @override
  Future<String?> prepareWorkspace(String folder) async {
    final normalized = normalizeDownloadFolder(folder);
    preparedFolders.add(normalized);
    return normalized.isEmpty ? '/documents' : '/documents/$normalized';
  }

  @override
  Future<String> publish(
    String sourcePath,
    String fileName,
    String folder,
  ) async {
    final normalized = normalizeDownloadFolder(folder);
    published.add((source: sourcePath, name: fileName, folder: normalized));
    if (failPublish) throw StateError('无法保存到 App Documents');
    final dir = displayPath(normalized);
    final dot = fileName.lastIndexOf('.');
    final base = dot > 0 ? fileName.substring(0, dot) : fileName;
    final ext = dot > 0 ? fileName.substring(dot) : '';
    var name = fileName;
    for (var index = 1; files.containsKey('$dir$name'); index += 1) {
      name = '$base ($index)$ext';
    }
    final saved = '$dir$name';
    files[saved] = sourcePath;
    return saved;
  }

  @override
  Future<void> cleanupTaskWork(String folder, String taskId) async {
    cleanedTasks.add((normalizeDownloadFolder(folder), taskId));
  }

  @override
  Future<void> cleanupOrphans(String folder, Set<String> keepIds) async {
    cleanedOrphans.add((normalizeDownloadFolder(folder), Set.of(keepIds)));
  }

  @override
  Future<String> supportDir() async => '/library/application-support';

  @override
  Future<String> downloadsDir() async => '/documents/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    _binary.addAll(bytes);
    files[path] = base64Encode(bytes);
  }

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      '「文件」App/$fileName';

  @override
  Future<void> deleteFile(String path) async {
    files.remove(path);
  }

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {
    files[zipPath] = entries.keys.join(',');
  }

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}
}
