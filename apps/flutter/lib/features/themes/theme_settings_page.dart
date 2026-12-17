import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';
import 'theme_ai_prompt.dart';
import 'theme_controller.dart';
import 'theme_picker_dialog.dart';

const String _askAiAction = '__ask_ai__';

/// 主题设置页：跟随系统模式的日间 / 夜间主题、当前主题、新建 / 导入 / 导出 / 删除。
///
/// 切换主题使用 [showThemePicker] 弹窗（含内置 / 自定义 / 日间 / 夜间筛选）。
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

class _ThemeSettingsPageState extends State<ThemeSettingsPage> {
  final GlobalKey _actionsKey = GlobalKey();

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
    showPixelToast(context, message, anchorKey: _actionsKey);
  }

  Future<void> _pickTheme() async {
    final picked = await showThemePicker(context, widget.theme);
    if (picked == null) return;
    if (picked == '__default__') {
      await widget.theme.useDefault();
    } else {
      await widget.theme.select(picked);
    }
  }

  Future<void> _pickDayTheme() async {
    final picked = await showThemePicker(
      context,
      widget.theme,
      title: '选择日间主题',
      allowFollowDefault: false,
    );
    if (picked == null || picked == '__default__') return;
    await widget.theme.setDayTheme(picked);
  }

  Future<void> _pickNightTheme() async {
    final picked = await showThemePicker(
      context,
      widget.theme,
      title: '选择夜间主题',
      allowFollowDefault: false,
    );
    if (picked == null || picked == '__default__') return;
    await widget.theme.setNightTheme(picked);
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
      extraActions: const [
        PixelDialogAction<String>(label: '问 AI', value: _askAiAction),
      ],
    );
    if (raw == _askAiAction) {
      await Clipboard.setData(ClipboardData(text: buildThemeAiPrompt()));
      if (!mounted) return;
      showPixelToast(
        context,
        '已复制主题提示词，发给 AI 生成后再粘贴回来',
        anchorKey: _actionsKey,
      );
      return;
    }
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
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '删除主题',
      subtitle: '删除「${active.name}」？删除后无法恢复，主题包和本机设置会一并移除。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '删除', value: true, danger: true),
      ],
    );
    if (!mounted || confirmed != true) return;
    await widget.theme.uninstall(active.id);
    if (!mounted) return;
    _toast('已删除「${active.name}」');
  }

  Widget _themeBindingRow(
    ThemeTokens t, {
    required Key key,
    required String title,
    required String value,
    required VoidCallback onTap,
    required bool last,
  }) {
    return PixelListTile(
      last: last,
      padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
      child: PixelListRow(
        key: key,
        title: title,
        onTap: onTap,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(value, style: t.type.body),
            SizedBox(width: t.metrics.xs),
            PixelIcon(
              t.icons.expandMore,
              size: t.metrics.icon,
              color: t.colors.icon,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final brightness = MediaQuery.platformBrightnessOf(context);
    final active = widget.theme.themeFor(brightness);
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(title: '主题设置', showBack: true),
          SizedBox(height: t.metrics.lg),
          PixelPanel(
            padding: EdgeInsets.symmetric(
              horizontal: t.metrics.md,
              vertical: t.metrics.xs,
            ),
            child: Column(
              children: [
                _themeBindingRow(
                  t,
                  key: const ValueKey('theme-day-theme-row'),
                  title: '日间主题',
                  value: widget.theme.dayTheme.name,
                  onTap: _pickDayTheme,
                  last: false,
                ),
                _themeBindingRow(
                  t,
                  key: const ValueKey('theme-night-theme-row'),
                  title: '夜间主题',
                  value: widget.theme.nightTheme.name,
                  onTap: _pickNightTheme,
                  last: true,
                ),
              ],
            ),
          ),
          SizedBox(height: t.metrics.lg),
          Text('当前主题', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          PixelSelect(
            key: const ValueKey('theme-settings-current-theme'),
            value: active.name,
            onTap: _pickTheme,
          ),
          SizedBox(height: t.metrics.xs),
          Text(
            [
              active.kind.label,
              widget.theme.isBuiltIn(active.id) ? '内置' : '自定义',
              if (widget.theme.selectedId == null) '跟随默认主题',
              if (active is PaletteTheme && active.palette.author != null)
                active.palette.author!,
              if (active is PaletteTheme && active.palette.license != null)
                active.palette.license!,
            ].join(' · '),
            style: t.type.caption,
          ),
          SizedBox(height: t.metrics.md),
          KeyedSubtree(
            key: _actionsKey,
            child: Row(
              key: const ValueKey('theme-actions-row'),
              children: [
                Expanded(
                  child: PixelActionButton(
                    icon: t.icons.add,
                    label: '新建',
                    primary: true,
                    onTap: _createTheme,
                  ),
                ),
                SizedBox(width: t.metrics.sm),
                Expanded(
                  child: PixelActionButton(
                    icon: t.icons.fileUpload,
                    label: '导入',
                    onTap: _importTheme,
                  ),
                ),
                SizedBox(width: t.metrics.sm),
                Expanded(
                  child: PixelActionButton(
                    icon: t.icons.fileDownload,
                    label: '导出',
                    onTap: () => _exportTheme(active),
                  ),
                ),
                SizedBox(width: t.metrics.sm),
                Expanded(
                  child: PixelActionButton(
                    icon: t.icons.delete,
                    label: '删除',
                    onTap: () => _deleteTheme(active),
                  ),
                ),
              ],
            ),
          ),
          if (active is PaletteTheme) ...[
            SizedBox(height: t.metrics.lg),
            _ThemeColorPanel(theme: widget.theme, active: active),
          ],
        ],
      ),
    );
  }
}

