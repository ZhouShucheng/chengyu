import 'dart:async';

/// 在线缓存默认目录（公共 Download 下的相对路径）。
const String defaultMusicCacheFolder = 'chengyu/Cache';

/// 严格规范化手动填写的缓存目录：只接受公共 Download 下的相对路径，
/// 拒绝空值、绝对路径、`..` 与非法字符；非法返回 null。
String? normalizeMusicCacheFolder(String raw) {
  final cleaned = raw.trim().replaceAll('\\', '/');
  if (cleaned.isEmpty) return null;
  if (cleaned.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(cleaned)) {
    return null;
  }
  final parts = <String>[];
  for (final part in cleaned.split('/')) {
    final segment = part.trim();
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') return null;
    if (RegExp(r'[\x00-\x1f:*?"<>|]').hasMatch(segment)) return null;
    parts.add(segment);
  }
  if (parts.isEmpty) return null;
  return parts.join('/');
}

/// 在线缓存下载取消标记：切歌 / 关闭播放时中止当前后台缓存。
class MusicCacheCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final listeners = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in listeners) {
      try {
        listener();
      } catch (_) {
        // 取消回调失败不影响清理
      }
    }
  }

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }
}

/// 单次音频下载结果。
class MusicCacheDownloadResult {
  const MusicCacheDownloadResult({
    required this.ok,
    this.cancelled = false,
    this.contentType = '',
    this.bytes = 0,
  });

  const MusicCacheDownloadResult.failed()
    : ok = false,
      cancelled = false,
      contentType = '',
      bytes = 0;

  const MusicCacheDownloadResult.cancelled()
    : ok = false,
      cancelled = true,
      contentType = '',
      bytes = 0;

  final bool ok;
  final bool cancelled;
  final String contentType;
  final int bytes;
}

/// 平台中立的在线缓存文件能力：目录解析 / 校验 / 移动 / 下载。
///
/// 平台差异（Android 公共 Download、Web 不支持）只留在能力层；功能层只
/// 通过本接口读写缓存目录，不直接接触 `dart:io`。
abstract interface class MusicCacheStorage {
  bool get supported;

  bool get supportsFolderPicker;

  String get defaultFolder;

  String displayPath(String folder);

  String? normalizeFolder(String raw);

  Future<String?> pickFolder();

  /// 不创建目录、不申请权限，只返回当前配置对应的根路径；不可用时返回 null。
  Future<String?> rootPath(String folder);

  /// 创建并验证目录可写；Android 10 首次写入会申请公共存储权限。
  Future<String?> prepareFolder(String folder);

  /// 返回 true 存在、false 明确不存在、null 无法判断（例如权限不足）。
  Future<bool?> fileExists(String path);

  Future<int?> fileSize(String path);

  Future<bool> deleteFile(String path);

  Future<bool> moveFile(String fromPath, String toPath);

  Future<bool> writeText(String path, String text);

  Future<bool> writeBytes(String path, List<int> bytes);

  Future<String?> readText(String path);

  /// 下载音频到 [targetPath]（内部先写 `.part` 再改名）；取消或失败时
  /// 清理临时文件。
  Future<MusicCacheDownloadResult> downloadFile({
    required String url,
    required Map<String, String> headers,
    required String targetPath,
    MusicCacheCancelToken? cancelToken,
  });

  Future<void> close();
}
