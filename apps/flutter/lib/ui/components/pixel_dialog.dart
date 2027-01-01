import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_scope.dart';
import '../motion/runtime/motion_transition.dart';
import '../theme/app_theme.dart';
import '../primitives/pixel_controls.dart';
import '../primitives/pixel_icon.dart';
import '../primitives/pixel_panel.dart';
import '../primitives/pixel_pressable.dart';
import '../theme/theme_icons.dart';

/// 对话框动作。`value` 为 null 表示「取消 / 关闭」。
class PixelDialogAction<T> {
  const PixelDialogAction({
    required this.label,
    this.value,
    this.resolve,
    this.canSubmit,
    this.primary = false,
    this.danger = false,
    this.enabled = true,
  });

  final String label;
  final T? value;

  /// 动态结果（例如把输入框内容带回页面）；优先于 [value]。
  final T Function()? resolve;

  /// 返回 false 时按钮不关闭对话框（用于输入校验）。
  final bool Function()? canSubmit;
  final bool primary;
  final bool danger;
  final bool enabled;
}

/// 统一样式的对话框：标题 + 可选说明 / 内容 + 动作按钮。
///
/// 页面不要直接 `showDialog + Dialog + PixelPanel`，否则换肤时对话框背景、
/// 内边距、按钮排布会各写一份。
Future<T?> showPixelDialog<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  WidgetBuilder? body,
  List<PixelDialogAction<T>> actions = const [],
}) {
  final t = context.tokens;
  const surfaceMatch = <String, String>{'surface': 'dialog'};
  final openDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.surfaceOpen,
    match: surfaceMatch,
  );
  final closeDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.surfaceClose,
    match: surfaceMatch,
  );
  return Navigator.of(context, rootNavigator: true).push<T>(
    _PixelDialogRoute<T>(
      barrierDismissible: true,
      barrierLabel: title,
      barrierColor: t.colors.overlay,
      transitionDuration: openDuration,
      reverseDuration: closeDuration,
      pageBuilder: (dialogContext, _, _) {
        final tokens = dialogContext.tokens;
        return Dialog(
          backgroundColor: tokens.colors.panel,
          insetPadding: EdgeInsets.all(tokens.metrics.lg),
          shape: RoundedRectangleBorder(
            borderRadius: tokens.metrics.dialogRadius ?? BorderRadius.zero,
          ),
          child: PixelPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: tokens.type.heading),
                if (subtitle != null) ...[
                  SizedBox(height: tokens.metrics.sm),
                  Text(subtitle, style: tokens.type.caption),
                ],
                if (body != null) ...[
                  SizedBox(height: tokens.metrics.md),
                  Flexible(child: Builder(builder: body)),
                ],
                if (actions.isNotEmpty) ...[
                  SizedBox(height: tokens.metrics.md),
                  _DialogActions<T>(actions: actions),
                ],
              ],
            ),
          ),
        );
      },
      transitionBuilder: (dialogContext, animation, _, child) {
        return buildMotionTransition(
          dialogContext,
          enterTrigger: MotionTriggerKind.surfaceOpen,
          exitTrigger: MotionTriggerKind.surfaceClose,
          match: surfaceMatch,
          animation: animation,
          child: child,
        );
      },
    ),
  );
}

/// 支持分别设置进入 / 退出时长的对话框路由。
class _PixelDialogRoute<T> extends RawDialogRoute<T> {
  _PixelDialogRoute({
    required super.pageBuilder,
    required super.barrierDismissible,
    required super.barrierLabel,
    required super.barrierColor,
    required super.transitionDuration,
    required this.reverseDuration,
    super.transitionBuilder,
  });

  final Duration reverseDuration;

  @override
  Duration get reverseTransitionDuration => reverseDuration;
}

class _DialogActions<T> extends StatelessWidget {
  const _DialogActions({required this.actions});

