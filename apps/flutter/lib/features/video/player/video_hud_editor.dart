import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';

/// 播放器 HUD 控件对应主题图标。
ThemeIcon videoHudControlIcon(ThemeTokens tokens, VideoHudControl control) {
  return switch (control) {
    VideoHudControl.speed => tokens.icons.speed,
    VideoHudControl.quality => tokens.icons.hd,
    VideoHudControl.audioTrack => tokens.icons.audioTrack,
    VideoHudControl.subtitles => tokens.icons.subtitles,
    VideoHudControl.fit => tokens.icons.aspectRatio,
    VideoHudControl.filter => tokens.icons.filter,
    VideoHudControl.equalizer => tokens.icons.equalizer,
    VideoHudControl.decoder => tokens.icons.decoder,
    VideoHudControl.clear => tokens.icons.fullscreen,
    VideoHudControl.sleep => tokens.icons.schedule,
    VideoHudControl.lock => tokens.icons.lock,
    VideoHudControl.mute => tokens.icons.volumeOff,
    VideoHudControl.mirror => tokens.icons.flip,
    VideoHudControl.zoomReset => tokens.icons.fitScreen,
    VideoHudControl.ambient => tokens.icons.palette,
    VideoHudControl.addBookmark => tokens.icons.bookmarkAdd,
    VideoHudControl.bookmarks => tokens.icons.bookmarks,
    VideoHudControl.brightness => tokens.icons.brightness,
    VideoHudControl.volume => tokens.icons.volumeUp,
    VideoHudControl.pip => tokens.icons.pictureInPicture,
    VideoHudControl.playbackMode => tokens.icons.playbackMode,
    VideoHudControl.abLoop => tokens.icons.abLoop,
    VideoHudControl.chapters => tokens.icons.chapters,
    VideoHudControl.screenshot => tokens.icons.screenshot,
    VideoHudControl.backgroundPlayback => tokens.icons.backgroundPlayback,
    VideoHudControl.subtitleStyle => tokens.icons.subtitleStyle,
    VideoHudControl.onlineSubtitles => tokens.icons.onlineSubtitles,
    VideoHudControl.info => tokens.icons.info,
    VideoHudControl.landscape => tokens.icons.fullscreenExit,
    VideoHudControl.hudLayout => tokens.icons.hudLayout,
    VideoHudControl.gestureSettings => tokens.icons.gesture,
    VideoHudControl.settingsBackup => tokens.icons.backup,
  };
}

/// 打开 HUD 四槽编排面板：移动、上下排序、恢复默认。
Future<void> showVideoHudEditor(
  BuildContext context,
  VideoPrefsController prefs,
) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (_) => _VideoHudEditorSheet(prefs: prefs),
  );
}

class _VideoHudEditorSheet extends StatefulWidget {
  const _VideoHudEditorSheet({required this.prefs});

  final VideoPrefsController prefs;

  @override
  State<_VideoHudEditorSheet> createState() => _VideoHudEditorSheetState();
}

class _VideoHudEditorSheetState extends State<_VideoHudEditorSheet> {
  VideoHudSlot _slot = VideoHudSlot.menu;

