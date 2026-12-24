import 'package:material_ui/material_ui.dart';

import '../platform_login/platform_login_controller.dart';
import 'media_settings.dart';

/// 全局设置与平台登录入口。
///
/// 播放器等深层组件拿不到设置页的构造参数，通过这个作用域跳到
/// 「平台登录管理」补齐播放所需配置（例如 YouTube 签名服务）。
class MediaSettingsScope extends InheritedWidget {
  const MediaSettingsScope({
    super.key,
    required this.settings,
    required this.platformLogin,
    required super.child,
  });

  final MediaSettingsStore settings;
  final PlatformLoginController platformLogin;

  static MediaSettingsScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MediaSettingsScope>();

  static MediaSettingsScope? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MediaSettingsScope>();

  @override
  bool updateShouldNotify(MediaSettingsScope oldWidget) =>
      settings != oldWidget.settings ||
      platformLogin != oldWidget.platformLogin;
}
