import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';
import 'theme_controller.dart';
import 'theme_picker_dialog.dart';

/// 主题设置页：当前主题、新建 / 导入 / 导出 / 删除。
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

  Future<void> _pickTheme() async {
    final picked = await showThemePicker(context, widget.theme);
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
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(
            title: '主题设置',
            showBack: true,
            subtitle: '当前主题可切换；主题按内置 / 自定义与日间 / 夜间分类。',
          ),
          SizedBox(height: t.metrics.lg),
          PixelSelect(value: active.name, onTap: _pickTheme),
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
          Row(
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

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final accentState = theme.accentStateFor(active.id);
    final accentColor = accentState.color ?? active.palette.accent;
    final accentDefault =
        accentColor.toARGB32() == active.palette.accent.toARGB32();
    final accentLow = contrastRatio(accentColor, t.colors.page) < 2.5;

    final textState = theme.textStateFor(active.id);
    final textColor = textState.color ?? active.palette.text;
    final textDefault = textColor.toARGB32() == active.palette.text.toARGB32();
    final textBackgrounds = [
      t.colors.page,
      t.colors.panel,
      t.colors.sunk,
      t.colors.field,
    ];
    final textLow = contrastAgainst(textColor, textBackgrounds) < 4.5;
    final textPresets = [
      ColorPreset('高对比', highContrastText(active.palette.page)),
      ColorPreset(
        '柔和',
        softTextColor(active.palette.text, active.palette.page),
      ),
    ];

    return PixelPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PixelSectionTitle(icon: t.icons.palette, text: '主题色'),
          SizedBox(height: t.metrics.xs),
          Text('作用于「${active.name}」', style: t.type.caption),
          SizedBox(height: t.metrics.md),
          _ColorSubsection(
            title: '强调色',
            toggleLabel: '启用自定义强调色',
            state: accentState,
            defaultColor: active.palette.accent,
            current: accentColor,
            isDefault: accentDefault,
            presets: accentPresets,
            lowContrast: accentLow,
            warning: '与页面背景对比度偏低',
            onEnabled: (value) => theme.setAccentEnabled(active.id, value),
            onColor: (color) => theme.setAccentColor(active.id, color),
            onReset: () => theme.resetAccent(active.id),
          ),
          SizedBox(height: t.metrics.lg),
          _ColorSubsection(
            title: '字体色',
            toggleLabel: '启用自定义字体色',
            state: textState,
            defaultColor: active.palette.text,
            current: textColor,
            isDefault: textDefault,
            presets: textPresets,
            lowContrast: textLow,
            warning: '与背景对比度偏低',
            autoFix: textLow
                ? () => theme.setTextColor(
                    active.id,
                    autoReadableText(textColor, textBackgrounds),
                  )
                : null,
            onEnabled: (value) => theme.setTextEnabled(active.id, value),
            onColor: (color) => theme.setTextColor(active.id, color),
            onReset: () => theme.resetText(active.id),
          ),
          SizedBox(height: t.metrics.lg),
          const _ColorPreview(),
        ],
      ),
    );
  }
}

/// 一个颜色子项：开关 + 预设 + 当前色 + 选择 / 恢复。
class _ColorSubsection extends StatelessWidget {
  const _ColorSubsection({
    required this.title,
    required this.toggleLabel,
    required this.state,
    required this.defaultColor,
    required this.current,
    required this.isDefault,
    required this.presets,
    required this.lowContrast,
    required this.warning,
    required this.onEnabled,
    required this.onColor,
    required this.onReset,
    this.autoFix,
  });

  final String title;
  final String toggleLabel;
  final ThemeColorState state;
  final Color defaultColor;
  final Color current;
  final bool isDefault;
  final List<ColorPreset> presets;
  final bool lowContrast;
  final String warning;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<Color> onColor;
  final VoidCallback onReset;
  final VoidCallback? autoFix;

  Future<void> _pick(BuildContext context) async {
    final picked = await showPixelColorPicker(context, initial: current);
    if (picked == null) return;
    onColor(picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: t.type.label.copyWith(color: t.colors.text)),
        SizedBox(height: t.metrics.xs),
        PixelCheckbox(
          checked: state.enabled,
          label: toggleLabel,
          labelStyle: t.type.label,
          onChanged: onEnabled,
        ),
        if (state.enabled) ...[
          SizedBox(height: t.metrics.md),
          Text('预设', style: t.type.label),
          SizedBox(height: t.metrics.sm),
          Wrap(
            spacing: t.metrics.sm,
            runSpacing: t.metrics.sm,
            children: [
              PixelColorOption(
                color: defaultColor,
                label: '默认',
                selected: isDefault,
                onTap: () => onColor(defaultColor),
              ),
              for (final preset in presets)
                PixelColorOption(
                  color: preset.color,
                  label: preset.label,
                  selected:
                      !isDefault &&
                      current.toARGB32() == preset.color.toARGB32(),
                  onTap: () => onColor(preset.color),
                ),
            ],
          ),
          SizedBox(height: t.metrics.md),
          Row(
            children: [
              Container(
                width: t.metrics.icon,
                height: t.metrics.icon,
                decoration: BoxDecoration(
                  color: current,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: t.colors.frame,
                    width: t.metrics.border,
                  ),
                ),
              ),
              SizedBox(width: t.metrics.sm),
              Expanded(child: Text(colorHex(current), style: t.type.body)),
              SizedBox(width: t.metrics.sm),
              PixelButton(label: '选择…', onTap: () => _pick(context)),
            ],
          ),
          if (lowContrast) ...[
            SizedBox(height: t.metrics.xs),
            Wrap(
              spacing: t.metrics.sm,
              runSpacing: t.metrics.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  warning,
                  style: t.type.caption.copyWith(color: t.colors.danger),
                ),
                if (autoFix != null)
                  PixelButton(label: '自动调整到可读', primary: true, onTap: autoFix),
              ],
            ),
          ],
          SizedBox(height: t.metrics.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [PixelButton(label: '恢复默认', onTap: onReset)],
          ),
        ],
      ],
    );
  }
}

/// 共享预览：强调色与字体的实际组合。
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
              Text('正文示例', style: t.type.body),
              SizedBox(height: t.metrics.xs),
              Text('次要文字示例', style: t.type.caption),
              SizedBox(height: t.metrics.xs),
              Text(
                '禁用文字示例',
                style: t.type.body.copyWith(color: t.colors.disabled),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