/// 主题色：每个主题独立保存强调色 / 字体色，默认关闭。
class _ThemeColorPanel extends StatelessWidget {
  const _ThemeColorPanel({required this.theme, required this.active});

  final ThemeController theme;
  final PaletteTheme active;

  static String _roleLabel(TextColorRole role) => switch (role) {
    TextColorRole.display => '页面标题',
    TextColorRole.heading => '区块标题',
    TextColorRole.label => '控件标题',
    TextColorRole.body => '正文',
    TextColorRole.caption => '注释',
    TextColorRole.icon => '图标',
    TextColorRole.micro => 'micro',
  };

  static double _minContrast(TextColorRole role) => switch (role) {
    TextColorRole.display ||
    TextColorRole.heading ||
    TextColorRole.label ||
    TextColorRole.body => 4.5,
    TextColorRole.caption || TextColorRole.icon || TextColorRole.micro => 3.0,
  };

  Color _roleColor(TextColorRole role) {
    final type = active.tokens.type;
    return switch (role) {
      TextColorRole.display => type.display.color ?? active.palette.text,
      TextColorRole.heading => type.heading.color ?? active.palette.text,
      TextColorRole.label => type.label.color ?? active.palette.text,
      TextColorRole.body => type.body.color ?? active.palette.text,
      TextColorRole.caption => type.caption.color ?? active.palette.muted,
      TextColorRole.icon => active.tokens.colors.icon,
      TextColorRole.micro => type.micro.color ?? active.palette.label,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final id = active.id;
    final accentState = theme.accentStateFor(id);
    final textState = theme.textStateFor(id);
    final roleOverrides = theme.textRoleOverridesFor(id);
    final backgrounds = [
      t.colors.page,
      t.colors.panel,
      t.colors.sunk,
      t.colors.field,
    ];
    final textPresets = [
      ColorPreset('高对比', highContrastText(active.palette.page)),
      ColorPreset(
        '柔和',
        softTextColor(active.tokens.colors.text, active.palette.page),
      ),
    ];

    return PixelPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PixelSectionTitle(icon: t.icons.palette, text: '主题色', accent: true),
          SizedBox(height: t.metrics.xs),
          Text('作用于「${active.name}」', style: t.type.caption),
          SizedBox(height: t.metrics.md),
          PixelCheckbox(
            checked: accentState.enabled,
            label: '强调色',
            labelStyle: t.type.label,
            onChanged: (value) => theme.setAccentEnabled(id, value),
          ),
          if (accentState.enabled) ...[
            SizedBox(height: t.metrics.sm),
            _ColorRow(
              label: '颜色',
              color: accentState.color ?? active.palette.accent,
              custom: accentState.color != null,
              follow: '跟随主题',
              title: '强调色',
              resetLabel: '恢复默认',
              presets: accentPresets,
              backgrounds: backgrounds,
              minContrast: 2.5,
              onPreview: (color) => theme.previewAccentColor(id, color),
              onReset: () => theme.previewResetAccent(id),
              onCommit: theme.commitColorPreview,
            ),
          ],
          SizedBox(height: t.metrics.md),
          PixelCheckbox(
            checked: textState.enabled,
            label: '字体色',
            labelStyle: t.type.label,
            onChanged: (value) => theme.setTextEnabled(id, value),
          ),
          if (textState.enabled) ...[
            SizedBox(height: t.metrics.sm),
            _ColorRow(
              label: '整体',
              color: active.tokens.colors.text,
              custom: textState.color != null,
              follow: '跟随主题',
              title: '字体色 · 整体',
              resetLabel: '恢复默认',
              presets: textPresets,
              backgrounds: backgrounds,
              minContrast: 4.5,
              onPreview: (color) => theme.previewTextColor(id, color),
              onReset: () => theme.previewResetText(id),
              onCommit: theme.commitColorPreview,
            ),
            for (final role in TextColorRole.values) ...[
              SizedBox(height: t.metrics.xs),
              _ColorRow(
                label: _roleLabel(role),
                color: _roleColor(role),
                custom: roleOverrides.containsKey(role),
                follow: '跟随整体',
                title: _roleLabel(role),
                resetLabel: '跟随整体',
                presets: const [],
                backgrounds: backgrounds,
                minContrast: _minContrast(role),
                onPreview: (color) =>
                    theme.previewTextRoleColor(id, role, color),
                onReset: () => theme.previewResetTextRole(id, role),
                onCommit: theme.commitColorPreview,
              ),
            ],
          ],
          SizedBox(height: t.metrics.lg),
          const _ColorPreview(),
        ],
      ),
    );
  }
}

