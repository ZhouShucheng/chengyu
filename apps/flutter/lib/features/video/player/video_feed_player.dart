import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../capabilities/video_feed/video_feed.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_controller.dart';
import '../session/video_font_library.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';
import '../session/video_scope.dart';
import 'video_extra_panels.dart';
import 'video_gesture_layer.dart';
import 'video_hud_editor.dart';
import 'video_player_panels.dart';
import 'video_player_widgets.dart';

/// 推荐流竖滑播放器：一屏一部剧，上下滑换剧。
///
/// 只用于「视频」tab 的推荐流；整剧与其它入口使用默认竖屏播放器
/// `VideoSeriesPlayer`。竖屏控件常驻、单击暂停 / 继续；横屏全屏只播当前
/// 这一部，上下滑不切剧，控件只有在正在播放且无操作时才自动隐藏。
class VideoFeedPlayer extends StatefulWidget {
  const VideoFeedPlayer({
    super.key,
    required this.session,
    required this.prefs,
    this.feedController,
    this.system,
    this.share,
    this.embedded = false,
    this.active = true,
    this.bottomInset = 0,
    this.onHome,
    this.onSearch,
    this.onOpenSource,
    this.onOpenSeries,
    this.onLandscapeChanged,
    this.files,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final VideoFeedController? feedController;
  final PlayerSystem? system;
  final MediaShare? share;
  final AppFiles? files;

  /// true 表示嵌在视频 tab 里；false 表示独立渲染（测试）。
  final bool embedded;
  final bool active;

  /// 底部 tab 栏占用的高度（嵌入式时进度条要在它上面）。
  final double bottomInset;

  /// 回视频首页；独立路由时为 null，顶部换成返回键。
  final VoidCallback? onHome;
  final VoidCallback? onSearch;
  final VoidCallback? onOpenSource;

  /// 点标题 / 剧集信息区进入整部剧。
  final VoidCallback? onOpenSeries;

  /// 进入 / 退出横屏全屏时通知外壳隐藏或恢复底部 tab 栏。
  final ValueChanged<bool>? onLandscapeChanged;

  @override
  State<VideoFeedPlayer> createState() => _VideoFeedPlayerState();
}

class _VideoFeedPlayerState extends State<VideoFeedPlayer>
    with WidgetsBindingObserver {
  static const Duration _landscapeAutoHide = Duration(seconds: 3);
  static const Duration _hudHold = Duration(milliseconds: 900);

  late final PageController _pageController;
  late final PlayerSystem _system;
  late final MediaShare _share;

  VideoFeedSession get session => widget.session;

  int _page = 0;
  bool _syncing = false;
  bool _landscape = false;
  bool _landscapeControls = true;
  bool _scrubbing = false;
  bool _interacting = false;
  bool _wasPlaying = false;
  Timer? _landscapeHideTimer;
  String? _hud;
  Timer? _hudTimer;
  Duration? _sleepRemaining;
  DateTime? _sleepEndsAt;
  Timer? _sleepTicker;
  final VideoZoomController _zoom = VideoZoomController();
  bool _locked = false;
  bool _zoomActive = false;
  String _zoomContext = '';
  bool _pip = false;
  bool _pipRequested = false;
  StreamSubscription<bool>? _pipSubscription;

  @override
  void initState() {
    super.initState();
    _system = widget.system ?? createPlayerSystem();
    _share = widget.share ?? createMediaShare();
    _page = session.index;
    _pageController = PageController(initialPage: _page);
    _zoom.addListener(_onZoomChanged);
    session.addListener(_onSessionChanged);
    widget.prefs.addListener(_onPrefsChanged);
    widget.feedController?.addListener(_onFeedChanged);
    _pipSubscription = _system.pictureInPictureChanges.listen(_onPipChanged);
    WidgetsBinding.instance.addObserver(this);
    _wasPlaying = session.playing;
    // 预热画中画能力：播放器打开时就探测一次，「更多」面板首帧即可显示入口。
    unawaited(_system.supportsPictureInPicture());
    if (widget.active) unawaited(_system.lockPortrait());
    if (widget.prefs.sleepTimerMinutes > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _startSleepCountdown(widget.prefs.sleepTimerMinutes);
      });
    }
  }