  final List<PixelDialogAction<T>> actions;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (actions.length == 1) {
      final action = actions.first;
      return Align(
        alignment: Alignment.centerRight,
        child: PixelButton(
          label: action.label,
          primary: action.primary,
          danger: action.danger,
          onTap: action.enabled
              ? () {
                  if (!(action.canSubmit?.call() ?? true)) return;
                  Navigator.of(context)
                      .pop(action.resolve?.call() ?? action.value);
                }
              : null,
        ),
      );
    }
    return Row(
      children: [
        for (var index = 0; index < actions.length; index += 1) ...[
          if (index > 0) SizedBox(width: t.metrics.md),
          Expanded(
            child: PixelButton(
              label: actions[index].label,
              primary: actions[index].primary,
              danger: actions[index].danger,
              expanded: true,
              onTap: actions[index].enabled
                  ? () {
                      if (!(actions[index].canSubmit?.call() ?? true)) {
                        return;
                      }
                      Navigator.of(context).pop(
                        actions[index].resolve?.call() ?? actions[index].value,
                      );
                    }
                  : null,
            ),
          ),
        ],
      ],
    );
  }
}

/// 单行 / 多行文字输入对话框。
///
/// 输入框控制器由对话框内部的 State 管理：关闭动画结束后才 dispose，
/// 页面不需要自己 `TextEditingController` + `whenComplete(dispose)`。
Future<String?> showPixelTextInputDialog({
  required BuildContext context,
  required String title,
  String? subtitle,
  String? label,
  String hint = '',
  String initial = '',
  bool obscure = false,
  int minLines = 1,
  int maxLines = 1,
  TextInputType? keyboardType,
  String confirmLabel = '确定',
  String? Function(String value)? validator,
  List<PixelDialogAction<String>> extraActions = const [],
}) {
  final value = ValueNotifier<String>(initial);
  return showPixelDialog<String>(
    context: context,
    title: title,
    subtitle: subtitle,
    body: (_) => _TextInputBody(
      value: value,
      label: label,
      hint: hint,
      initial: initial,
      obscure: obscure,
      minLines: minLines,
      maxLines: maxLines,
      keyboardType: keyboardType,
      validator: validator,
    ),
    actions: [
      const PixelDialogAction<String>(label: '取消'),
      ...extraActions,
      PixelDialogAction<String>(
        label: confirmLabel,
        primary: true,
        canSubmit: () => validator?.call(value.value) == null,
        resolve: () => value.value.trim(),
      ),
    ],
  );
}

class _TextInputBody extends StatefulWidget {
  const _TextInputBody({
    required this.value,
    required this.label,
    required this.hint,
    required this.initial,
    required this.obscure,
    required this.minLines,
    required this.maxLines,
    required this.keyboardType,
    this.validator,
  });

  final ValueNotifier<String> value;
  final String? label;
  final String hint;
  final String initial;
  final bool obscure;
  final int minLines;
  final int maxLines;
  final TextInputType? keyboardType;
  final String? Function(String value)? validator;

  @override
  State<_TextInputBody> createState() => _TextInputBodyState();
}

class _TextInputBodyState extends State<_TextInputBody> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial)
      ..addListener(_sync);
    _error = widget.validator?.call(widget.initial);
  }

  void _sync() {
    widget.value.value = _controller.text;
    final error = widget.validator?.call(_controller.text);
    if (error == _error) return;
    setState(() => _error = error);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_sync)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Text(widget.label!, style: t.type.label),
          SizedBox(height: t.metrics.xs),
        ],
        PixelTextField(
          controller: _controller,
          hint: widget.hint,
          obscure: widget.obscure,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          keyboardType: widget.keyboardType,
          autofocus: true,
        ),
        if (_error != null) ...[
          SizedBox(height: t.metrics.xs),
          Text(_error!, style: t.type.caption.copyWith(color: t.colors.danger)),
        ],
      ],
    );
  }
}

