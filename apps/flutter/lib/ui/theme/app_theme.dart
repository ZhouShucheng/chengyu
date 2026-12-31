import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/home/home_tile.dart';
import '../motion/events/motion_event.dart';
import '../motion/recipe/motion_clip.dart';
import '../motion/recipe/motion_recipe.dart';
import 'theme_icons.dart';

/// 主题是日间还是夜间。`.tooltheme` 的 `mode` 字段只接受「日间」「夜间」。
enum ThemeKind {
  day,
  night;

  String get label => this == ThemeKind.day ? '日间' : '夜间';

  static ThemeKind? parse(Object? raw) {
    final text = '${raw ?? ''}'.trim();
    if (text.isEmpty) return null;
    return switch (text.toLowerCase()) {
      '日间' || 'day' || 'light' => ThemeKind.day,
      '夜间' || 'night' || 'dark' => ThemeKind.night,
      _ => null,
    };
  }
}

/// 一套主题的全部样式 token。
///
/// 页面与组件**只允许**通过 [ThemeTokens] 取样式，不直接写颜色、字号、间距；
/// 新增主题时实现 [AppTheme] 并把 token 放进 `themes/` 目录。
class ThemeTokens {
  const ThemeTokens({
    required this.colors,
    required this.type,
    required this.tabBar,
    required this.metrics,
    required this.patterns,
    required this.motion,
    required this.icons,
    required this.player,
    required this.music,
    required this.soda,
    required this.homeShapes,
    this.backgroundMotion,
  });

  final AppColors colors;
  final AppType type;

  /// 底部标签栏专属排版：选中 / 未选中两套字号与字重（随主题字体族与 fontScale）。
  final AppTabBarTokens tabBar;

  final AppMetrics metrics;
  final AppPatterns patterns;

  /// 沉浸式视频播放器浮层的专属视觉 token（始终深色）。
  final AppPlayerTokens player;

  /// 公共音乐播放器（经典模式）专属 token：随日间 / 夜间主题派生，主题包可覆盖。
  final AppMusicPlayerTokens music;

  /// 仿汽水音乐播放器专属 token：与经典模式分开配色，随日间 / 夜间派生，
  /// 主题包可用 `soda*` 额外键覆盖。
  final AppSodaPlayerTokens soda;

  /// 当前主题允许首页磁贴使用的形状集合。
  final List<HomeTileShape> homeShapes;

  /// 动效 token：组件只读这里的时长与曲线，不写死毫秒数。
  final AppMotion motion;

  /// 图标 token：主题可以换 Material 图标，也可以换主题包里的位图。
  final AppIcons icons;

  /// 背景星点动效；为 null 时背景完全静止。
  final AppBackdropMotion? backgroundMotion;
}

class AppColors {
  const AppColors({
    required this.page,
    required this.pageDot,
    required this.panel,
    required this.panelDot,
    required this.sunk,
    required this.sunkDot,
    required this.frame,
    required this.shade,
    required this.accent,
    required this.accentDark,
    required this.success,
    required this.danger,
    required this.text,
    required this.muted,
    required this.label,
    required this.icon,
    required this.field,
    required this.fieldDot,
    required this.focus,
    required this.disabled,
    required this.overlay,
    required this.selection,
    required this.scrollbar,
    required this.divider,
  });

  final Color page;
  final Color pageDot;
  final Color panel;
  final Color panelDot;
  final Color sunk;
  final Color sunkDot;
  final Color frame;
  final Color shade;
  final Color accent;
  final Color accentDark;
  final Color success;
  final Color danger;
  final Color text;
  final Color muted;
  final Color label;

  /// 默认 / 次级图标的颜色；选中、强调色底、危险、禁用仍用语义色。
  final Color icon;

  final Color field;
  final Color fieldDot;
  final Color focus;

  /// 禁用态前景 / 图标。
  final Color disabled;

  /// 模态遮罩（对话框、底部动作表）。
  final Color overlay;

  /// 文本选择背景。
  final Color selection;

  /// 滚动条滑块。
  final Color scrollbar;

  /// 分隔线。
  final Color divider;

  /// 强调色上的前景色（主按钮文字、勾选图标、Material `onPrimary`）。
  ///
  /// 不放进 [ThemePalette]：主题作者只提供 `accent`，前景由亮度自动推导，
  /// 保证浅黄 / 深蓝强调色都能得到可读的对比度。
  Color get onAccent => accent.computeLuminance() > 0.5
      ? const Color(0xFF000000)
      : const Color(0xFFFFFFFF);
}

/// 播放器专属 token：默认深色半透明浮层，可由主题包的 `colors` 额外键覆盖。
const List<Shadow> _playerTextShadows = [
  Shadow(color: Color(0xCC000000), offset: Offset(0, 1), blurRadius: 4),
  Shadow(color: Color(0x99000000), offset: Offset(0, 0), blurRadius: 10),
];

/// 视频播放器浮层专属排版：系统无衬线、纯白、带阴影。
/// 不跟随全局点阵字体，保证压在亮色视频上也能看清。
class AppPlayerType {
  const AppPlayerType({
    required this.title,
    required this.heading,
    required this.meta,
    required this.actionLabel,
    required this.chromeLabel,
    required this.sourceName,
    required this.time,
    required this.scrubTime,
    required this.scrubTotal,
    required this.tag,
    required this.hud,
    required this.subtitleSmall,
    required this.subtitleMedium,
    required this.subtitleLarge,
  });

