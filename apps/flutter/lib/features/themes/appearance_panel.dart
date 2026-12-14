import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';
import 'theme_controller.dart';
import 'theme_picker_dialog.dart';
import 'theme_settings_page.dart';

/// 设置页「外观」面板：默认主题、自定义主题入口、全局快捷按钮开关。
class AppearancePanel extends StatelessWidget {
  const AppearancePanel({
    super.key,
    required this.theme,
    required this.files,
    this.accent = true,
    this.titleShift = 0,
  });

  final ThemeController theme;
  final AppFiles files;

  /// 设置页当前高亮的小节图标；其他入口默认保持强调色。
  final bool accent;

  /// 标题与图标相对配置内容整体左移的像素；设置页用于让标题更靠左。
  final double titleShift;

  Future<void> _openThemeSettings(BuildContext context) async {
    await Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => ThemeSettingsPage(theme: theme, files: files),
      ),
    );
  }

  Future<void> _openThemePicker(BuildContext context) async {
    final picked = await showThemePicker(context, theme);
    if (picked == null) return;
    if (picked == '__default__') {
      await theme.useDefault();
    } else {
      await theme.select(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: theme,
      builder: (context, _) {
        return PixelPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Transform.translate(
                offset: Offset(-titleShift, 0),
                child: PixelSectionTitle(
                  icon: t.icons.palette,
                  text: '外观',
                  accent: accent,
                ),
              ),
              SizedBox(height: t.metrics.md),
              Text('默认主题', style: t.type.label),
              SizedBox(height: t.metrics.sm),
              PixelSegmented(
                options: [
                  (icon: t.icons.brightnessAuto, label: '跟随系统'),
                  (icon: t.icons.lightMode, label: '日间'),
                  (icon: t.icons.darkMode, label: '夜间'),
                ],
                // 显式选择主题时默认模式不再高亮，但仍可点击切回。
                selected: theme.selectedId == null ? theme.mode.index : -1,
                onChanged: (index) => theme.setMode(AppThemeMode.values[index]),
              ),
              SizedBox(height: t.metrics.md),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('自定义主题', style: t.type.label),
                        SizedBox(height: t.metrics.xs),
                        PixelSelect(
                          value: theme.selectedName,
                          accent: theme.selectedId != null,
                          onTap: () => _openThemePicker(context),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: t.metrics.md),
                  PixelButton(
                    label: '设置',
                    onTap: () => _openThemeSettings(context),
                  ),
                ],
              ),
              SizedBox(height: t.metrics.md),
              PixelCheckbox(
                checked: theme.quickButtonVisible,
                label: '显示全局快捷主题按钮',
                labelStyle: t.type.label,
                onChanged: theme.setQuickButtonVisible,
              ),
            ],
          ),
        );
      },
    );
  }
}
