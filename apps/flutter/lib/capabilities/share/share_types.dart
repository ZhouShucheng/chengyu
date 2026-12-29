import '../files/app_files.dart';

/// 把本地文件交给系统分享面板（Android `ACTION_SEND`）。
///
/// Web 与未实现的平台 [supported] 为 false，界面据此提示「当前平台不支持」，
/// 不静默失败。
abstract interface class MediaShare {
  bool get supported;

  Future<void> shareFile(DownloadLocation location, {String? title});
}
