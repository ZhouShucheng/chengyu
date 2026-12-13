import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';
import 'theme_controller.dart';

/// 主题设置页：当前主题、新建 / 导入 / 导出 / 删除，以及内置 / 自定义 / 日间 / 夜间筛选。
class ThemeSettingsPage extends StatefulWidget {
  const ThemeSettingsPage({
    super.key,
    required this.theme,
    required this.files,
  });

  final ThemeController theme;
  final AppFiles files;

  @override
  State<ThemeSettingsPage> createState() => _ThemeSettingsPageState();
}

enum _ThemeFilter { builtIn, custom, day, night }

class _ThemeSettingsPageState extends State<ThemeSettingsPage> {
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

  void _toast(String message) {
    if (!mounted) return;
    showPixelToast(context, message);
  }

  List<AppTheme> _visibleThemes() {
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

  Future<void> _pickTheme(AppTheme active) async {
    final picked = await showPixelDialog<String>(
      context: context,
      title: '切换主题',
      body: (dialogContext) {
        final t = dialogContext.tokens;
        return ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.metrics.md - 2),
              child: PixelListRow(
                icon: Icons.restart_alt,
                iconColor: t.colors.muted,
                title: '跟随默认主题',
                subtitle: widget.theme.mode.label,
                onTap: () => Navigator.of(dialogContext).pop('__default__'),
              ),
            ),
            for (final theme in widget.theme.themes)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.md - 2),
                child: PixelListRow(
                  icon: theme.id == active.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  iconColor: theme.id == active.id
                      ? t.colors.accent
                      : t.colors.muted,
                  title: theme.name,
                  subtitle: theme.kind.label,
                  onTap: () => Navigator.of(dialogContext).pop(theme.id),
                ),
              ),
          ],
        );
      },
      actions: const [PixelDialogAction<String>(label: '取消')],
    );
    if (picked == null) return;
    if (picked == '__default__') {
      await widget.theme.useDefault();
    } else {
      await widget.theme.select(picked);
    }
  }

  Future<void> _createTheme() async {
    final raw = await showPixelTextInputDialog(
      context: context,
      title: '新建主题',
      subtitle: '粘贴主题 JSON；需要 id、name、colors，mode 为「日间」或「夜间」。',
      hint: '{"version":1,"format":"toolbox-theme",…}',
      minLines: 6,
      maxLines: 10,
      confirmLabel: '导入',
    );
    if (raw == null || raw.trim().isEmpty) return;
    final result = await widget.theme.installJson(raw);
    _toast(result.message);
  }

  Future<void> _importTheme() async {
    final bytes = await widget.files.pickFile();
    if (bytes == null) return;
    final result = await widget.theme.installBytes(bytes);
    _toast(result.message);
  }

  Future<void> _exportTheme(AppTheme active) async {
    try {
      final bytes = await widget.theme.exportBytes(theme: active);
      final support = await widget.files.supportDir();
      final temp = '$support/export-theme.tooltheme';
      await widget.files.writeBytes(temp, bytes);
      final saved = await widget.files.saveToDownloads(
        temp,
        '${active.name}.tooltheme',
      );
      await widget.files.deleteFile(temp);
      _toast('已导出到 $saved');
    } catch (error) {
      _toast('导出失败：$error');
    }
  }

  Future<void> _deleteTheme(AppTheme active) async {
    if (widget.theme.isBuiltIn(active.id)) {
      _toast('内置主题不能删除');
      return;
    }
    await widget.theme.uninstall(active.id);
    _toast('已删除「${active.name}」');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final brightness = MediaQuery.platformBrightnessOf(context);
    final active = widget.theme.themeFor(brightness);
    final visible = _visibleThemes();
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(
            title: '主题设置',
            showBack: true,
            subtitle: '当前主题可切换；内置与自定义主题按日间 / 夜间分类。',
          ),
          SizedBox(height: t.metrics.lg),
          PixelSelect(value: active.name, onTap: () => _pickTheme(active)),
          SizedBox(height: t.metrics.md),
          Row(
            children: [
              Expanded(
                child: PixelActionButton(
                  icon: Icons.add,
                  label: '新建',
                  primary: true,
                  onTap: _createTheme,
                ),
              ),
              SizedBox(width: t.metrics.sm),
              Expanded(
                child: PixelActionButton(
                  icon: Icons.file_upload_outlined,
                  label: '导入',
                  onTap: _importTheme,
                ),
              ),
              SizedBox(width: t.metrics.sm),
              Expanded(
                child: PixelActionButton(
                  icon: Icons.file_download_outlined,
                  label: '导出',
                  onTap: () => _exportTheme(active),
                ),
              ),
              SizedBox(width: t.metrics.sm),
              Expanded(
                child: PixelActionButton(
                  icon: Icons.delete_outline,
                  label: '删除',
                  onTap: () => _deleteTheme(active),
                ),
              ),
            ],
          ),
          SizedBox(height: t.metrics.md),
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
          SizedBox(height: t.metrics.md),
          if (visible.isEmpty)
            PixelEmptyState(
              icon: Icons.palette_outlined,
              message: _filter == _ThemeFilter.custom
                  ? '还没有自定义主题，点「导入」添加。'
                  : '这个分类下还没有主题。',
            )
          else
            PixelPanel(
              child: Column(
                children: [
                  for (var index = 0; index < visible.length; index += 1)
                    PixelListTile(
                      last: index == visible.length - 1,
                      child: PixelListRow(
                        icon: visible[index].id == active.id
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        iconColor: visible[index].id == active.id
                            ? t.colors.accent
                            : t.colors.muted,
                        title: visible[index].name,
                        subtitle:
                            '${visible[index].kind.label} · '
                            '${widget.theme.isBuiltIn(visible[index].id) ? '内置' : '自定义'}',
                        trailing: visible[index].id == active.id
                            ? Text(
                                '已启用',
                                style: t.type.caption.copyWith(
                                  color: t.colors.success,
                                ),
                              )
                            : null,
                        onTap: () => widget.theme.select(visible[index].id),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