  final TextStyle title;
  final TextStyle heading;
  final TextStyle meta;
  final TextStyle actionLabel;
  final TextStyle chromeLabel;
  final TextStyle sourceName;
  final TextStyle time;
  final TextStyle scrubTime;
  final TextStyle scrubTotal;
  final TextStyle tag;
  final TextStyle hud;

  /// 视频字幕三档字号，只在 Flutter 字幕浮层使用。
  final TextStyle subtitleSmall;
  final TextStyle subtitleMedium;
  final TextStyle subtitleLarge;
}

const AppPlayerType defaultAppPlayerType = AppPlayerType(
  title: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 20,
    height: 1.25,
    fontWeight: FontWeight.w700,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
  heading: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 17,
    height: 1.25,
    fontWeight: FontWeight.w700,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
  meta: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 13,
    height: 1.35,
    fontWeight: FontWeight.w500,
    color: Color(0xF2FFFFFF),
    shadows: _playerTextShadows,
  ),
  actionLabel: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 13,
    height: 1.2,
    fontWeight: FontWeight.w600,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
  chromeLabel: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w600,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
  sourceName: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 13,
    height: 1.25,
    fontWeight: FontWeight.w500,
    color: Color(0xF2FFFFFF),
    shadows: _playerTextShadows,
  ),
  time: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w600,
    color: Color(0xF2FFFFFF),
    shadows: _playerTextShadows,
  ),
  scrubTime: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 24,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
  scrubTotal: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 24,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: Color(0x99FFFFFF),
    shadows: _playerTextShadows,
  ),
  tag: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 12,
    height: 1.25,
    fontWeight: FontWeight.w600,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
  hud: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 14,
    height: 1.25,
    fontWeight: FontWeight.w600,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
  subtitleSmall: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 14,
    height: 1.35,
    fontWeight: FontWeight.w600,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
  subtitleMedium: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 18,
    height: 1.35,
    fontWeight: FontWeight.w600,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
  subtitleLarge: TextStyle(
    fontFamily: 'sans-serif',
    fontSize: 22,
    height: 1.35,
    fontWeight: FontWeight.w700,
    color: Color(0xFFFFFFFF),
    shadows: _playerTextShadows,
  ),
);

class AppPlayerTokens {
  const AppPlayerTokens({
    required this.background,
    required this.topScrim,
    required this.bottomScrim,
    required this.surface,
    required this.surfaceAlt,
    required this.sheet,
    required this.foreground,
    required this.muted,
    required this.track,
    required this.played,
    required this.thumb,
    this.buffered = const Color(0xB3FFFFFF),
    required this.hudBackground,
    required this.hudForeground,
    required this.error,
    this.type = defaultAppPlayerType,
    this.tagBackground = const Color(0x99000000),
    this.iconShadows = _playerTextShadows,
    this.chromeIconSize = 26,
    this.chromeTouchSize = 48,
    this.compactBarHeight = 44,
    this.actionIconSize = 32,
    this.actionTouchSize = 60,
    this.centerPlaySize = 56,
    this.topScrimHeight = 180,
    this.bottomScrimHeight = 340,
    this.tabPlaySize = 52,
    this.tabPlayIconSize = 30,
    this.tabMuted = const Color(0x99FFFFFF),
    this.feedCornerRadius = 16,
    this.moreSheetCollapsedFactor = 0.5,
    this.moreSheetExpandedFactor = 0.5,
    this.moreSheetCompactHeight = 480,
    this.moreSheetCompactCollapsedFactor = 0.85,
    this.moreSheetCompactExpandedFactor = 0.85,
    this.seekRange = const Color(0xFF8E8E93),
    this.seekNormalHeight = 4,
    this.seekExpandedHeight = 16,
    this.seekThumbSize = 12,
    this.seekExpandedThumbWidth = 8,
    this.seekExpandedThumbHeight = 28,
    this.seekMarkerWidth = 3,
    this.seekMarkerHeight = 24,
    this.seekTouchHeight = 36,
    this.seekPreviewMaxWidth = 200,
    this.seekPreviewMaxHeight = 200,
    this.seekPreviewSampleSize = 360,
    this.seekPreviewRadius = 12,
    this.seekPreviewBorderWidth = 2,
    this.seekBookmark = const Color(0xFFFFD54F),
    this.seekBookmarkWidth = 3,
    this.seekBookmarkHeight = 10,
    this.ambientScrim = const Color(0x8A000000),
    this.ambientOpacity = 0.58,
    this.ambientBlurSigma = 36,
    this.ambientCornerRadius = 18,
    this.subtitleBottomInset = 28,
    this.subtitleControlsInset = 132,
    this.seekChapter = const Color(0xFF64B5F6),
    this.seekChapterWidth = 2,
    this.seekChapterHeight = 8,
    this.subtitleWhite = const Color(0xFFFFFFFF),
    this.subtitleYellow = const Color(0xFFFFEB3B),
    this.subtitleCyan = const Color(0xFF80DEEA),
    this.subtitleGreen = const Color(0xFFA5D6A7),
    this.subtitlePink = const Color(0xFFF48FB1),
    this.subtitleOutline = const Color(0xFF000000),
    this.subtitleShadow = const Color(0xFF000000),
  });

