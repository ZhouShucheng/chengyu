import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../primitives/pixel_controls.dart';
import '../primitives/pixel_panel.dart';

/// 对话框动作。`value` 为 null 表示「取消 / 关闭」。
class PixelDialogAction<T> {
  const PixelDialogAction({
    required this.label,
    this.value,
    this.resolve,
    this.primary = false,
    this.danger = false,
    this.enabled = true,
  });

  final String label;
  final T? value;

  /// 动态结果（例如把输入框内容带回页面）；优先于 [value]。
  final T Function()? resolve;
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
  return showDialog<T>(
    context: context,
    builder: (dialogContext) {
      final t = dialogContext.tokens;
      return Dialog(
        backgroundColor: t.colors.panel,
        insetPadding: EdgeInsets.all(t.metrics.lg),
        child: PixelPanel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: t.type.heading),
              if (subtitle != null) ...[
                SizedBox(height: t.metrics.sm),
                Text(subtitle, style: t.type.caption),
              ],
              if (body != null) ...[
                SizedBox(height: t.metrics.md),
                Flexible(child: Builder(builder: body)),
              ],
              if (actions.isNotEmpty) ...[
                SizedBox(height: t.metrics.md),
                _DialogActions<T>(actions: actions),
              ],
            ],
          ),
        ),
      );
    },
  );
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
              ? () =>
                    Navigator.of(context)
                        .pop(action.resolve?.call() ?? action.value)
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
                  ? () => Navigator.of(context).pop(
                      actions[index].resolve?.call() ?? actions[index].value,
                    )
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
    ),
    actions: [
      const PixelDialogAction<String>(label: '取消'),
      PixelDialogAction<String>(
        label: confirmLabel,
        primary: true,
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
  });

  final ValueNotifier<String> value;
  final String? label;
  final String hint;
  final String initial;
  final bool obscure;
  final int minLines;
  final int maxLines;
  final TextInputType? keyboardType;

  @override
  State<_TextInputBody> createState() => _TextInputBodyState();
}

class _TextInputBodyState extends State<_TextInputBody> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial)
      ..addListener(_sync);
  }

  void _sync() => widget.value.value = _controller.text;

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
  });

  final IconData icon;
  final String label;
  final T value;
  final bool danger;
}

/// 统一样式的底部动作表；页面不要手写 `showModalBottomSheet + 列表`。
Future<T?> showPixelActionSheet<T>({
  required BuildContext context,
  required List<PixelSheetAction<T>> actions,
  String? title,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: context.tokens.colors.panel,
    builder: (sheetContext) {
      final t = sheetContext.tokens;
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.metrics.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    t.metrics.lg,
                    t.metrics.xs,
                    t.metrics.lg,
                    t.metrics.sm,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(title, style: t.type.label),
                  ),
                ),
              for (final action in actions)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(sheetContext).pop(action.value),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: t.metrics.lg,
                      vertical: t.metrics.md - 2,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          action.icon,
                          size: t.metrics.icon,
                          color: action.danger
                              ? t.colors.danger
                              : t.colors.label,
                        ),
                        SizedBox(width: t.metrics.md),
                        Text(
                          action.label,
                          style: action.danger
                              ? t.type.body.copyWith(color: t.colors.danger)
                              : t.type.body,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
