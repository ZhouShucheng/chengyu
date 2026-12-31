import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/vault/vault.dart';
import '../../../capabilities/video_remote/video_remote_types.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';
import '../session/video_subtitles.dart';
import 'video_extra_panels.dart';
import 'video_hud_editor.dart';
import 'video_player_widgets.dart';

const List<double> _speeds = [0.5, 0.75, 1, 1.25, 1.5, 2, 3];
const List<int> _sleepOptions = [0, 15, 30, 60];

enum _ToolPanel {
  speed,
  quality,
  audioTrack,
  subtitle,
  fit,
  filter,
  equalizer,
  decoder,
  sleep,
  clear,
  brightness,
  volume,
  playbackMode,
  abLoop,
}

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
  AppFiles? files,
  VoidCallback? onEnterPictureInPicture,
  VoidCallback? onScreenshot,
  VideoHudControl? initialControl,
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
      files: files,
      onEnterPictureInPicture: onEnterPictureInPicture,
      onScreenshot: onScreenshot,
      initialControl: initialControl,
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
    this.files,
    this.onEnterPictureInPicture,
    this.onScreenshot,
    this.initialControl,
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
  final AppFiles? files;
  final VoidCallback? onEnterPictureInPicture;
  final VoidCallback? onScreenshot;
  final VideoHudControl? initialControl;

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
  late VideoSubtitleSize _subtitleSize;
  late VideoSubtitleStyle _subtitleStyle;
  late VideoSubtitleStyleSettings _subtitleOptions;
  late VideoFilterSettings _filter;
  late VideoEqualizerSettings _equalizer;
  late VideoDecoderPreference _decoder;
  late VideoPlaybackMode _playbackMode;
  late bool _backgroundPlayback;
  bool _pipSupported = false;
  String? _subtitleNotice;
  String? _abNotice;
  String? _presetNotice;

  @override
  void initState() {
    super.initState();
    _selectedQualityLabel = _initialQualityLabel(widget.qualityOptions);
    _muted = widget.prefs.muted;
    _mirror = widget.prefs.mirror;
    _ambient = widget.prefs.ambientMode;
    _stopEpisode = widget.stopAfterEpisode;
    _sleepMinutes = widget.sleepMinutes;
    _subtitleSize = widget.prefs.subtitleSize;
    _subtitleStyle = widget.prefs.subtitleStyle;
    _subtitleOptions = widget.prefs.subtitleOptions;
    _filter = widget.prefs.videoFilter;
    _equalizer = widget.prefs.equalizer;
    _decoder = widget.prefs.decoderPreference;
    _playbackMode = widget.prefs.playbackMode;
    _backgroundPlayback = widget.prefs.backgroundPlayback;
    _panel = _panelForControl(widget.initialControl);
    widget.session.addListener(_onSessionChanged);
    widget.prefs.addListener(_onPrefsChanged);
    // 系统亮度 / 音量 / 画中画能力异步读取；拿不到就保持默认值。
    _loadSystemValues();
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    widget.prefs.removeListener(_onPrefsChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _onPrefsChanged() {
    if (!mounted) return;
    setState(() {
      _playbackMode = widget.prefs.playbackMode;
      _backgroundPlayback = widget.prefs.backgroundPlayback;
      _subtitleOptions = widget.prefs.subtitleOptions;
    });
  }

  _ToolPanel? _panelForControl(VideoHudControl? control) => switch (control) {
    VideoHudControl.speed => _ToolPanel.speed,
    VideoHudControl.quality => _ToolPanel.quality,
    VideoHudControl.audioTrack => _ToolPanel.audioTrack,
    VideoHudControl.subtitles ||
    VideoHudControl.subtitleStyle ||
    VideoHudControl.onlineSubtitles => _ToolPanel.subtitle,
    VideoHudControl.fit => _ToolPanel.fit,
    VideoHudControl.filter => _ToolPanel.filter,
    VideoHudControl.equalizer => _ToolPanel.equalizer,
    VideoHudControl.decoder => _ToolPanel.decoder,
    VideoHudControl.clear => _ToolPanel.clear,
    VideoHudControl.sleep => _ToolPanel.sleep,
    VideoHudControl.brightness => _ToolPanel.brightness,
    VideoHudControl.volume => _ToolPanel.volume,
    VideoHudControl.playbackMode => _ToolPanel.playbackMode,
    VideoHudControl.abLoop => _ToolPanel.abLoop,
    _ => null,
  };

  Future<void> _loadPipSupport() async {
    var supported = false;
    try {
      supported = await widget.system.supportsPictureInPicture();
    } catch (_) {
      supported = false;
    }
    if (!mounted) return;
    setState(() => _pipSupported = supported);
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
    await _loadPipSupport();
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

  String _abSubtitle() {
    final start = widget.session.abStart;
    final end = widget.session.abEnd;
    if (start == null && end == null) return '未设置';
    if (start != null && end == null) {
      return 'A ${formatVideoClock(start)} · 待设 B';
    }
    if (start == null && end != null) return 'B ${formatVideoClock(end)}';
    return '${formatVideoClock(start!)} – ${formatVideoClock(end!)}${widget.session.abLoopActive ? ' · 循环中' : ' · 已暂停'}';
  }

  List<_ToolCardData> _buildCards(ThemeTokens tokens) {
    final supportsTracks = widget.session.supportsTracks;
    final supportsEqualizer = widget.session.supportsEqualizer;
    final audioTracks = widget.session.audioTracks;
    final subtitleTracks = widget.session.subtitleTracks;
    final selectedAudio = audioTracks.where((track) => track.selected);
    final selectedSubtitle = subtitleTracks.where((track) => track.selected);
    final showPip = _pipSupported && widget.onEnterPictureInPicture != null;
    final cards = <_ToolCardData>[];
    for (final control in widget.prefs.hud.menu) {
      final card = switch (control) {
        VideoHudControl.speed => _ToolCardData(
          keyId: 'video-more-speed',
          icon: tokens.icons.speed,
          label: '倍速',
          subtitle: _speedLabel(widget.prefs.speed),
          active: _panel == _ToolPanel.speed,
          onTap: () => _togglePanel(_ToolPanel.speed),
        ),
        VideoHudControl.quality => _ToolCardData(
          keyId: 'video-more-quality',
          icon: tokens.icons.hd,
          label: '清晰度',
          subtitle: _selectedQualityLabel.isEmpty
              ? '原画'
              : _selectedQualityLabel,
          active: _panel == _ToolPanel.quality,
          onTap: () => _togglePanel(_ToolPanel.quality),
        ),
        VideoHudControl.audioTrack when supportsTracks => _ToolCardData(
          keyId: 'video-more-audio-track',
          icon: tokens.icons.audioTrack,
          label: '音轨',
          subtitle: selectedAudio.isEmpty
              ? (audioTracks.isEmpty ? '默认音轨' : '自动')
              : _audioTrackLabel(selectedAudio.first),
          active: _panel == _ToolPanel.audioTrack,
          onTap: () => _togglePanel(_ToolPanel.audioTrack),
        ),
        VideoHudControl.subtitles when supportsTracks => _ToolCardData(
          keyId: 'video-more-subtitles',
          icon: tokens.icons.subtitles,
          label: '字幕',
          subtitle: selectedSubtitle.isEmpty
              ? '关闭'
              : selectedSubtitle.first.label,
          active: _panel == _ToolPanel.subtitle,
          onTap: () => _togglePanel(_ToolPanel.subtitle),
        ),
        VideoHudControl.fit => _ToolCardData(
          keyId: 'video-more-fit',
          icon: tokens.icons.aspectRatio,
          label: '画面比例',
          subtitle: widget.prefs.fit.label,
          active: _panel == _ToolPanel.fit,
          onTap: () => _togglePanel(_ToolPanel.fit),
        ),
        VideoHudControl.filter when supportsTracks => _ToolCardData(
          keyId: 'video-more-filter',
          icon: tokens.icons.filter,
          label: '画面滤镜',
          subtitle: _filterPresetLabel(_filter),
          active: _panel == _ToolPanel.filter,
          onTap: () => _togglePanel(_ToolPanel.filter),
        ),
        VideoHudControl.equalizer when supportsTracks || supportsEqualizer =>
          _ToolCardData(
            keyId: 'video-more-equalizer',
            icon: tokens.icons.equalizer,
            label: '均衡器',
            subtitle: _equalizer.enabled
                ? _equalizerPresetLabel(_equalizer.bands)
                : '关闭',
            active: _panel == _ToolPanel.equalizer,
            onTap: () => _togglePanel(_ToolPanel.equalizer),
          ),
        VideoHudControl.decoder when supportsTracks => _ToolCardData(
          keyId: 'video-more-decoder',
          icon: tokens.icons.decoder,
          label: '解码器',
          subtitle: _decoder.label,
          active: _panel == _ToolPanel.decoder,
          onTap: () => _togglePanel(_ToolPanel.decoder),
        ),
        VideoHudControl.clear
            when widget.clearLevel != null &&
                widget.onClearLevelSelected != null =>
          _ToolCardData(
            keyId: 'video-more-clear',
            icon: tokens.icons.fullscreen,
            label: '清屏播放',
            subtitle: widget.clearLevel!.label,
            active: _panel == _ToolPanel.clear,
            onTap: () => _togglePanel(_ToolPanel.clear),
          ),
        VideoHudControl.sleep => _ToolCardData(
          keyId: 'video-more-sleep',
          icon: tokens.icons.schedule,
          label: '定时关闭',
          subtitle: _sleepSubtitle(),
          active: _panel == _ToolPanel.sleep,
          onTap: () => _togglePanel(_ToolPanel.sleep),
        ),
        VideoHudControl.lock => _ToolCardData(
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
        VideoHudControl.mute => _ToolCardData(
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
        VideoHudControl.mirror => _ToolCardData(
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
        VideoHudControl.zoomReset => _ToolCardData(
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
        VideoHudControl.ambient => _ToolCardData(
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
        VideoHudControl.addBookmark => _ToolCardData(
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
        VideoHudControl.bookmarks => _ToolCardData(
          keyId: 'video-more-bookmarks',
          icon: tokens.icons.bookmarks,
          label: '播放标记',
          subtitle: widget.bookmarkCount > 0
              ? '${widget.bookmarkCount} 个'
              : '暂无',
          active: false,
          onTap: () {
            Navigator.of(context).pop();
            widget.onOpenBookmarks();
          },
        ),
        VideoHudControl.brightness => _ToolCardData(
          keyId: 'video-more-brightness',
          icon: tokens.icons.brightness,
          label: '亮度',
          subtitle: '调节屏幕',
          active: _panel == _ToolPanel.brightness,
          onTap: () => _togglePanel(_ToolPanel.brightness),
        ),
        VideoHudControl.volume => _ToolCardData(
          keyId: 'video-more-volume',
          icon: tokens.icons.volumeUp,
          label: '音量',
          subtitle: '系统媒体',
          active: _panel == _ToolPanel.volume,
          onTap: () => _togglePanel(_ToolPanel.volume),
        ),
        VideoHudControl.pip when showPip => _ToolCardData(
          keyId: 'video-more-pip',
          icon: tokens.icons.pictureInPicture,
          label: '画中画',
          subtitle: '小窗播放',
          active: false,
          onTap: () {
            Navigator.of(context).pop();
            widget.onEnterPictureInPicture?.call();
          },
        ),
        VideoHudControl.playbackMode => _ToolCardData(
          keyId: 'video-more-playback-mode',
          icon: tokens.icons.playbackMode,
          label: '播放模式',
          subtitle: _playbackMode.label,
          active: _panel == _ToolPanel.playbackMode,
          onTap: () => _togglePanel(_ToolPanel.playbackMode),
        ),
        VideoHudControl.abLoop => _ToolCardData(
          keyId: 'video-more-ab-loop',
          icon: tokens.icons.abLoop,
          label: 'A-B 循环',
          subtitle: _abSubtitle(),
          active: _panel == _ToolPanel.abLoop || widget.session.abLoopActive,
          onTap: () => _togglePanel(_ToolPanel.abLoop),
        ),
        VideoHudControl.chapters when widget.session.chapters.isNotEmpty =>
          _ToolCardData(
            keyId: 'video-more-chapters',
            icon: tokens.icons.chapters,
            label: '章节',
            subtitle:
                widget.session.currentChapter?.title ??
                '${widget.session.chapters.length} 章',
            active: false,
            onTap: () {
              Navigator.of(context).pop();
              unawaited(
                showVideoChaptersSheet(
                  context: context,
                  session: widget.session,
                ),
              );
            },
          ),
        VideoHudControl.screenshot when widget.onScreenshot != null =>
          _ToolCardData(
            keyId: 'video-more-screenshot',
            icon: tokens.icons.screenshot,
            label: '截图',
            subtitle: '保存当前画面',
            active: false,
            onTap: () {
              Navigator.of(context).pop();
              widget.onScreenshot?.call();
            },
          ),
        VideoHudControl.backgroundPlayback => _ToolCardData(
          keyId: 'video-more-background-playback',
          icon: tokens.icons.backgroundPlayback,
          label: '后台播放',
          subtitle: _backgroundPlayback ? '已开启' : '关闭',
          active: _backgroundPlayback,
          onTap: () {
            final next = !_backgroundPlayback;
            setState(() => _backgroundPlayback = next);
            unawaited(widget.session.setBackgroundPlayback(next));
          },
        ),
        VideoHudControl.subtitleStyle when supportsTracks => _ToolCardData(
          keyId: 'video-more-subtitle-style',
          icon: tokens.icons.subtitleStyle,
          label: '字幕样式',
          subtitle: '字体与外观',
          active: _panel == _ToolPanel.subtitle,
          onTap: () => _togglePanel(_ToolPanel.subtitle),
        ),
        VideoHudControl.onlineSubtitles when supportsTracks => _ToolCardData(
          keyId: 'video-more-online-subtitles',
          icon: tokens.icons.onlineSubtitles,
          label: '在线字幕',
          subtitle: '按需搜索',
          active: false,
          onTap: () => unawaited(_openOnlineSubtitles()),
        ),
        VideoHudControl.info => _ToolCardData(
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
        VideoHudControl.landscape when widget.onLandscape != null =>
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
        VideoHudControl.hudLayout => _ToolCardData(
          keyId: 'video-more-hud-layout',
          icon: tokens.icons.hudLayout,
          label: 'HUD 编排',
          subtitle: '四槽排布',
          active: false,
          onTap: () => unawaited(showVideoHudEditor(context, widget.prefs)),
        ),
        VideoHudControl.gestureSettings => _ToolCardData(
          keyId: 'video-more-gesture-settings',
          icon: tokens.icons.gesture,
          label: '手势设置',
          subtitle: '双击与长按倍速',
          active: false,
          onTap: () =>
              unawaited(showVideoGestureSettings(context, widget.prefs)),
        ),
        VideoHudControl.settingsBackup => _ToolCardData(
          keyId: 'video-more-settings-backup',
          icon: tokens.icons.backup,
          label: '设置备份',
          subtitle: '导出 / 恢复',
          active: false,
          onTap: () => unawaited(
            showVideoSettingsBackupSheet(
              context: context,
              prefs: widget.prefs,
              files: widget.files,
            ),
          ),
        ),
        _ => null,
      };
      if (card != null) cards.add(card);
    }
    return cards;
  }

  Future<void> _openOnlineSubtitles() async {
    await showVideoOnlineSubtitleSearchSheet(
      context: context,
      session: widget.session,
      prefs: widget.prefs,
      files: widget.files,
      vault: createCredentialVault(),
    );
  }

  String _audioTrackLabel(MediaAudioTrack track) {
    final parts = <String>[
      track.label.trim().isEmpty ? '音轨' : track.label.trim(),
      if (track.channels > 0) '${track.channels}声道',
    ];
    return parts.join(' · ');
  }

  List<VideoFilterPreset> get _filterPresets => [
    ...builtInVideoFilterPresets,
    ...widget.prefs.customFilterPresets,
  ];

  List<VideoEqualizerPreset> get _equalizerPresets => [
    ...builtInVideoEqualizerPresets,
    ...widget.prefs.customEqualizerPresets,
  ];

  bool _filterMatches(VideoFilterSettings a, VideoFilterSettings b) {
    return (a.brightness - b.brightness).abs() < 0.001 &&
        (a.contrast - b.contrast).abs() < 0.001 &&
        (a.saturation - b.saturation).abs() < 0.001 &&
        (a.hue - b.hue).abs() < 0.001 &&
        (a.gamma - b.gamma).abs() < 0.001 &&
        (a.sharpen - b.sharpen).abs() < 0.001;
  }

  String _filterPresetLabel(VideoFilterSettings settings) {
    for (final preset in _filterPresets) {
      if (_filterMatches(preset.settings, settings)) return preset.label;
    }
    return '自定义';
  }

  bool _bandsMatch(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if ((a[index] - b[index]).abs() > 0.01) return false;
    }
    return true;
  }

  String _equalizerPresetLabel(List<double> bands) {
    for (final preset in _equalizerPresets) {
      if (_bandsMatch(preset.bands, bands)) return preset.label;
    }
    return '自定义';
  }

  void _applyFilter(VideoFilterSettings next) {
    setState(() => _filter = next);
    unawaited(widget.session.setVideoFilter(next));
  }

  void _applyEqualizer(VideoEqualizerSettings next) {
    setState(() => _equalizer = next);
    unawaited(widget.session.setEqualizer(next));
  }

  Future<void> _mountSubtitle() async {
    final files = widget.files;
    if (files == null) {
      setState(() => _subtitleNotice = '当前无法选择字幕文件');
      return;
    }
    final picked = await pickAndStoreSubtitleFileWithEncoding(
      files,
      encoding: widget.prefs.subtitleOptions.encoding,
    );
    if (!mounted) return;
    if (picked == null) {
      setState(() => _subtitleNotice = '未选择可用的字幕文件（支持 SRT / ASS / VTT / TTML）');
      return;
    }
    setState(() => _subtitleNotice = null);
    await widget.session.mountSubtitle(
      path: picked.path,
      label: picked.label,
      language: picked.language,
      mimeType: picked.mimeType,
      timelineText: picked.text,
    );
  }

  void _applySubtitleOptions(VideoSubtitleStyleSettings next) {
    setState(() => _subtitleOptions = next);
    widget.prefs.setSubtitleOptions(next);
  }

  Widget _rangeSliderRow(
    ThemeTokens t, {
    required String label,
    required String keyId,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
    String Function(double)? format,
  }) {
    final normalized = ((value - min) / (max - min)).clamp(0.0, 1.0);
    return Padding(
      padding: EdgeInsets.only(top: t.metrics.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label ${format?.call(value) ?? value.toStringAsFixed(2)}',
            style: t.type.caption.copyWith(color: t.colors.label),
          ),
          PixelSlider(
            key: ValueKey(keyId),
            value: normalized,
            semanticLabel: label,
            onChanged: (raw) => onChanged(min + raw * (max - min)),
          ),
        ],
      ),
    );
  }

  Widget _sliderRow(
    ThemeTokens t, {
    required String label,
    required String keyId,
    required double value,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: EdgeInsets.only(top: t.metrics.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label ${value >= 0 ? '+' : ''}${(value * 100).round()}',
            style: t.type.caption.copyWith(color: t.colors.label),
          ),
          PixelSlider(
            key: ValueKey(keyId),
            value: (value + 1) / 2,
            semanticLabel: label,
            onChanged: (raw) => onChanged(raw * 2 - 1),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioTrackPanel(ThemeTokens t) {
    final tracks = widget.session.audioTracks;
    if (tracks.isEmpty) {
      return Text(
        '当前视频只有默认音轨。',
        style: t.type.caption.copyWith(color: t.colors.muted),
      );
    }
    return Wrap(
      spacing: t.metrics.sm,
      runSpacing: t.metrics.sm,
      children: [
        PixelChoiceChip(
          key: const ValueKey('video-more-audio-auto'),
          icon: t.icons.audioTrack,
          label: '自动',
          selected: !tracks.any((track) => track.selected),
          onTap: () => unawaited(widget.session.selectAudioTrack(null)),
        ),
        for (final track in tracks)
          PixelChoiceChip(
            key: ValueKey('video-more-audio-${track.id}'),
            icon: t.icons.audioTrack,
            label: _audioTrackLabel(track),
            selected: track.selected,
            onTap: () => unawaited(widget.session.selectAudioTrack(track.id)),
          ),
      ],
    );
  }

  Widget _buildSubtitlePanel(ThemeTokens t) {
    final tracks = widget.session.subtitleTracks;
    final anySelected = tracks.any((track) => track.selected);
    final options = _subtitleOptions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            PixelChoiceChip(
              key: const ValueKey('video-more-subtitle-off'),
              icon: t.icons.subtitles,
              label: '关闭',
              selected: !anySelected,
              onTap: () => unawaited(widget.session.selectSubtitleTrack(null)),
            ),
            for (final track in tracks)
              PixelChoiceChip(
                key: ValueKey('video-more-subtitle-${track.id}'),
                icon: t.icons.subtitles,
                label: track.external ? '${track.label}（外挂）' : track.label,
                selected: track.selected,
                onTap: () =>
                    unawaited(widget.session.selectSubtitleTrack(track.id)),
              ),
          ],
        ),
        if (tracks.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: t.metrics.xs),
            child: Text(
              '当前视频没有内置字幕，可挂载本地字幕文件。',
              style: t.type.caption.copyWith(color: t.colors.muted),
            ),
          ),
        SizedBox(height: t.metrics.sm),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            if (widget.files != null)
              PixelButton(
                key: const ValueKey('video-more-subtitle-mount'),
                label: '挂载字幕文件',
                compact: true,
                onTap: () => unawaited(_mountSubtitle()),
              ),
            PixelButton(
              key: const ValueKey('video-more-subtitle-online-search'),
              label: '在线搜索字幕',
              compact: true,
              onTap: () => unawaited(_openOnlineSubtitles()),
            ),
            PixelButton(
              key: const ValueKey('video-more-subtitle-fonts'),
              label: '字体库',
              compact: true,
              onTap: () => unawaited(
                showVideoSubtitleFontSheet(
                  context: context,
                  prefs: widget.prefs,
                  files: widget.files,
                ),
              ),
            ),
          ],
        ),
        if (_subtitleNotice != null) ...[
          SizedBox(height: t.metrics.xs),
          Text(
            _subtitleNotice!,
            style: t.type.caption.copyWith(color: t.colors.danger),
          ),
        ],
        SizedBox(height: t.metrics.md),
        Text(
          '外挂字幕编码（导入时探测，可手动覆盖）',
          style: t.type.caption.copyWith(color: t.colors.label),
        ),
        SizedBox(height: t.metrics.xs),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final encoding in VideoSubtitleEncoding.values)
              PixelChoiceChip(
                key: ValueKey('video-more-subtitle-encoding-${encoding.name}'),
                icon: t.icons.subtitles,
                label: encoding.label,
                selected: options.encoding == encoding,
                onTap: () =>
                    _applySubtitleOptions(options.copyWith(encoding: encoding)),
              ),
          ],
        ),
        SizedBox(height: t.metrics.md),
        Text(
          '字幕同步校准（外挂字幕）',
          style: t.type.caption.copyWith(color: t.colors.label),
        ),
        _rangeSliderRow(
          t,
          label: '延迟',
          keyId: 'video-more-subtitle-delay',
          value: options.delayMs.toDouble(),
          min: -5000,
          max: 5000,
          format: (value) {
            final ms = value.round();
            return '${ms >= 0 ? '+' : ''}$ms ms';
          },
          onChanged: (value) =>
              _applySubtitleOptions(options.copyWith(delayMs: value.round())),
        ),
        _rangeSliderRow(
          t,
          label: '速度',
          keyId: 'video-more-subtitle-speed',
          value: options.speed,
          min: 0.5,
          max: 1.5,
          format: (value) => '${value.toStringAsFixed(2)}x',
          onChanged: (value) =>
              _applySubtitleOptions(options.copyWith(speed: value)),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: PixelButton(
            key: const ValueKey('video-more-subtitle-calibration-reset'),
            label: '重置校准',
            compact: true,
            onTap: () =>
                _applySubtitleOptions(options.copyWith(delayMs: 0, speed: 1)),
          ),
        ),
        SizedBox(height: t.metrics.md),
        Text('字幕字号', style: t.type.caption.copyWith(color: t.colors.label)),
        SizedBox(height: t.metrics.xs),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final size in VideoSubtitleSize.values)
              PixelChoiceChip(
                key: ValueKey('video-more-subtitle-size-${size.name}'),
                icon: t.icons.subtitles,
                label: size.label,
                selected: _subtitleSize == size,
                onTap: () {
                  widget.prefs.setSubtitleSize(size);
                  setState(() => _subtitleSize = size);
                },
              ),
          ],
        ),
        SizedBox(height: t.metrics.sm),
        Text('字幕样式', style: t.type.caption.copyWith(color: t.colors.label)),
        SizedBox(height: t.metrics.xs),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final style in VideoSubtitleStyle.values)
              PixelChoiceChip(
                key: ValueKey('video-more-subtitle-style-${style.name}'),
                icon: t.icons.subtitles,
                label: style.label,
                selected: _subtitleStyle == style,
                onTap: () {
                  widget.prefs.setSubtitleStyle(style);
                  setState(() => _subtitleStyle = style);
                },
              ),
          ],
        ),
        SizedBox(height: t.metrics.sm),
        Text('字幕颜色', style: t.type.caption.copyWith(color: t.colors.label)),
        SizedBox(height: t.metrics.xs),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final color in VideoSubtitleColor.values)
              PixelChoiceChip(
                key: ValueKey('video-more-subtitle-color-${color.name}'),
                icon: t.icons.subtitles,
                label: color.label,
                selected: options.color == color,
                onTap: () =>
                    _applySubtitleOptions(options.copyWith(color: color)),
              ),
          ],
        ),
        SizedBox(height: t.metrics.sm),
        PixelCheckbox(
          key: const ValueKey('video-more-subtitle-bold'),
          checked: options.bold,
          label: '粗体字幕',
          onChanged: (value) =>
              _applySubtitleOptions(options.copyWith(bold: value)),
        ),
        _rangeSliderRow(
          t,
          label: '描边',
          keyId: 'video-more-subtitle-outline',
          value: options.outlineWidth,
          min: 0,
          max: 4,
          format: (value) => value.toStringAsFixed(1),
          onChanged: (value) =>
              _applySubtitleOptions(options.copyWith(outlineWidth: value)),
        ),
        _rangeSliderRow(
          t,
          label: '阴影',
          keyId: 'video-more-subtitle-shadow',
          value: options.shadowOpacity,
          min: 0,
          max: 1,
          format: (value) => '${(value * 100).round()}%',
          onChanged: (value) =>
              _applySubtitleOptions(options.copyWith(shadowOpacity: value)),
        ),
        _rangeSliderRow(
          t,
          label: '底部边距',
          keyId: 'video-more-subtitle-bottom-offset',
          value: options.bottomOffset,
          min: 0,
          max: 120,
          format: (value) => '${value.round()}',
          onChanged: (value) =>
              _applySubtitleOptions(options.copyWith(bottomOffset: value)),
        ),
        _rangeSliderRow(
          t,
          label: '缩放',
          keyId: 'video-more-subtitle-scale',
          value: options.scale,
          min: 0.75,
          max: 1.5,
          format: (value) => '${value.toStringAsFixed(2)}x',
          onChanged: (value) =>
              _applySubtitleOptions(options.copyWith(scale: value)),
        ),
        SizedBox(height: t.metrics.sm),
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(t.metrics.sm),
          decoration: BoxDecoration(
            color: t.player.surface,
            borderRadius: t.metrics.chipRadius,
          ),
          child: Center(
            child: VideoSubtitleOverlay(
              cues: const ['字幕预览效果'],
              size: _subtitleSize,
              style: _subtitleStyle,
              options: options,
              preview: true,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _saveEqualizerPreset() async {
    final name = await showPixelTextInputDialog(
      context: context,
      title: '保存均衡器预设',
      label: '预设名称',
      hint: '例如：我的摇滚',
    );
    if (!mounted || name == null || name.trim().isEmpty) return;
    widget.prefs.saveEqualizerPreset(name, _equalizer.bands);
    setState(() => _presetNotice = '已保存均衡器预设：${name.trim()}');
  }

  Widget _buildEqualizerPanel(ThemeTokens t) {
    if (!widget.session.supportsEqualizer) {
      return Text(
        '当前设备不支持均衡器。',
        style: t.type.caption.copyWith(color: t.colors.muted),
      );
    }
    final anyPreset =
        _equalizer.enabled &&
        _equalizerPresets.any(
          (preset) => _bandsMatch(preset.bands, _equalizer.bands),
        );
    final customMatch = _equalizer.enabled
        ? widget.prefs.customEqualizerPresets.where(
            (preset) => _bandsMatch(preset.bands, _equalizer.bands),
          )
        : const <VideoEqualizerPreset>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            PixelChoiceChip(
              key: const ValueKey('video-more-eq-off'),
              icon: t.icons.equalizer,
              label: '关闭',
              selected: !_equalizer.enabled,
              onTap: () => _applyEqualizer(_equalizer.copyWith(enabled: false)),
            ),
            for (final preset in _equalizerPresets)
              PixelChoiceChip(
                key: ValueKey('video-more-eq-preset-${preset.id}'),
                icon: t.icons.equalizer,
                label: preset.label,
                selected:
                    _equalizer.enabled &&
                    _bandsMatch(preset.bands, _equalizer.bands),
                onTap: () => _applyEqualizer(
                  _equalizer.copyWith(enabled: true, bands: preset.bands),
                ),
              ),
          ],
        ),
        if (_equalizer.enabled && !anyPreset)
          Padding(
            padding: EdgeInsets.only(top: t.metrics.xs),
            child: Text(
              '自定义',
              style: t.type.caption.copyWith(color: t.colors.label),
            ),
          ),
        SizedBox(height: t.metrics.xs),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            PixelButton(
              key: const ValueKey('video-more-eq-save-preset'),
              label: '保存预设',
              compact: true,
              onTap: () => unawaited(_saveEqualizerPreset()),
            ),
            if (_equalizer.enabled && customMatch.isNotEmpty)
              PixelButton(
                key: const ValueKey('video-more-eq-delete-preset'),
                label: '删除预设',
                compact: true,
                danger: true,
                onTap: () {
                  for (final preset in customMatch.toList()) {
                    widget.prefs.deleteEqualizerPreset(preset.id);
                  }
                  setState(() => _presetNotice = '已删除均衡器预设');
                },
              ),
          ],
        ),
        if (_presetNotice != null) ...[
          SizedBox(height: t.metrics.xs),
          Text(
            _presetNotice!,
            style: t.type.caption.copyWith(color: t.colors.label),
          ),
        ],
        for (var index = 0; index < VideoEqualizerSettings.bandCount; index++)
          _sliderRow(
            t,
            label: VideoEqualizerSettings.bandLabels[index],
            keyId: 'video-more-eq-band-$index',
            value: _equalizer.bands.length > index
                ? _equalizer.bands[index]
                : 0,
            onChanged: (value) {
              final bands = List<double>.of(_equalizer.bands);
              while (bands.length < VideoEqualizerSettings.bandCount) {
                bands.add(0);
              }
              bands[index] = value;
              _applyEqualizer(_equalizer.copyWith(enabled: true, bands: bands));
            },
          ),
      ],
    );
  }

  Future<void> _saveCurrentFilterPreset() async {
    final name = await showPixelTextInputDialog(
      context: context,
      title: '保存滤镜预设',
      label: '预设名称',
      hint: '例如：我的胶片',
    );
    if (!mounted || name == null || name.trim().isEmpty) return;
    widget.prefs.saveFilterPreset(name, _filter);
    setState(() => _presetNotice = '已保存滤镜预设：${name.trim()}');
  }

  Widget _buildFilterPanel(ThemeTokens t) {
    final customMatch = widget.prefs.customFilterPresets
        .where((preset) => _filterMatches(preset.settings, _filter))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final preset in _filterPresets)
              PixelChoiceChip(
                key: ValueKey('video-more-filter-${preset.id}'),
                icon: t.icons.filter,
                label: preset.label,
                selected: _filterMatches(preset.settings, _filter),
                onTap: () => _applyFilter(preset.settings),
              ),
          ],
        ),
        SizedBox(height: t.metrics.xs),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            PixelButton(
              key: const ValueKey('video-more-filter-save-preset'),
              label: '保存预设',
              compact: true,
              onTap: () => unawaited(_saveCurrentFilterPreset()),
            ),
            if (customMatch.isNotEmpty)
              PixelButton(
                key: const ValueKey('video-more-filter-delete-preset'),
                label: '删除预设',
                compact: true,
                danger: true,
                onTap: () {
                  for (final preset in customMatch) {
                    widget.prefs.deleteFilterPreset(preset.id);
                  }
                  setState(() => _presetNotice = '已删除滤镜预设');
                },
              ),
            PixelButton(
              key: const ValueKey('video-more-filter-reset'),
              label: '原画直出',
              compact: true,
              onTap: () => _applyFilter(VideoFilterSettings.neutral),
            ),
          ],
        ),
        if (_presetNotice != null) ...[
          SizedBox(height: t.metrics.xs),
          Text(
            _presetNotice!,
            style: t.type.caption.copyWith(color: t.colors.label),
          ),
        ],
        _sliderRow(
          t,
          label: '亮度',
          keyId: 'video-more-filter-brightness',
          value: _filter.brightness,
          onChanged: (value) =>
              _applyFilter(_filter.copyWith(brightness: value)),
        ),
        _sliderRow(
          t,
          label: '对比度',
          keyId: 'video-more-filter-contrast',
          value: _filter.contrast,
          onChanged: (value) => _applyFilter(_filter.copyWith(contrast: value)),
        ),
        _sliderRow(
          t,
          label: '饱和度',
          keyId: 'video-more-filter-saturation',
          value: _filter.saturation,
          onChanged: (value) =>
              _applyFilter(_filter.copyWith(saturation: value)),
        ),
        _sliderRow(
          t,
          label: '色相',
          keyId: 'video-more-filter-hue',
          value: _filter.hue,
          onChanged: (value) => _applyFilter(_filter.copyWith(hue: value)),
        ),
        _sliderRow(
          t,
          label: '伽马',
          keyId: 'video-more-filter-gamma',
          value: _filter.gamma,
          onChanged: (value) => _applyFilter(_filter.copyWith(gamma: value)),
        ),
        _sliderRow(
          t,
          label: '锐化',
          keyId: 'video-more-filter-sharpen',
          value: _filter.sharpen.clamp(0.0, 1.0),
          onChanged: (value) => _applyFilter(_filter.copyWith(sharpen: value)),
        ),
      ],
    );
  }

  Widget _buildDecoderPanel(ThemeTokens t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final preference in VideoDecoderPreference.values)
              PixelChoiceChip(
                key: ValueKey('video-more-decoder-${preference.name}'),
                icon: t.icons.decoder,
                label: preference.label,
                selected: _decoder == preference,
                onTap: () {
                  setState(() => _decoder = preference);
                  unawaited(widget.session.setDecoderPreference(preference));
                },
              ),
          ],
        ),
        SizedBox(height: t.metrics.sm),
        Text(
          '当前解码器：${widget.session.decoderName.isEmpty ? '未知' : widget.session.decoderName}',
          style: t.type.caption.copyWith(color: t.colors.muted),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildAbLoopPanel(ThemeTokens t) {
    final start = widget.session.abStart;
    final end = widget.session.abEnd;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'A 点：${start == null ? '未设置' : formatVideoClock(start)}',
          style: t.type.caption.copyWith(color: t.colors.label),
        ),
        SizedBox(height: t.metrics.xs),
        Text(
          'B 点：${end == null ? '未设置' : formatVideoClock(end)}',
          style: t.type.caption.copyWith(color: t.colors.label),
        ),
        SizedBox(height: t.metrics.sm),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            PixelChoiceChip(
              key: const ValueKey('video-more-ab-set-a'),
              icon: t.icons.abLoop,
              label: '设 A 点为当前',
              selected: false,
              onTap: () {
                widget.session.setAbStart();
                setState(() => _abNotice = null);
              },
            ),
            PixelChoiceChip(
              key: const ValueKey('video-more-ab-set-b'),
              icon: t.icons.abLoop,
              label: '设 B 点为当前',
              selected: false,
              onTap: () {
                if (widget.session.setAbEnd()) {
                  setState(() => _abNotice = null);
                } else {
                  setState(() => _abNotice = '先设置 A 点，且 B 点需晚于 A 点');
                }
              },
            ),
            if (widget.session.abLoopReady)
              PixelChoiceChip(
                key: const ValueKey('video-more-ab-toggle'),
                icon: t.icons.abLoop,
                label: widget.session.abLoopActive ? '循环中' : '已暂停',
                selected: widget.session.abLoopActive,
                onTap: () {
                  widget.session.toggleAbLoop();
                  setState(() {});
                },
              ),
            PixelChoiceChip(
              key: const ValueKey('video-more-ab-clear'),
              icon: t.icons.close,
              label: '清除标记',
              selected: false,
              onTap: () {
                widget.session.clearAbLoop();
                setState(() => _abNotice = null);
              },
            ),
          ],
        ),
        if (_abNotice != null) ...[
          SizedBox(height: t.metrics.xs),
          Text(
            _abNotice!,
            style: t.type.caption.copyWith(color: t.colors.danger),
          ),
        ],
      ],
    );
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
      _ToolPanel.audioTrack => (
        t.icons.audioTrack,
        '音轨',
        _buildAudioTrackPanel(t),
      ),
      _ToolPanel.subtitle => (t.icons.subtitles, '字幕', _buildSubtitlePanel(t)),
      _ToolPanel.filter => (t.icons.filter, '画面滤镜', _buildFilterPanel(t)),
      _ToolPanel.equalizer => (
        t.icons.equalizer,
        '均衡器',
        _buildEqualizerPanel(t),
      ),
      _ToolPanel.decoder => (t.icons.decoder, '解码器', _buildDecoderPanel(t)),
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
      _ToolPanel.playbackMode => (
        t.icons.playbackMode,
        '播放模式',
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final mode in VideoPlaybackMode.values)
              PixelChoiceChip(
                key: ValueKey('video-more-playback-mode-${mode.name}'),
                icon: t.icons.playbackMode,
                label: mode.label,
                selected: _playbackMode == mode,
                onTap: () {
                  setState(() => _playbackMode = mode);
                  unawaited(widget.session.setPlaybackMode(mode));
                },
              ),
          ],
        ),
      ),
      _ToolPanel.abLoop => (t.icons.abLoop, 'A-B 循环', _buildAbLoopPanel(t)),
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