  /// 播放器舞台背景（视频 / 音乐共用）。
  final Color background;

  /// 顶部 / 底部渐变遮罩。
  final Color topScrim;
  final Color bottomScrim;

  /// 浮层按钮 / 中央按钮 / 面板底色。
  final Color surface;
  final Color surfaceAlt;
  final Color sheet;

  final Color foreground;
  final Color muted;

  /// 进度条轨道 / 已缓冲段 / 已播放段 / 滑块。
  final Color track;
  final Color buffered;
  final Color played;
  final Color thumb;

  /// 手势 / 续播 HUD。
  final Color hudBackground;
  final Color hudForeground;
  final Color error;

  /// 视频播放器浮层的系统无衬线纯白排版。
  final AppPlayerType type;

  /// 标签 / 元信息半透明深色底。
  final Color tagBackground;

  /// 白色图标阴影，压在亮色视频上也清楚。
  final List<Shadow> iconShadows;

  final double chromeIconSize;
  final double chromeTouchSize;

  /// 竖屏进度条下方紧凑操作行的触控高度（选集小胶囊 + 清屏 / 退出全屏）。
  final double compactBarHeight;

  final double actionIconSize;
  final double actionTouchSize;
  final double centerPlaySize;
  final double topScrimHeight;
  final double bottomScrimHeight;
  final double tabPlaySize;
  final double tabPlayIconSize;

  /// 视频 tab 底部栏未选中文字色（半透明白，默认 60% 白）。
  final Color tabMuted;

  /// 竖屏推荐流视频画面底部的圆角半径（画面止于 App 底部栏上沿）。
  final double feedCornerRadius;

  /// 「更多」工具面板默认高度占屏比（收起 / 展开）与矮屏 / 横屏切换阈值、占屏比。
  final double moreSheetCollapsedFactor;
  final double moreSheetExpandedFactor;
  final double moreSheetCompactHeight;
  final double moreSheetCompactCollapsedFactor;
  final double moreSheetCompactExpandedFactor;

  /// 拖动进度条时当前播放位置到目标位置之间的高亮段。
  final Color seekRange;

  /// 进度条普通 / 长按放大后的轨道高度。
  final double seekNormalHeight;
  final double seekExpandedHeight;

  /// 普通状态圆形滑块直径；长按放大后改为竖向胶囊滑块。
  final double seekThumbSize;
  final double seekExpandedThumbWidth;
  final double seekExpandedThumbHeight;

  /// 拖动时当前播放位置的竖向标记线尺寸。
  final double seekMarkerWidth;
  final double seekMarkerHeight;

  /// 进度条可点击 / 长按的触控带高度。
  final double seekTouchHeight;

  /// 长按进度条时的预览卡片上限尺寸、抽帧采样边长与圆角 / 描边。
  final double seekPreviewMaxWidth;
  final double seekPreviewMaxHeight;
  final double seekPreviewSampleSize;
  final double seekPreviewRadius;
  final double seekPreviewBorderWidth;

  /// 进度条上的播放标记点颜色与尺寸。
  final Color seekBookmark;
  final double seekBookmarkWidth;
  final double seekBookmarkHeight;

  /// 氛围模式背景的暗化遮罩、模糊封面透明度与模糊半径。
  final Color ambientScrim;
  final double ambientOpacity;
  final double ambientBlurSigma;
  final double ambientCornerRadius;

  /// 字幕浮层底边距：无控件 / 画中画与显示底部控件时的站内边距。
  final double subtitleBottomInset;
  final double subtitleControlsInset;

  /// 进度条上的章节刻度颜色与尺寸。
  final Color seekChapter;
  final double seekChapterWidth;
  final double seekChapterHeight;

  /// 字幕可选颜色与描边 / 阴影颜色。
  final Color subtitleWhite;
  final Color subtitleYellow;
  final Color subtitleCyan;
  final Color subtitleGreen;
  final Color subtitlePink;
  final Color subtitleOutline;
  final Color subtitleShadow;
}

/// 音乐播放器专属 token：跟随当前主题的日间 / 夜间色板派生，
/// 可由主题包 `colors` 里的 `music*` 额外键覆盖。视频播放器不使用这组 token。
class AppMusicPlayerTokens {
  const AppMusicPlayerTokens({
    required this.background,
    required this.backgroundTop,
    required this.backgroundMiddle,
    required this.backgroundBottom,
    required this.glow,
    required this.card,
    required this.surface,
    required this.surfaceAlt,
    required this.sheet,
    required this.outline,
    required this.foreground,
    required this.muted,
    required this.track,
    required this.played,
    required this.accentSoft,
    required this.thumb,
    required this.playForeground,
    required this.playGlow,
    required this.disc,
    required this.discGroove,
    required this.discRim,
    required this.arm,
    required this.armWeight,
    required this.noticeBackground,
    required this.noticeForeground,
    required this.error,
    required this.shadow,
  });

  /// 舞台兜底底色与顶部 / 中部 / 底部渐变。
  final Color background;
  final Color backgroundTop;
  final Color backgroundMiddle;
  final Color backgroundBottom;

