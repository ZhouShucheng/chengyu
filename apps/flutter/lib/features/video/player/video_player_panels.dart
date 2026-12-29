import 'package:material_ui/material_ui.dart';

import '../../../capabilities/player_system/player_system.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';

const List<double> _speeds = [0.5, 0.75, 1, 1.25, 1.5, 2, 3];
const List<int> _sleepOptions = [0, 15, 30, 60];

/// 播放器「更多」面板：倍速 / 清晰度 / 清屏 / 画面比例 / 亮度 / 音量 / 定时关闭 / 文件信息。
///
/// 清晰度按来源可用档位显示，本地单档时其余档位灰显不可选；清屏只在竖屏整剧
/// 传入当前等级与回调时出现。推荐流没有清屏状态，不显示这一行。
Future<void> showVideoMorePanel({
  required BuildContext context,
  required VideoFeedSession session,
  required VideoPrefsController prefs,
  required PlayerSystem system,
  required List<VideoQualityOption> qualityOptions,
  ValueChanged<VideoQualityOption>? onQualitySelected,
  VideoClearLevel? clearLevel,
  ValueChanged<VideoClearLevel>? onClearLevelSelected,
  required int sleepMinutes,
  required Duration? sleepRemaining,
  required ValueChanged<int> onSleepTimerChanged,
  VoidCallback? onLandscape,
  required VoidCallback onShowInfo,
}) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (sheetContext) => _VideoMoreSheet(
      session: session,
      prefs: prefs,
      system: system,
      qualityOptions: qualityOptions,
      onQualitySelected: onQualitySelected,
      clearLevel: clearLevel,
      onClearLevelSelected: onClearLevelSelected,
      sleepMinutes: sleepMinutes,
      sleepRemaining: sleepRemaining,
      onSleepTimerChanged: onSleepTimerChanged,
      onLandscape: onLandscape,
      onShowInfo: onShowInfo,
    ),
  );
}