  @override
  void didUpdateWidget(covariant VideoFeedPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      unawaited(session.pause());
      _landscapeHideTimer?.cancel();
      unawaited(_restoreSystem());
    } else if (!oldWidget.active && widget.active) {
      unawaited(_system.lockPortrait());
      unawaited(_system.setImmersive(false));
    }
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionChanged);
      widget.session.addListener(_onSessionChanged);
    }
    if (oldWidget.prefs != widget.prefs) {
      oldWidget.prefs.removeListener(_onPrefsChanged);
      widget.prefs.addListener(_onPrefsChanged);
    }
    if (oldWidget.feedController != widget.feedController) {
      oldWidget.feedController?.removeListener(_onFeedChanged);
      widget.feedController?.addListener(_onFeedChanged);
    }
  }

  void _onFeedChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _onPrefsChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _onZoomChanged() {
    final active = _zoom.isZoomed;
    if (active == _zoomActive) return;
    _zoomActive = active;
    if (!mounted) return;
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        !_pip &&
        !_pipRequested &&
        !widget.prefs.backgroundPlayback) {
      unawaited(session.pause());
    }
  }

  bool _fontChecked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fontChecked) return;
    _fontChecked = true;
    final files = widget.files ?? VideoScope.maybeOf(context)?.files;
    final family = widget.prefs.subtitleOptions.fontFamily;
    if (files != null && family.trim().isNotEmpty) {
      unawaited(VideoFontLibrary(files).ensureFamilyLoaded(family));
    }
  }

  void _onPipChanged(bool active) {
    if (!mounted) return;
    if (active) {
      _landscapeHideTimer?.cancel();
      _zoom.reset();
      setState(() {
        _pip = true;
        _pipRequested = false;
      });
    } else {
      setState(() {
        _pip = false;
        _pipRequested = false;
      });
      if (_landscape) _restartLandscapeHide();
    }
  }

  Future<void> _enterPip() async {
    if (_pip || _pipRequested) return;
    setState(() => _pipRequested = true);
    final ratio = session.aspectRatio ?? 9 / 16;
    final entered = await _system.enterPictureInPicture(aspectRatio: ratio);
    if (!mounted) return;
    if (!entered) {
      setState(() => _pipRequested = false);
      _showHud('无法进入画中画');
      return;
    }
    if (!_pip) setState(() => _pip = true);
  }

  Future<void> _restoreSystem() async {
    await _system.setImmersive(false);
    await _system.restoreOrientation();
  }

  @override
  void dispose() {
    if (_landscape) widget.onLandscapeChanged?.call(false);
    session.removeListener(_onSessionChanged);
    widget.prefs.removeListener(_onPrefsChanged);
    widget.feedController?.removeListener(_onFeedChanged);
    unawaited(_pipSubscription?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    _landscapeHideTimer?.cancel();
    _hudTimer?.cancel();
    _sleepTicker?.cancel();
    _pageController.dispose();
    _zoom.dispose();
    unawaited(_restoreSystem());
    unawaited(_system.resetBrightness().catchError((Object _) {}));
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final index = session.index;
    if (index != _page && _pageController.hasClients) {
      _syncing = true;
      unawaited(
        _pageController
            .animateToPage(
              index,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(() {
              if (mounted) _syncing = false;
            }),
      );
      _page = index;
    }
    final zoomContext =
        '${session.currentSeries?.id ?? ''}#${session.index}#${session.episodeIndex}';
    if (zoomContext != _zoomContext) {
      _zoomContext = zoomContext;
      _zoom.reset();
    }
    if (session.consumeSleepEpisodeTriggered()) {
      _showHud('本集已播完，结束播放');
    }
    _syncLandscapePlaybackState();
    setState(() {});
  }

  void _syncLandscapePlaybackState() {
    final playing = session.playing;
    final status = session.status;
    final stopped = _wasPlaying && !playing && status == VideoFeedStatus.ready;
    _wasPlaying = playing;
    if (!_landscape) return;
    if (status == VideoFeedStatus.loading || status == VideoFeedStatus.idle) {
      _landscapeHideTimer?.cancel();
      return;
    }
    if (status == VideoFeedStatus.error || stopped) {
      _landscapeHideTimer?.cancel();
      _landscapeControls = true;
      return;
    }
    if (playing && _landscapeControls) _restartLandscapeHide();
  }

  void _onPageChanged(int page) {
    _page = page;
    if (_syncing) return;
    unawaited(session.jumpTo(page, play: true));
  }

  void _restartLandscapeHide() {
    _landscapeHideTimer?.cancel();
    if (!_landscape ||
        !_landscapeControls ||
        !session.playing ||
        session.buffering) {
      return;
    }
    _landscapeHideTimer = Timer(_landscapeAutoHide, () {
      if (!mounted || !_landscape || !session.playing) return;
      setState(() => _landscapeControls = false);
    });
  }

  void _landscapeTouch() {
    if (!_landscape) return;
    if (!_landscapeControls) {
      setState(() => _landscapeControls = true);
    }
    _restartLandscapeHide();
  }

  void _toggleLandscapeControls() {
    if (!_landscape || _locked) return;
    if (_landscapeControls) {
      _landscapeHideTimer?.cancel();
      setState(() => _landscapeControls = false);
    } else {
      setState(() => _landscapeControls = true);
      _restartLandscapeHide();
    }
  }

  void _setScrubbing(bool value) {
    if (_scrubbing == value) return;
    setState(() => _scrubbing = value);
  }

  void _setInteracting(bool value) {
    if (_interacting == value) return;
    setState(() => _interacting = value);
  }

  void _handleSurfaceTap() {
    if (_locked) return;
    if (_landscape) {
      _toggleLandscapeControls();
      return;
    }
    unawaited(session.togglePlay());
  }

  void _lock() {
    if (_locked) return;
    _landscapeHideTimer?.cancel();
    _zoom.reset();
    setState(() => _locked = true);
    _showHud('屏幕已锁定');
  }

  void _unlock() {
    if (!_locked) return;
    setState(() => _locked = false);
    _showHud('已解锁');
    if (_landscape) _restartLandscapeHide();
  }

  void _showHud(String text) {
    _hudTimer?.cancel();
    setState(() => _hud = text);
    _hudTimer = Timer(_hudHold, () {
      if (mounted) setState(() => _hud = null);
    });
  }

  Future<void> _openMore({VideoHudControl? initialControl}) async {
    _landscapeHideTimer?.cancel();
    if (_landscape && !_landscapeControls) {
      setState(() => _landscapeControls = true);
    }
    await showVideoMorePanel(
      context: context,
      session: session,
      prefs: widget.prefs,
      system: _system,
      qualityOptions: session.currentSeries?.qualityOptions ?? const [],
      onQualitySelected: (session.currentSeries?.isRemote ?? false)
          ? (option) => unawaited(session.setQuality(option))
          : null,
      sleepMinutes: widget.prefs.sleepTimerMinutes,
      sleepRemaining: _sleepRemaining,
      onSleepTimerChanged: _applySleepTimer,
      stopAfterEpisode: session.stopAfterEpisode,
      onStopAfterEpisodeChanged: _applyStopAfterEpisode,
      onShowInfo: () => unawaited(_showInfo()),
      onAddBookmark: () => unawaited(_addBookmark()),
      onOpenBookmarks: () => unawaited(_openBookmarks()),
      onLock: _lock,
      onResetZoom: () {
        _zoom.reset();
        _showHud('缩放已复位');
      },
      bookmarkCount: session.currentBookmarks.length,
      files: widget.files ?? VideoScope.maybeOf(context)?.files,
      onEnterPictureInPicture: () => unawaited(_enterPip()),
      onScreenshot: () => unawaited(_captureScreenshot()),
      onLandscape: isLandscapeVideoAspect(session.aspectRatio)
          ? () => unawaited(_enterLandscape())
          : null,
      initialControl: initialControl,
    );
    if (!mounted) return;
    if (_landscape) _landscapeTouch();
  }

  Future<void> _captureScreenshot() async {
    final files = widget.files ?? VideoScope.maybeOf(context)?.files;
    final result = await session.captureScreenshot(files);
    if (!mounted) return;
    showPixelToast(context, result.message);
  }

  Future<void> _handleHudControl(VideoHudControl control) async {
    switch (control) {
      case VideoHudControl.speed:
        final speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0];
        final current = widget.prefs.speed;
        final next = speeds.firstWhere(
          (value) => value > current + 0.001,
          orElse: () => speeds.first,
        );
        await session.setSpeed(next);
        _showHud('${videoSpeedLabel(next)} 倍速');
      case VideoHudControl.playbackMode:
        final modes = VideoPlaybackMode.values;
        final index = modes.indexOf(widget.prefs.playbackMode);
        final next = modes[(index + 1) % modes.length];
        await session.setPlaybackMode(next);
        _showHud(next.label);
      case VideoHudControl.lock:
        _lock();
      case VideoHudControl.mute:
        await session.toggleMuted();
        _showHud(session.prefs.muted ? '已静音' : '已取消静音');
      case VideoHudControl.mirror:
        session.toggleMirror();
        _showHud(widget.prefs.mirror ? '镜像已开启' : '镜像已关闭');
      case VideoHudControl.ambient:
        session.toggleAmbientMode();
        _showHud(widget.prefs.ambientMode ? '氛围模式已开启' : '氛围模式已关闭');
      case VideoHudControl.zoomReset:
        _zoom.reset();
        _showHud('缩放已复位');
      case VideoHudControl.addBookmark:
        await _addBookmark();
      case VideoHudControl.bookmarks:
        await _openBookmarks();
      case VideoHudControl.backgroundPlayback:
        final next = !widget.prefs.backgroundPlayback;
        await session.setBackgroundPlayback(next);
        _showHud(next ? '后台播放已开启' : '后台播放已关闭');
      case VideoHudControl.chapters:
        if (session.chapters.isNotEmpty) {
          await showVideoChaptersSheet(context: context, session: session);
        }
      case VideoHudControl.screenshot:
        await _captureScreenshot();
      case VideoHudControl.pip:
        await _enterPip();
      case VideoHudControl.info:
        await _showInfo();
      case VideoHudControl.landscape:
        await _enterLandscape();
      case VideoHudControl.hudLayout:
        await showVideoHudEditor(context, widget.prefs);
      case VideoHudControl.gestureSettings:
        await showVideoGestureSettings(context, widget.prefs);
      case VideoHudControl.settingsBackup:
        await showVideoSettingsBackupSheet(
          context: context,
          prefs: widget.prefs,
          files: widget.files ?? VideoScope.maybeOf(context)?.files,
        );
      case VideoHudControl.onlineSubtitles:
        await showVideoOnlineSubtitleSearchSheet(
          context: context,
          session: session,
          prefs: widget.prefs,
          files: widget.files ?? VideoScope.maybeOf(context)?.files,
        );
      default:
        await _openMore(initialControl: control);
    }
  }

  Future<void> _addBookmark() async {
    final bookmark = await session.addBookmark();
    if (!mounted || bookmark == null) return;
    showPixelToast(context, '已添加标记 ${formatVideoClock(bookmark.position)}');
  }

  Future<void> _openBookmarks() async {
    _landscapeHideTimer?.cancel();
    if (_landscape && !_landscapeControls) {
      setState(() => _landscapeControls = true);
    }
    await showVideoBookmarksSheet(context: context, session: session);
    if (!mounted) return;
    if (_landscape) _landscapeTouch();
  }

  Future<void> _showInfo() async {
    await showVideoInfoDialog(
      context: context,
      session: session,
      prefs: widget.prefs,
    );
  }

  Future<void> _shareCurrent() async {
    final series = session.currentSeries;
    if (series == null) return;
    if (!_share.supported) {
      showPixelToast(context, '当前平台不支持分享文件');
      return;
    }
    final location = series.location;
    if (location == null) {
      showPixelToast(context, '在线视频暂不支持分享文件');
      return;
    }
    try {
      await _share.shareFile(location, title: series.title);
    } catch (_) {
      if (mounted) showPixelToast(context, '分享失败，稍后重试');
    }
  }

  Future<void> _toggleFavorite() async {
    final added = await session.toggleFavorite();
    if (!mounted) return;
    showPixelToast(context, added ? '已收藏' : '已取消收藏');
  }

  void _applySleepTimer(int minutes, {bool persist = true}) {
    if (persist) widget.prefs.setSleepTimerMinutes(minutes);
    if (minutes > 0) session.setStopAfterEpisode(false);
    _sleepTicker?.cancel();
    _sleepTicker = null;
    _sleepEndsAt = null;
    if (minutes <= 0) {
      if (mounted) setState(() => _sleepRemaining = null);
      return;
    }
    _startSleepCountdown(minutes);
  }

  void _applyStopAfterEpisode(bool enabled) {
    session.setStopAfterEpisode(enabled);
    if (!enabled) return;
    _showHud('播完本集后结束播放');
  }

  void _startSleepCountdown(int minutes) {
    _sleepEndsAt = DateTime.now().add(Duration(minutes: minutes));
    if (mounted) setState(() => _sleepRemaining = Duration(minutes: minutes));
    _sleepTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final end = _sleepEndsAt;
      if (end == null) {
        timer.cancel();
        return;
      }
      final left = end.difference(DateTime.now());
      if (left <= Duration.zero) {
        timer.cancel();
        _sleepTicker = null;
        _sleepEndsAt = null;
        unawaited(session.pause());
        if (mounted) {
          setState(() => _sleepRemaining = null);
          showPixelToast(context, '定时关闭已暂停播放');
        }
        return;
      }
      if (mounted) setState(() => _sleepRemaining = left);
    });
  }

  Future<void> _enterLandscape() async {
    if (_landscape || _locked) return;
    _landscapeHideTimer?.cancel();
    await _system.lockLandscape();
    await _system.setImmersive(true);
    if (!mounted) return;
    setState(() {
      _landscape = true;
      _landscapeControls = true;
      _scrubbing = false;
      _interacting = false;
      _wasPlaying = session.playing;
    });
    widget.onLandscapeChanged?.call(true);
    _restartLandscapeHide();
  }

  Future<void> _exitLandscape() async {
    if (!_landscape) return;
    if (_locked) {
      _showHud('已锁定，请先解锁');
      return;
    }
    _landscapeHideTimer?.cancel();
    await _system.lockPortrait();
    await _system.setImmersive(false);
    if (!mounted) return;
    setState(() {
      _landscape = false;
      _landscapeControls = true;
      _scrubbing = false;
      _interacting = false;
    });
    widget.onLandscapeChanged?.call(false);
  }

  void _openEpisodesFallback() {
    final series = session.currentSeries;
    if (series == null || series.episodeCount <= 1) return;
    unawaited(
      showVideoEpisodeSheet(
        context: context,
        series: series,
        current: session.episodeIndex,
        onSelected: (index) => unawaited(session.setEpisode(index)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final series = session.currentSeries;
    if (_pip) {
      return PopScope(
        canPop: false,
        child: ColoredBox(
          color: p.background,
          child: VideoPlaybackStage(
            session: session,
            prefs: widget.prefs,
            zoomEnabled: false,
            subtitleBottomInset: p.subtitleBottomInset,
            disableAmbient: true,
          ),
        ),
      );
    }
    return PopScope(
      canPop: !_landscape && !_locked,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_locked) {
          _showHud('已锁定，请先解锁');
        } else if (_landscape) {
          unawaited(_exitLandscape());
        }
      },
      child: ColoredBox(
        color: p.background,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final portrait = !_landscape;
            final bottomReserve = portrait ? widget.bottomInset : 0.0;
            final viewportHeight = math.max(
              0.0,
              constraints.maxHeight - bottomReserve,
            );
            final showPortraitChrome = portrait && series != null && !_locked;
            final pillTop = showPortraitChrome && !_locked
                ? _fullscreenPillTop(context, constraints)
                : null;
            final radius = portrait && widget.bottomInset > 0
                ? BorderRadius.vertical(
                    bottom: Radius.circular(p.feedCornerRadius),
                  )
                : BorderRadius.zero;
            final videoStack = Stack(
              fit: StackFit.expand,
              children: [
                VideoGestureLayer(
                  session: session,
                  prefs: widget.prefs,
                  zoom: _zoom,
                  enabled: !_locked,
                  locked: _locked,
                  onTap: _handleSurfaceTap,
                  onHud: _showHud,
                  onInteractionChanged: (active) {
                    if (!_landscape) return;
                    if (active) {
                      _landscapeHideTimer?.cancel();
                    } else {
                      _restartLandscapeHide();
                    }
                  },
                  child: PageView.builder(
                    key: const ValueKey('video-feed-pages'),
                    scrollDirection: Axis.vertical,
                    physics: _landscape || _locked || _zoom.isZoomed
                        ? const NeverScrollableScrollPhysics()
                        : const PageScrollPhysics(),
                    controller: _pageController,
                    itemCount: session.queue.length,
                    onPageChanged: _onPageChanged,
                    itemBuilder: (context, index) => _buildPage(context, index),
                  ),
                ),
                if (pillTop != null)
                  Positioned(
                    top: pillTop,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: VideoFullscreenPill(
                        key: const ValueKey('video-feed-fullscreen'),
                        onTap: () => unawaited(_enterLandscape()),
                      ),
                    ),
                  ),
                if (showPortraitChrome)
                  _buildPortraitChrome(context, t, series),
                if (showPortraitChrome) ...[
                  Positioned(
                    top:
                        MediaQuery.paddingOf(context).top +
                        p.chromeTouchSize +
                        t.metrics.sm,
                    right: t.metrics.sm,
                    child: VideoHudQuickBar(
                      keyPrefix: 'video-feed-top',
                      controls: widget.prefs.hud.topRight,
                      onControl: (control) =>
                          unawaited(_handleHudControl(control)),
                    ),
                  ),
                  Positioned(
                    right: t.metrics.sm,
                    bottom: t.metrics.tabBarHeight * 4.2,
                    child: VideoHudQuickBar(
                      keyPrefix: 'video-feed-bottom',
                      controls: widget.prefs.hud.bottomRight,
                      onControl: (control) =>
                          unawaited(_handleHudControl(control)),
                    ),
                  ),
                ],
                if (!showPortraitChrome && portrait && !_locked) ...[
                  _buildEmptyFeedBody(context, t),
                  _buildTopBar(context, t),
                ],
                if (portrait &&
                    !_locked &&
                    !_scrubbing &&
                    !_interacting &&
                    !session.playing &&
                    session.status == VideoFeedStatus.ready)
                  Center(
                    child: VideoCenterPlayButton(
                      key: const ValueKey('video-feed-play'),
                      replay: session.completed,
                    ),
                  ),
              ],
            );
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: viewportHeight,
                  child: ClipRRect(
                    key: const ValueKey('video-feed-viewport'),
                    borderRadius: radius,
                    clipBehavior: Clip.hardEdge,
                    child: videoStack,
                  ),
                ),
                if (_landscape &&
                    _landscapeControls &&
                    series != null &&
                    !_locked)
                  VideoLandscapeOverlay(
                    session: session,
                    title: series.title,
                    onExit: () => unawaited(_exitLandscape()),
                    onMore: () => unawaited(_openMore()),
                    onLock: _lock,
                    onToggleFavorite: () {
                      _landscapeTouch();
                      unawaited(_toggleFavorite());
                    },
                    onShare: () {
                      _landscapeTouch();
                      unawaited(_shareCurrent());
                    },
                    onSeekingChanged: (seeking) {
                      if (seeking) {
                        _landscapeHideTimer?.cancel();
                      } else {
                        _landscapeTouch();
                      }
                    },
                    scrubbing: _scrubbing,
                    onScrubbingChanged: _setScrubbing,
                  ),
                if (_landscape &&
                    _landscapeControls &&
                    series != null &&
                    !_locked) ...[
                  Positioned(
                    top:
                        MediaQuery.paddingOf(context).top +
                        p.chromeTouchSize +
                        t.metrics.sm,
                    right: t.metrics.md,
                    child: VideoHudQuickBar(
                      keyPrefix: 'video-landscape-top',
                      controls: widget.prefs.hud.topRight,
                      onControl: (control) =>
                          unawaited(_handleHudControl(control)),
                    ),
                  ),
                  Positioned(
                    right: t.metrics.md,
                    bottom: p.actionTouchSize + t.metrics.xl * 2,
                    child: VideoHudQuickBar(
                      keyPrefix: 'video-landscape-bottom',
                      controls: widget.prefs.hud.bottomRight,
                      onControl: (control) =>
                          unawaited(_handleHudControl(control)),
                    ),
                  ),
                ],
                if (_locked) VideoLockOverlay(onUnlock: _unlock),
                if (_hud != null) VideoHud(text: _hud!),
              ],
            );
          },
        ),
      ),
    );
  }

  double? _fullscreenPillTop(BuildContext context, BoxConstraints constraints) {
    if (!isLandscapeVideoAspect(session.aspectRatio)) return null;
    final t = context.tokens;
    final aspect = session.aspectRatio!;
    final viewportHeight = math.max(
      0.0,
      constraints.maxHeight - widget.bottomInset,
    );
    final videoHeight = constraints.maxWidth / aspect;
    final centeredTop = (viewportHeight - videoHeight) / 2;
    final belowVideo = centeredTop + videoHeight + t.metrics.sm;
    final maxTop = viewportHeight - t.metrics.tabBarHeight * 3.6;
    final minTop = t.metrics.homeHeaderHeight * 2;
    return belowVideo.clamp(minTop, math.max(minTop, maxTop));
  }

  Widget _buildPage(BuildContext context, int index) {
    final series = session.queue[index];
    final current = index == session.index;
    final t = context.tokens;
    return ColoredBox(
      key: ValueKey('video-feed-page-$index'),
      color: t.player.background,
      child: current
          ? VideoPlaybackStage(
              session: session,
              prefs: widget.prefs,
              zoom: _zoom,
              zoomEnabled: !_locked,
              subtitleBottomInset: _landscape
                  ? (_landscapeControls
                        ? t.player.subtitleControlsInset
                        : t.player.subtitleBottomInset)
                  : t.player.subtitleControlsInset,
            )
          : VideoPagePlaceholder(series: series),
    );
  }

  Widget _buildEmptyFeedBody(BuildContext context, ThemeTokens t) {
    final p = t.player;
    final feed = widget.feedController;
    final status = feed?.status;
    if (status == VideoFeedLoadStatus.loading) {
      return Center(child: Text('正在加载推荐…', style: p.type.meta));
    }
    if (status == VideoFeedLoadStatus.error) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(t.metrics.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PixelIcon(
                t.icons.info,
                size: t.metrics.actionButtonHeight,
                color: p.error,
              ),
              SizedBox(height: t.metrics.md),
              Text(
                feed?.error ?? '读取推荐列表失败，重试一次。',
                style: p.type.meta,
                textAlign: TextAlign.center,
              ),
              SizedBox(height: t.metrics.lg),
              PixelButton(
                label: '重试',
                compact: true,
                onTap: () => unawaited(feed?.startFresh()),
              ),
            ],
          ),
        ),
      );
    }
    return Center(child: Text('还没有可播放的视频', style: p.type.meta));
  }

  Widget _buildTopBar(BuildContext context, ThemeTokens t) {
    final sourceName = VideoFeedRegistry.descriptor(widget.prefs.sourceId)
        .buttonLabel;
    return Positioned(
      key: const ValueKey('video-feed-top'),
      left: 0,
      right: 0,
      top: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.sm,
            vertical: t.metrics.xs,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Row(
                children: [
                  VideoChromeButton(
                    key: const ValueKey('video-feed-home'),
                    icon: widget.onHome != null
                        ? t.icons.homeFilled
                        : t.icons.arrowBack,
                    label: widget.onHome != null ? '视频首页' : '返回',
                    onTap:
                        widget.onHome ?? () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  VideoChromeButton(
                    key: const ValueKey('video-feed-lock'),
                    icon: t.icons.lock,
                    label: '锁定',
                    onTap: _lock,
                  ),
                  if (widget.onSearch != null)
                    VideoChromeButton(
                      key: const ValueKey('video-feed-search'),
                      icon: t.icons.search,
                      label: '搜索',
                      onTap: widget.onSearch!,
                    ),
                ],
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: t.metrics.buttonHeight * 2 + t.metrics.sm,
                ),
                child: VideoSourceSwitchButton(
                  key: const ValueKey('video-feed-source'),
                  sourceName: sourceName,
                  onTap: widget.onOpenSource,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPortraitChrome(
    BuildContext context,
    ThemeTokens t,
    VideoSeries series,
  ) {
    final p = t.player;
    final showSwipeHint = session.queue.length > 1 && session.index == 0;
    return Stack(
      fit: StackFit.expand,
      children: [
        VideoPortraitScrims(
          topHeight: p.topScrimHeight,
          bottomHeight: p.bottomScrimHeight,
        ),
        if (!_scrubbing) _buildTopBar(context, t),
        if (!_scrubbing)
          Positioned(
            key: const ValueKey('video-feed-rail'),
            right: t.metrics.sm,
            bottom: t.metrics.tabBarHeight * 2.1,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                VideoActionRailButton(
                  key: const ValueKey('video-feed-favorite'),
                  icon: t.icons.favoriteFilled,
                  label: session.isFavorite ? '已收藏' : '收藏',
                  onTap: () => unawaited(_toggleFavorite()),
                ),
                SizedBox(height: t.metrics.xs),
                VideoActionRailButton(
                  key: const ValueKey('video-feed-share'),
                  icon: t.icons.shareFilled,
                  label: '分享',
                  onTap: () => unawaited(_shareCurrent()),
                ),
                SizedBox(height: t.metrics.xs),
                VideoActionRailButton(
                  key: const ValueKey('video-feed-more'),
                  icon: t.icons.more,
                  label: '更多',
                  onTap: () => unawaited(_openMore()),
                ),
              ],
            ),
          ),
        Positioned(
          key: const ValueKey('video-feed-bottom'),
          left: 0,
          right: 0,
          bottom: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.only(
                  left: t.metrics.md,
                  right: p.actionTouchSize + t.metrics.md + t.metrics.sm,
                ),
                child: IgnorePointer(
                  ignoring: _scrubbing,
                  child: Opacity(
                    opacity: _scrubbing ? 0 : 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showSwipeHint)
                          Padding(
                            padding: EdgeInsets.only(bottom: t.metrics.xs),
                            child: Text('上滑看下一个', style: p.type.meta),
                          ),
                        GestureDetector(
                          key: const ValueKey('video-feed-open-series'),
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onOpenSeries ?? _openEpisodesFallback,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (series.episodeCount > 1)
                                Padding(
                                  padding: EdgeInsets.only(
                                    bottom: t.metrics.xs,
                                  ),
                                  child: VideoPlayerTag(
                                    '第 ${session.episodeIndex + 1} 集 · 共 ${series.episodeCount} 集',
                                  ),
                                ),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      series.title,
                                      style: p.type.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (widget.onOpenSeries != null) ...[
                                    SizedBox(width: t.metrics.xs),
                                    PixelIcon(
                                      t.icons.chevronRight,
                                      size: t.metrics.icon + t.metrics.xs,
                                      color: p.foreground,
                                      shadows: p.iconShadows,
                                    ),
                                  ],
                                ],
                              ),
                              if (series.subtitle.isNotEmpty) ...[
                                SizedBox(height: t.metrics.xs),
                                VideoPlayerTag(
                                  series.subtitle,
                                  style: p.type.meta,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(height: t.metrics.sm),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
                child: _buildProgress(context, t),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProgress(BuildContext context, ThemeTokens t) {
    return VideoSeekBar(
      key: const ValueKey('video-feed-seek'),
      session: session,
      bookmarks: session.currentBookmarks,
      chapters: session.chapters,
      onInteracting: _setInteracting,
      onScrubbingChanged: _setScrubbing,
    );
  }
}