  /// 顶部装饰光晕。
  final Color glow;

  /// 唱机卡片、按钮底色、面板与细分隔线。
  final Color card;
  final Color surface;
  final Color surfaceAlt;
  final Color sheet;
  final Color outline;

  final Color foreground;
  final Color muted;

  /// 进度条轨道 / 已播放段 / 滑块。
  final Color track;
  final Color played;

  /// 音乐页强调色浅底（图标底块、当前曲目高亮等）。
  final Color accentSoft;

  final Color thumb;

  /// 实心播放键上的图标前景色与圆盘 / 进度滑块光晕。
  final Color playForeground;
  final Color playGlow;

  /// 黑胶唱片本体、纹路、高光边缘。
  final Color disc;
  final Color discGroove;
  final Color discRim;

  /// 唱臂本体与配重 / 转轴。
  final Color arm;
  final Color armWeight;

  /// 底部轻提示条。
  final Color noticeBackground;
  final Color noticeForeground;

  final Color error;

  /// 非扁平主题里唱机卡片的硬投影。
  final Color shadow;
}

/// 仿汽水播放页歌名上方两行歌词的专属样式 token。
///
/// 歌词不套用五级文字层级：当前行用中等字重与较大字号，下一句用常规字重与
/// 略小字号，两行都从封面氛围色 / 前景色派生。
class AppSodaLyricTokens {
  const AppSodaLyricTokens({
    required this.currentStyle,
    required this.nextStyle,
  });

  final TextStyle currentStyle;
  final TextStyle nextStyle;
}

class AppSodaPlayerTokens {
  const AppSodaPlayerTokens({
    required this.lyric,
    required this.background,
    required this.backgroundTop,
    required this.backgroundMiddle,
    required this.backgroundBottom,
    required this.glow,
    required this.surface,
    required this.surfaceAlt,
    required this.sheet,
    required this.outline,
    required this.foreground,
    required this.muted,
    required this.track,
    required this.played,
    required this.progressTrack,
    required this.progressPlayed,
    required this.progressThumb,
    required this.progressThumbGlow,
    required this.progressTouchHeight,
    required this.accentSoft,
    required this.thumb,
    required this.playForeground,
    required this.playGlow,
    required this.noticeBackground,
    required this.noticeForeground,
    required this.error,
    required this.shadow,
    required this.tabPlaySize,
    required this.tabPlayStroke,
    required this.tabPlayIconSize,
    required this.actionIconSize,
    required this.actionButtonSize,
    required this.actionGap,
    required this.tabEqualizerBarWidth,
    required this.tabEqualizerGap,
    required this.tabEqualizerMinHeight,
    required this.tabEqualizerMaxHeight,
    required this.tabEqualizerPeriod,
    required this.tabEqualizerColor,
    required this.tabEqualizerScrim,
  });

  /// 舞台兜底底色与顶部 / 中部 / 底部渐变。
  final Color background;
  final Color backgroundTop;
  final Color backgroundMiddle;
  final Color backgroundBottom;

  /// 顶部装饰光晕。
  final Color glow;

  /// 药丸按钮 / 封面托底 / 面板与细分隔线。
  final Color surface;
  final Color surfaceAlt;
  final Color sheet;
  final Color outline;

  final Color foreground;
  final Color muted;

  /// 强调色进度条轨道 / 已播放段 / 滑块（选中态等强调元素也使用 `played`）。
  final Color track;
  final Color played;

  /// 仿汽水播放器进度条专属轨道 / 已播放段 / 滑块与滑块光晕：
  /// 默认由前景色派生，参考汽水音乐的高对比白色进度条。
  final Color progressTrack;
  final Color progressPlayed;
  final Color progressThumb;
  final Color progressThumbGlow;

  /// 仿汽水进度条触控区高度（视觉细线居中，压缩时间行到细线的空白）。
  final double progressTouchHeight;

  /// 强调色浅底（队列信息、占位与选中态）。
  final Color accentSoft;

  final Color thumb;

  /// 实心播放键上的图标前景色与光晕。
  final Color playForeground;
  final Color playGlow;

  /// 底部轻提示条。
  final Color noticeBackground;
  final Color noticeForeground;

  final Color error;

  /// 非扁平主题里的硬投影。
  final Color shadow;

  /// 仿汽水音乐 tab 底部播放圆键尺寸、圆环线宽与图标尺寸。
  final double tabPlaySize;
  final double tabPlayStroke;
  final double tabPlayIconSize;

  /// 仿汽水操作行（喜欢 / 评论 / 分享 / 更多）图标尺寸、触控区与间距。
  final double actionIconSize;
  final double actionButtonSize;
  final double actionGap;

  /// 底部「音乐」缩略图推荐流播放均衡器：三条圆角竖条的宽 / 间距 / 高度、
  /// 循环周期、颜色与封面暗色遮罩。
  final double tabEqualizerBarWidth;
  final double tabEqualizerGap;
  final double tabEqualizerMinHeight;
  final double tabEqualizerMaxHeight;
  final Duration tabEqualizerPeriod;
  final Color tabEqualizerColor;
  final Color tabEqualizerScrim;

  /// 歌名上方两行歌词的专属样式；。
  final AppSodaLyricTokens lyric;
}

class AppTabBarTokens {
  const AppTabBarTokens({required this.label, required this.selectedLabel});