class _VideoMoreSheet extends StatefulWidget {
  const _VideoMoreSheet({
    required this.session,
    required this.prefs,
    required this.system,
    required this.qualityOptions,
    required this.onQualitySelected,
    required this.clearLevel,
    required this.onClearLevelSelected,
    required this.sleepMinutes,
    required this.sleepRemaining,
    required this.onSleepTimerChanged,
    this.onLandscape,
    required this.onShowInfo,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final PlayerSystem system;
  final List<VideoQualityOption> qualityOptions;
  final ValueChanged<VideoQualityOption>? onQualitySelected;
  final VideoClearLevel? clearLevel;
  final ValueChanged<VideoClearLevel>? onClearLevelSelected;
  final int sleepMinutes;
  final Duration? sleepRemaining;
  final ValueChanged<int> onSleepTimerChanged;
  final VoidCallback? onLandscape;
  final VoidCallback onShowInfo;

  @override
  State<_VideoMoreSheet> createState() => _VideoMoreSheetState();
}

class _VideoMoreSheetState extends State<_VideoMoreSheet> {
  double _brightness = 0.5;
  double _volume = 0.5;
  late String _selectedQualityLabel;

  @override
  void initState() {
    super.initState();
    _selectedQualityLabel = _initialQualityLabel(widget.qualityOptions);
    // 系统亮度 / 音量异步读取；拿不到就保持默认值，滑杆照样能拖。
    _loadSystemValues();
  }

  String _initialQualityLabel(List<VideoQualityOption> options) {
    for (final option in options) {
      if (option.selected) return option.label;
    }
    return options.isEmpty ? '' : options.first.label;
  }

  Future<void> _loadSystemValues() async {
    try {
      final brightness = await widget.system.getBrightness();
      if (!mounted) return;
      setState(() => _brightness = brightness);
    } catch (_) {
      // 缺能力时忽略
    }
    try {
      final volume = await widget.system.getVolume();
      if (!mounted) return;
      setState(() => _volume = volume);
    } catch (_) {
      // 缺能力时忽略
    }
  }

  List<_VideoSegmentOption> _qualitySegments(ThemeTokens tokens) {
    final byLabel = <String, VideoQualityOption>{};
    final byShortSide = <int, VideoQualityOption>{};
    for (final option in widget.qualityOptions) {
      byLabel[option.label] = option;
      final shortSide = option.shortSide;
      if (shortSide != null) byShortSide[shortSide] = option;
    }
    final entries = <_VideoSegmentOption>[];
    final usedLabels = <String>{};
    for (final shortSide in standardVideoQualityShortSides) {
      final label = '${shortSide}P';
      final option = byLabel[label] ?? byShortSide[shortSide];
      if (option != null) usedLabels.add(option.label);
      entries.add(
        _VideoSegmentOption(
          id: 'video-more-quality-$label',
          label: label,
          selected:
              _selectedQualityLabel == label ||
              option?.label == _selectedQualityLabel,
          enabled:
              option != null &&
              (option.selected || widget.onQualitySelected != null),
          onTap: option == null
              ? null
              : () {
                  setState(() => _selectedQualityLabel = option.label);
                  widget.onQualitySelected?.call(option);
                },
        ),
      );
    }
    for (final option in widget.qualityOptions) {
      if (usedLabels.contains(option.label)) continue;
      entries.add(
        _VideoSegmentOption(
          id: 'video-more-quality-${option.label}',
          label: option.label,
          selected: _selectedQualityLabel == option.label,
          enabled: option.selected || widget.onQualitySelected != null,
          onTap: () {
            setState(() => _selectedQualityLabel = option.label);
            widget.onQualitySelected?.call(option);
          },
        ),
      );
    }
    if (entries.isEmpty) {
      entries.add(
        _VideoSegmentOption(
          id: 'video-more-quality-original',
          label: '原画',
          selected: _selectedQualityLabel.isEmpty,
          enabled: false,
          onTap: null,
        ),
      );
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.all(tokens.metrics.lg),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: tokens.metrics.xl,
                  height: tokens.metrics.border * 2,
                  decoration: BoxDecoration(
                    color: tokens.colors.frame,
                    borderRadius: tokens.metrics.chipRadius,
                  ),
                ),
              ),
              SizedBox(height: tokens.metrics.lg),
              _PanelRow(
                icon: tokens.icons.speed,
                label: '倍速',
                child: _VideoSegmentedOptions(
                  options: [
                    for (final speed in _speeds)
                      _VideoSegmentOption(
                        id: 'video-more-speed-${_speedLabel(speed)}',
                        label: _speedLabel(speed),
                        selected: (widget.prefs.speed - speed).abs() < 0.001,
                        onTap: () {
                          widget.session.setSpeed(speed);
                          setState(() {});
                        },
                      ),
                  ],
                ),
              ),
              SizedBox(height: tokens.metrics.md),
              _PanelRow(
                icon: tokens.icons.hd,
                label: '清晰度',
                child: _VideoSegmentedOptions(
                  options: _qualitySegments(tokens),
                ),
              ),
              if (widget.clearLevel != null &&
                  widget.onClearLevelSelected != null) ...[
                SizedBox(height: tokens.metrics.md),
                _PanelRow(
                  icon: tokens.icons.fullscreen,
                  label: '清屏播放',
                  child: _VideoSegmentedOptions(
                    options: [
                      for (final level in VideoClearLevel.values)
                        _VideoSegmentOption(
                          id: 'video-more-clear-${level.name}',
                          label: level.label,
                          selected: widget.clearLevel == level,
                          onTap: () {
                            Navigator.of(context).pop();
                            widget.onClearLevelSelected!(level);
                          },
                        ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: tokens.metrics.md),
              _PanelRow(
                icon: tokens.icons.fullscreen,
                label: '画面比例',
                child: Wrap(
                  spacing: tokens.metrics.sm,
                  runSpacing: tokens.metrics.sm,
                  children: [
                    for (final fit in VideoFitMode.values)
                      PixelChoiceChip(
                        icon: tokens.icons.fullscreen,
                        label: fit.label,
                        selected: widget.prefs.fit == fit,
                        onTap: () {
                          widget.session.setFit(fit);
                          setState(() {});
                        },
                      ),
                  ],
                ),
              ),
              SizedBox(height: tokens.metrics.md),
              _PanelRow(
                icon: tokens.icons.brightness,
                label: '亮度',
                child: PixelSlider(
                  value: _brightness,
                  semanticLabel: '亮度',
                  onChanged: (value) {
                    setState(() => _brightness = value);
                    widget.system
                        .setBrightness(value)
                        .catchError((Object _) {});
                  },
                ),
              ),
              _PanelRow(
                icon: tokens.icons.volumeUp,
                label: '音量',
                child: PixelSlider(
                  value: _volume,
                  semanticLabel: '音量',
                  onChanged: (value) {
                    setState(() => _volume = value);
                    widget.system.setVolume(value).catchError((Object _) {});
                  },
                ),
              ),
              SizedBox(height: tokens.metrics.md),
              if (widget.onLandscape != null)
                _PanelAction(
                  icon: tokens.icons.fullscreenExit,
                  label: '横屏全屏',
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onLandscape!();
                  },
                ),
              _PanelRow(
                icon: tokens.icons.schedule,
                label: widget.sleepRemaining == null
                    ? '定时关闭'
                    : '定时关闭 · 剩 ${formatVideoClock(widget.sleepRemaining!)}',
                child: Wrap(
                  spacing: tokens.metrics.sm,
                  runSpacing: tokens.metrics.sm,
                  children: [
                    for (final minutes in _sleepOptions)
                      PixelChoiceChip(
                        icon: tokens.icons.schedule,
                        label: minutes == 0 ? '关闭' : '$minutes 分钟',
                        selected: widget.sleepMinutes == minutes,
                        onTap: () {
                          widget.onSleepTimerChanged(minutes);
                          Navigator.of(context).pop();
                        },
                      ),
                  ],
                ),
              ),
              SizedBox(height: tokens.metrics.md),
              _PanelAction(
                icon: tokens.icons.info,
                label: '文件信息',
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onShowInfo();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _speedLabel(double speed) {
  final text = speed.toStringAsFixed(2);
  final trimmed = text
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
  return '${trimmed}x';
}

class _VideoSegmentOption {
  const _VideoSegmentOption({
    required this.id,
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String id;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;
}

class _VideoSegmentedOptions extends StatelessWidget {
  const _VideoSegmentedOptions({required this.options});

  final List<_VideoSegmentOption> options;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.all(t.metrics.xs / 2),
      decoration: BoxDecoration(
        color: t.colors.field,
        borderRadius: t.metrics.chipRadius,
        border: Border.all(color: t.colors.frame, width: t.metrics.border / 2),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in options)
              Padding(
                padding: EdgeInsets.all(t.metrics.xs / 2),
                child: Semantics(
                  button: true,
                  selected: option.selected,
                  enabled: option.enabled,
                  label: option.label,
                  child: GestureDetector(
                    key: ValueKey(option.id),
                    behavior: HitTestBehavior.opaque,
                    onTap: option.enabled ? option.onTap : null,
                    child: Container(
                      height: t.metrics.buttonHeight - t.metrics.xs,
                      alignment: Alignment.center,
                      padding: EdgeInsets.symmetric(horizontal: t.metrics.md),
                      decoration: option.selected
                          ? BoxDecoration(
                              color: t.colors.accent,
                              borderRadius: t.metrics.chipRadius,
                            )
                          : null,
                      child: Text(
                        option.label,
                        maxLines: 1,
                        style: option.selected
                            ? t.type.button.copyWith(color: t.colors.onAccent)
                            : t.type.body.copyWith(
                                color: option.enabled
                                    ? t.colors.text
                                    : t.colors.disabled,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PanelRow extends StatelessWidget {
  const _PanelRow({
    required this.icon,
    required this.label,
    required this.child,
  });

  final ThemeIcon icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            PixelIcon(icon, size: t.metrics.icon, color: t.colors.icon),
            SizedBox(width: t.metrics.sm),
            Text(label, style: t.type.label),
          ],
        ),
        SizedBox(height: t.metrics.xs),
        child,
      ],
    );
  }
}

class _PanelAction extends StatelessWidget {
  const _PanelAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: Row(
          children: [
            PixelIcon(icon, size: t.metrics.icon, color: t.colors.icon),
            SizedBox(width: t.metrics.sm),
            Expanded(child: Text(label, style: t.type.label)),
            PixelIcon(
              t.icons.chevronRight,
              size: t.metrics.iconSmall,
              color: t.colors.icon,
            ),
          ],
        ),
      ),
    );
  }
}

/// 选集面板：4 列网格，首屏 60 集，滚到底继续追加。
Future<void> showVideoEpisodeSheet({
  required BuildContext context,
  required VideoSeries series,
  required int current,
  required ValueChanged<int> onSelected,
}) async {
  if (series.episodeCount <= 1) return;
  const pageSize = 60;
  final t = context.tokens;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          final tokens = context.tokens;
          final total = series.episodeCount;
          final visible = total < pageSize ? total : pageSize;
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.all(tokens.metrics.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('选集 · 共 $total 集', style: tokens.type.heading),
                  SizedBox(height: tokens.metrics.md),
                  Flexible(
                    child: GridView.builder(
                      shrinkWrap: true,
                      itemCount: visible,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: tokens.metrics.sm,
                        crossAxisSpacing: tokens.metrics.sm,
                        childAspectRatio: 2.2,
                      ),
                      itemBuilder: (context, index) {
                        final selected = index == current;
                        return PixelChoiceChip(
                          icon: tokens.icons.play,
                          label: '第 ${index + 1} 集',
                          selected: selected,
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            onSelected(index);
                          },
                        );
                      },
                    ),
                  ),
                  if (total > pageSize) ...[
                    SizedBox(height: tokens.metrics.md),
                    Text(
                      '首屏显示前 $pageSize 集，其余集数接入在线来源后支持滚动加载。',
                      style: tokens.type.caption.copyWith(
                        color: tokens.player.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