/// 底部动作表的一行。
class PixelSheetAction<T> {
  const PixelSheetAction({
    required this.icon,
    required this.label,
    required this.value,
    this.danger = false,
    this.trailing,
  });

  final ThemeIcon icon;
  final String label;
  final T value;
  final bool danger;

  /// 右侧状态 / 动作文字（如「未登录」「昵称」）；为空时不占位。
  final String? trailing;
}

/// 底部动作表的分组：面板顶部用分段控件切换，每组各自带动作行。
class PixelSheetTab<T> {
  const PixelSheetTab({
    required this.icon,
    required this.label,
    required this.actions,
  });

  final ThemeIcon icon;
  final String label;
  final List<PixelSheetAction<T>> actions;
}

/// 通用底部面板：承载任意内容，统一走 `surface.open/close` + `surface: sheet`。
///
/// 页面不要直接调用 `showModalBottomSheet`；否则视频、设置等自定义面板会
/// 绕过用户配置的底部面板动画。
Future<T?> showPixelSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? barrierLabel,
}) {
  return _pushPixelSheetRoute<T>(
    context,
    barrierLabel: barrierLabel ?? '关闭',
    pageBuilder: (sheetContext) {
      final tokens = sheetContext.tokens;
      return Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          width: double.infinity,
          child: Material(
            color: tokens.colors.panel,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: tokens.metrics.panelRadius ?? BorderRadius.zero,
            ),
            child: PixelSheetDragSurface(
              onDismiss: () => Navigator.of(sheetContext).pop(),
              child: builder(sheetContext),
            ),
          ),
        ),
      );
    },
  );
}

/// 统一样式的底部动作表；页面不要手写 `showModalBottomSheet + 列表`。
Future<T?> showPixelActionSheet<T>({
  required BuildContext context,
  required List<PixelSheetAction<T>> actions,
  String? title,
}) => _pushPixelSheetRoute<T>(
  context,
  barrierLabel: title ?? '关闭',
  pageBuilder: (sheetContext) =>
      _PixelSheetBody<T>(title: title, actions: actions),
);

/// 带 tab 分组的底部动作表：默认选中第一组，切换 tab 不关闭面板；
/// 点击动作行直接返回对应 `value`。
Future<T?> showPixelTabbedActionSheet<T>({
  required BuildContext context,
  required List<PixelSheetTab<T>> tabs,
  String? title,
}) => _pushPixelSheetRoute<T>(
  context,
  barrierLabel: title ?? '关闭',
  pageBuilder: (sheetContext) => _PixelSheetBody<T>(title: title, tabs: tabs),
);

Future<T?> _pushPixelSheetRoute<T>(
  BuildContext context, {
  required String barrierLabel,
  required WidgetBuilder pageBuilder,
}) {
  final base = context.tokens;
  const surfaceMatch = <String, String>{'surface': 'sheet'};
  final openDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.surfaceOpen,
    match: surfaceMatch,
  );
  final closeDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.surfaceClose,
    match: surfaceMatch,
  );
  return Navigator.of(context, rootNavigator: true).push<T>(
    _PixelSheetRoute<T>(
      barrierDismissible: true,
      barrierLabel: barrierLabel,
      barrierColor: base.colors.overlay,
      transitionDuration: openDuration,
      reverseDuration: closeDuration,
      pageBuilder: (sheetContext, _, _) => pageBuilder(sheetContext),
      transitionBuilder: (sheetContext, animation, _, child) {
        return buildMotionTransition(
          sheetContext,
          enterTrigger: MotionTriggerKind.surfaceOpen,
          exitTrigger: MotionTriggerKind.surfaceClose,
          match: surfaceMatch,
          animation: animation,
          child: child,
        );
      },
    ),
  );
}

/// 底部面板的统一拖拽层：从顶部向下拖时跟手，松手后按位移 / 速度
/// 决定关闭或弹簧回弹。拖拽直接改位移，不重播整段 open 程序。
class PixelSheetDragSurface extends StatefulWidget {
  const PixelSheetDragSurface({
    super.key,
    required this.child,
    required this.onDismiss,
  });