  Future<void> _move(VideoHudControl control) async {
    final t = context.tokens;
    final current = widget.prefs.hud;
    final picked = await showPixelActionSheet<VideoHudSlot>(
      context: context,
      title: '移动「${control.label}」',
      actions: [
        for (final slot in VideoHudSlot.values)
          if (slot != current.slotOf(control))
            PixelSheetAction(
              icon: videoHudControlIcon(t, control),
              label: slot.label,
              value: slot,
            ),
      ],
    );
    if (picked == null || !mounted) return;
    widget.prefs.setHud(widget.prefs.hud.moveTo(control, picked));
    setState(() => _slot = picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: ListenableBuilder(
          listenable: widget.prefs,
          builder: (context, _) {
            final hud = widget.prefs.hud;
            final controls = hud.controlsFor(_slot);
            return SingleChildScrollView(
              padding: EdgeInsets.all(t.metrics.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: t.metrics.xl,
                      height: t.metrics.border * 2,
                      decoration: BoxDecoration(
                        color: t.colors.frame,
                        borderRadius: t.metrics.chipRadius,
                      ),
                    ),
                  ),
                  SizedBox(height: t.metrics.md),
                  Row(
                    children: [
                      PixelIcon(
                        t.icons.hudLayout,
                        size: t.metrics.icon,
                        color: t.colors.icon,
                      ),
                      SizedBox(width: t.metrics.sm),
                      Expanded(child: Text('HUD 编排', style: t.type.label)),
                    ],
                  ),
                  SizedBox(height: t.metrics.xs),
                  Text(
                    '返回 / 播放 / 菜单等核心键固定显示；其余工具可在右上、右下、更多菜单与隐藏四槽间移动。',
                    style: t.type.caption.copyWith(color: t.colors.muted),
                  ),
                  SizedBox(height: t.metrics.sm),
                  Wrap(
                    spacing: t.metrics.sm,
                    runSpacing: t.metrics.sm,
                    children: [
                      for (final slot in VideoHudSlot.values)
                        PixelChoiceChip(
                          key: ValueKey('video-hud-slot-${slot.name}'),
                          icon: t.icons.hudLayout,
                          label:
                              '${slot.label} ${hud.controlsFor(slot).length}',
                          selected: _slot == slot,
                          onTap: () => setState(() => _slot = slot),
                        ),
                    ],
                  ),
                  SizedBox(height: t.metrics.md),
                  if (controls.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
                      child: Center(
                        child: Text(
                          _slot == VideoHudSlot.hidden
                              ? '没有隐藏的控件'
                              : '这个槽位还没有控件，可从其他槽位移入。',
                          style: t.type.caption.copyWith(color: t.colors.muted),
                        ),
                      ),
                    ),
                  for (var index = 0; index < controls.length; index++)
                    _HudControlRow(
                      key: ValueKey('video-hud-row-${controls[index].name}'),
                      control: controls[index],
                      index: index,
                      count: controls.length,
                      onUp: index == 0
                          ? null
                          : () => widget.prefs.setHud(
                              hud.reorder(_slot, controls[index], -1),
                            ),
                      onDown: index == controls.length - 1
                          ? null
                          : () => widget.prefs.setHud(
                              hud.reorder(_slot, controls[index], 1),
                            ),
                      onMove: () => unawaited(_move(controls[index])),
                    ),
                  SizedBox(height: t.metrics.md),
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(
                          key: const ValueKey('video-hud-reset'),
                          label: '恢复默认',
                          onTap: () {
                            widget.prefs.resetHud();
                            setState(() => _slot = VideoHudSlot.menu);
                          },
                        ),
                      ),
                      SizedBox(width: t.metrics.sm),
                      Expanded(
                        child: PixelButton(
                          key: const ValueKey('video-hud-done'),
                          label: '完成',
                          primary: true,
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HudControlRow extends StatelessWidget {
  const _HudControlRow({
    super.key,
    required this.control,
    required this.index,
    required this.count,
    required this.onUp,
    required this.onDown,
    required this.onMove,
  });

  final VideoHudControl control;
  final int index;
  final int count;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback onMove;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      margin: EdgeInsets.only(bottom: t.metrics.xs),
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.sm,
        vertical: t.metrics.xs,
      ),
      decoration: BoxDecoration(
        color: t.colors.field,
        borderRadius: t.metrics.chipRadius,
        border: Border.all(color: t.colors.frame, width: t.metrics.border / 2),
      ),
      child: Row(
        children: [
          PixelIcon(
            videoHudControlIcon(t, control),
            size: t.metrics.icon,
            color: t.colors.icon,
          ),
          SizedBox(width: t.metrics.sm),
          Expanded(child: Text(control.label, style: t.type.body)),
          IconTapButton(
            key: ValueKey('video-hud-up-${control.name}'),
            icon: t.icons.expandMore,
            label: '上移',
            enabled: onUp != null,
            rotateQuarterTurns: 2,
            onTap: onUp,
          ),
          IconTapButton(
            key: ValueKey('video-hud-down-${control.name}'),
            icon: t.icons.expandMore,
            label: '下移',
            enabled: onDown != null,
            onTap: onDown,
          ),
          SizedBox(width: t.metrics.xs),
          PixelButton(
            key: ValueKey('video-hud-move-${control.name}'),
            label: '移入',
            compact: true,
            onTap: onMove,
          ),
        ],
      ),
    );
  }
}

/// 小型图标按钮：只用于编辑器行内排序。
class IconTapButton extends StatelessWidget {
  const IconTapButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
    this.rotateQuarterTurns = 0,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback? onTap;
  final bool enabled;
  final int rotateQuarterTurns;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget child = PixelIcon(
      icon,
      size: t.metrics.icon,
      color: enabled ? t.colors.icon : t.colors.disabled,
    );
    if (rotateQuarterTurns != 0) {
      child = RotatedBox(quarterTurns: rotateQuarterTurns, child: child);
    }
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Padding(padding: EdgeInsets.all(t.metrics.xs), child: child),
      ),
    );
  }
}

/// 打开手势设置面板：双击左 / 中 / 右动作与秒数、长按无级变速范围。
Future<void> showVideoGestureSettings(
  BuildContext context,
  VideoPrefsController prefs,
) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (_) => _VideoGestureSettingsSheet(prefs: prefs),
  );
}

class _VideoGestureSettingsSheet extends StatefulWidget {
  const _VideoGestureSettingsSheet({required this.prefs});

  final VideoPrefsController prefs;

  @override
  State<_VideoGestureSettingsSheet> createState() =>
      _VideoGestureSettingsSheetState();
}

