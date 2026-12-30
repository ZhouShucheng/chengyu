import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/video_remote/video_remote_types.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';
import 'video_player_widgets.dart';

const List<double> _speeds = [0.5, 0.75, 1, 1.25, 1.5, 2, 3];
const List<int> _sleepOptions = [0, 15, 30, 60];

enum _ToolPanel { speed, quality, fit, sleep, clear, brightness, volume }

/// 共享播放器工具菜单：3 列卡片式工具入口 + 选中工具的选项区。
///
/// 推荐流与整剧播放器共用：主入口覆盖倍速 / 清晰度 / 画面比例 / 定时关闭 /
/// 屏幕锁定 / 静音 / 镜像 / 缩放复位 / 氛围模式 / 播放标记 / 亮度音量 / 文件信息；
/// 清屏与横屏只在实际可用时出现。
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
  bool stopAfterEpisode = false,
  ValueChanged<bool>? onStopAfterEpisodeChanged,
  VoidCallback? onLandscape,
  required VoidCallback onShowInfo,
  required VoidCallback onAddBookmark,
  required VoidCallback onOpenBookmarks,
  required VoidCallback onLock,
  required VoidCallback onResetZoom,
  int bookmarkCount = 0,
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
      stopAfterEpisode: stopAfterEpisode,
      onStopAfterEpisodeChanged: onStopAfterEpisodeChanged,
      onLandscape: onLandscape,
      onShowInfo: onShowInfo,
      onAddBookmark: onAddBookmark,
      onOpenBookmarks: onOpenBookmarks,
      onLock: onLock,
      onResetZoom: onResetZoom,
      bookmarkCount: bookmarkCount,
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
    required this.stopAfterEpisode,
    required this.onStopAfterEpisodeChanged,
    this.onLandscape,
    required this.onShowInfo,
    required this.onAddBookmark,
    required this.onOpenBookmarks,
    required this.onLock,
    required this.onResetZoom,
    required this.bookmarkCount,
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
  final bool stopAfterEpisode;
  final ValueChanged<bool>? onStopAfterEpisodeChanged;
  final VoidCallback? onLandscape;
  final VoidCallback onShowInfo;
  final VoidCallback onAddBookmark;
  final VoidCallback onOpenBookmarks;
  final VoidCallback onLock;
  final VoidCallback onResetZoom;
  final int bookmarkCount;

  @override
  State<_VideoMoreSheet> createState() => _VideoMoreSheetState();
}

class _VideoMoreSheetState extends State<_VideoMoreSheet> {
  double _brightness = 0.5;
  double _volume = 0.5;
  late String _selectedQualityLabel;
  _ToolPanel? _panel;
  late bool _muted;
  late bool _mirror;
  late bool _ambient;
  late bool _stopEpisode;
  late int _sleepMinutes;

