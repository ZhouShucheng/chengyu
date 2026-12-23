/// 系统返回与回到桌面能力。
abstract interface class SystemNavigation {
  /// 是否在根页面拦截系统返回并做“再返回一次回到桌面”确认。
  ///
  /// 仅 Android 的系统返回手势 / 返回键启用；Web 与 iOS 保持系统默认行为。
  bool get supportsDoubleBackToHome;

  /// 把应用切到后台回到桌面，不结束进程。
  Future<void> moveToBackground();

  /// 用系统浏览器 / 默认应用打开外部链接；平台不支持时返回 false。
  Future<bool> openExternalUrl(String url);
}

/// 不支持系统返回确认的平台：保持系统默认行为。
class NoopSystemNavigation implements SystemNavigation {
  const NoopSystemNavigation();

  @override
  bool get supportsDoubleBackToHome => false;

  @override
  Future<void> moveToBackground() async {}

  @override
  Future<bool> openExternalUrl(String url) async => false;
}