  final Widget child;
  final VoidCallback onDismiss;

  @override
  State<PixelSheetDragSurface> createState() => _PixelSheetDragSurfaceState();
}

class _PixelSheetDragSurfaceState extends State<PixelSheetDragSurface>
    with SingleTickerProviderStateMixin {
  late final AnimationController _offset;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _offset = AnimationController.unbounded(vsync: this);
  }

  void _dismiss() {
    if (_dismissed) return;
    _dismissed = true;
    widget.onDismiss();
  }

  void _start(DragStartDetails details) {
    _offset.stop();
  }

  void _update(DragUpdateDetails details) {
    _offset.value = (_offset.value + details.delta.dy).clamp(
      0.0,
      double.infinity,
    );
  }

  void _end(DragEndDetails details) {
    final height = MediaQuery.sizeOf(context).height;
    final velocity = details.primaryVelocity ?? 0;
    final close = _offset.value > height * 0.16 || velocity > 700;
    final reduceMotion = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    if (reduceMotion) {
      if (close) {
        _dismiss();
      } else {
        _offset.value = 0;
      }
      return;
    }
    final target = close ? height : 0.0;
    final spring = close
        ? Springs.standardDefaultSpatial
        : Springs.standardFastSpatial;
    _offset
        .animateWith(SpringSimulation(spring, _offset.value, target, velocity))
        .whenComplete(() {
          if (!mounted) return;
          if (close) _dismiss();
        });
  }

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Stack(
      children: [
        AnimatedBuilder(
          animation: _offset,
          child: widget.child,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, _offset.value),
            child: child,
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: t.metrics.buttonHeight * 0.6,
          child: GestureDetector(
            key: const ValueKey('pixel-sheet-drag-handle'),
            behavior: HitTestBehavior.translucent,
            onVerticalDragStart: _start,
            onVerticalDragUpdate: _update,
            onVerticalDragEnd: _end,
          ),
        ),
      ],
    );
  }
}

class _PixelSheetBody<T> extends StatefulWidget {
  const _PixelSheetBody({this.title, this.actions, this.tabs});

  final String? title;
  final List<PixelSheetAction<T>>? actions;
  final List<PixelSheetTab<T>>? tabs;

  @override
  State<_PixelSheetBody<T>> createState() => _PixelSheetBodyState<T>();
}

class _PixelSheetBodyState<T> extends State<_PixelSheetBody<T>> {
  int _index = 0;

  void _select(int index) {
    if (index == _index) return;
    setState(() => _index = index);
  }