  /// 未选中标签：次级文字色、常规中等字重。
  final TextStyle label;

  /// 选中标签：主文字色、加粗并略放大（汽水式纯文字底栏）。
  final TextStyle selectedLabel;
}

class AppType {
  const AppType({
    required this.family,
    required this.display,
    required this.heading,
    required this.body,
    required this.caption,
    required this.label,
    required this.button,
    required this.micro,
  });

  final String family;
  final TextStyle display;
  final TextStyle heading;
  final TextStyle body;
  final TextStyle caption;
  final TextStyle label;
  final TextStyle button;
  final TextStyle micro;
}

class AppMetrics {
  const AppMetrics({
    required this.border,
    required this.shadow,
    required this.bracket,
    required this.cell,
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
    required this.pagePadding,
    required this.buttonHeight,
    required this.fieldHeight,
    required this.iconSmall,
    required this.icon,
    required this.iconGap,
    required this.progressHeight,
    required this.coverThumb,
    required this.historyThumb,
    required this.indexBarWidth,
    required this.indexBubbleSize,
    required this.indexBubbleGap,
    required this.tabBarHeight,
    required this.tabBarCoverSize,
    required this.tabBarCoverGap,
    required this.quickButton,
    required this.selectAllButton,
    required this.homeHeaderHeight,
    required this.homeTabIndicatorWidth,
    required this.homeTabIndicatorHeight,
    required this.menuWidth,
    required this.menuLineHeight,
    required this.menuLineGap,
    required this.homeGridGap,
    required this.homeTileCut,
    required this.drawerWidth,
    required this.popoverWidth,
    required this.popoverMaxHeight,
    required this.colorLabelWidth,
    required this.panelPadding,
    required this.wellPadding,
    required this.actionButtonHeight,
    required this.radius,
    required this.radiusPanel,
    required this.radiusButton,
    required this.radiusField,
    required this.radiusDialog,
    required this.radiusThumb,
    required this.radiusChip,
    required this.radiusSegment,
    required this.radiusBadge,
    required this.radiusTabCover,
    required this.radiusHomeTile,
    required this.disabledOpacity,
    required this.flat,
  });

  /// 描边宽度。
  final double border;

  /// 硬投影偏移。
  final double shadow;

  /// 面板角落括角长度。
  final double bracket;

  /// 棋盘格边长。
  final double cell;

  // 间距阶梯
  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;

  final EdgeInsets pagePadding;
  final double buttonHeight;
  final double fieldHeight;
  final double iconSmall;
  final double icon;

  /// 图标与紧随其后的文字之间的间距。
  final double iconGap;
  final double progressHeight;
  final double coverThumb;
  final double historyThumb;

  /// 本地音乐字母索引条的宽度（右侧可滑动的那一列）。
  final double indexBarWidth;

  /// 索引条互动时居中显示的大字母方块边长。
  final double indexBubbleSize;

  /// 大字母方块与索引条之间的间距，约一个手指宽。
  final double indexBubbleGap;

  /// 底部标签栏内容区高度（不含系统底部安全区）与「音乐」标签小封面尺寸 / 间距。
  final double tabBarHeight;
  final double tabBarCoverSize;
  final double tabBarCoverGap;
  final double quickButton;

  /// 首页顶部模块栏高度与选中下划线尺寸。
  final double homeHeaderHeight;
  final double homeTabIndicatorWidth;
  final double homeTabIndicatorHeight;

  /// 三横线菜单按钮的线宽、高度与间距。
  final double menuWidth;
  final double menuLineHeight;
  final double menuLineGap;

  /// 首页磁贴网格间距与切角尺寸。
  final double homeGridGap;
  final double homeTileCut;

  /// 侧边栏宽度（实际还会受屏幕宽度约束）。
  final double drawerWidth;

  /// 「全选 / 全不选」固定宽度，切换文案时不跳动。
  final double selectAllButton;

  /// 锚定浮层（取色器等）的宽度与最大高度；主题可通过 metrics 覆盖。
  final double popoverWidth;
  final double popoverMaxHeight;

  /// 主题色分级行的标签列宽度。
  final double colorLabelWidth;

  /// 面板内边距与输入框（凹陷区）内边距。
  final EdgeInsets panelPadding;
  final EdgeInsets wellPadding;

  /// 带图标与文字的大方形按钮高度。
  final double actionButtonHeight;

  /// 全局圆角半径（面板 / 按钮 / 输入框的默认值）。
  final double radius;

  /// 分类圆角；主题可以用 `radii` 单独覆盖。
  final double radiusPanel;
  final double radiusButton;
  final double radiusField;
  final double radiusDialog;
  final double radiusThumb;
  final double radiusChip;
  final double radiusSegment;
  final double radiusBadge;
  final double radiusTabCover;
  final double radiusHomeTile;

  /// 禁用态整体透明度。
  final double disabledOpacity;

  /// 是否扁平主题：关闭棋盘格、括角与硬投影。
  final bool flat;

  BorderRadius? get borderRadius => _radius(radiusPanel);

