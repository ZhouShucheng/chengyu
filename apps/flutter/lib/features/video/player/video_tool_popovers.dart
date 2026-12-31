import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/vault/vault.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';
import '../session/video_subtitles.dart';
import 'video_extra_panels.dart';
import 'video_player_widgets.dart';

const List<double> videoToolSpeeds = [0.5, 0.75, 1, 1.25, 1.5, 2, 3];
const List<int> videoToolSleepOptions = [0, 15, 30, 60];

/// 轻量工具（chip 行 / 单滑杆）走锚定气泡，其余重面板在弹窗内下钻。
bool isVideoLightTool(VideoHudControl control) => switch (control) {
  VideoHudControl.speed ||
  VideoHudControl.quality ||
  VideoHudControl.audioTrack ||
  VideoHudControl.subtitles ||
  VideoHudControl.fit ||
  VideoHudControl.clear ||
  VideoHudControl.sleep ||
  VideoHudControl.playbackMode ||
  VideoHudControl.decoder ||
  VideoHudControl.abLoop ||
  VideoHudControl.brightness ||
  VideoHudControl.volume => true,
  _ => false,
};

enum VideoLightToolActionKind {
  clearLevel,
  sleepTimer,
  stopAfterEpisode,
  openSubtitleStyle,
}

/// 轻量工具里需要联动外层「更多」弹窗的动作。
class VideoLightToolAction {
  const VideoLightToolAction.clearLevel(VideoClearLevel level)
    : kind = VideoLightToolActionKind.clearLevel,
      clearLevel = level,
      sleepMinutes = 0;

  const VideoLightToolAction.sleepTimer(int minutes)
    : kind = VideoLightToolActionKind.sleepTimer,
      clearLevel = null,
      sleepMinutes = minutes;

  const VideoLightToolAction.stopAfterEpisode()
    : kind = VideoLightToolActionKind.stopAfterEpisode,
      clearLevel = null,
      sleepMinutes = 0;

  const VideoLightToolAction.openSubtitleStyle()
    : kind = VideoLightToolActionKind.openSubtitleStyle,
      clearLevel = null,
      sleepMinutes = 0;

  final VideoLightToolActionKind kind;
  final VideoClearLevel? clearLevel;
  final int sleepMinutes;
}

/// 把轻量工具气泡挂到 Overlay 上并按卡片位置定位：上方优先，空间不够翻到下方，
/// 横向夹在安全区内；点击气泡与工具栏卡片以外的区域关闭。
class VideoToolPopoverHost extends StatelessWidget {
  const VideoToolPopoverHost({
    super.key,
    required this.anchorKey,
    required this.groupId,
    required this.onDismiss,
    required this.child,
    this.animationKey,
  });

  final GlobalKey anchorKey;
  final Object groupId;
  final VoidCallback onDismiss;
  final Widget child;
  final Key? animationKey;

  @override
  Widget build(BuildContext context) {
    final render = anchorKey.currentContext?.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return const SizedBox.shrink();
    }
    final anchor = render.localToGlobal(Offset.zero) & render.size;
    final t = context.tokens;
    final safe = MediaQuery.paddingOf(context);
    final margin = t.metrics.lg;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final animated = TweenAnimationBuilder<double>(
      key: animationKey,
      tween: Tween<double>(begin: 0, end: 1),
      duration: t.motion.fast,
      curve: t.motion.standard,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: 0.94 + value * 0.06,
          alignment: Alignment.center,
          child: child,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: TapRegion(
          groupId: groupId,
          onTapOutside: (_) => onDismiss(),
          child: child,
        ),
      ),
    );
    return CustomSingleChildLayout(
      delegate: _VideoPopoverLayout(
        anchor: anchor,
        maxWidth: t.metrics.popoverWidth,
        maxHeight: t.metrics.popoverMaxHeight,
        gap: t.metrics.sm,
        left: margin > safe.left ? margin : safe.left,
        right: margin > safe.right ? margin : safe.right,
        top: margin > safe.top ? margin : safe.top,
        bottom: margin > safe.bottom ? margin : safe.bottom,
        keyboard: keyboard,
      ),
      child: animated,
    );
  }
}

class _VideoPopoverLayout extends SingleChildLayoutDelegate {
  const _VideoPopoverLayout({
    required this.anchor,
    required this.maxWidth,
    required this.maxHeight,
    required this.gap,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    required this.keyboard,
  });

