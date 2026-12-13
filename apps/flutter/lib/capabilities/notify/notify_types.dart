/// 下载通知能力：任务开始 / 进度 / 结束。
///
/// Android 用前台服务 + 系统通知；Web / iOS 暂不支持，调用方无感降级。
abstract interface class TaskNotifier {
  /// 请求通知权限（Android 13+）；重复调用应安全。
  Future<void> requestPermission();

  /// 开始一个前台任务通知。
  ///
  /// [color] 是 ARGB 颜色（通常取主题强调色），Android 用它给通知着色。
  Future<void> start({
    required String title,
    required String text,
    required double progress,
    int? color,
  });

  /// 更新进行中的通知。
  Future<void> update({
    required String title,
    required String text,
    required double progress,
    int? color,
  });

  /// 任务结束：通知改为可点击、可清除。
  Future<void> finish({
    required String title,
    required String text,
    required bool ok,
    int? color,
  });

  /// 取消通知并停止前台服务。
  Future<void> stop();

  /// 点开系统「下载」。
  Future<void> openDownloads();
}

/// 不支持通知的平台与测试用实现。
class NoopTaskNotifier implements TaskNotifier {
  const NoopTaskNotifier();

  @override
  Future<void> requestPermission() async {}

  @override
  Future<void> start({
    required String title,
    required String text,
    required double progress,
    int? color,
  }) async {}

  @override
  Future<void> update({
    required String title,
    required String text,
    required double progress,
    int? color,
  }) async {}

  @override
  Future<void> finish({
    required String title,
    required String text,
    required bool ok,
    int? color,
  }) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> openDownloads() async {}
}