/// 一行颜色：色块 + 当前值 + 选择。取色浮层贴着「选择」按钮弹出。
class _ColorRow extends StatefulWidget {
  const _ColorRow({
    required this.label,
    required this.color,
    required this.custom,
    required this.follow,
    required this.title,
    required this.resetLabel,
    required this.presets,
    required this.backgrounds,
    required this.minContrast,
    required this.onPreview,
    required this.onReset,
    required this.onCommit,
  });

  final String label;
  final Color color;
  final bool custom;
  final String follow;
  final String title;
  final String resetLabel;
  final List<ColorPreset> presets;
  final Iterable<Color> backgrounds;
  final double minContrast;
  final ValueChanged<Color> onPreview;
  final VoidCallback onReset;
  final Future<void> Function() onCommit;

  @override
  State<_ColorRow> createState() => _ColorRowState();
}

class _ColorRowState extends State<_ColorRow> {
  final GlobalKey _anchorKey = GlobalKey();

  Future<void> _pick() async {
    try {
      await showPixelColorPopover(
        context: context,
        anchorKey: _anchorKey,
        title: widget.title,
        initial: widget.color,
        onChanged: widget.onPreview,
        presets: widget.presets,
        onReset: widget.onReset,
        resetLabel: widget.resetLabel,
        backgrounds: widget.backgrounds,
        minContrast: widget.minContrast,
      );
    } finally {
      await widget.onCommit();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        SizedBox(
          width: t.metrics.colorLabelWidth,
          child: Text(widget.label, style: t.type.label),
        ),
        Container(
          width: t.metrics.icon,
          height: t.metrics.icon,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            border: Border.all(color: t.colors.frame, width: t.metrics.border),
          ),
        ),
        SizedBox(width: t.metrics.sm),
        Expanded(
          child: Text(
            widget.custom ? colorHex(widget.color) : widget.follow,
            style: widget.custom
                ? t.type.body
                : t.type.body.copyWith(color: t.colors.label),
          ),
        ),
        SizedBox(width: t.metrics.sm),
        KeyedSubtree(
          key: _anchorKey,
          child: PixelButton(label: '选择', onTap: _pick),
        ),
      ],
    );
  }
}

/// 预览：所有文字级别、图标与 micro 的实际组合。
class _ColorPreview extends StatelessWidget {
  const _ColorPreview();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('预览', style: t.type.label),
        SizedBox(height: t.metrics.sm),
        PixelWell(
          padding: EdgeInsets.all(t.metrics.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IgnorePointer(
                child: PixelButton(label: '主按钮', primary: true, onTap: () {}),
              ),
              SizedBox(height: t.metrics.sm),
              Text('页面标题', style: t.type.display),
              Text('区块标题', style: t.type.heading),
              Text('控件标题', style: t.type.label),
              Text('正文示例', style: t.type.body),
              Text('注释示例', style: t.type.caption),
              SizedBox(height: t.metrics.xs),
              Row(
                children: [
                  PixelIcon(
                    t.icons.bookmark,
                    size: t.metrics.iconSmall,
                    color: t.colors.icon,
                  ),
                  SizedBox(width: t.metrics.xs / 2),
                  Text('micro', style: t.type.micro),
                ],
              ),
              SizedBox(height: t.metrics.xs),
              Text(
                '禁用文字',
                style: t.type.body.copyWith(color: t.colors.disabled),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
