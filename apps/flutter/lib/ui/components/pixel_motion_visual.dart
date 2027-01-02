import 'dart:async';

import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_visual.dart';
import '../motion/runtime/motion_scope.dart';
import '../primitives/pixel_icon.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';

/// 内置视觉动效（Lottie JSON）的共享播放器。
///
/// 只渲染 [MotionVisualKind] 白名单里的本地素材，页面与组件不直接使用 Lottie，
/// 也不接收任意文件路径。由本组件统一处理：
/// - 本地资源加载，不发起网络请求；
/// - 把素材里的语义图层映射到当前主题色（`accent` / `accentDark` / `text` /
///   `muted` / `panel`）；
/// - `MotionScope.reduceMotion` 时只绘制静态首帧，不启动 ticker；
/// - 素材缺失或解析失败时回退到 [fallbackIcon]；
/// - 不拦截点击，离开可视区域后由 `TickerMode` 自动暂停。
class PixelMotionVisual extends StatefulWidget {
  const PixelMotionVisual({
    super.key,
    required this.visual,
    required this.size,
    this.fallbackIcon,
    this.semanticLabel,
    this.loop = false,
  });

  /// 内置视觉动效素材；只能来自 [MotionVisualKind]。
  final MotionVisualKind visual;

  /// 动画显示边长（正方形），取自当前主题 metrics。
  final double size;

  /// 加载中 / 加载失败时显示的占位图标。
  final ThemeIcon? fallbackIcon;

  /// 无障碍语义文案；为空时对读屏隐藏装饰动画。
  final String? semanticLabel;

  /// 是否循环播放；为空时默认播放一次后停在末帧。
  final bool loop;

  @override
  State<PixelMotionVisual> createState() => _PixelMotionVisualState();
}

class _PixelMotionVisualState extends State<PixelMotionVisual>
    with TickerProviderStateMixin {
  LottieComposition? _composition;
  AnimationController? _controller;
  MotionVisualKind? _requestedVisual;
  bool _failed = false;
  bool _reduceMotion = false;
  double _rate = 1;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _readMotionSettings();
    if (!_started || _requestedVisual != widget.visual) {
      _started = true;
      unawaited(_load(widget.visual));
    }
    _syncPlayback();
  }

  @override
  void didUpdateWidget(covariant PixelMotionVisual oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visual != widget.visual) {
      _stopPlayback();
      _composition = null;
      _failed = false;
      unawaited(_load(widget.visual));
    } else if (oldWidget.loop != widget.loop) {
      _syncPlayback();
    }
  }

  void _readMotionSettings() {
    final scope = MotionScope.maybeOf(context);
    _reduceMotion = scope?.reduceMotion ?? false;
    final rate = scope?.rate ?? 1;
    _rate = rate <= 0 ? 1 : rate;
  }

  Future<void> _load(MotionVisualKind visual) async {
    _requestedVisual = visual;
    try {
      final bundle = DefaultAssetBundle.of(context);
      final composition = await AssetLottie(
        visual.asset,
        bundle: bundle,
      ).load();
      if (!mounted || _requestedVisual != visual) return;
      _composition = composition;
      _failed = false;
      setState(() {});
      _syncPlayback();
    } catch (_) {
      if (!mounted || _requestedVisual != visual) return;
      _stopPlayback();
      _composition = null;
      _failed = true;
      setState(() {});
    }
  }

  void _syncPlayback() {
    if (!_started) return;
    final composition = _composition;
    if (composition == null || _failed || _reduceMotion) {
      _stopPlayback();
      return;
    }
    final controller = _controller ??= AnimationController(vsync: this);
    final micros = (composition.duration.inMicroseconds / _rate).round();
    if (micros <= 0) {
      _stopPlayback();
      return;
    }
    controller.duration = Duration(microseconds: micros);
    controller.stop();
    if (widget.loop) {
      controller.repeat();
    } else {
      controller.forward(from: 0);
    }
  }

  void _stopPlayback() {
    final controller = _controller;
    if (controller == null) return;
    controller
      ..stop()
      ..value = 0;
  }

  LottieDelegates _delegates(ThemeTokens t) => LottieDelegates(
    values: [
      ValueDelegate.strokeColor(const [
        'rippleA',
        'Ring',
        'Stroke',
      ], value: t.colors.accent),
      ValueDelegate.strokeColor(const [
        'rippleB',
        'Ring',
        'Stroke',
      ], value: t.colors.accent),
      ValueDelegate.color(const [
        'record',
        'Accent',
        'Fill',
      ], value: t.colors.accent),
      ValueDelegate.strokeColor(const [
        'record',
        'Groove',
        'Stroke',
      ], value: t.colors.accentDark),
      ValueDelegate.color(const [
        'record',
        'Hole',
        'Fill',
      ], value: t.colors.panel),
      ValueDelegate.color(const [
        'record',
        'Notch',
        'Fill',
      ], value: t.colors.panel),
      ValueDelegate.color(const [
        'sparkA',
        'Star',
        'Fill',
      ], value: t.colors.accent),
      ValueDelegate.color(const [
        'sparkB',
        'Star',
        'Fill',
      ], value: t.colors.text),
      ValueDelegate.color(const [
        'sparkC',
        'Star',
        'Fill',
      ], value: t.colors.muted),
    ],
  );

  Widget _fallback(ThemeTokens t) => Center(
    child: PixelIcon(
      widget.fallbackIcon ?? t.icons.animation,
      size: widget.size / 2,
      color: t.colors.icon,
    ),
  );

  Widget _frame(
    LottieComposition composition,
    LottieDelegates delegates,
    double progress,
  ) {
    return RawLottie(
      composition: composition,
      delegates: delegates,
      progress: progress,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      alignment: Alignment.center,
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final composition = _composition;
    Widget content;
    if (_failed || composition == null) {
      content = _fallback(t);
    } else {
      final delegates = _delegates(t);
      final controller = _controller;
      if (_reduceMotion || controller == null) {
        content = _frame(composition, delegates, 0);
      } else {
        content = AnimatedBuilder(
          animation: controller,
          builder: (context, _) =>
              _frame(composition, delegates, controller.value),
        );
      }
    }
    final sized = SizedBox(
      width: widget.size,
      height: widget.size,
      child: IgnorePointer(child: content),
    );
    final label = widget.semanticLabel;
    return label == null
        ? ExcludeSemantics(child: sized)
        : Semantics(label: label, image: true, child: sized);
  }
}
