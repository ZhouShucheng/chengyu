import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';
import 'theme_ai_prompt.dart';
import 'theme_controller.dart';
import 'preset_save_prompt.dart';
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
  final GlobalKey<_ThemeColorPanelState> _colorPanelKey =
      GlobalKey<_ThemeColorPanelState>();
  bool _leaving = false;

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
      hint: '{"version":1,"format":"chengyu-theme",…}',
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

  Future<void> _handleLeaveRequested() async {
    if (_leaving || !mounted) return;
    if (!Navigator.of(context).canPop()) return;
    final panel = _colorPanelKey.currentState;
    final proceed = panel == null ? true : await panel.confirmSaveBeforeLeave();
    if (!proceed || !mounted) return;
    _leaving = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final brightness = MediaQuery.platformBrightnessOf(context);
    final active = widget.theme.themeFor(brightness);
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_handleLeaveRequested());
      },
      child: PixelPage(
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
              _ThemeColorPanel(
                key: _colorPanelKey,
                theme: widget.theme,
                active: active,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 主题色：第一个是每个主题自己的「主题默认」，其余内置 / 自定义预设全局通用。
class _ThemeColorPanel extends StatefulWidget {
  const _ThemeColorPanel({
    super.key,
    required this.theme,
    required this.active,
  });

  final ThemeController theme;
  final PaletteTheme active;

  @override
  State<_ThemeColorPanel> createState() => _ThemeColorPanelState();
}

class _ThemeColorPanelState extends State<_ThemeColorPanel> {
  ThemeColorPreset? _draft;
  bool _editing = false;
  bool _draftDirty = false;
  bool _confirmingSave = false;
  String? _error;

  ThemeController get theme => widget.theme;
  PaletteTheme get active => widget.active;

  @override
  void didUpdateWidget(covariant _ThemeColorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active.id != widget.active.id) {
      _editing = false;
      _draft = null;
      _draftDirty = false;
      _error = null;
    }
  }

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

  ThemeOverrides get _effectiveOverrides {
    if (_editing && _draft != null) return _draft!.overrides;
    final selected = theme.selectedColorPresetFor(active.id);
    if (selected != null) return selected.resolve(active.palette);
    return const ThemeOverrides();
  }

  PaletteTheme _previewTheme(ThemeOverrides overrides) => PaletteTheme(
    active.palette,
    resources: active.resources,
    accentOverride: overrides.accent.enabled ? overrides.accent.color : null,
    textOverride: overrides.text.enabled ? overrides.text.color : null,
    textRoleOverrides: overrides.text.enabled
        ? overrides.roles
        : const <TextColorRole, Color>{},
  );

  Color _presetDot(ThemeColorPreset? preset) {
    if (preset == null) return active.palette.accent;
    final resolved = preset.resolve(active.palette);
    if (resolved.accent.enabled && resolved.accent.color != null) {
      return resolved.accent.color!;
    }
    if (resolved.text.enabled && resolved.text.color != null) {
      return resolved.text.color!;
    }
    return active.palette.accent;
  }

  bool get _hasUnsavedDraft => _editing && _draft != null && _draftDirty;

  bool get _isNewDraft {
    final draft = _draft;
    return _editing && draft != null && theme.colorPresetById(draft.id) == null;
  }

  Future<bool> _confirmDiscardDraft() async {
    if (!_editing || !_draftDirty) return true;
    final discard = await showPixelDialog<bool>(
      context: context,
      title: '放弃未保存的修改？',
      subtitle: '切换后当前草稿的修改会丢失。',
      actions: const [
        PixelDialogAction<bool>(label: '继续编辑'),
        PixelDialogAction<bool>(label: '放弃', value: true, danger: true),
      ],
    );
    return mounted && discard == true;
  }

  Future<void> _selectPreset(String id) async {
    if (_editing) return;
    if (theme.selectedColorPresetIdFor(active.id) == id) return;
    await theme.selectColorPreset(active.id, id);
    if (!mounted) return;
    setState(() => _error = null);
  }

  Future<void> _createPreset() async {
    if (!await _confirmDiscardDraft()) return;
    if (!mounted) return;
    final source = _editing && _draft != null
        ? _draft!.overrides
        : theme.followsThemeColorPreset(active.id)
        ? ThemeOverrides(
            accent: ThemeColorState(
              enabled: true,
              color: active.palette.accent,
            ),
            text: ThemeColorState(enabled: true, color: active.palette.text),
          )
        : _effectiveOverrides;
    final name = await showPixelTextInputDialog(
      context: context,
      title: '新建主题色预设',
      subtitle: '复制当前主题色配置',
      label: '名称',
      hint: '输入预设名称',
      initial: theme.nextColorPresetName(),
      confirmLabel: '创建',
      validator: theme.colorPresetNameError,
    );
    if (!mounted || name == null) return;
    final draft = theme.newColorPresetDraft(name: name, overrides: source);
    setState(() {
      _editing = true;
      _draft = draft;
      _draftDirty = true;
      _error = null;
    });
  }

  void _startEditing() {
    final selected = theme.selectedColorPresetFor(active.id);
    if (selected == null || !selected.isCustom || _editing) return;
    setState(() {
      _editing = true;
      _draft = selected.copyWith();
      _draftDirty = false;
      _error = null;
    });
  }

  void _discardEditing() {
    setState(() {
      _editing = false;
      _draft = null;
      _draftDirty = false;
      _error = null;
    });
  }

  Future<void> _cancelEditing() async {
    if (!_editing) return;
    if (!_hasUnsavedDraft) {
      _discardEditing();
      return;
    }
    if (!await _confirmSaveBeforeLeave()) return;
    if (!mounted || !_editing) return;
    _discardEditing();
  }

  Future<bool> _confirmSaveBeforeLeave() async {
    if (!_hasUnsavedDraft) return true;
    if (_confirmingSave) return false;
    _confirmingSave = true;
    final choice = await showPresetSavePrompt(context, isNew: _isNewDraft);
    _confirmingSave = false;
    if (!mounted) return false;
    return switch (choice) {
      PresetSaveChoice.stay => false,
      PresetSaveChoice.discard => () {
        _discardEditing();
        return true;
      }(),
      PresetSaveChoice.save => await _saveDraft(),
    };
  }

  Future<bool> confirmSaveBeforeLeave() async {
    if (!_editing) return true;
    if (!_hasUnsavedDraft) {
      _discardEditing();
      return true;
    }
    final proceed = await _confirmSaveBeforeLeave();
    if (!proceed || !mounted) return false;
    if (_editing) _discardEditing();
    return true;
  }

  Future<bool> _saveDraft() async {
    final draft = _draft;
    if (!_editing || draft == null) return false;
    final nameError = theme.colorPresetNameError(
      draft.name,
      exceptId: draft.id,
    );
    if (nameError != null) {
      setState(() => _error = nameError);
      return false;
    }
    if (draft.overrides.isEmpty) {
      setState(() => _error = '请至少设置一种颜色');
      return false;
    }
    var overrides = draft.overrides;
    if (overrides.roles.isNotEmpty && !overrides.text.enabled) {
      overrides = overrides.copyWith(
        text: const ThemeColorState(enabled: true),
      );
    }
    final saved = await theme.saveColorPreset(
      draft.copyWith(overrides: overrides),
      bindThemeId: active.id,
    );
    if (!mounted) return false;
    if (!saved) {
      setState(() => _error = '保存失败');
      return false;
    }
    setState(() {
      _editing = false;
      _draft = null;
      _draftDirty = false;
      _error = null;
    });
    return true;
  }

  Future<void> _renameDraft() async {
    final draft = _draft;
    if (!_editing || draft == null) return;
    final name = await showPixelTextInputDialog(
      context: context,
      title: '重命名主题色预设',
      label: '名称',
      hint: '输入新的预设名称',
      initial: draft.name,
      confirmLabel: '确定',
      validator: (value) =>
          theme.colorPresetNameError(value, exceptId: draft.id),
    );
    if (!mounted || name == null) return;
    setState(() {
      _draft = draft.copyWith(name: name.trim());
      _draftDirty = true;
      _error = null;
    });
  }

  Future<void> _deleteDraft() async {
    final draft = _draft;
    if (!_editing || draft == null) return;
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '删除主题色预设',
      subtitle: '删除「${draft.name}」？已使用它的主题会回落「主题默认」。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '删除', value: true, danger: true),
      ],
    );
    if (!mounted || confirmed != true) return;
    final persisted = theme.colorPresetById(draft.id) != null;
    if (persisted) await theme.deleteColorPreset(draft.id);
    if (!mounted) return;
    setState(() {
      _editing = false;
      _draft = null;
      _draftDirty = false;
      _error = null;
    });
  }

  void _updateDraft(ThemeOverrides Function(ThemeOverrides) update) {
    final draft = _draft;
    if (!_editing || draft == null) return;
    setState(() {
      _draft = draft.copyWith(overrides: update(draft.overrides));
      _draftDirty = true;
      _error = null;
    });
  }

  Widget _presetChip({
    required ThemeTokens t,
    required Key key,
    required String label,
    required Color dotColor,
    required bool selected,
    required VoidCallback? onTap,
    bool isCreate = false,
  }) {
    final radius = t.metrics.radius > 0
        ? t.metrics.borderRadiusScaled(2)
        : BorderRadius.zero;
    final chip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.md,
        vertical: t.metrics.sm,
      ),
      decoration: BoxDecoration(
        color: selected ? t.colors.shade : t.colors.panel,
        borderRadius: radius,
        border: Border.all(
          color: selected ? t.colors.accent : t.colors.frame,
          width: selected ? t.metrics.border : t.metrics.border / 2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCreate)
            PixelIcon(
              t.icons.add,
              size: t.metrics.iconSmall,
              color: t.colors.icon,
            )
          else
            Container(
              width: t.metrics.iconSmall,
              height: t.metrics.iconSmall,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
          SizedBox(width: t.metrics.sm),
          Text(
            label,
            style: t.type.body.copyWith(
              color: selected ? t.colors.text : t.colors.label,
            ),
          ),
          if (selected) ...[
            SizedBox(width: t.metrics.xs),
            PixelIcon(
              t.icons.check,
              size: t.metrics.iconSmall,
              color: t.colors.accent,
            ),
          ],
        ],
      ),
    );
    if (onTap == null) {
      return Opacity(
        opacity: t.metrics.disabledOpacity,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          child: chip,
        ),
      );
    }
    return GestureDetector(
      key: key,
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: chip,
    );
  }

  Widget _presetChips(ThemeTokens t) {
    final selectedId = _editing
        ? _draft?.id
        : theme.selectedColorPresetIdFor(active.id);
    final customPresets = [...theme.customColorPresets];
    final draft = _editing ? _draft : null;
    if (draft != null) {
      final index = customPresets.indexWhere((preset) => preset.id == draft.id);
      if (index >= 0) {
        customPresets[index] = draft;
      } else {
        customPresets.insert(0, draft);
      }
    }
    return Wrap(
      spacing: t.metrics.sm,
      runSpacing: t.metrics.sm,
      children: [
        _presetChip(
          t: t,
          key: const ValueKey('theme-color-preset-theme'),
          label: ThemeController.reservedColorPresetName,
          dotColor: _presetDot(null),
          selected: selectedId == ThemeController.colorThemePresetId,
          onTap: _editing
              ? null
              : () => _selectPreset(ThemeController.colorThemePresetId),
        ),
        for (final preset in theme.builtInColorPresets)
          _presetChip(
            t: t,
            key: ValueKey('theme-color-preset-${preset.id}'),
            label: preset.name,
            dotColor: _presetDot(preset),
            selected: selectedId == preset.id,
            onTap: _editing ? null : () => _selectPreset(preset.id),
          ),
        for (final preset in customPresets)
          _presetChip(
            t: t,
            key: ValueKey('theme-color-preset-${preset.id}'),
            label: preset.name,
            dotColor: _presetDot(preset),
            selected: selectedId == preset.id,
            onTap: _editing && selectedId != preset.id
                ? null
                : () => _selectPreset(preset.id),
          ),
        _presetChip(
          t: t,
          key: const ValueKey('theme-color-preset-create'),
          label: '自定义...',
          dotColor: t.colors.accent,
          selected: false,
          isCreate: true,
          onTap: _createPreset,
        ),
      ],
    );
  }

  Widget _readOnlySummary(ThemeTokens t, ThemeOverrides overrides) {
    String stateLabel(ThemeColorState state) {
      if (!state.enabled) return '跟随主题';
      final color = state.color;
      return color == null ? '跟随主题' : colorHex(color);
    }

    Widget row(String label, String value) => Row(
      children: [
        SizedBox(
          width: t.metrics.colorLabelWidth,
          child: Text(label, style: t.type.label),
        ),
        Expanded(child: Text(value, style: t.type.body)),
      ],
    );

    return PixelWell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row('强调色', stateLabel(overrides.accent)),
          SizedBox(height: t.metrics.xs),
          row('字体色', stateLabel(overrides.text)),
          SizedBox(height: t.metrics.xs),
          row(
            '分级颜色',
            overrides.roles.isEmpty ? '跟随整体' : '${overrides.roles.length} 项',
          ),
        ],
      ),
    );
  }

  Widget _themeDefaultSummary(ThemeTokens t, PaletteTheme active) {
    Widget row(String label, String value) => Row(
      children: [
        SizedBox(
          width: t.metrics.colorLabelWidth,
          child: Text(label, style: t.type.label),
        ),
        Expanded(child: Text(value, style: t.type.body)),
      ],
    );

    return PixelWell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row('强调色', colorHex(active.palette.accent)),
          SizedBox(height: t.metrics.xs),
          row('字体色', colorHex(active.palette.text)),
          SizedBox(height: t.metrics.xs),
          row('分级颜色', '跟随主题'),
        ],
      ),
    );
  }

  Widget _colorEditor(
    ThemeTokens t, {
    required ThemeOverrides overrides,
    required ThemeTokens previewTokens,
    required bool editable,
    required ValueChanged<bool> onAccentEnabled,
    required ValueChanged<Color> onAccentPreview,
    required VoidCallback onAccentReset,
    required ValueChanged<bool> onTextEnabled,
    required ValueChanged<Color> onTextPreview,
    required VoidCallback onTextReset,
    required void Function(TextColorRole, Color) onRolePreview,
    required ValueChanged<TextColorRole> onRoleReset,
    required Future<void> Function() onCommit,
  }) {
    Color roleColor(TextColorRole role) {
      final type = previewTokens.type;
      return switch (role) {
        TextColorRole.display => type.display.color ?? active.palette.text,
        TextColorRole.heading => type.heading.color ?? active.palette.text,
        TextColorRole.label => type.label.color ?? active.palette.text,
        TextColorRole.body => type.body.color ?? active.palette.text,
        TextColorRole.caption => type.caption.color ?? active.palette.muted,
        TextColorRole.icon => previewTokens.colors.icon,
        TextColorRole.micro => type.micro.color ?? active.palette.label,
      };
    }

    final accentState = overrides.accent;
    final textState = overrides.text;
    final backgrounds = [
      previewTokens.colors.page,
      previewTokens.colors.panel,
      previewTokens.colors.sunk,
      previewTokens.colors.field,
    ];
    final textPresets = [
      ColorPreset('高对比', highContrastText(active.palette.page)),
      ColorPreset(
        '柔和',
        softTextColor(previewTokens.colors.text, active.palette.page),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelCheckbox(
          key: const ValueKey('theme-color-accent-enabled'),
          checked: accentState.enabled,
          enabled: editable,
          label: '强调色',
          labelStyle: t.type.label,
          onChanged: onAccentEnabled,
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
            buttonKey: const ValueKey('theme-color-accent-select'),
            onPreview: onAccentPreview,
            onReset: onAccentReset,
            onCommit: onCommit,
          ),
        ],
        SizedBox(height: t.metrics.md),
        PixelCheckbox(
          key: const ValueKey('theme-color-text-enabled'),
          checked: textState.enabled,
          enabled: editable,
          label: '字体色',
          labelStyle: t.type.label,
          onChanged: onTextEnabled,
        ),
        if (textState.enabled) ...[
          SizedBox(height: t.metrics.sm),
          _ColorRow(
            label: '整体',
            color: previewTokens.colors.text,
            custom: textState.color != null,
            follow: '跟随主题',
            title: '字体色 · 整体',
            resetLabel: '恢复默认',
            presets: textPresets,
            backgrounds: backgrounds,
            minContrast: 4.5,
            buttonKey: const ValueKey('theme-color-text-select'),
            onPreview: onTextPreview,
            onReset: onTextReset,
            onCommit: onCommit,
          ),
          for (final role in TextColorRole.values) ...[
            SizedBox(height: t.metrics.xs),
            _ColorRow(
              label: _roleLabel(role),
              color: roleColor(role),
              custom: overrides.roles.containsKey(role),
              follow: '跟随整体',
              title: _roleLabel(role),
              resetLabel: '跟随整体',
              presets: const [],
              backgrounds: backgrounds,
              minContrast: _minContrast(role),
              buttonKey: ValueKey('theme-color-role-${role.name}-select'),
              onPreview: (color) => onRolePreview(role, color),
              onReset: () => onRoleReset(role),
              onCommit: onCommit,
            ),
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final id = active.id;
    final selectedPreset = theme.selectedColorPresetFor(id);
    final draft = _editing ? _draft : null;
    final previewOverrides = _effectiveOverrides;
    final previewTheme = _previewTheme(previewOverrides);
    final previewTokens = previewTheme.tokens;
    final editing = _editing && draft != null;
    final followsTheme = theme.followsThemeColorPreset(id);

    Widget? actions;
    if (editing) {
      actions = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: PixelButton(
                  key: const ValueKey('theme-color-preset-rename'),
                  label: '重命名',
                  onTap: _renameDraft,
                ),
              ),
              SizedBox(width: t.metrics.xs),
              Expanded(
                child: PixelButton(
                  key: const ValueKey('theme-color-preset-delete'),
                  label: '删除',
                  danger: true,
                  onTap: _deleteDraft,
                ),
              ),
              SizedBox(width: t.metrics.xs),
              Expanded(
                child: PixelButton(
                  key: const ValueKey('theme-color-preset-save'),
                  label: '保存',
                  primary: true,
                  onTap: _saveDraft,
                ),
              ),
              SizedBox(width: t.metrics.xs),
              Expanded(
                child: PixelButton(
                  key: const ValueKey('theme-color-preset-cancel'),
                  label: '取消',
                  onTap: _cancelEditing,
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            SizedBox(height: t.metrics.xs),
            Text(
              _error!,
              key: const ValueKey('theme-color-preset-error'),
              style: t.type.caption.copyWith(color: t.colors.danger),
            ),
          ],
        ],
      );
    } else if (selectedPreset != null && selectedPreset.isCustom) {
      actions = Row(
        children: [
          Expanded(
            child: PixelButton(
              key: const ValueKey('theme-color-preset-edit'),
              label: '编辑',
              onTap: _startEditing,
            ),
          ),
        ],
      );
    }

    return PixelPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PixelSectionTitle(icon: t.icons.palette, text: '主题色', accent: true),
          SizedBox(height: t.metrics.xs),
          Text('作用于「${active.name}」', style: t.type.caption),
          SizedBox(height: t.metrics.md),
          _presetChips(t),
          if (editing) ...[
            SizedBox(height: t.metrics.xs),
            Text('正在编辑「${draft.name}」', style: t.type.caption),
          ] else ...[
            SizedBox(height: t.metrics.xs),
            Text(
              selectedPreset == null || selectedPreset.isBuiltIn
                  ? '内置预设 · 只读'
                  : '自定义预设',
              style: t.type.caption,
            ),
          ],
          if (actions != null) ...[SizedBox(height: t.metrics.sm), actions],
          SizedBox(height: t.metrics.md),
          if (editing)
            _colorEditor(
              t,
              overrides: draft.overrides,
              previewTokens: previewTokens,
              editable: true,
              onAccentEnabled: (value) => _updateDraft(
                (current) => current.copyWith(
                  accent: current.accent.copyWith(enabled: value),
                ),
              ),
              onAccentPreview: (color) => _updateDraft(
                (current) => current.copyWith(
                  accent: ThemeColorState(enabled: true, color: color),
                ),
              ),
              onAccentReset: () => _updateDraft(
                (current) => current.copyWith(
                  accent: const ThemeColorState(enabled: false),
                ),
              ),
              onTextEnabled: (value) => _updateDraft(
                (current) => current.copyWith(
                  text: current.text.copyWith(enabled: value),
                ),
              ),
              onTextPreview: (color) => _updateDraft(
                (current) => current.copyWith(
                  text: ThemeColorState(enabled: true, color: color),
                ),
              ),
              onTextReset: () => _updateDraft(
                (current) => current.copyWith(
                  text: const ThemeColorState(enabled: false),
                  roles: const {},
                ),
              ),
              onRolePreview: (role, color) => _updateDraft(
                (current) => current.copyWith(
                  text: current.text.enabled
                      ? current.text
                      : ThemeColorState(
                          enabled: true,
                          color: current.text.color,
                        ),
                  roles: {...current.roles, role: color},
                ),
              ),
              onRoleReset: (role) => _updateDraft(
                (current) => current.copyWith(
                  roles: Map<TextColorRole, Color>.from(current.roles)
                    ..remove(role),
                ),
              ),
              onCommit: () async {},
            )
          else if (followsTheme)
            _themeDefaultSummary(t, active)
          else
            _readOnlySummary(t, previewOverrides),
          SizedBox(height: t.metrics.lg),
          AppThemeScope(theme: previewTheme, child: const _ColorPreview()),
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
    this.buttonKey,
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
  final Key? buttonKey;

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
          child: PixelButton(key: widget.buttonKey, label: '选择', onTap: _pick),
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
