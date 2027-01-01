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
import 'video_extra_panels.dart';
import 'video_hud_editor.dart';
import 'video_player_widgets.dart';
import 'video_tool_popovers.dart';

typedef _ToolCardEntry = ({VideoHudControl control, _ToolCardData card});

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
  return showPixelSheet<void>(
    context: context,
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
  VideoHudControl? _detailControl;
  VideoHudControl? _popoverControl;
  bool _popoverVisible = false;
  Rect? _popoverAnchor;
  final OverlayPortalController _popoverPortal = OverlayPortalController();
  final Object _popoverGroup = Object();
  final Map<VideoHudControl, GlobalKey> _cardAnchors =
      <VideoHudControl, GlobalKey>{};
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
  late VideoPlaybackMode _playbackMode;
  late bool _backgroundPlayback;
  bool _pipSupported = false;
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
    _playbackMode = widget.prefs.playbackMode;
    _backgroundPlayback = widget.prefs.backgroundPlayback;
    final initial = widget.initialControl;
    if (initial != null &&
        (isVideoLightTool(initial) || _isHeavyDetail(initial))) {
      _detailControl = initial;
    }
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
      _subtitleSize = widget.prefs.subtitleSize;
      _subtitleStyle = widget.prefs.subtitleStyle;
    });
  }

  bool _isHeavyDetail(VideoHudControl? control) => switch (control) {
    VideoHudControl.filter ||
    VideoHudControl.equalizer ||
    VideoHudControl.subtitleStyle => true,
    _ => false,
  };

  ThemeIcon _controlIcon(ThemeTokens t, VideoHudControl control) =>
      switch (control) {
        VideoHudControl.speed => t.icons.speed,
        VideoHudControl.quality => t.icons.hd,
        VideoHudControl.audioTrack => t.icons.audioTrack,
        VideoHudControl.subtitles => t.icons.subtitles,
        VideoHudControl.fit => t.icons.aspectRatio,
        VideoHudControl.filter => t.icons.filter,
        VideoHudControl.equalizer => t.icons.equalizer,
        VideoHudControl.decoder => t.icons.decoder,
        VideoHudControl.clear => t.icons.fullscreen,
        VideoHudControl.sleep => t.icons.schedule,
        VideoHudControl.playbackMode => t.icons.playbackMode,
        VideoHudControl.abLoop => t.icons.abLoop,
        VideoHudControl.brightness => t.icons.brightness,
        VideoHudControl.volume => t.icons.volumeUp,
        VideoHudControl.subtitleStyle => t.icons.subtitleStyle,
        _ => t.icons.tune,
      };

  GlobalKey _cardAnchorFor(VideoHudControl control) =>
      _cardAnchors.putIfAbsent(control, GlobalKey.new);

  void _closePopover() {
    if (_popoverControl == null && !_popoverPortal.isShowing) return;
    if (!_popoverVisible) return;
    if (mounted) setState(() => _popoverVisible = false);
  }

  Rect? _anchorRectFor(VideoHudControl control) {
    final anchorKey = _cardAnchors.putIfAbsent(control, GlobalKey.new);
    final render = anchorKey.currentContext?.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    return render.localToGlobal(Offset.zero) & render.size;
  }

  void _openPopover(VideoHudControl control) {
    if (_popoverControl == control && _popoverVisible) {
      _closePopover();
      return;
    }
    final anchor = _anchorRectFor(control);
    if (anchor == null) return;
    setState(() {
      _popoverControl = control;
      _popoverVisible = true;
      _popoverAnchor = anchor;
    });
    if (!_popoverPortal.isShowing) _popoverPortal.show();
  }

  void _onPopoverExited() {
    if (!mounted || _popoverVisible) return;
    if (_popoverControl != null) setState(() => _popoverControl = null);
    if (_popoverPortal.isShowing) _popoverPortal.hide();
  }

  void _openDetail(VideoHudControl control) {
    _closePopover();
    setState(() {
      _detailControl = control;
      _presetNotice = null;
    });
  }

  void _closeDetail() {
    if (_detailControl == null) return;
    setState(() => _detailControl = null);
  }

  void _handleLightAction(VideoLightToolAction action) {
    switch (action.kind) {
      case VideoLightToolActionKind.clearLevel:
        final level = action.clearLevel;
        _closePopover();
        Navigator.of(context).pop();
        if (level != null) widget.onClearLevelSelected?.call(level);
      case VideoLightToolActionKind.sleepTimer:
        _closePopover();
        setState(() {
          _sleepMinutes = action.sleepMinutes;
          _stopEpisode = false;
        });
        widget.onStopAfterEpisodeChanged?.call(false);
        widget.onSleepTimerChanged(action.sleepMinutes);
        Navigator.of(context).pop();
      case VideoLightToolActionKind.stopAfterEpisode:
        _closePopover();
        setState(() {
          _sleepMinutes = 0;
          _stopEpisode = true;
        });
        widget.onSleepTimerChanged(0);
        widget.onStopAfterEpisodeChanged?.call(true);
        Navigator.of(context).pop();
      case VideoLightToolActionKind.openSubtitleStyle:
        _closePopover();
        setState(() {
          _detailControl = VideoHudControl.subtitleStyle;
          _presetNotice = null;
        });
    }
  }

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

  String _sleepSubtitle() {
    if (_stopEpisode) return '播完本集';
    final remaining = widget.sleepRemaining;
    if (remaining != null) return '剩 ${formatVideoClock(remaining)}';
    if (_sleepMinutes > 0) return '$_sleepMinutes 分钟';
    return '未开启';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final cards = _buildCards(tokens);
    final media = MediaQuery.of(context);
    final screenHeight = media.size.height;
    final compact =
        screenHeight < tokens.player.moreSheetCompactHeight ||
        media.orientation == Orientation.landscape;
    final collapsedFactor = compact
        ? tokens.player.moreSheetCompactCollapsedFactor
        : tokens.player.moreSheetCollapsedFactor;
    final expandedFactor = compact
        ? tokens.player.moreSheetCompactExpandedFactor
        : tokens.player.moreSheetExpandedFactor;
    final detail = _detailControl;
    // 分类网格与二级详情共用同一高度上限（竖屏上限 50%，横屏 / 矮屏 85%）。
    final maxHeight =
        screenHeight * (detail != null ? expandedFactor : collapsedFactor);
    return PopScope(
      canPop: detail == null && !_popoverVisible,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_popoverVisible) {
          _closePopover();
        } else if (_detailControl != null) {
          _closeDetail();
        }
      },
      child: OverlayPortal(
        controller: _popoverPortal,
        overlayChildBuilder: _buildPopoverLayer,
        child: SafeArea(
          top: false,
          child: AnimatedSize(
            duration: tokens.motion.base,
            curve: tokens.motion.standard,
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              key: const ValueKey('video-more-sheet'),
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: detail != null
                  ? _buildDetailView(tokens, detail)
                  : _buildGridView(tokens, cards),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHandle(ThemeTokens t) {
    return Center(
      child: Container(
        width: t.metrics.xl,
        height: t.metrics.border * 2,
        decoration: BoxDecoration(
          color: t.colors.frame,
          borderRadius: t.metrics.chipRadius,
        ),
      ),
    );
  }

  Widget _buildGridView(ThemeTokens t, List<_ToolCardEntry> entries) {
    final grouped = <VideoMoreTab, List<_ToolCardEntry>>{
      for (final tab in VideoMoreTab.values) tab: <_ToolCardEntry>[],
    };
    for (final entry in entries) {
      grouped[videoMoreTabForControl(entry.control)]!.add(entry);
    }
    final availableTabs = [
      for (final tab in VideoMoreTab.values)
        if (grouped[tab]!.isNotEmpty) tab,
    ];
    final stored = widget.prefs.moreToolsTab;
    final selected = availableTabs.contains(stored)
        ? stored
        : availableTabs.isEmpty
        ? VideoMoreTab.play
        : availableTabs.first;
    final tabEntries = grouped[selected]!;
    var maxRows = 0;
    for (final tab in availableTabs) {
      final rows = (grouped[tab]!.length + 2) ~/ 3;
      if (rows > maxRows) maxRows = rows;
    }
    final maxGridHeight = maxRows <= 0
        ? null
        : maxRows * t.metrics.actionButtonHeight +
              (maxRows - 1) * t.metrics.sm +
              t.metrics.lg;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            t.metrics.lg,
            t.metrics.sm,
            t.metrics.lg,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHandle(t),
              SizedBox(height: t.metrics.xs),
              Row(
                children: [
                  PixelIcon(
                    t.icons.tune,
                    size: t.metrics.icon,
                    color: t.colors.icon,
                  ),
                  SizedBox(width: t.metrics.sm),
                  Text('播放工具', style: t.type.label),
                  SizedBox(width: t.metrics.sm),
                  Expanded(
                    child: Text(
                      '${entries.length} 项',
                      style: t.type.caption.copyWith(color: t.colors.muted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (availableTabs.isNotEmpty)
          PixelTopTabs(
            labels: [for (final tab in availableTabs) tab.label],
            selected: availableTabs.indexOf(selected),
            onChanged: (index) {
              if (index < 0 || index >= availableTabs.length) return;
              _closePopover();
              widget.prefs.setMoreToolsTab(availableTabs[index]);
            },
          )
        else
          Padding(
            padding: EdgeInsets.fromLTRB(
              t.metrics.lg,
              t.metrics.md,
              t.metrics.lg,
              0,
            ),
            child: Text(
              '当前没有可用工具',
              style: t.type.caption.copyWith(color: t.colors.muted),
            ),
          ),
        SizedBox(height: t.metrics.xs),
        Flexible(
          child: SizedBox(
            width: double.infinity,
            height: maxGridHeight,
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollStartNotification &&
                    _popoverVisible) {
                  _closePopover();
                }
                return false;
              },
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  t.metrics.lg,
                  0,
                  t.metrics.lg,
                  t.metrics.lg,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final spacing = t.metrics.sm;
                    final width = (constraints.maxWidth - spacing * 2) / 3;
                    return Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: [
                        for (final entry in tabEntries)
                          TapRegion(
                            groupId: _popoverGroup,
                            child: SizedBox(
                              width: width,
                              height: t.metrics.actionButtonHeight,
                              child: _ToolCard(data: entry.card),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailView(ThemeTokens t, VideoHudControl control) {
    final light = isVideoLightTool(control);
    final Widget content = light
        ? Container(
            width: double.infinity,
            padding: EdgeInsets.all(t.metrics.md),
            decoration: BoxDecoration(
              color: t.colors.sunk,
              borderRadius: t.metrics.panelRadius,
              border: Border.all(
                color: t.colors.frame,
                width: t.metrics.border / 2,
              ),
            ),
            child: VideoLightToolBody(
              control: control,
              session: widget.session,
              prefs: widget.prefs,
              system: widget.system,
              icon: _controlIcon(t, control),
              showHeader: false,
              qualityOptions: widget.qualityOptions,
              onQualitySelected: widget.onQualitySelected,
              onQualityLabelChanged: (label) {
                if (mounted) setState(() => _selectedQualityLabel = label);
              },
              clearLevel: widget.clearLevel,
              sleepMinutes: _sleepMinutes,
              stopAfterEpisode: _stopEpisode,
              brightness: _brightness,
              volume: _volume,
              onBrightnessChanged: (value) {
                if (mounted) setState(() => _brightness = value);
              },
              onVolumeChanged: (value) {
                if (mounted) setState(() => _volume = value);
              },
              files: widget.files,
              onAction: _handleLightAction,
            ),
          )
        : _buildDetailContent(t, control);
    return Column(
      key: const ValueKey('video-more-detail'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            t.metrics.lg,
            t.metrics.sm,
            t.metrics.lg,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHandle(t),
              SizedBox(height: t.metrics.xs),
              Row(
                children: [
                  Semantics(
                    button: true,
                    label: '返回',
                    child: PixelPressable(
                      key: const ValueKey('video-more-detail-back'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _closeDetail,
                      child: Padding(
                        padding: EdgeInsets.all(t.metrics.xs),
                        child: PixelIcon(
                          t.icons.arrowBack,
                          size: t.metrics.icon,
                          color: t.colors.icon,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: t.metrics.xs),
                  PixelIcon(
                    _controlIcon(t, control),
                    size: t.metrics.icon,
                    color: t.colors.icon,
                  ),
                  SizedBox(width: t.metrics.sm),
                  Expanded(child: Text(control.label, style: t.type.label)),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: t.metrics.sm),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              t.metrics.lg,
              0,
              t.metrics.lg,
              t.metrics.lg,
            ),
            child: content,
          ),
        ),
      ],
    );
  }

  Widget _buildPopoverLayer(BuildContext overlayContext) {
    final control = _popoverControl;
    final anchor = _popoverAnchor;
    if (control == null || anchor == null) return const SizedBox.shrink();
    final t = overlayContext.tokens;
    final open = _popoverVisible;
    return MotionSurfaceTransition(
      key: ValueKey('video-tool-popover-${control.name}'),
      open: open,
      enterTrigger: MotionTriggerKind.surfaceOpen,
      exitTrigger: MotionTriggerKind.surfaceClose,
      match: const <String, String>{'surface': 'popover'},
      onExited: _onPopoverExited,
      child: VideoToolPopoverHost(
        anchor: anchor,
        groupId: _popoverGroup,
        onDismiss: _closePopover,
        child: PixelPanel(
          key: const ValueKey('video-more-detail'),
          padding: EdgeInsets.all(t.metrics.md),
          child: SingleChildScrollView(
            child: VideoLightToolBody(
              control: control,
              session: widget.session,
              prefs: widget.prefs,
              system: widget.system,
              icon: _controlIcon(t, control),
              qualityOptions: widget.qualityOptions,
              onQualitySelected: widget.onQualitySelected,
              onQualityLabelChanged: (label) {
                if (mounted) setState(() => _selectedQualityLabel = label);
              },
              clearLevel: widget.clearLevel,
              sleepMinutes: _sleepMinutes,
              stopAfterEpisode: _stopEpisode,
              brightness: _brightness,
              volume: _volume,
              onBrightnessChanged: (value) {
                if (mounted) setState(() => _brightness = value);
              },
              onVolumeChanged: (value) {
                if (mounted) setState(() => _volume = value);
              },
              files: widget.files,
              onAction: _handleLightAction,
            ),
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

  List<_ToolCardEntry> _buildCards(ThemeTokens tokens) {
    final supportsTracks = widget.session.supportsTracks;
    final supportsEqualizer = widget.session.supportsEqualizer;
    final audioTracks = widget.session.audioTracks;
    final subtitleTracks = widget.session.subtitleTracks;
    final selectedAudio = audioTracks.where((track) => track.selected);
    final selectedSubtitle = subtitleTracks.where((track) => track.selected);
    final showPip = _pipSupported && widget.onEnterPictureInPicture != null;
    final cards = <_ToolCardEntry>[];
    for (final control in widget.prefs.hud.menu) {
      final card = switch (control) {
        VideoHudControl.speed => _ToolCardData(
          keyId: 'video-more-speed',
          icon: tokens.icons.speed,
          label: '倍速',
          subtitle: videoSpeedLabel(widget.prefs.speed),
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
        ),
        VideoHudControl.quality => _ToolCardData(
          keyId: 'video-more-quality',
          icon: tokens.icons.hd,
          label: '清晰度',
          subtitle: _selectedQualityLabel.isEmpty
              ? '原画'
              : _selectedQualityLabel,
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
        ),
        VideoHudControl.audioTrack when supportsTracks => _ToolCardData(
          keyId: 'video-more-audio-track',
          icon: tokens.icons.audioTrack,
          label: '音轨',
          subtitle: selectedAudio.isEmpty
              ? (audioTracks.isEmpty ? '默认音轨' : '自动')
              : _audioTrackLabel(selectedAudio.first),
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
        ),
        VideoHudControl.subtitles when supportsTracks => _ToolCardData(
          keyId: 'video-more-subtitles',
          icon: tokens.icons.subtitles,
          label: '字幕',
          subtitle: selectedSubtitle.isEmpty
              ? '关闭'
              : selectedSubtitle.first.label,
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
        ),
        VideoHudControl.fit => _ToolCardData(
          keyId: 'video-more-fit',
          icon: tokens.icons.aspectRatio,
          label: '画面比例',
          subtitle: widget.prefs.fit.label,
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
        ),
        VideoHudControl.filter when supportsTracks => _ToolCardData(
          keyId: 'video-more-filter',
          icon: tokens.icons.filter,
          label: '画面滤镜',
          subtitle: _filterPresetLabel(_filter),
          active: _detailControl == VideoHudControl.filter,
          onTap: () => _openDetail(VideoHudControl.filter),
        ),
        VideoHudControl.equalizer when supportsTracks || supportsEqualizer =>
          _ToolCardData(
            keyId: 'video-more-equalizer',
            icon: tokens.icons.equalizer,
            label: '均衡器',
            subtitle: _equalizer.enabled
                ? _equalizerPresetLabel(_equalizer.bands)
                : '关闭',
            active: _detailControl == VideoHudControl.equalizer,
            onTap: () => _openDetail(VideoHudControl.equalizer),
          ),
        VideoHudControl.decoder when supportsTracks => _ToolCardData(
          keyId: 'video-more-decoder',
          icon: tokens.icons.decoder,
          label: '解码器',
          subtitle: widget.prefs.decoderPreference.label,
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
        ),
        VideoHudControl.clear
            when widget.clearLevel != null &&
                widget.onClearLevelSelected != null =>
          _ToolCardData(
            keyId: 'video-more-clear',
            icon: tokens.icons.fullscreen,
            label: '清屏播放',
            subtitle: widget.clearLevel!.label,
            active: _popoverControl == control,
            anchorKey: _cardAnchorFor(control),
            onTap: () => _openPopover(control),
          ),
        VideoHudControl.sleep => _ToolCardData(
          keyId: 'video-more-sleep',
          icon: tokens.icons.schedule,
          label: '定时关闭',
          subtitle: _sleepSubtitle(),
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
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
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
        ),
        VideoHudControl.volume => _ToolCardData(
          keyId: 'video-more-volume',
          icon: tokens.icons.volumeUp,
          label: '音量',
          subtitle: '系统媒体',
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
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
          active: _popoverControl == control,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
        ),
        VideoHudControl.abLoop => _ToolCardData(
          keyId: 'video-more-ab-loop',
          icon: tokens.icons.abLoop,
          label: 'A-B 循环',
          subtitle: _abSubtitle(),
          active: _popoverControl == control || widget.session.abLoopActive,
          anchorKey: _cardAnchorFor(control),
          onTap: () => _openPopover(control),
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
          active: _detailControl == VideoHudControl.subtitleStyle,
          onTap: () => _openDetail(VideoHudControl.subtitleStyle),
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
      if (card != null) {
        if (isVideoLightTool(control)) {
          cards.add((control: control, card: card));
        } else {
          final action = card.onTap;
          cards.add((
            control: control,
            card: _ToolCardData(
              keyId: card.keyId,
              icon: card.icon,
              label: card.label,
              subtitle: card.subtitle,
              active: card.active,
              onTap: () {
                _closePopover();
                action();
              },
            ),
          ));
        }
      }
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

  Widget _buildSubtitleStylePanel(ThemeTokens t) {
    final options = _subtitleOptions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: t.metrics.md,
          runSpacing: t.metrics.sm,
          children: [
            PixelCheckbox(
              key: const ValueKey('video-more-subtitle-bold'),
              checked: options.bold,
              label: '粗体字幕',
              expandLabel: false,
              onChanged: (value) =>
                  _applySubtitleOptions(options.copyWith(bold: value)),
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

  Widget _buildDetailContent(ThemeTokens t, VideoHudControl control) {
    return switch (control) {
      VideoHudControl.filter => _buildFilterPanel(t),
      VideoHudControl.equalizer => _buildEqualizerPanel(t),
      VideoHudControl.subtitleStyle => _buildSubtitleStylePanel(t),
      _ => const SizedBox.shrink(),
    };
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
    this.anchorKey,
  });

  final String keyId;
  final ThemeIcon icon;
  final String label;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;
  final GlobalKey? anchorKey;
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
    final card = Semantics(
      button: true,
      selected: active,
      label: data.label,
      child: PixelPressable(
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
    final anchor = data.anchorKey;
    return anchor == null ? card : KeyedSubtree(key: anchor, child: card);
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
  await showPixelSheet<void>(
    context: context,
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
    return PixelPressable(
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
            PixelPressable(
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
            PixelPressable(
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
  await showPixelSheet<void>(
    context: context,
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
