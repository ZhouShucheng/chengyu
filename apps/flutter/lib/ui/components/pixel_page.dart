import 'package:material_ui/material_ui.dart';

import '../primitives/pixel_display.dart';
import '../primitives/pixel_pattern.dart';
import '../slots/app_slots.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';

/// 页面骨架：主题底色 + 棋盘背景 + SafeArea。
///
/// 页面不要自己拼 `Scaffold + Stack + CheckerBackground`，否则换肤时背景、
/// 状态栏留白会各写一份。需要滚动时直接放 [PixelPageList] 或自建 ListView。
class PixelPage extends StatelessWidget {
  const PixelPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      backgroundColor: t.colors.page,
      body: Stack(
        children: [
          const Positioned.fill(child: CheckerBackground()),
          SafeArea(child: child),
        ],
      ),
    );
  }
}

/// 全屏舞台占位控制器：根级浮层（如迷你播放器）在舞台打开时隐藏。
class MediaStageController extends ChangeNotifier {
  int _active = 0;
  bool _notifyScheduled = false;
  bool _disposed = false;

  bool get active => _active > 0;

  void _notifySoon() {
    if (_notifyScheduled || _disposed) return;
    _notifyScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notifyScheduled = false;
      if (!_disposed) notifyListeners();
    });
  }

  void register() {
    _active += 1;
    _notifySoon();
  }

  void unregister() {
    if (_active <= 0) return;
    _active -= 1;
    _notifySoon();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// 向页面提供 [MediaStageController]；未挂载时全屏舞台照常工作。
class MediaStageScope extends InheritedWidget {
  const MediaStageScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final MediaStageController controller;

  static MediaStageController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MediaStageScope>()?.controller;

  @override
  bool updateShouldNotify(MediaStageScope oldWidget) =>
      controller != oldWidget.controller;
}

/// 沉浸式播放器舞台：纯色背景、不套普通页面棋盘格与标题栏。
class PixelMediaStage extends StatefulWidget {
  const PixelMediaStage({super.key, required this.child, this.background});

  final Widget child;

  /// 舞台兜底底色；不传时使用视频播放器的深色背景。
  final Color? background;

  @override
  State<PixelMediaStage> createState() => _PixelMediaStageState();
}

class _PixelMediaStageState extends State<PixelMediaStage> {
  MediaStageController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = MediaStageScope.maybeOf(context);
    if (identical(next, _controller)) return;
    _controller?.unregister();
    _controller = next;
    _controller?.register();
  }

  @override
  void dispose() {
    _controller?.unregister();
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      backgroundColor: widget.background ?? t.player.background,
      resizeToAvoidBottomInset: false,
      body: widget.child,
    );
  }
}

/// 带统一页面内边距的滚动列表。

/// 带统一页面内边距的滚动列表。
class PixelPageList extends StatelessWidget {
  const PixelPageList({
    super.key,
    required this.children,
    this.padding,
    this.controller,
  });

  final List<Widget> children;
  final EdgeInsets? padding;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListView(
      padding: padding ?? t.metrics.pagePadding,
      controller: controller,
      children: children,
    );
  }
}

/// 标题栏右侧的图标动作。

/// 标题栏右侧的图标动作。
class PixelHeaderAction {
  const PixelHeaderAction({
    required this.icon,
    required this.label,
    this.badge = 0,
    this.onTap,
    this.anchorKey,
  });

  final ThemeIcon icon;
  final String label;

  /// 大于 0 时在右上角显示计数角标（例如未完成下载数）。
  final int badge;
  final VoidCallback? onTap;

  /// 可选锚点：需要以该按钮为锚弹出浮层时传入。
  final GlobalKey? anchorKey;
}

/// 方形图标按钮：标题栏动作、返回键共用。

/// 页面标题栏：标题、说明、返回键与右侧动作。
///
/// - 根页面：`showBack: false, display: true`
/// - 二级页面：`showBack: true, display: false`
/// - 需要额外动作时用 [actions]，需要注入插件按钮时用 [slot]。
class PixelPageHeader extends StatelessWidget {
  const PixelPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showBack = false,
    this.onBack,
    this.display = false,
    this.actions = const [],
    this.trailing,
    this.slot,
  });

  final String title;
  final String? subtitle;
  final bool showBack;

  /// 自定义返回行为；为空时按路由返回（`Navigator.maybePop`）。
  final VoidCallback? onBack;

  /// 根页面用大号展示字；二级页面用 `heading`。
  final bool display;
  final List<PixelHeaderAction> actions;

  /// 自由尾部 widget，例如文字按钮。
  final Widget? trailing;

  /// 插件扩展点，排在内置动作之后。
  final AppSlot? slot;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final titleStyle = display ? t.type.display : t.type.heading;
    final slotWidgets = slot == null
        ? const <Widget>[]
        : context.uiSlots.build(context, slot!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (showBack) ...[
              PixelIconButton(
                icon: t.icons.arrowBack,
                label: '返回',
                onTap: onBack ?? () => Navigator.of(context).maybePop(),
              ),
              SizedBox(width: t.metrics.md),
            ],
            Expanded(
              child: Text(
                title,
                style: titleStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final widget in slotWidgets) ...[
              widget,
              SizedBox(width: t.metrics.sm),
            ],
            for (var index = 0; index < actions.length; index += 1) ...[
              if (index > 0) SizedBox(width: t.metrics.sm),
              KeyedSubtree(
                key: actions[index].anchorKey,
                child: PixelIconButton(
                  icon: actions[index].icon,
                  label: actions[index].label,
                  badge: actions[index].badge,
                  onTap: actions[index].onTap,
                ),
              ),
            ],
            if (trailing != null) ...[SizedBox(width: t.metrics.sm), trailing!],
          ],
        ),
        if (subtitle != null) ...[
          SizedBox(height: t.metrics.sm),
          Text(subtitle!, style: t.type.caption),
        ],
      ],
    );
  }
}

/// 面板小节标题：图标 + 标题。设置页与解析设置面板共用。