String _signedPercent(double value) {
  final rounded = (value * 100).round();
  return rounded >= 0 ? '+$rounded' : '$rounded';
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
    (
      '音轨',
      session.audioTracks.where((track) => track.selected).isEmpty
          ? '默认'
          : session.audioTracks.firstWhere((track) => track.selected).label,
    ),
    (
      '字幕',
      session.subtitleTracks.where((track) => track.selected).isEmpty
          ? '关闭'
          : session.subtitleTracks.firstWhere((track) => track.selected).label,
    ),
    (
      '解码器',
      [
        prefs.decoderPreference.label,
        if (session.decoderName.isNotEmpty) session.decoderName,
      ].join(' · '),
    ),
    if (!prefs.videoFilter.isDefault)
      (
        '画面滤镜',
        '亮度 ${_signedPercent(prefs.videoFilter.brightness)} · '
            '对比度 ${_signedPercent(prefs.videoFilter.contrast)} · '
            '饱和度 ${_signedPercent(prefs.videoFilter.saturation)}',
      ),
    if (prefs.equalizer.enabled) ('均衡器', '已开启'),
    ('播放速度', videoSpeedLabel(prefs.speed)),
    ('字幕样式', '${prefs.subtitleSize.label} · ${prefs.subtitleStyle.label}'),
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
