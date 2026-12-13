import '../app_theme.dart';
import 'dark/theme.dart';
import 'light/theme.dart';
import 'pixel_dark/theme.dart';
import 'pixel_light/theme.dart';

export 'dark/theme.dart';
export 'light/theme.dart';
export 'pixel_dark/theme.dart';
export 'pixel_light/theme.dart';

/// 默认主题（兜底）；正常启动按日夜模式解析。
const AppTheme defaultTheme = PixelDarkTheme();

/// 内置主题：浅色 / 深色为默认日夜主题，像素深 / 浅保留为可选。
const List<AppTheme> builtInThemes = [
  DeepseekLightTheme(),
  DeepseekDarkTheme(),
  PixelDarkTheme(),
  PixelLightTheme(),
];