  @override
  void initState() {
    super.initState();
    _selectedQualityLabel = _initialQualityLabel(widget.qualityOptions);
    _muted = widget.prefs.muted;
    _mirror = widget.prefs.mirror;
    _ambient = widget.prefs.ambientMode;
    _stopEpisode = widget.stopAfterEpisode;
    _sleepMinutes = widget.sleepMinutes;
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

  void _togglePanel(_ToolPanel panel) {
    setState(() => _panel = _panel == panel ? null : panel);
  }

  String _sleepSubtitle() {
    if (_stopEpisode) return '播完本集';
    final remaining = widget.sleepRemaining;
    if (remaining != null) return '剩 ${formatVideoClock(remaining)}';
    if (_sleepMinutes > 0) return '$_sleepMinutes 分钟';
    return '未开启';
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
    final cards = _buildCards(tokens);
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
              SizedBox(height: tokens.metrics.md),
              Row(
                children: [
                  PixelIcon(
                    tokens.icons.tune,
                    size: tokens.metrics.icon,
                    color: tokens.colors.icon,
                  ),
                  SizedBox(width: tokens.metrics.sm),
                  Text('播放工具', style: tokens.type.label),
                ],
              ),
              SizedBox(height: tokens.metrics.sm),
              LayoutBuilder(
                builder: (context, constraints) {
                  final spacing = tokens.metrics.sm;
                  final width = (constraints.maxWidth - spacing * 2) / 3;
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (final card in cards)
                        SizedBox(
                          width: width,
                          height: tokens.metrics.actionButtonHeight,
                          child: _ToolCard(data: card),
                        ),
                    ],
                  );
                },
              ),
              if (_panel != null) ...[
                SizedBox(height: tokens.metrics.md),
                _buildDetailPanel(tokens),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<_ToolCardData> _buildCards(ThemeTokens tokens) {
    return [
      _ToolCardData(
        keyId: 'video-more-speed',
        icon: tokens.icons.speed,
        label: '倍速',
        subtitle: _speedLabel(widget.prefs.speed),
        active: _panel == _ToolPanel.speed,
        onTap: () => _togglePanel(_ToolPanel.speed),
      ),
      _ToolCardData(
        keyId: 'video-more-quality',
        icon: tokens.icons.hd,
        label: '清晰度',
        subtitle: _selectedQualityLabel.isEmpty ? '原画' : _selectedQualityLabel,
        active: _panel == _ToolPanel.quality,
        onTap: () => _togglePanel(_ToolPanel.quality),
      ),
      _ToolCardData(
        keyId: 'video-more-fit',
        icon: tokens.icons.aspectRatio,
        label: '画面比例',
        subtitle: widget.prefs.fit.label,
        active: _panel == _ToolPanel.fit,
        onTap: () => _togglePanel(_ToolPanel.fit),
      ),
      if (widget.clearLevel != null && widget.onClearLevelSelected != null)
        _ToolCardData(
          keyId: 'video-more-clear',
          icon: tokens.icons.fullscreen,
          label: '清屏播放',
          subtitle: widget.clearLevel!.label,
          active: _panel == _ToolPanel.clear,
          onTap: () => _togglePanel(_ToolPanel.clear),
        ),
      _ToolCardData(
        keyId: 'video-more-sleep',
        icon: tokens.icons.schedule,
        label: '定时关闭',
        subtitle: _sleepSubtitle(),
        active: _panel == _ToolPanel.sleep,
        onTap: () => _togglePanel(_ToolPanel.sleep),
      ),
      _ToolCardData(
        keyId: 'video-more-lock',
        icon: tokens.icons.lock,
        label: '屏幕锁定',
        subtitle: '防误触',
        active: false,
        onTap: () {
          Navigator.of(context).pop();
          widget.onLock();
        },
      ),
      _ToolCardData(
        keyId: 'video-more-mute',
        icon: _muted ? tokens.icons.volumeOff : tokens.icons.volumeUp,
        label: '静音',
        subtitle: _muted ? '已开启' : '关闭',
        active: _muted,
        onTap: () {
          final next = !_muted;
          setState(() => _muted = next);
          unawaited(widget.session.setMuted(next));
        },
      ),
      _ToolCardData(
        keyId: 'video-more-mirror',
        icon: tokens.icons.flip,
        label: '镜像画面',
        subtitle: _mirror ? '已开启' : '关闭',
        active: _mirror,
        onTap: () {
          widget.session.toggleMirror();
          setState(() => _mirror = widget.prefs.mirror);
        },
      ),
      _ToolCardData(
        keyId: 'video-more-zoom-reset',
        icon: tokens.icons.fitScreen,
        label: '缩放复位',
        subtitle: '重置画面',
        active: false,
        onTap: () {
          Navigator.of(context).pop();
          widget.onResetZoom();
        },
      ),
      _ToolCardData(
        keyId: 'video-more-ambient',
        icon: tokens.icons.palette,
        label: '氛围模式',
        subtitle: _ambient ? '已开启' : '关闭',
        active: _ambient,
        onTap: () {
          widget.session.toggleAmbientMode();
          setState(() => _ambient = widget.prefs.ambientMode);
        },
      ),
      _ToolCardData(
        keyId: 'video-more-add-bookmark',
        icon: tokens.icons.bookmarkAdd,
        label: '添加标记',
        subtitle: '当前进度',
        active: false,
        onTap: () {
          Navigator.of(context).pop();
          widget.onAddBookmark();
        },
      ),
      _ToolCardData(
        keyId: 'video-more-bookmarks',
        icon: tokens.icons.bookmarks,
        label: '播放标记',
        subtitle: widget.bookmarkCount > 0 ? '${widget.bookmarkCount} 个' : '暂无',
        active: false,
        onTap: () {
          Navigator.of(context).pop();
          widget.onOpenBookmarks();
        },
      ),
      _ToolCardData(
        keyId: 'video-more-brightness',
        icon: tokens.icons.brightness,
        label: '亮度',
        subtitle: '调节屏幕',
        active: _panel == _ToolPanel.brightness,
        onTap: () => _togglePanel(_ToolPanel.brightness),
      ),
      _ToolCardData(
        keyId: 'video-more-volume',
        icon: tokens.icons.volumeUp,
        label: '音量',
        subtitle: '系统媒体',
        active: _panel == _ToolPanel.volume,
        onTap: () => _togglePanel(_ToolPanel.volume),
      ),
      _ToolCardData(
        keyId: 'video-more-info',
        icon: tokens.icons.info,
        label: '文件信息',
        subtitle: '视频详情',
        active: false,
        onTap: () {
          Navigator.of(context).pop();
          widget.onShowInfo();
        },
      ),
      if (widget.onLandscape != null)
        _ToolCardData(
          keyId: 'video-more-landscape',
          icon: tokens.icons.fullscreenExit,
          label: '横屏全屏',
          subtitle: '全屏观看',
          active: false,
          onTap: () {
            Navigator.of(context).pop();
            widget.onLandscape!();
          },
        ),
    ];
  }

  Widget _buildDetailPanel(ThemeTokens t) {
    final panel = _panel;
    if (panel == null) return const SizedBox.shrink();
    final (ThemeIcon icon, String title, Widget child) = switch (panel) {
      _ToolPanel.speed => (
        t.icons.speed,
        '倍速',
        _VideoSegmentedOptions(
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
      _ToolPanel.quality => (
        t.icons.hd,
        '清晰度',
        _VideoSegmentedOptions(options: _qualitySegments(t)),
      ),
      _ToolPanel.fit => (
        t.icons.aspectRatio,
        '画面比例',
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final fit in VideoFitMode.values)
              PixelChoiceChip(
                key: ValueKey('video-more-fit-${fit.name}'),
                icon: t.icons.aspectRatio,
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
      _ToolPanel.clear => (
        t.icons.fullscreen,
        '清屏播放',
        _VideoSegmentedOptions(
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
      _ToolPanel.sleep => (
        t.icons.schedule,
        widget.sleepRemaining == null
            ? '定时关闭'
            : '定时关闭 · 剩 ${formatVideoClock(widget.sleepRemaining!)}',
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final minutes in _sleepOptions)
              PixelChoiceChip(
                key: ValueKey('video-more-sleep-$minutes'),
                icon: t.icons.schedule,
                label: minutes == 0 ? '关闭' : '$minutes 分钟',
                selected: !_stopEpisode && _sleepMinutes == minutes,
                onTap: () {
                  setState(() {
                    _sleepMinutes = minutes;
                    _stopEpisode = false;
                  });
                  widget.onStopAfterEpisodeChanged?.call(false);
                  widget.onSleepTimerChanged(minutes);
                  Navigator.of(context).pop();
                },
              ),
            PixelChoiceChip(
              key: const ValueKey('video-more-sleep-episode'),
              icon: t.icons.bookmarks,
              label: '播完本集',
              selected: _stopEpisode,
              onTap: () {
                setState(() => _stopEpisode = true);
                widget.onSleepTimerChanged(0);
                widget.onStopAfterEpisodeChanged?.call(true);
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
      _ToolPanel.brightness => (
        t.icons.brightness,
        '亮度',
        PixelSlider(
          key: const ValueKey('video-more-brightness-slider'),
          value: _brightness,
          semanticLabel: '亮度',
          onChanged: (value) {
            setState(() => _brightness = value);
            widget.system.setBrightness(value).catchError((Object _) {});
          },
        ),
      ),
      _ToolPanel.volume => (
        t.icons.volumeUp,
        '音量',
        PixelSlider(
          key: const ValueKey('video-more-volume-slider'),
          value: _volume,
          semanticLabel: '音量',
          onChanged: (value) {
            setState(() => _volume = value);
            widget.system.setVolume(value).catchError((Object _) {});
          },
        ),
      ),
    };
    return Container(
      key: const ValueKey('video-more-detail'),
      width: double.infinity,
      padding: EdgeInsets.all(t.metrics.md),
      decoration: BoxDecoration(
        color: t.colors.sunk,
        borderRadius: t.metrics.panelRadius,
        border: Border.all(color: t.colors.frame, width: t.metrics.border / 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PixelIcon(icon, size: t.metrics.icon, color: t.colors.icon),
              SizedBox(width: t.metrics.sm),
              Expanded(child: Text(title, style: t.type.label)),
            ],
          ),
          SizedBox(height: t.metrics.sm),
          child,
        ],
      ),
    );
  }
}

class _ToolCardData {
  const _ToolCardData({
    required this.keyId,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.active,
    required this.onTap,
  });

  final String keyId;
  final ThemeIcon icon;
  final String label;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.data});

  final _ToolCardData data;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final active = data.active;
    final foreground = active ? t.colors.onAccent : t.colors.text;
    final secondary = active ? t.colors.onAccent : t.colors.muted;
    final iconColor = active ? t.colors.onAccent : t.colors.icon;
    return Semantics(
      button: true,
      selected: active,
      label: data.label,
      child: GestureDetector(
        key: ValueKey(data.keyId),
        behavior: HitTestBehavior.opaque,
        onTap: data.onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
          decoration: BoxDecoration(
            color: active ? t.colors.accent : t.colors.field,
            borderRadius: t.metrics.chipRadius,
            border: Border.all(
              color: active ? t.colors.accent : t.colors.frame,
              width: t.metrics.border / 2,
            ),
          ),
          child: Row(
            children: [
              PixelIcon(data.icon, size: t.metrics.icon, color: iconColor),
              SizedBox(width: t.metrics.xs),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.type.button.copyWith(color: foreground),
                    ),
                    SizedBox(height: t.metrics.xs / 2),
                    Text(
                      data.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.type.micro.copyWith(color: secondary),
                    ),
                  ],
                ),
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

String _formatBytes(int bytes) {
  if (bytes <= 0) return '';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  if (unit == 0) return '${value.round()} B';
  return '${value.toStringAsFixed(unit == 1 ? 0 : 2)} ${units[unit]}';
}

String _formatBitrate(int bps) {
  if (bps <= 0) return '';
  if (bps >= 1000000) return '${(bps / 1000000).toStringAsFixed(2)} Mbps';
  return '${(bps / 1000).round()} kbps';
}

String _formatAspect(double? aspect) {
  if (aspect == null || aspect <= 0) return '';
  const common = <(int, int)>[
    (16, 9),
    (9, 16),
    (4, 3),
    (3, 4),
    (16, 10),
    (10, 16),
    (21, 9),
    (9, 21),
    (1, 1),
  ];
  for (final (w, h) in common) {
    if ((aspect - w / h).abs() <= 0.03) return '$w:$h';
  }
  return aspect.toStringAsFixed(2);
}

String _streamFormatLabel(VideoFeedSession session) {
  final series = session.currentSeries;
  if (series == null || !series.isRemote) return '本地文件';
  return switch (session.streamFormat) {
    RemoteVideoFormat.dash => '分段 DASH（本机回放）',
    RemoteVideoFormat.progressive => '在线渐进流（本机回环）',
    null => '在线视频',
  };
}

/// 播放器「文件信息」对话框：基础信息 + 清晰度 / 编码 / 码率 / 流格式等扩展详情。
Future<void> showVideoInfoDialog({
  required BuildContext context,
  required VideoFeedSession session,
  required VideoPrefsController prefs,
}) async {
  final series = session.currentSeries;
  if (series == null) return;
  final quality = session.selectedQuality;
  final qualityParts = <String>[
    if (quality != null) quality.label,
    if (quality != null && quality.codec.trim().isNotEmpty)
      quality.codec.trim().toUpperCase(),
    if (quality != null && quality.bitrate > 0) _formatBitrate(quality.bitrate),
    if (quality != null && quality.sizeBytes > 0)
      _formatBytes(quality.sizeBytes),
  ];
  final duration = session.duration > Duration.zero
      ? session.duration
      : series.duration;
  final sizeBytes = series.sizeBytes ?? quality?.sizeBytes ?? 0;
  final settings = <String>[
    prefs.fit.label,
    if (prefs.muted) '静音',
    if (prefs.mirror) '镜像',
    if (prefs.ambientMode) '氛围',
  ];
  final rows = <(String, String)>[
    ('名称', series.title),
    if (series.episodeCount > 1 || series.isRemote)
      ('分集', '第 ${session.episodeIndex + 1} 集 · 共 ${series.episodeCount} 集'),
    ('来源', series.sourceLabel),
    if ((series.folder ?? '').isNotEmpty) ('文件夹', series.folder!),
    if (duration > Duration.zero) ('时长', formatVideoClock(duration)),
    if (series.resolutionLabel.isNotEmpty) ('分辨率', series.resolutionLabel),
    if (_formatAspect(session.aspectRatio).isNotEmpty)
      ('画面比例', _formatAspect(session.aspectRatio)),
    if (qualityParts.isNotEmpty) ('当前清晰度', qualityParts.join(' · ')),
    if (sizeBytes > 0) ('文件大小', _formatBytes(sizeBytes)),
    ('流格式', _streamFormatLabel(session)),
    ('播放速度', videoSpeedLabel(prefs.speed)),
    ('画面设置', settings.join(' · ')),
    (
      '位置',
      series.location == null
          ? '在线 · ${series.sourceLabel}'
          : series.location!.isContentUri
          ? '系统媒体库'
          : series.location!.value,
    ),
  ];
  await showPixelDialog<void>(
    context: context,
    title: '文件信息',
    actions: const [PixelDialogAction<void>(label: '关闭')],
    body: (dialogContext) {
      final t = dialogContext.tokens;
      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final row in rows)
              Padding(
                padding: EdgeInsets.only(bottom: t.metrics.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: t.metrics.selectAllButton + t.metrics.xs * 2,
                      child: Text(
                        row.$1,
                        style: t.type.caption.copyWith(color: t.colors.label),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        row.$2,
                        style: t.type.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// 播放标记列表：添加当前进度标记、点击跳转、重命名与删除。
Future<void> showVideoBookmarksSheet({
  required BuildContext context,
  required VideoFeedSession session,
}) async {
  final t = context.tokens;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (sheetContext) => _VideoBookmarksSheet(session: session),
  );
}

class _VideoBookmarksSheet extends StatelessWidget {
  const _VideoBookmarksSheet({required this.session});

  final VideoFeedSession session;

  Future<void> _rename(BuildContext context, VideoBookmark bookmark) async {
    final next = await showPixelTextInputDialog(
      context: context,
      title: '重命名标记',
      label: '标记名称',
      initial: bookmark.label,
      confirmLabel: '保存',
      validator: (value) => value.trim().isEmpty ? '名称不能为空' : null,
    );
    if (next == null || next.trim().isEmpty) return;
    await session.renameBookmark(bookmark.id, next.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) {
        final t = context.tokens;
        final bookmarks = session.currentBookmarks;
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.all(t.metrics.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PixelIcon(
                      t.icons.bookmarks,
                      size: t.metrics.icon,
                      color: t.colors.icon,
                    ),
                    SizedBox(width: t.metrics.sm),
                    Expanded(child: Text('播放标记', style: t.type.heading)),
                    PixelButton(
                      key: const ValueKey('video-bookmark-add'),
                      label: '添加当前标记',
                      compact: true,
                      primary: true,
                      onTap: () => unawaited(session.addBookmark()),
                    ),
                  ],
                ),
                SizedBox(height: t.metrics.md),
                if (bookmarks.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
                    child: Text(
                      '还没有标记，点「添加当前标记」记下当前进度。',
                      style: t.type.caption,
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: bookmarks.length,
                      itemBuilder: (context, index) {
                        final bookmark = bookmarks[index];
                        return _VideoBookmarkRow(
                          key: ValueKey('video-bookmark-row-$index'),
                          index: index,
                          bookmark: bookmark,
                          onJump: () {
                            Navigator.of(context).pop();
                            unawaited(session.jumpToBookmark(bookmark));
                          },
                          onRename: () => unawaited(_rename(context, bookmark)),
                          onDelete: () =>
                              unawaited(session.removeBookmark(bookmark.id)),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VideoBookmarkRow extends StatelessWidget {
  const _VideoBookmarkRow({
    super.key,
    required this.index,
    required this.bookmark,
    required this.onJump,
    required this.onRename,
    required this.onDelete,
  });

  final int index;
  final VideoBookmark bookmark;
  final VoidCallback onJump;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      key: ValueKey('video-bookmark-jump-$index'),
      behavior: HitTestBehavior.opaque,
      onTap: onJump,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
        child: Row(
          children: [
            PixelIcon(
              t.icons.bookmark,
              size: t.metrics.icon,
              color: t.colors.accent,
            ),
            SizedBox(width: t.metrics.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bookmark.label,
                    style: t.type.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: t.metrics.xs / 2),
                  Text(
                    formatVideoClock(bookmark.position),
                    style: t.type.caption.copyWith(color: t.colors.muted),
                  ),
                ],
              ),
            ),
            GestureDetector(
              key: ValueKey('video-bookmark-rename-$index'),
              behavior: HitTestBehavior.opaque,
              onTap: onRename,
              child: SizedBox(
                width: t.metrics.buttonHeight,
                height: t.metrics.buttonHeight,
                child: Center(
                  child: PixelIcon(
                    t.icons.edit,
                    size: t.metrics.icon,
                    color: t.colors.icon,
                  ),
                ),
              ),
            ),
            GestureDetector(
              key: ValueKey('video-bookmark-delete-$index'),
              behavior: HitTestBehavior.opaque,
              onTap: onDelete,
              child: SizedBox(
                width: t.metrics.buttonHeight,
                height: t.metrics.buttonHeight,
                child: Center(
                  child: PixelIcon(
                    t.icons.delete,
                    size: t.metrics.icon,
                    color: t.colors.danger,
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
