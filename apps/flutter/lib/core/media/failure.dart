/// 解析 / 下载失败的统一结构。
///
/// 文案与动作沿用服务端 `media-core` 的约定：UI 只根据 `action` 决定显示哪个
/// 按钮，不解析 `message`。
class MediaFailure implements Exception {
  const MediaFailure({
    required this.code,
    required this.message,
    this.status,
    this.action = FailureAction.none,
    this.retryable = false,
    this.hint,
  });

  final String code;
  final String message;
  final int? status;
  final FailureAction action;
  final bool retryable;
  final String? hint;

  /// 服务端错误体：`{ code, message, status, action, retryable, hint }`。
  factory MediaFailure.fromJson(Map<String, dynamic> json, {int? status}) {
    final code = json['code'] as String? ?? 'INTERNAL';
    final actionName = json['action'] as String?;
    return MediaFailure(
      code: code,
      message: json['message'] as String? ?? hintFor(code),
      status: (json['status'] as num?)?.toInt() ?? status,
      action: actionFromName(actionName) ?? actionFor(code),
      retryable: json['retryable'] as bool? ?? retryableFor(code),
      hint: json['hint'] as String?,
    );
  }

  factory MediaFailure.unknown([Object? error]) => MediaFailure(
    code: 'INTERNAL',
    message: error?.toString() ?? hintFor('INTERNAL'),
    action: FailureAction.retry,
    retryable: true,
  );

  @override
  String toString() => 'MediaFailure($code): $message';
}

enum FailureAction {
  openSettings,
  openCookieSettings,
  openQualitySettings,
  openTemplateSettings,
  retry,
  startService,
  none,
}

FailureAction? actionFromName(String? name) => switch (name) {
  'open-settings' => FailureAction.openSettings,
  'open-cookie-settings' => FailureAction.openCookieSettings,
  'open-quality-settings' => FailureAction.openQualitySettings,
  'open-template-settings' => FailureAction.openTemplateSettings,
  'retry' => FailureAction.retry,
  'start-service' => FailureAction.startService,
  'none' => FailureAction.none,
  _ => null,
};

/// 与 `packages/media-core/src/media.ts` 的 `ERROR_ACTIONS` 一致。
FailureAction actionFor(String code) => switch (code) {
  'UNAUTHORIZED' => FailureAction.openSettings,
  'INVALID_TEMPLATE' => FailureAction.openTemplateSettings,
  'QUALITY_NOT_AVAILABLE' => FailureAction.openQualitySettings,
  'DOWNLOAD_FAILED' ||
  'URL_EXPIRED' ||
  'RATE_LIMITED' ||
  'FFMPEG_FAILED' ||
  'SHORTLINK_FAILED' ||
  'RESOLVE_FAILED' ||
  'TTWID_FAILED' ||
  'TIMEOUT' ||
  'BUSY' ||
  'NOT_FOUND' ||
  'INTERNAL' => FailureAction.retry,
  _ => FailureAction.none,
};

const _retryable = {
  'DOWNLOAD_FAILED',
  'URL_EXPIRED',
  'RATE_LIMITED',
  'FFMPEG_FAILED',
  'SHORTLINK_FAILED',
  'RESOLVE_FAILED',
  'TTWID_FAILED',
  'TIMEOUT',
  'BUSY',
  'INTERNAL',
  'NOT_READY',
};

bool retryableFor(String code) => _retryable.contains(code);

const _hints = {
  'UNSUPPORTED_PLATFORM': '暂不支持这个平台或链接格式，请确认链接来自已支持的平台',
  'INVALID_URL': '链接里没有找到作品 ID，请重新复制完整的分享文案',
  'SHORTLINK_FAILED': '短链展开失败，请确认链接完整或改用长链接',
  'RESOLVE_FAILED': '作品不存在、已删除，或平台暂时无法解析',
  'NO_MEDIA': '解析成功，但没有可下载的视频或图片',
  'TTWID_FAILED': '平台访问标识获取失败，请稍后重试',
  'DOWNLOAD_FAILED': '媒体下载失败，链接可能已过期，请重新解析',
  'URL_EXPIRED': '下载链接已过期，请重新解析',
  'RATE_LIMITED': '平台暂时限流，请稍后重试',
  'FFMPEG_FAILED': '音视频处理失败，请检查磁盘空间后重试',
  'DISK_FULL': '磁盘空间不足，请清理后重试',
  'QUALITY_NOT_AVAILABLE': '没有这个低档位的画质，请选择更高档画质或默认',
  'INVALID_TEMPLATE': '文件名模板里有不支持的字段，请在设置里检查',
  'TOO_LARGE': '文件超过大小上限，已停止下载',
  'TIMEOUT': '平台响应超时，请稍后重试',
  'BUSY': '任务队列已满，请稍等几秒再试',
  'UNAUTHORIZED': 'Token 不正确：只粘贴值本身，不要带 Bearer 前缀或 RESOLVER_TOKEN 字样',
  'NOT_FOUND': '任务或文件已过期，请重新解析',
  'NOT_READY': '文件还没准备好，请稍等几秒',
  'BAD_REQUEST': '请求参数不合法',
  'CANCELED': '任务已取消',
  'INTERNAL': '解析服务内部错误，请查看服务端日志',
};

String hintFor(String code) => _hints[code] ?? '未知错误（$code）';