  BorderRadius? get panelRadius => _radius(radiusPanel);
  BorderRadius? get buttonRadius => _radius(radiusButton);
  BorderRadius? get fieldRadius => _radius(radiusField);
  BorderRadius? get dialogRadius => _radius(radiusDialog);
  BorderRadius? get thumbRadius => _radius(radiusThumb);
  BorderRadius? get chipRadius => _radius(radiusChip);
  BorderRadius? get segmentRadius => _radius(radiusSegment);
  BorderRadius? get badgeRadius => _radius(radiusBadge);
  BorderRadius? get tabCoverRadius => _radius(radiusTabCover);
  BorderRadius? get homeTileRadius => _radius(radiusHomeTile);

  BorderRadius borderRadiusScaled(double factor) =>
      BorderRadius.circular(radius * factor);

  static BorderRadius? _radius(double value) =>
      value > 0 ? BorderRadius.circular(value) : null;
}

class AppPattern {
  const AppPattern({
    required this.base,
    required this.dot,
    this.cell = 8,
    this.image,
    this.svg,
  });

  final Color base;
  final Color dot;
  final double cell;

  /// 主题包位图背景；有值时整屏改用图片而不是棋盘格。
  final Uint8List? image;

  /// 主题包 SVG 背景；优先于 [image]，整屏矢量渲染。
  final Uint8List? svg;
}

/// 背景星点动效 token：数量、闪烁、漂移、颜色全部来自主题。
///
/// 只在主题显式配置 `backgroundMotion` 时启用；不配置则保持静态背景。
class AppBackdropMotion {
  const AppBackdropMotion({
    required this.stars,
    required this.twinkle,
    required this.speed,
    required this.drift,
    required this.minSize,
    required this.maxSize,
    required this.colors,
    required this.glow,
    required this.seed,
  });

  final int stars;

  /// 闪烁幅度：0 不闪，1 从全暗到全亮。
  final double twinkle;

  /// 闪烁与漂移速度倍率。
  final double speed;

  /// 每个动画周期向上漂移的屏幕高度比例。
  final double drift;

  final double minSize;
  final double maxSize;
  final List<Color> colors;

  /// 光晕强度：0 关闭，1 最亮。
  final double glow;

  /// 由主题 id 生成的稳定种子，保证同一主题的星点位置不跳。
  final int seed;

  /// 主题 token 每次构建都会生成新实例；按值比较，避免无意义的动效重置。
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AppBackdropMotion ||
        other.stars != stars ||
        other.twinkle != twinkle ||
        other.speed != speed ||
        other.drift != drift ||
        other.minSize != minSize ||
        other.maxSize != maxSize ||
        other.glow != glow ||
        other.seed != seed ||
        other.colors.length != colors.length) {
      return false;
    }
    for (var i = 0; i < colors.length; i += 1) {
      if (other.colors[i] != colors[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    stars,
    twinkle,
    speed,
    drift,
    minSize,
    maxSize,
    glow,
    seed,
    Object.hashAll(colors),
  );
}

/// 动效 token。主题可以调快调慢，也可以为每个事件提供配方；
/// 页面与组件不写死 `Duration` / `Curves`，也不直接拼过渡动画。
class AppMotion {
  const AppMotion({
    required this.fast,
    required this.base,
    required this.slow,
    required this.standard,
    required this.emphasized,
    required this.toast,
    this.recipes = const <MotionEvent, MotionRecipe>{},
    this.clips = const <MotionClip>[],
    this.assignments = const <String, String>{},
    this.bindings = const <String, String>{},
  });

  final Duration fast;
  final Duration base;
  final Duration slow;
  final Curve standard;
  final Curve emphasized;

  /// 轻提示停留时长。
  final Duration toast;

  /// 事件 → 配方表；缺失的事件用默认配方。
  final Map<MotionEvent, MotionRecipe> recipes;

  /// 主题自带的整体动画成品（自定义预设里的成品由预设单独保存）。
  final List<MotionClip> clips;

  /// 操作名 → 整体动画成品 id；未写时由对应事件配方回落合成。
  final Map<String, String> assignments;

  /// 控件锚点 id / `any.button` → 控件整体动画成品 id。
  final Map<String, String> bindings;

  /// 取某个事件的配方；主题没写时返回默认配方。
  MotionRecipe recipeFor(MotionEvent event) =>
      recipes[event] ??
      defaultMotionRecipe(event, fast: fast, base: base, standard: standard);
}

class AppPatterns {
  const AppPatterns({
    required this.page,
    required this.panel,
    required this.sunk,
    required this.field,
  });

  final AppPattern page;
  final AppPattern panel;
  final AppPattern sunk;
  final AppPattern field;
}

/// 主题实现接口。新增主题只需要实现这三项，并在 `themes/registry.dart` 注册。
abstract interface class AppTheme {
  String get id;
  String get name;
  ThemeKind get kind;
  ThemeTokens get tokens;
}

/// 把当前主题挂到 widget 树上；页面用 `context.tokens` 取。
class AppThemeScope extends InheritedWidget {
  const AppThemeScope({super.key, required this.theme, required super.child});

  final AppTheme theme;

  static AppTheme of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AppThemeScope>()?.theme ??
        _fallback;
  }

  static ThemeTokens tokensOf(BuildContext context) => of(context).tokens;

  @override
  bool updateShouldNotify(AppThemeScope oldWidget) => oldWidget.theme != theme;

  static const AppTheme _fallback = _DefaultTheme();
}

