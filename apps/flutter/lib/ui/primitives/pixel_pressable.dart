import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_target.dart';
import '../motion/runtime/motion_press.dart';

/// 统一的可点控件包装：按下时触发 `press` 事件，松开回弹。
///
/// 按钮、菜单行、可点列表项都应使用它（或更具体的 PixelButton 等组件），
/// 避免各页面自己写 GestureDetector 后漏掉交互按压动画。
class PixelPressable extends StatefulWidget {
  const PixelPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onTapDown,
    this.onTapUp,
    this.onTapCancel,
    this.behavior = HitTestBehavior.opaque,
    this.motionId,
  });

  final Widget child;
  final VoidCallback? onTap;
  final GestureTapDownCallback? onTapDown;
  final GestureTapUpCallback? onTapUp;
  final GestureTapCancelCallback? onTapCancel;
  final HitTestBehavior behavior;

  /// 具名控件锚点：设置专属按压动画时只影响该控件。
  final String? motionId;

  @override
  State<PixelPressable> createState() => _PixelPressableState();
}

class _PixelPressableState extends State<PixelPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || widget.onTap == null) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    return MotionPress(
      pressed: _pressed,
      target: MotionTarget(
        roleId: MotionAnchorIds.buttonRole,
        anchorId: widget.motionId,
      ),
      child: GestureDetector(
        behavior: widget.behavior,
        onTap: widget.onTap,
        onTapDown: (details) {
          _setPressed(true);
          widget.onTapDown?.call(details);
        },
        onTapUp: (details) {
          _setPressed(false);
          widget.onTapUp?.call(details);
        },
        onTapCancel: () {
          _setPressed(false);
          widget.onTapCancel?.call();
        },
        child: widget.child,
      ),
    );
  }
}
