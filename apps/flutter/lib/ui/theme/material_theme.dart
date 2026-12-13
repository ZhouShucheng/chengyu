import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// 把主题 token 映射到 Material 自带组件（文本选择、滚动条、键盘、SnackBar 等）。
///
/// 自绘组件只读 `context.tokens`；这里负责让主题「不漏掉 Material 默认样式」。
/// 新增主题不需要改这个文件：明暗取 [ThemeKind]，颜色全部取 [AppColors]。
ThemeData buildMaterialTheme(AppTheme theme) {
  final t = theme.tokens;
  final dark = theme.kind == ThemeKind.night;
  final base = dark ? const ColorScheme.dark() : const ColorScheme.light();
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: t.type.family,
    scaffoldBackgroundColor: t.colors.page,
    canvasColor: t.colors.page,
    splashFactory: NoSplash.splashFactory,
    colorScheme: base.copyWith(
      primary: t.colors.accent,
      onPrimary: t.colors.onAccent,
      secondary: t.colors.accentDark,
      onSecondary: t.colors.onAccent,
      surface: t.colors.panel,
      onSurface: t.colors.text,
      error: t.colors.danger,
      onError: t.colors.onAccent,
      outline: t.colors.frame,
      surfaceTint: Colors.transparent,
    ),
    iconTheme: IconThemeData(color: t.colors.text, size: t.metrics.icon),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: t.colors.accent,
      selectionColor: t.colors.accent.withValues(alpha: 0.28),
      selectionHandleColor: t.colors.accent,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(t.colors.muted),
      trackColor: WidgetStatePropertyAll(t.colors.sunk),
      thickness: WidgetStatePropertyAll(t.metrics.border * 2),
      radius: Radius.circular(t.metrics.radius / 2),
    ),
    dividerTheme: DividerThemeData(
      color: t.colors.frame,
      thickness: t.metrics.border,
      space: t.metrics.border,
    ),
  );
}

/// 状态栏 / 导航栏跟随主题；由 `MaterialApp.builder` 里的 `AnnotatedRegion` 应用。
///
/// 只读 [ThemeKind] 与 `metrics`，不引入平台判断；Android / iOS 各自读取其中字段。
SystemUiOverlayStyle systemUiOverlayStyleFor(AppTheme theme) {
  final t = theme.tokens;
  final dark = theme.kind == ThemeKind.night;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: t.colors.page,
    systemNavigationBarDividerColor: t.colors.page,
    systemNavigationBarIconBrightness: dark
        ? Brightness.light
        : Brightness.dark,
  );
}
