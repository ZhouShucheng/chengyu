import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'theme_controller.dart';

/// 切换主题弹窗：一行筛选标签（内置 / 自定义 / 日间 / 夜间）+ 下方主题列表。
///
/// 返回选中的主题 id；返回 `__default__` 表示改为跟随默认主题；取消返回 null。
Future<String?> showThemePicker(BuildContext context, ThemeController theme) {
  return showPixelDialog<String>(
    context: context,
    title: '切换主题',
    body: (_) => _ThemePickerBody(theme: theme),
    actions: const [
      PixelDialogAction<String>(label: '跟随默认', value: '__default__'),
      PixelDialogAction<String>(label: '取消'),
    ],
  );
}

enum _ThemeFilter { builtIn, custom, day, night }

class _ThemePickerBody extends StatefulWidget {
  const _ThemePickerBody({required this.theme});

  final ThemeController theme;

  @override
  State<_ThemePickerBody> createState() => _ThemePickerBodyState();
}

class _ThemePickerBodyState extends State<_ThemePickerBody> {
  _ThemeFilter _filter = _ThemeFilter.builtIn;

  @override
  void initState() {
    super.initState();
    widget.theme.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.theme.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  List<AppTheme> _visible() {
    final all = widget.theme.themes;
    return switch (_filter) {
      _ThemeFilter.builtIn =>
        all.where((theme) => widget.theme.isBuiltIn(theme.id)).toList(),
      _ThemeFilter.custom =>
        all.where((theme) => !widget.theme.isBuiltIn(theme.id)).toList(),
      _ThemeFilter.day =>
        all.where((theme) => theme.kind == ThemeKind.day).toList(),
      _ThemeFilter.night =>
        all.where((theme) => theme.kind == ThemeKind.night).toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final visible = _visible();
    final activeId = widget.theme.selectedId;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelSegmented(
          options: const [
            (icon: Icons.inventory_2_outlined, label: '内置'),
            (icon: Icons.extension_outlined, label: '自定义'),
            (icon: Icons.light_mode_outlined, label: '日间'),
            (icon: Icons.dark_mode_outlined, label: '夜间'),
          ],
          selected: _filter.index,
          onChanged: (index) =>
              setState(() => _filter = _ThemeFilter.values[index]),
        ),
        SizedBox(height: t.metrics.sm),
        if (visible.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
            child: Text(
              _filter == _ThemeFilter.custom
                  ? '还没有自定义主题，去主题设置页导入。'
                  : '这个分类下还没有主题。',
              style: t.type.caption,
              textAlign: TextAlign.center,
            ),
          )
        else
          Flexible(
            child: SingleChildScrollView(
              child: PixelPanel(
                padding: EdgeInsets.symmetric(
                  horizontal: t.metrics.md,
                  vertical: t.metrics.xs,
                ),
                child: Column(
                  children: [
                    for (var index = 0; index < visible.length; index += 1)
                      PixelListTile(
                        last: index == visible.length - 1,
                        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
                        child: PixelListRow(
                          icon: visible[index].id == activeId
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          iconColor: visible[index].id == activeId
                              ? t.colors.accent
                              : t.colors.muted,
                          title: visible[index].name,
                          subtitle:
                              '${visible[index].kind.label} · '
                              '${widget.theme.isBuiltIn(visible[index].id) ? '内置' : '自定义'}',
                          onTap: () =>
                              Navigator.of(context).pop(visible[index].id),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