  final Rect anchor;
  final double maxWidth;
  final double maxHeight;
  final double gap;
  final double left;
  final double right;
  final double top;
  final double bottom;
  final double keyboard;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final widthLimit = (constraints.maxWidth - left - right).clamp(
      0.0,
      maxWidth,
    );
    final topLimit = top;
    final bottomLimit = constraints.maxHeight - bottom - keyboard;
    final anchorTop = anchor.top.clamp(topLimit, bottomLimit);
    final anchorBottom = anchor.bottom.clamp(topLimit, bottomLimit);
    final below = bottomLimit - anchorBottom - gap;
    final above = anchorTop - topLimit - gap;
    final available = below > above ? below : above;
    return BoxConstraints(
      maxWidth: widthLimit,
      maxHeight: available.clamp(0.0, maxHeight),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final bottomLimit = size.height - bottom - keyboard;
    final anchorTop = anchor.top.clamp(top, bottomLimit);
    final anchorBottom = anchor.bottom.clamp(top, bottomLimit);

    final belowTop = anchorBottom + gap;
    final aboveTop = anchorTop - gap - childSize.height;
    final fitsBelow = belowTop + childSize.height <= bottomLimit;
    final fitsAbove = aboveTop >= top;
    // 工具面板位于底部弹窗内：优先浮在卡片上方（覆盖视频区），让网格继续可见。
    final preferredTop = fitsAbove
        ? aboveTop
        : fitsBelow
        ? belowTop
        : bottomLimit - childSize.height;
    final minTop = top.ceilToDouble();
    final maxTop = bottomLimit.floorToDouble();
    final dy = preferredTop.roundToDouble().clamp(minTop, maxTop);

    final maxLeft = (size.width - right - childSize.width).clamp(
      left,
      size.width,
    );
    final preferredLeft = anchor.right - childSize.width;
    final leftLimit = left.ceilToDouble();
    final rightLimit = maxLeft.floorToDouble();
    final dx = preferredLeft.roundToDouble().clamp(leftLimit, rightLimit);
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _VideoPopoverLayout old) =>
      old.anchor != anchor ||
      old.maxWidth != maxWidth ||
      old.maxHeight != maxHeight ||
      old.gap != gap ||
      old.left != left ||
      old.right != right ||
      old.top != top ||
      old.bottom != bottom ||
      old.keyboard != keyboard;
}

/// 轻量工具的共享内容：既用于卡片旁的气泡，也用于快捷槽直达的弹窗内面板。
class VideoLightToolBody extends StatefulWidget {
  const VideoLightToolBody({
    super.key,
    required this.control,
    required this.session,
    required this.prefs,
    required this.system,
    required this.icon,
    this.showHeader = true,
    required this.qualityOptions,
    this.onQualitySelected,
    this.onQualityLabelChanged,
    this.clearLevel,
    required this.sleepMinutes,
    required this.stopAfterEpisode,
    required this.brightness,
    required this.volume,
    this.onBrightnessChanged,
    this.onVolumeChanged,
    this.files,
    required this.onAction,
  });

  final VideoHudControl control;
  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final PlayerSystem system;
  final ThemeIcon icon;
  final bool showHeader;
  final List<VideoQualityOption> qualityOptions;
  final ValueChanged<VideoQualityOption>? onQualitySelected;
  final ValueChanged<String>? onQualityLabelChanged;
  final VideoClearLevel? clearLevel;
  final int sleepMinutes;
  final bool stopAfterEpisode;
  final double brightness;
  final double volume;
  final ValueChanged<double>? onBrightnessChanged;
  final ValueChanged<double>? onVolumeChanged;
  final AppFiles? files;
  final ValueChanged<VideoLightToolAction> onAction;

  @override
  State<VideoLightToolBody> createState() => _VideoLightToolBodyState();
}

class _VideoLightToolBodyState extends State<VideoLightToolBody> {
  late String _qualityLabel;
  late double _brightness;
  late double _volume;
  String? _abNotice;
  String? _subtitleNotice;

  @override
  void initState() {
    super.initState();
    _qualityLabel = _initialQualityLabel(widget.qualityOptions);
    _brightness = widget.brightness;
    _volume = widget.volume;
  }

