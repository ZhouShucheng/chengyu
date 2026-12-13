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
            _ThemeAccentPanel(theme: widget.theme, active: active),
          ],
        ],
      ),
    );
  }
}

/// 主题色：每个主题独立保存，默认关闭；只覆盖强调色体系。
class _ThemeAccentPanel extends StatelessWidget {
  const _ThemeAccentPanel({required this.theme, required this.active});

  final ThemeController theme;
  final PaletteTheme active;

  Future<void> _pickCustom(BuildContext context) async {
    final state = theme.accentStateFor(active.id);
    final picked = await showPixelColorPicker(
      context,
      initial: state.color ?? active.palette.accent,
    );
    if (picked == null) return;
    await theme.setAccentColor(active.id, picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final state = theme.accentStateFor(active.id);
    final current = state.color ?? active.palette.accent;
    final isDefault = current.toARGB32() == active.palette.accent.toARGB32();
    final lowContrast = contrastRatio(current, t.colors.page) < 2.5;
    return PixelPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PixelSectionTitle(icon: t.icons.palette, text: '主题色'),
          SizedBox(height: t.metrics.xs),
          Text('作用于「${active.name}」', style: t.type.caption),
          SizedBox(height: t.metrics.sm),
          PixelCheckbox(
            checked: state.enabled,
            label: '启用自定义主题色',
            onChanged: (value) => theme.setAccentEnabled(active.id, value),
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
                  color: active.palette.accent,
                  label: '默认',
                  selected: isDefault,
                  onTap: () =>
                      theme.setAccentColor(active.id, active.palette.accent),
                ),
                for (final preset in accentPresets)
                  PixelColorOption(
                    color: preset.color,
                    label: preset.label,
                    selected:
                        !isDefault &&
                        current.toARGB32() == preset.color.toARGB32(),
                    onTap: () => theme.setAccentColor(active.id, preset.color),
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
                PixelButton(label: '自定义…', onTap: () => _pickCustom(context)),
              ],
            ),
            if (lowContrast) ...[
              SizedBox(height: t.metrics.xs),
              Text(
                '与页面背景对比度偏低',
                style: t.type.caption.copyWith(color: t.colors.danger),
              ),
            ],
            SizedBox(height: t.metrics.md),
            Text('预览', style: t.type.label),
            SizedBox(height: t.metrics.sm),
            PixelWell(
              padding: EdgeInsets.all(t.metrics.md),
              child: Row(
                children: [
                  IgnorePointer(
                    child: PixelButton(
                      label: '主按钮',
                      primary: true,
                      onTap: () {},
                    ),
                  ),
                  SizedBox(width: t.metrics.md),
                  Expanded(
                    child: Text(
                      '选中态',
                      style: t.type.body.copyWith(color: t.colors.accent),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: t.metrics.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                PixelButton(
                  label: '恢复默认',
                  onTap: () => theme.resetAccent(active.id),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