class _VideoGestureSettingsSheetState
    extends State<_VideoGestureSettingsSheet> {
  void _update(VideoGestureSettings next) => widget.prefs.setGesture(next);

  Widget _actionGroup(
    ThemeTokens t,
    String label,
    VideoDoubleTapAction current,
    VideoGestureSettings Function(VideoDoubleTapAction) apply,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.type.caption.copyWith(color: t.colors.label)),
        SizedBox(height: t.metrics.xs),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final action in VideoDoubleTapAction.values)
              PixelChoiceChip(
                key: ValueKey('video-gesture-$label-${action.name}'),
                icon: t.icons.gesture,
                label: action.label,
                selected: current == action,
                onTap: () => _update(apply(action)),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: ListenableBuilder(
          listenable: widget.prefs,
          builder: (context, _) {
            final gesture = widget.prefs.gesture;
            return SingleChildScrollView(
              padding: EdgeInsets.all(t.metrics.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: t.metrics.xl,
                      height: t.metrics.border * 2,
                      decoration: BoxDecoration(
                        color: t.colors.frame,
                        borderRadius: t.metrics.chipRadius,
                      ),
                    ),
                  ),
                  SizedBox(height: t.metrics.md),
                  Row(
                    children: [
                      PixelIcon(
                        t.icons.gesture,
                        size: t.metrics.icon,
                        color: t.colors.icon,
                      ),
                      SizedBox(width: t.metrics.sm),
                      Expanded(child: Text('手势设置', style: t.type.label)),
                    ],
                  ),
                  SizedBox(height: t.metrics.sm),
                  _actionGroup(
                    t,
                    '双击左侧',
                    gesture.leftAction,
                    (action) => gesture.copyWith(leftAction: action),
                  ),
                  SizedBox(height: t.metrics.md),
                  _actionGroup(
                    t,
                    '双击中间',
                    gesture.centerAction,
                    (action) => gesture.copyWith(centerAction: action),
                  ),
                  SizedBox(height: t.metrics.md),
                  _actionGroup(
                    t,
                    '双击右侧',
                    gesture.rightAction,
                    (action) => gesture.copyWith(rightAction: action),
                  ),
                  SizedBox(height: t.metrics.md),
                  Text(
                    '快进 / 快退秒数',
                    style: t.type.caption.copyWith(color: t.colors.label),
                  ),
                  SizedBox(height: t.metrics.xs),
                  Wrap(
                    spacing: t.metrics.sm,
                    runSpacing: t.metrics.sm,
                    children: [
                      for (final seconds
                          in VideoGestureSettings.seekSecondOptions)
                        PixelChoiceChip(
                          key: ValueKey('video-gesture-seconds-$seconds'),
                          icon: t.icons.speed,
                          label: '$seconds 秒',
                          selected: gesture.seekSeconds == seconds,
                          onTap: () =>
                              _update(gesture.copyWith(seekSeconds: seconds)),
                        ),
                    ],
                  ),
                  SizedBox(height: t.metrics.md),
                  PixelCheckbox(
                    key: const ValueKey('video-gesture-variable-speed'),
                    checked: gesture.longPressVariableSpeed,
                    label: '长按倍速支持左右拖动无级调速',
                    onChanged: (value) => _update(
                      gesture.copyWith(longPressVariableSpeed: value),
                    ),
                  ),
                  if (gesture.longPressVariableSpeed) ...[
                    SizedBox(height: t.metrics.sm),
                    Text(
                      '最慢 ${gesture.longPressMinSpeed.toStringAsFixed(1)}x',
                      style: t.type.caption.copyWith(color: t.colors.label),
                    ),
                    PixelSlider(
                      key: const ValueKey('video-gesture-min-speed'),
                      value: ((gesture.longPressMinSpeed - 0.2) / 1.8).clamp(
                        0.0,
                        1.0,
                      ),
                      semanticLabel: '长按最慢倍速',
                      onChanged: (raw) => _update(
                        gesture.copyWith(longPressMinSpeed: 0.2 + raw * 1.8),
                      ),
                    ),
                    Text(
                      '最快 ${gesture.longPressMaxSpeed.toStringAsFixed(1)}x',
                      style: t.type.caption.copyWith(color: t.colors.label),
                    ),
                    PixelSlider(
                      key: const ValueKey('video-gesture-max-speed'),
                      value: ((gesture.longPressMaxSpeed - 1.0) / 3.0).clamp(
                        0.0,
                        1.0,
                      ),
                      semanticLabel: '长按最快倍速',
                      onChanged: (raw) => _update(
                        gesture.copyWith(longPressMaxSpeed: 1.0 + raw * 3.0),
                      ),
                    ),
                  ],
                  SizedBox(height: t.metrics.xs),
                  Text(
                    '全屏横向拖动进度、双指缩放与竖屏上下翻页保持原有行为，不加入亮度 / 音量手势。',
                    style: t.type.caption.copyWith(color: t.colors.muted),
                  ),
                  SizedBox(height: t.metrics.md),
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(
                          key: const ValueKey('video-gesture-reset'),
                          label: '恢复默认',
                          onTap: () => _update(const VideoGestureSettings()),
                        ),
                      ),
                      SizedBox(width: t.metrics.sm),
                      Expanded(
                        child: PixelButton(
                          key: const ValueKey('video-gesture-done'),
                          label: '完成',
                          primary: true,
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