extension AppThemeContext on BuildContext {
  ThemeTokens get tokens => AppThemeScope.tokensOf(this);
}

/// 极端情况下（例如脱离 App 单独渲染组件）使用的兜底主题。
class _DefaultTheme implements AppTheme {
  const _DefaultTheme();

  @override
  String get id => 'fallback';

  @override
  String get name => '默认';

  @override
  ThemeKind get kind => ThemeKind.night;

  @override
  ThemeTokens get tokens => const ThemeTokens(
    colors: AppColors(
      page: Color(0xFF000000),
      pageDot: Color(0xFF0F0F19),
      panel: Color(0xFF14141D),
      panelDot: Color(0xFF1A1A26),
      sunk: Color(0xFF0B0B12),
      sunkDot: Color(0xFF14141F),
      frame: Color(0xFF6A6A99),
      shade: Color(0xFF26263C),
      accent: Color(0xFFFFD23F),
      accentDark: Color(0xFFF4C437),
      success: Color(0xFF5CFF8F),
      danger: Color(0xFFFF5A5F),
      text: Color(0xFFDCDCF0),
      muted: Color(0xFF8E8EA8),
      label: Color(0xFFB4B4CC),
      icon: Color(0xFFB4B4CC),
      field: Color(0xFF20202E),
      fieldDot: Color(0xFF272738),
      focus: Color(0xFF38E8FF),
      disabled: Color(0xFF8E8EA8),
      overlay: Color(0x8A000000),
      selection: Color(0x4738E8FF),
      scrollbar: Color(0xFF8E8EA8),
      divider: Color(0xFF26263C),
    ),
    type: AppType(
      family: 'FusionPixel',
      display: TextStyle(
        fontFamily: 'FusionPixel',
        fontSize: 28,
        height: 1.2,
        letterSpacing: 3,
        fontWeight: FontWeight.w700,
        color: Color(0xFFDCDCF0),
      ),
      heading: TextStyle(
        fontFamily: 'FusionPixel',
        fontSize: 15,
        height: 1.2,
        letterSpacing: 1.2,
        fontWeight: FontWeight.w700,
        color: Color(0xFFDCDCF0),
      ),
      body: TextStyle(
        fontFamily: 'FusionPixel',
        fontSize: 12,
        height: 1.5,
        color: Color(0xFFDCDCF0),
      ),
      caption: TextStyle(
        fontFamily: 'FusionPixel',
        fontSize: 12,
        height: 1.6,
        color: Color(0xFF8E8EA8),
      ),
      label: TextStyle(
        fontFamily: 'FusionPixel',
        fontSize: 12,
        height: 1.4,
        letterSpacing: 0.5,
        color: Color(0xFFB4B4CC),
      ),
      button: TextStyle(
        fontFamily: 'FusionPixel',
        fontSize: 11,
        height: 1.2,
        color: Color(0xFFB4B4CC),
      ),
      micro: TextStyle(
        fontFamily: 'FusionPixel',
        fontSize: 10,
        height: 1.2,
        color: Color(0xFF8E8EA8),
      ),
    ),
    tabBar: AppTabBarTokens(
      label: TextStyle(
        fontFamily: 'FusionPixel',
        fontSize: 14,
        height: 1.2,
        fontWeight: FontWeight.w600,
        color: Color(0xFF8E8EA8),
      ),
      selectedLabel: TextStyle(
        fontFamily: 'FusionPixel',
        fontSize: 16,
        height: 1.2,
        fontWeight: FontWeight.w700,
        color: Color(0xFFDCDCF0),
      ),
    ),
    metrics: AppMetrics(
      border: 2,
      shadow: 4,
      bracket: 10,
      cell: 8,
      xs: 4,
      sm: 6,
      md: 10,
      lg: 16,
      xl: 22,
      pagePadding: EdgeInsets.fromLTRB(16, 24, 20, 24),
      buttonHeight: 36,
      fieldHeight: 32,
      iconSmall: 14,
      icon: 18,
      iconGap: 5,
      progressHeight: 8,
      coverThumb: 88,
      historyThumb: 56,
      indexBarWidth: 18,
      indexBubbleSize: 72,
      indexBubbleGap: 44,
      tabBarHeight: 52,
      tabBarCoverSize: 22,
      tabBarCoverGap: 5,
      quickButton: 40,
      selectAllButton: 68,
      homeHeaderHeight: 48,
      homeTabIndicatorWidth: 28,
      homeTabIndicatorHeight: 3,
      menuWidth: 20,
      menuLineHeight: 2,
      menuLineGap: 4,
      homeGridGap: 12,
      homeTileCut: 10,
      drawerWidth: 300,
      popoverWidth: 280,
      popoverMaxHeight: 440,
      colorLabelWidth: 84,
      panelPadding: EdgeInsets.all(14),
      wellPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      actionButtonHeight: 56,
      radius: 0,
      radiusPanel: 0,
      radiusButton: 0,
      radiusField: 0,
      radiusDialog: 0,
      radiusThumb: 0,
      radiusChip: 0,
      radiusSegment: 0,
      radiusBadge: 0,
      radiusTabCover: 5,
      radiusHomeTile: 0,
      disabledOpacity: 0.6,
      flat: false,
    ),
    patterns: AppPatterns(
      page: AppPattern(base: Color(0xFF000000), dot: Color(0xFF0F0F19)),
      panel: AppPattern(base: Color(0xFF14141D), dot: Color(0xFF1A1A26)),
      sunk: AppPattern(base: Color(0xFF0B0B12), dot: Color(0xFF14141F)),
      field: AppPattern(base: Color(0xFF20202E), dot: Color(0xFF272738)),
    ),
    motion: AppMotion(
      fast: Duration(milliseconds: 120),
      base: Duration(milliseconds: 200),
      slow: Duration(milliseconds: 320),
      standard: Curves.easeOutCubic,
      emphasized: Curves.easeOutBack,
      toast: Duration(seconds: 3),
    ),
    icons: AppIcons.defaults,
    player: AppPlayerTokens(
      background: Color(0xFF000000),
      topScrim: Color(0xE6000000),
      bottomScrim: Color(0xF2000000),
      surface: Color(0xCC0B0B12),
      surfaceAlt: Color(0xFF20202E),
      sheet: Color(0xF214141D),
      foreground: Color(0xFFFFFFFF),
      muted: Color(0xFFC8C8D8),
      track: Color(0x66FFFFFF),
      played: Color(0xFFFFFFFF),
      thumb: Color(0xFFFFFFFF),
      hudBackground: Color(0xB3000000),
      hudForeground: Color(0xFFFFFFFF),
      error: Color(0xFFFF8A8F),
    ),
    music: AppMusicPlayerTokens(
      background: Color(0xFF0F0F16),
      backgroundTop: Color(0xFF2A2517),
      backgroundMiddle: Color(0xFF1A1A26),
      backgroundBottom: Color(0xFF0F0F16),
      glow: Color(0x33FFD23F),
      card: Color(0x8C14141D),
      surface: Color(0xFF1A1A26),
      surfaceAlt: Color(0xFF20202E),
      sheet: Color(0xFF14141D),
      outline: Color(0xFF3F3F5B),
      foreground: Color(0xFFDCDCF0),
      muted: Color(0xFF8E8EA8),
      track: Color(0xFF2A2A3B),
      played: Color(0xFFFFD23F),
      accentSoft: Color(0xFF28241A),
      thumb: Color(0xFFFFD23F),
      playForeground: Color(0xFF000000),
      playGlow: Color(0x59FFD23F),
      disc: Color(0xFF5A4D27),
      discGroove: Color(0xFF937F3B),
      discRim: Color(0xFF8C7E4D),
      arm: Color(0xFF84848F),
      armWeight: Color(0xFFB89A2F),
      noticeBackground: Color(0xFF28241A),
      noticeForeground: Color(0xFFB4B4CC),
      error: Color(0xFFFF5A5F),
      shadow: Color(0xFF26263C),
    ),
    soda: AppSodaPlayerTokens(
      lyric: AppSodaLyricTokens(
        currentStyle: TextStyle(
          fontFamily: 'FusionPixel',
          fontSize: 16,
          height: 1.35,
          letterSpacing: 0.2,
          fontWeight: FontWeight.w500,
          color: Color(0xEBE8EBDC),
        ),
        nextStyle: TextStyle(
          fontFamily: 'FusionPixel',
          fontSize: 15,
          height: 1.35,
          letterSpacing: 0.2,
          fontWeight: FontWeight.w400,
          color: Color(0xE0A0A894),
        ),
      ),
      background: Color(0xFF12160F),
      backgroundTop: Color(0xFF3A3A16),
      backgroundMiddle: Color(0xFF1C2118),
      backgroundBottom: Color(0xFF12160F),
      glow: Color(0x38FFD23F),
      surface: Color(0xFF1E241B),
      surfaceAlt: Color(0xFF262E22),
      sheet: Color(0xFF141A13),
      outline: Color(0xFF47503D),
      foreground: Color(0xFFE8EBDC),
      muted: Color(0xFFA0A894),
      track: Color(0xFF313A2C),
      played: Color(0xFFFFD23F),
      progressTrack: Color(0x47E8EBDC),
      progressPlayed: Color(0xFFE8EBDC),
      progressThumb: Color(0xFFE8EBDC),
      progressThumbGlow: Color(0x00000000),
      progressTouchHeight: 26,
      accentSoft: Color(0xFF34331F),
      thumb: Color(0xFFFFE27A),
      playForeground: Color(0xFF000000),
      playGlow: Color(0x66FFD23F),
      noticeBackground: Color(0xFF34331F),
      noticeForeground: Color(0xFFD7DBC4),
      error: Color(0xFFFF6B6B),
      shadow: Color(0xFF2E3528),
      tabPlaySize: 52,
      tabPlayStroke: 2.5,
      tabPlayIconSize: 30,
      actionIconSize: 32,
      actionButtonSize: 48,
      actionGap: 20,
      tabEqualizerBarWidth: 2,
      tabEqualizerGap: 2,
      tabEqualizerMinHeight: 4,
      tabEqualizerMaxHeight: 11,
      tabEqualizerPeriod: Duration(milliseconds: 1100),
      tabEqualizerColor: Color(0xFFFFFFFF),
      tabEqualizerScrim: Color(0x59000000),
    ),
    homeShapes: defaultHomeTileShapes,
  );
}
