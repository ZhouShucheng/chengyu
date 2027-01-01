import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'theme_controller.dart';

/// 切换主题弹窗：一行筛选标签（内置 / 自定义 / 日间 / 夜间）+ 下方主题列表。
///
/// 返回选中的主题 id；返回 `__default__` 表示改为跟随默认主题；取消返回 null。
/// 选择日间 / 夜间主题绑定时可自定义标题并隐藏「跟随默认」。
Future<String?> showThemePicker(
  BuildContext context,
  ThemeController theme, {
  String title = '切换主题',
  bool allowFollowDefault = true,
}) {
  return showPixelDialog<String>(
    context: context,
    title: title,
    body: (_) => _ThemePickerBody(theme: theme),
    actions: [
      if (allowFollowDefault)
        const PixelDialogAction<String>(label: '跟随默认', value: '__default__'),
      const PixelDialogAction<String>(label: '取消'),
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
          options: [
            (icon: t.icons.inventory, label: '内置'),
            (icon: t.icons.extension, label: '自定义'),
            (icon: t.icons.lightMode, label: '日间'),
            (icon: t.icons.darkMode, label: '夜间'),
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
                        child: Builder(
                          builder: (rowContext) {
                            final theme = visible[index];
                            final active = theme.id == activeId;
                            final previewBytes = theme is PaletteTheme
                                ? theme.resources.previewBytes
                                : null;
                            final previewSvg = theme is PaletteTheme
                                ? theme.resources.previewSvgBytes
                                : null;
                            final preview = previewBytes ?? previewSvg;
                            return PixelListRow(
                              leading: preview == null
                                  ? null
                                  : PixelIcon(
                                      active
                                          ? t.icons.radioOn
                                          : t.icons.radioOff,
                                      size: t.metrics.iconSmall,
                                      color: active
                                          ? t.colors.accent
                                          : t.colors.icon,
                                    ),
                              avatar: preview == null
                                  ? null
                                  : ClipRRect(
                                      borderRadius:
                                          t.metrics.thumbRadius ??
                                          BorderRadius.zero,
                                      child: previewSvg != null
                                          ? SvgPicture.memory(
                                              previewSvg,
                                              width: t.metrics.historyThumb,
                                              height: t.metrics.historyThumb,
                                              fit: BoxFit.cover,
                                              excludeFromSemantics: true,
                                              errorBuilder: (_, _, _) =>
                                                  const SizedBox.shrink(),
                                            )
                                          : PixelImageReveal(
                                              signal: previewBytes,
                                              child: Image.memory(
                                                previewBytes!,
                                                width: t.metrics.historyThumb,
                                                height: t.metrics.historyThumb,
                                                fit: BoxFit.cover,
                                                gaplessPlayback: true,
                                                errorBuilder: (_, _, _) =>
                                                    const SizedBox.shrink(),
                                              ),
                                            ),
                                    ),
                              icon: preview != null
                                  ? null
                                  : (active
                                        ? t.icons.radioOn
                                        : t.icons.radioOff),
                              iconColor: active
                                  ? t.colors.accent
                                  : t.colors.icon,
                              title: theme.name,
                              subtitle: [
                                theme.kind.label,
                                widget.theme.isBuiltIn(theme.id) ? '内置' : '自定义',
                                if (theme is PaletteTheme &&
                                    theme.palette.author != null)
                                  theme.palette.author!,
                              ].join(' · '),
                              onTap: () =>
                                  Navigator.of(rowContext).pop(theme.id),
                            );
                          },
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