  String _initialQualityLabel(List<VideoQualityOption> options) {
    for (final option in options) {
      if (option.selected) return option.label;
    }
    return options.isEmpty ? '' : options.first.label;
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

  List<({String label, VideoQualityOption? option})> _qualityEntries() {
    final byLabel = <String, VideoQualityOption>{};
    final byShortSide = <int, VideoQualityOption>{};
    for (final option in widget.qualityOptions) {
      byLabel[option.label] = option;
      final shortSide = option.shortSide;
      if (shortSide != null) byShortSide[shortSide] = option;
    }
    final entries = <({String label, VideoQualityOption? option})>[];
    final usedLabels = <String>{};
    for (final shortSide in standardVideoQualityShortSides) {
      final label = '${shortSide}P';
      final option = byLabel[label] ?? byShortSide[shortSide];
      if (option != null) usedLabels.add(option.label);
      entries.add((label: label, option: option));
    }
    for (final option in widget.qualityOptions) {
      if (usedLabels.contains(option.label)) continue;
      entries.add((label: option.label, option: option));
    }
    if (entries.isEmpty) entries.add((label: '原画', option: null));
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.session, widget.prefs]),
      builder: (context, _) {
        final content = _buildContent(t);
        if (!widget.showHeader) return content;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PixelIcon(
                  widget.icon,
                  size: t.metrics.icon,
                  color: t.colors.icon,
                ),
                SizedBox(width: t.metrics.sm),
                Expanded(
                  child: Text(widget.control.label, style: t.type.label),
                ),
              ],
            ),
            SizedBox(height: t.metrics.sm),
            content,
          ],
        );
      },
    );
  }

  Widget _buildContent(ThemeTokens t) {
    switch (widget.control) {
      case VideoHudControl.speed:
        return Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final speed in videoToolSpeeds)
              PixelChoiceChip(
                key: ValueKey('video-more-speed-${videoSpeedLabel(speed)}'),
                icon: t.icons.speed,
                label: videoSpeedLabel(speed),
                selected: (widget.prefs.speed - speed).abs() < 0.001,
                onTap: () => unawaited(widget.session.setSpeed(speed)),
              ),
          ],
        );
      case VideoHudControl.quality:
        return Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final entry in _qualityEntries())
              Builder(
                builder: (context) {
                  final option = entry.option;
                  final enabled =
                      option != null &&
                      (option.selected || widget.onQualitySelected != null);
                  final selected =
                      _qualityLabel == entry.label ||
                      (option != null && option.label == _qualityLabel);
                  final chip = PixelChoiceChip(
                    key: ValueKey('video-more-quality-${entry.label}'),
                    icon: t.icons.hd,
                    label: entry.label,
                    selected: selected,
                    onTap: enabled
                        ? () {
                            setState(() => _qualityLabel = entry.label);
                            widget.onQualityLabelChanged?.call(entry.label);
                            widget.onQualitySelected?.call(option);
                          }
                        : null,
                  );
                  return enabled
                      ? chip
                      : Opacity(
                          opacity: t.metrics.disabledOpacity,
                          child: chip,
                        );
                },
              ),
          ],
        );
      case VideoHudControl.audioTrack:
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
                onTap: () =>
                    unawaited(widget.session.selectAudioTrack(track.id)),
              ),
          ],
        );
      case VideoHudControl.subtitles:
        final tracks = widget.session.subtitleTracks;
        final anySelected = tracks.any((track) => track.selected);
        final options = widget.prefs.subtitleOptions;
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
                  onTap: () =>
                      unawaited(widget.session.selectSubtitleTrack(null)),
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
                    key: ValueKey(
                      'video-more-subtitle-encoding-${encoding.name}',
                    ),
                    icon: t.icons.subtitles,
                    label: encoding.label,
                    selected: options.encoding == encoding,
                    onTap: () => widget.prefs.setSubtitleOptions(
                      options.copyWith(encoding: encoding),
                    ),
                  ),
              ],
            ),
            SizedBox(height: t.metrics.sm),
            PixelButton(
              key: const ValueKey('video-more-subtitle-open-style'),
              label: '字幕样式与校准',
              compact: true,
              onTap: () => widget.onAction(
                const VideoLightToolAction.openSubtitleStyle(),
              ),
            ),
          ],
        );
      case VideoHudControl.fit:
        return Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final fit in VideoFitMode.values)
              PixelChoiceChip(
                key: ValueKey('video-more-fit-${fit.name}'),
                icon: t.icons.aspectRatio,
                label: fit.label,
                selected: widget.prefs.fit == fit,
                onTap: () => widget.session.setFit(fit),
              ),
          ],
        );
      case VideoHudControl.clear:
        final current = widget.clearLevel;
        if (current == null) return const SizedBox.shrink();
        return Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final level in VideoClearLevel.values)
              PixelChoiceChip(
                key: ValueKey('video-more-clear-${level.name}'),
                icon: t.icons.fullscreen,
                label: level.label,
                selected: current == level,
                onTap: () =>
                    widget.onAction(VideoLightToolAction.clearLevel(level)),
              ),
          ],
        );
      case VideoHudControl.sleep:
        return Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final minutes in videoToolSleepOptions)
              PixelChoiceChip(
                key: ValueKey('video-more-sleep-$minutes'),
                icon: t.icons.schedule,
                label: minutes == 0 ? '关闭' : '$minutes 分钟',
                selected:
                    !widget.stopAfterEpisode && widget.sleepMinutes == minutes,
                onTap: () => widget.onAction(
                  minutes == 0
                      ? const VideoLightToolAction.sleepTimer(0)
                      : VideoLightToolAction.sleepTimer(minutes),
                ),
              ),
            PixelChoiceChip(
              key: const ValueKey('video-more-sleep-episode'),
              icon: t.icons.bookmarks,
              label: '播完本集',
              selected: widget.stopAfterEpisode,
              onTap: () => widget.onAction(
                const VideoLightToolAction.stopAfterEpisode(),
              ),
            ),
          ],
        );
      case VideoHudControl.playbackMode:
        return Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final mode in VideoPlaybackMode.values)
              PixelChoiceChip(
                key: ValueKey('video-more-playback-mode-${mode.name}'),
                icon: t.icons.playbackMode,
                label: mode.label,
                selected: widget.prefs.playbackMode == mode,
                onTap: () => unawaited(widget.session.setPlaybackMode(mode)),
              ),
          ],
        );
      case VideoHudControl.decoder:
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
                    selected: widget.prefs.decoderPreference == preference,
                    onTap: () => unawaited(
                      widget.session.setDecoderPreference(preference),
                    ),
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
      case VideoHudControl.abLoop:
        final session = widget.session;
        final start = session.abStart;
        final end = session.abEnd;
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
                    session.setAbStart();
                    setState(() => _abNotice = null);
                  },
                ),
                PixelChoiceChip(
                  key: const ValueKey('video-more-ab-set-b'),
                  icon: t.icons.abLoop,
                  label: '设 B 点为当前',
                  selected: false,
                  onTap: () {
                    if (session.setAbEnd()) {
                      setState(() => _abNotice = null);
                    } else {
                      setState(() => _abNotice = '先设置 A 点，且 B 点需晚于 A 点');
                    }
                  },
                ),
                if (session.abLoopReady)
                  PixelChoiceChip(
                    key: const ValueKey('video-more-ab-toggle'),
                    icon: t.icons.abLoop,
                    label: session.abLoopActive ? '循环中' : '已暂停',
                    selected: session.abLoopActive,
                    onTap: () {
                      session.toggleAbLoop();
                      setState(() {});
                    },
                  ),
                PixelChoiceChip(
                  key: const ValueKey('video-more-ab-clear'),
                  icon: t.icons.close,
                  label: '清除标记',
                  selected: false,
                  onTap: () {
                    session.clearAbLoop();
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
      case VideoHudControl.brightness:
        return PixelSlider(
          key: const ValueKey('video-more-brightness-slider'),
          value: _brightness,
          semanticLabel: '亮度',
          onChanged: (value) {
            setState(() => _brightness = value);
            widget.onBrightnessChanged?.call(value);
            widget.system.setBrightness(value).catchError((Object _) {});
          },
        );
      case VideoHudControl.volume:
        return PixelSlider(
          key: const ValueKey('video-more-volume-slider'),
          value: _volume,
          semanticLabel: '音量',
          onChanged: (value) {
            setState(() => _volume = value);
            widget.onVolumeChanged?.call(value);
            widget.system.setVolume(value).catchError((Object _) {});
          },
        );
      default:
        return const SizedBox.shrink();
    }
  }
}