  void _pick(PixelSheetAction<T> action) {
    Navigator.of(context).pop(action.value);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final tabs = widget.tabs;
    final current = tabs == null || tabs.isEmpty
        ? null
        : tabs[_index.clamp(0, tabs.length - 1)];
    final actions =
        current?.actions ?? widget.actions ?? <PixelSheetAction<T>>[];
    return Align(
      alignment: Alignment.bottomCenter,
      child: PixelSheetDragSurface(
        onDismiss: () => Navigator.of(context).pop(),
        child: Material(
          color: t.colors.panel,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: t.metrics.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.title != null)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        t.metrics.lg,
                        t.metrics.xs,
                        t.metrics.lg,
                        t.metrics.sm,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(widget.title!, style: t.type.label),
                      ),
                    ),
                  if (tabs != null && tabs.length > 1)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        t.metrics.lg,
                        0,
                        t.metrics.lg,
                        t.metrics.sm,
                      ),
                      child: PixelSegmented(
                        options: [
                          for (final tab in tabs)
                            (icon: tab.icon, label: tab.label),
                        ],
                        selected: _index,
                        onChanged: _select,
                      ),
                    ),
                  ..._actionsArea(context, t, tabs, actions),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 动作区：多 tab 时用 [IndexedStack] 按最高 tab 固定高度，切换 tab 不改变
  /// 面板高度；单 tab / 无 tab 保持按内容自适应。
  List<Widget> _actionsArea(
    BuildContext context,
    ThemeTokens t,
    List<PixelSheetTab<T>>? tabs,
    List<PixelSheetAction<T>> actions,
  ) {
    if (tabs == null || tabs.length < 2) {
      return [for (final action in actions) _actionRow(t, action)];
    }
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;
    return [
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: IndexedStack(
          index: _index.clamp(0, tabs.length - 1),
          children: [
            for (final tab in tabs)
              SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final action in tab.actions) _actionRow(t, action),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _actionRow(ThemeTokens t, PixelSheetAction<T> action) {
    final trailing = action.trailing?.trim() ?? '';
    return PixelPressable(
      key: ValueKey('sheet-action-${action.value}'),
      onTap: () => _pick(action),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: t.metrics.lg,
          vertical: t.metrics.md - 2,
        ),
        child: Row(
          children: [
            PixelIcon(
              action.icon,
              size: t.metrics.icon,
              color: action.danger ? t.colors.danger : t.colors.icon,
            ),
            SizedBox(width: t.metrics.md),
            Expanded(
              child: Text(
                action.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: action.danger
                    ? t.type.body.copyWith(color: t.colors.danger)
                    : t.type.body,
              ),
            ),
            if (trailing.isNotEmpty) ...[
              SizedBox(width: t.metrics.sm),
              Text(
                trailing,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.type.caption.copyWith(color: t.colors.label),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 支持分别设置进入 / 退出时长的底部动作表路由。
class _PixelSheetRoute<T> extends RawDialogRoute<T> {
  _PixelSheetRoute({
    required super.pageBuilder,
    required super.barrierDismissible,
    required super.barrierLabel,
    required super.barrierColor,
    required super.transitionDuration,
    required this.reverseDuration,
    super.transitionBuilder,
  });

  final Duration reverseDuration;

  @override
  Duration get reverseTransitionDuration => reverseDuration;
}

/// 结果卡 / 设置页通用的单选列表项。
class PixelChoiceOption<T> {
  const PixelChoiceOption({
    required this.value,
    required this.title,
    this.detail,
    this.selected = false,
    this.enabled = true,
  });

  final T value;
  final String title;
  final String? detail;
  final bool selected;
  final bool enabled;
}

/// 统一样式的单选列表对话框：标题 + 可滚动的选项列表，当前项打勾。
Future<T?> showPixelChoiceDialog<T>({
  required BuildContext context,
  required String title,
  required List<PixelChoiceOption<T>> options,
  String? subtitle,
}) {
  return showPixelDialog<T>(
    context: context,
    title: title,
    subtitle: subtitle,
    actions: [PixelDialogAction<T>(label: '取消')],
    body: (dialogContext) {
      final t = dialogContext.tokens;
      return ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: options.length,
        separatorBuilder: (_, _) =>
            Container(height: t.metrics.border / 2, color: t.colors.divider),
        itemBuilder: (_, index) {
          final option = options[index];
          return Opacity(
            opacity: option.enabled ? 1 : t.metrics.disabledOpacity,
            child: PixelPressable(
              onTap: option.enabled
                  ? () => Navigator.of(dialogContext).pop(option.value)
                  : null,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            option.title,
                            style: option.selected
                                ? t.type.body.copyWith(color: t.colors.accent)
                                : t.type.body,
                          ),
                          if (option.detail != null &&
                              option.detail!.isNotEmpty) ...[
                            SizedBox(height: t.metrics.xs),
                            Text(option.detail!, style: t.type.caption),
                          ],
                        ],
                      ),
                    ),
                    if (option.selected) ...[
                      SizedBox(width: t.metrics.sm),
                      PixelIcon(
                        t.icons.check,
                        size: t.metrics.icon,
                        color: t.colors.accent,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
