import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_font_library.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';
import '../session/video_scope.dart';
import 'video_extra_panels.dart';
import 'video_gesture_layer.dart';
import 'video_hud_editor.dart';
import 'video_player_panels.dart';
import 'video_player_widgets.dart';

/// 默认竖屏整剧播放器：除推荐流外的所有视频入口都走这里。
///
/// - 一进入锁竖屏 + 沉浸式，不按片源比例自动旋转。
/// - 竖屏三级清屏：完整 / 精简级视频只铺到进度条视觉下沿，进度条以下为紧凑操作行，
///   返回箭头行及以上拦截视频手势；全屏级画面铺满整屏、控件立即隐藏，点画面切换显隐，
///   退出全屏回到完整级形成三级闭环。
/// - 完整 / 精简级单击画面暂停 / 继续；全屏级点画面切换控件，中央按钮控制播放。
/// - 竖屏上下滑切上一集 / 下一集；系统返回直接退出整剧页。
/// - 横屏片点「全屏观看」才进横屏；横屏里上下滑切集、控件自动隐藏，
///   返回只退出横屏并保留原集与原清屏等级。
class VideoSeriesPlayer extends StatefulWidget {
  const VideoSeriesPlayer({
    super.key,
    required this.session,
    required this.prefs,
    this.system,
    this.share,
    this.keepPortraitOnExit = false,
    this.files,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final PlayerSystem? system;
  final MediaShare? share;
  final AppFiles? files;

  /// 从推荐流进入时为 true：退出整剧页要回到推荐流的竖屏，而不是放开旋转。
  final bool keepPortraitOnExit;

  @override
  State<VideoSeriesPlayer> createState() => _VideoSeriesPlayerState();
}

class _VideoSeriesPlayerState extends State<VideoSeriesPlayer>
    with WidgetsBindingObserver {
  static const Duration _landscapeAutoHide = Duration(seconds: 3);
  static const Duration _cleanAutoHide = Duration(seconds: 3);
  static const Duration _hudHold = Duration(milliseconds: 900);
  static const Duration _episodeHudHold = Duration(seconds: 1);

  late final PageController _pageController;
  late final PlayerSystem _system;
  late final MediaShare _share;

  VideoFeedSession get session => widget.session;

  int _episodePage = 0;
  bool _syncing = false;
  VideoClearLevel _level = VideoClearLevel.full;
  bool _cleanControls = false;
  bool _landscape = false;
  bool _landscapeControls = true;
  bool _scrubbing = false;
  bool _interacting = false;
  bool _panelOpen = false;
  bool _wasPlaying = false;
  Timer? _landscapeHideTimer;
  Timer? _cleanHideTimer;
  String? _hud;
  Timer? _hudTimer;
  Duration? _sleepRemaining;
  DateTime? _sleepEndsAt;
  Timer? _sleepTicker;
  final VideoZoomController _zoom = VideoZoomController();
  bool _locked = false;
  bool _zoomActive = false;
  String _zoomContext = '';
  late int _lastEpisode;
  bool _pip = false;
  bool _pipRequested = false;
  StreamSubscription<bool>? _pipSubscription;

  @override
  void initState() {
    super.initState();
    _system = widget.system ?? createPlayerSystem();
    _share = widget.share ?? createMediaShare();
    _episodePage = session.episodeIndex;
    _lastEpisode = session.episodeIndex;
    _pageController = PageController(initialPage: _episodePage);
    _zoom.addListener(_onZoomChanged);
    session.addListener(_onSessionChanged);
    widget.prefs.addListener(_onPrefsChanged);
    _pipSubscription = _system.pictureInPictureChanges.listen(_onPipChanged);
    WidgetsBinding.instance.addObserver(this);
    _wasPlaying = session.playing;
    // 预热画中画能力：播放器打开时就探测一次，「更多」面板首帧即可显示入口。
    unawaited(_system.supportsPictureInPicture());
    if (widget.prefs.sleepTimerMinutes > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _startSleepCountdown(widget.prefs.sleepTimerMinutes);
      });
    }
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
  bool _enterSystemApplied = false;
  Animation<double>? _enterAnimation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleSystemOnEnter();
    if (_fontChecked) return;
    _fontChecked = true;
    final files = widget.files ?? VideoScope.maybeOf(context)?.files;
    final family = widget.prefs.subtitleOptions.fontFamily;
    if (files != null && family.trim().isNotEmpty) {
      unawaited(VideoFontLibrary(files).ensureFamilyLoaded(family));
    }
  }

  void _scheduleSystemOnEnter() {
    if (_enterSystemApplied) return;
    final route = ModalRoute.of(context);
    final animation = route?.animation;
    // `_ModalScope` 刚挂上时若路由过渡尚未开始（offstage == true 或未完成），
    // `ModalRoute.animation` 可能是 `kAlwaysCompleteAnimation`，需等动画真正开始且落到 completed 再切沉浸式。
    if (route == null ||
        animation == null ||
        (!route.offstage && animation.status == AnimationStatus.completed)) {
      _applySystemOnEnter();
      return;
    }
    if (_enterAnimation == animation) return;
    _enterAnimation?.removeStatusListener(_onEnterRouteStatus);
    _enterAnimation = animation..addStatusListener(_onEnterRouteStatus);
  }

  void _onEnterRouteStatus(AnimationStatus status) {
    final route = mounted ? ModalRoute.of(context) : null;
    if (status != AnimationStatus.completed || (route?.offstage ?? false)) {
      return;
    }
    _enterAnimation?.removeStatusListener(_onEnterRouteStatus);
    _enterAnimation = null;
    if (!mounted) return;
    _applySystemOnEnter();
  }

  void _applySystemOnEnter() {
    if (_enterSystemApplied) return;
    _enterSystemApplied = true;
    // 等页面进入过渡完成后再锁竖屏与切沉浸式，避免转场半途隐藏系统栏导致窗口重排跳帧。
    unawaited(_system.lockPortrait());
    unawaited(_system.setImmersive(true));
  }

  void _onPipChanged(bool active) {
    if (!mounted) return;
    if (active) {
      _cancelLandscapeHide();
      _cancelCleanHide();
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
      if (_level == VideoClearLevel.clean) _restartCleanHide();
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

  Future<void> _restoreSystemOnExit() async {
    await _system.setImmersive(false);
    if (widget.keepPortraitOnExit) {
      await _system.lockPortrait();
    } else {
      await _system.restoreOrientation();
    }
  }

  void _onPrefsChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _enterAnimation?.removeStatusListener(_onEnterRouteStatus);
    _enterAnimation = null;
    session.removeListener(_onSessionChanged);
    widget.prefs.removeListener(_onPrefsChanged);
    unawaited(_pipSubscription?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    _cancelLandscapeHide();
    _cleanHideTimer?.cancel();
    _hudTimer?.cancel();
    _sleepTicker?.cancel();
    _pageController.dispose();
    _zoom.dispose();
    unawaited(_restoreSystemOnExit());
    unawaited(_system.resetBrightness().catchError((Object _) {}));
    super.dispose();
  }

  void _onZoomChanged() {
    final active = _zoom.isZoomed;
    if (active == _zoomActive) return;
    _zoomActive = active;
    if (!mounted) return;
    setState(() {});
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final episode = session.episodeIndex;
    if (episode != _lastEpisode) {
      _lastEpisode = episode;
      if (_landscape) {
        _showHud('第 ${episode + 1} 集', duration: _episodeHudHold);
      }
    }
    if (episode != _episodePage && _pageController.hasClients) {
      _syncing = true;
      unawaited(
        _pageController
            .animateToPage(
              episode,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(() {
              if (mounted) _syncing = false;
            }),
      );
      _episodePage = episode;
    }
    final zoomContext =
        '${session.currentSeries?.id ?? ''}#${session.episodeIndex}';
    if (zoomContext != _zoomContext) {
      _zoomContext = zoomContext;
      _zoom.reset();
    }
    if (session.consumeSleepEpisodeTriggered()) {
      _showHud('本集已播完，结束播放');
    }
    _syncLandscapePlaybackState();
    _syncCleanPlaybackState();
    setState(() {});
  }

  void _syncLandscapePlaybackState() {
    final playing = session.playing;
    final status = session.status;
    final stopped = _wasPlaying && !playing && status == VideoFeedStatus.ready;
    _wasPlaying = playing;
    if (!_landscape) return;
    if (status == VideoFeedStatus.loading || status == VideoFeedStatus.idle) {
      _cancelLandscapeHide();
      return;
    }
    if (status == VideoFeedStatus.error) {
      _cancelLandscapeHide();
      _landscapeControls = true;
      return;
    }
    if (playing) {
      // 播放进度通知很频繁，只有尚未计时时才启动，避免每次通知都把隐藏计时重置。
      if (_landscapeControls && _landscapeHideTimer == null) {
        _restartLandscapeHide();
      }
      return;
    }
    if (stopped) {
      final series = session.currentSeries;
      final autoNext =
          session.completed &&
          series != null &&
          session.episodeIndex < series.episodeCount - 1;
      if (!autoNext) {
        _cancelLandscapeHide();
        _landscapeControls = true;
      }
    }
  }

  bool get _cleanAutoHideAllowed {
    return !_landscape &&
        !_locked &&
        _level == VideoClearLevel.clean &&
        _cleanControls &&
        !_panelOpen &&
        !_scrubbing &&
        !_interacting &&
        !session.buffering &&
        session.status == VideoFeedStatus.ready &&
        session.playing;
  }

  void _cancelCleanHide() {
    _cleanHideTimer?.cancel();
    _cleanHideTimer = null;
  }

  void _restartCleanHide() {
    _cancelCleanHide();
    if (!_cleanAutoHideAllowed) return;
    _cleanHideTimer = Timer(_cleanAutoHide, () {
      _cleanHideTimer = null;
      if (!mounted || !_cleanAutoHideAllowed) return;
      setState(() => _cleanControls = false);
    });
  }

  void _syncCleanPlaybackState() {
    if (!_cleanAutoHideAllowed) {
      _cancelCleanHide();
      return;
    }
    // 播放进度每次通知都会走到这里；已有计时器时不重置，否则控件永远不会隐藏。
    if (_cleanHideTimer == null) _restartCleanHide();
  }

  void _onPageChanged(int page) {
    _episodePage = page;
    if (_syncing) return;
    if (page == session.episodeIndex) return;
    unawaited(session.setEpisode(page));
  }

  void _cancelLandscapeHide() {
    _landscapeHideTimer?.cancel();
    _landscapeHideTimer = null;
  }

  void _restartLandscapeHide() {
    _cancelLandscapeHide();
    _landscapeHideTimer = null;
    if (!_landscape ||
        _locked ||
        !_landscapeControls ||
        !session.playing ||
        session.buffering) {
      return;
    }
    _landscapeHideTimer = Timer(_landscapeAutoHide, () {
      _landscapeHideTimer = null;
      if (!mounted ||
          !_landscape ||
          !_landscapeControls ||
          !session.playing ||
          session.buffering) {
        return;
      }
      setState(() => _landscapeControls = false);
    });
  }

  void _landscapeTouch() {
    if (!_landscape || _locked) return;
    if (!_landscapeControls) {
      setState(() => _landscapeControls = true);
    }
    _restartLandscapeHide();
  }

  void _toggleLandscapeControls() {
    if (!_landscape || _locked) return;
    if (_landscapeControls) {
      _cancelLandscapeHide();
      setState(() => _landscapeControls = false);
    } else {
      setState(() => _landscapeControls = true);
      _restartLandscapeHide();
    }
  }

  void _setScrubbing(bool value) {
    if (_scrubbing == value) return;
    if (value) _cancelCleanHide();
    setState(() => _scrubbing = value);
    if (!value && _level == VideoClearLevel.clean) _restartCleanHide();
  }

  void _setInteracting(bool value) {
    if (_interacting == value) return;
    if (value) _cancelCleanHide();
    setState(() => _interacting = value);
    if (!value && _level == VideoClearLevel.clean) _restartCleanHide();
  }

  void _handleSurfaceTap() {
    if (_locked) return;
    if (_landscape) {
      _toggleLandscapeControls();
      return;
    }
    if (_level == VideoClearLevel.clean) {
      _toggleCleanControls();
      return;
    }
    unawaited(session.togglePlay());
  }

  void _lock() {
    if (_locked) return;
    _cancelLandscapeHide();
    _cancelCleanHide();
    _zoom.reset();
    setState(() => _locked = true);
    _showHud('屏幕已锁定');
  }

  void _unlock() {
    if (!_locked) return;
    setState(() => _locked = false);
    _showHud('已解锁');
    if (_landscape) {
      _restartLandscapeHide();
    } else if (_level == VideoClearLevel.clean) {
      _restartCleanHide();
    }
  }

  void _toggleCleanControls() {
    if (_landscape || _locked || _level != VideoClearLevel.clean) return;
    if (_cleanControls) {
      _cancelCleanHide();
      setState(() => _cleanControls = false);
    } else {
      setState(() => _cleanControls = true);
      _restartCleanHide();
    }
  }

  void _cycleClearLevel() {
    if (_landscape) return;
    if (_level == VideoClearLevel.full) {
      _applyClearLevel(VideoClearLevel.lean);
    } else if (_level == VideoClearLevel.lean) {
      _applyClearLevel(VideoClearLevel.clean);
    }
  }

  void _exitCleanLevel() => _applyClearLevel(VideoClearLevel.full);

  void _applyClearLevel(VideoClearLevel level) {
    if (_landscape || _locked) return;
    if (_level == level) {
      // 已在全屏级时从更多面板再次选「全屏」，按清屏处理隐藏控件。
      if (level == VideoClearLevel.clean && _cleanControls) {
        _cancelCleanHide();
        setState(() => _cleanControls = false);
      }
      return;
    }
    _cancelCleanHide();
    setState(() {
      _level = level;
      _cleanControls = false;
      _scrubbing = false;
      _interacting = false;
    });
    if (level == VideoClearLevel.clean) {
      // 从更多面板进入全屏级时也按直接清屏处理：先隐藏控件，点画面再唤出。
      _cancelCleanHide();
    }
  }

  void _showHud(String text, {Duration duration = _hudHold}) {
    _hudTimer?.cancel();
    setState(() => _hud = text);
    _hudTimer = Timer(duration, () {
      if (mounted) setState(() => _hud = null);
    });
  }

  Future<void> _openMore({VideoHudControl? initialControl}) async {
    _cancelLandscapeHide();
    _cancelCleanHide();
    _panelOpen = true;
    if (_landscape && !_landscapeControls) {
      setState(() => _landscapeControls = true);
    }
    final series = session.currentSeries;
    await showVideoMorePanel(
      context: context,
      session: session,
      prefs: widget.prefs,
      system: _system,
      qualityOptions: series?.qualityOptions ?? const [],
      onQualitySelected: (series?.isRemote ?? false)
          ? (option) => unawaited(session.setQuality(option))
          : null,
      clearLevel: _landscape ? null : _level,
      onClearLevelSelected: _landscape ? null : _applyClearLevel,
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
    _panelOpen = false;
    if (!mounted) return;
    if (_landscape) {
      _landscapeTouch();
    } else if (_level == VideoClearLevel.clean) {
      _restartCleanHide();
    }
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
    _cancelLandscapeHide();
    _cancelCleanHide();
    _panelOpen = true;
    if (_landscape && !_landscapeControls) {
      setState(() => _landscapeControls = true);
    }
    await showVideoBookmarksSheet(context: context, session: session);
    _panelOpen = false;
    if (!mounted) return;
    if (_landscape) {
      _landscapeTouch();
    } else if (_level == VideoClearLevel.clean) {
      _restartCleanHide();
    }
  }

  Future<void> _openEpisodes() async {
    final series = session.currentSeries;
    if (series == null || series.episodeCount <= 1 || _locked) return;
    _cancelCleanHide();
    _panelOpen = true;
    await showVideoEpisodeSheet(
      context: context,
      series: series,
      current: session.episodeIndex,
      onSelected: (index) => unawaited(session.setEpisode(index)),
    );
    _panelOpen = false;
    if (!mounted) return;
    if (_landscape) {
      _landscapeTouch();
    } else if (_level == VideoClearLevel.clean) {
      _restartCleanHide();
    }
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
    _cancelLandscapeHide();
    _cancelCleanHide();
    await _system.lockLandscape();
    await _system.setImmersive(true);
    if (!mounted) return;
    setState(() {
      _landscape = true;
      _landscapeControls = true;
      _scrubbing = false;
      _interacting = false;
      _cleanControls = false;
      _wasPlaying = session.playing;
    });
    _restartLandscapeHide();
  }

  Future<void> _exitLandscape() async {
    if (!_landscape) return;
    if (_locked) {
      _showHud('已锁定，请先解锁');
      return;
    }
    _cancelLandscapeHide();
    await _system.lockPortrait();
    await _system.setImmersive(true);
    if (!mounted) return;
    setState(() {
      _landscape = false;
      _landscapeControls = true;
      _scrubbing = false;
      _interacting = false;
    });
  }

  double _portraitBottomInset(BuildContext context, ThemeTokens t) {
    final padding = MediaQuery.paddingOf(context).bottom;
    final p = t.player;
    // 画面底边对齐进度条视觉区域的最下沿（含圆形滑块外沿）：进度条触控带
    // 在视觉轨道下方还有一段留白，这段留白归入下方纯色紧凑操作区。
    final seekVisualInset = (p.seekTouchHeight - p.seekThumbSize) / 2;
    return padding +
        p.compactBarHeight +
        t.metrics.xs +
        math.max(0.0, seekVisualInset);
  }

  double? _pillTop(
    BuildContext context,
    BoxConstraints constraints,
    ThemeTokens t,
    double bottomInset,
  ) {
    if (_level == VideoClearLevel.clean ||
        _locked ||
        !isLandscapeVideoAspect(session.aspectRatio)) {
      return null;
    }
    final p = t.player;
    final aspect = session.aspectRatio!;
    final stageHeight = math.max(0.0, constraints.maxHeight - bottomInset);
    final videoHeight = constraints.maxWidth / aspect;
    final videoBottom = (stageHeight - videoHeight) / 2 + videoHeight;
    final belowVideo = videoBottom + t.metrics.sm;
    final topBarBottom =
        MediaQuery.paddingOf(context).top +
        p.chromeTouchSize +
        t.metrics.xs * 2;
    final maxTop = math.max(
      0.0,
      stageHeight - p.seekTouchHeight - t.metrics.xs * 2 - p.compactBarHeight,
    );
    final minTop = math.min(topBarBottom, maxTop);
    return belowVideo.clamp(minTop, math.max(minTop, maxTop));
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
            final portrait = !_landscape && series != null;
            final stageBottomInset = portrait && _level != VideoClearLevel.clean
                ? _portraitBottomInset(context, t)
                : 0.0;
            final pillTop = portrait
                ? _pillTop(context, constraints, t, stageBottomInset)
                : null;
            final pageCount = series == null ? 1 : series.episodeCount;
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  key: const ValueKey('video-series-stage-region'),
                  top: 0,
                  left: 0,
                  right: 0,
                  bottom: stageBottomInset,
                  child: VideoGestureLayer(
                    session: session,
                    prefs: widget.prefs,
                    zoom: _zoom,
                    enabled: !_locked,
                    locked: _locked,
                    onTap: _handleSurfaceTap,
                    onHud: _showHud,
                    onInteractionChanged: (active) {
                      if (active) {
                        _cancelLandscapeHide();
                        _cancelCleanHide();
                      } else if (_landscape) {
                        _restartLandscapeHide();
                      } else if (_level == VideoClearLevel.clean) {
                        _restartCleanHide();
                      }
                    },
                    child: PageView.builder(
                      key: const ValueKey('video-series-pages'),
                      scrollDirection: Axis.vertical,
                      physics: pageCount > 1 && !_locked && !_zoom.isZoomed
                          ? const PageScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      controller: _pageController,
                      itemCount: pageCount,
                      onPageChanged: _onPageChanged,
                      itemBuilder: (context, index) {
                        if (series == null) {
                          return const SizedBox.shrink();
                        }
                        final current = index == session.episodeIndex;
                        return ColoredBox(
                          key: ValueKey('video-series-page-$index'),
                          color: p.background,
                          child: current
                              ? VideoPlaybackStage(
                                  session: session,
                                  prefs: widget.prefs,
                                  zoom: _zoom,
                                  zoomEnabled: !_locked,
                                  subtitleBottomInset: _landscape
                                      ? (_landscapeControls
                                            ? p.subtitleControlsInset
                                            : p.subtitleBottomInset)
                                      : (_level == VideoClearLevel.clean &&
                                                !_cleanControls
                                            ? p.subtitleBottomInset
                                            : p.subtitleControlsInset),
                                )
                              : VideoPagePlaceholder(series: series),
                        );
                      },
                    ),
                  ),
                ),
                if (pillTop != null)
                  Positioned(
                    top: pillTop,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: VideoFullscreenPill(
                        key: const ValueKey('video-series-fullscreen'),
                        onTap: () => unawaited(_enterLandscape()),
                      ),
                    ),
                  ),
                if (!_landscape && series != null && !_locked)
                  ..._buildPortraitChrome(context, t, series),
                if (_landscape &&
                    _landscapeControls &&
                    series != null &&
                    !_locked)
                  VideoLandscapeOverlay(
                    session: session,
                    title: series.title,
                    episodeLabel: series.episodeCount > 1
                        ? '第 ${session.episodeIndex + 1} 集'
                        : null,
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
                        _cancelLandscapeHide();
                      } else {
                        _landscapeTouch();
                      }
                    },
                    scrubbing: _scrubbing,
                    onScrubbingChanged: _setScrubbing,
                  ),
                if (!_landscape && !_locked)
                  ?_buildCenterOverlay(context, t, stageBottomInset),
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

  bool get _showCenterPlay {
    return !session.playing && session.status == VideoFeedStatus.ready;
  }

  Widget? _buildCenterOverlay(
    BuildContext context,
    ThemeTokens t,
    double stageBottomInset,
  ) {
    if (_landscape || _locked || session.currentSeries == null) return null;
    final clean = _level == VideoClearLevel.clean;
    if (clean) {
      if (_scrubbing || session.status != VideoFeedStatus.ready) return null;
      // 全屏级：控件显示时中央是播放 / 暂停键；控件隐藏后只有暂停 / 播完时保留中央键。
      if (!_cleanControls && session.playing) return null;
      return Positioned.fill(
        child: Center(
          child: VideoCenterPlayButton(
            key: const ValueKey('video-series-clean-toggle'),
            replay: session.completed,
            playing: session.playing,
            onTap: () => unawaited(session.togglePlay()),
          ),
        ),
      );
    }
    if (!_showCenterPlay || _scrubbing || _interacting) return null;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      bottom: stageBottomInset,
      child: Center(
        child: VideoCenterPlayButton(
          key: const ValueKey('video-series-play'),
          replay: session.completed,
        ),
      ),
    );
  }

  Widget _buildEpisodePill(
    BuildContext context,
    ThemeTokens t,
    VideoSeries series,
  ) {
    final p = t.player;
    return GestureDetector(
      key: const ValueKey('video-series-episodes'),
      behavior: HitTestBehavior.opaque,
      onTap: () => unawaited(_openEpisodes()),
      child: Container(
        height: t.metrics.buttonHeight,
        padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.all(
            Radius.circular(t.metrics.buttonHeight / 2),
          ),
          border: Border.all(color: p.surfaceAlt, width: t.metrics.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '选集 · 共 ${series.episodeCount} 集',
              style: p.type.chromeLabel,
              maxLines: 1,
            ),
            SizedBox(width: t.metrics.xs),
            PixelIcon(
              t.icons.expandMore,
              size: p.chromeIconSize - t.metrics.xs,
              color: p.foreground,
              shadows: p.iconShadows,
            ),
          ],
        ),
      ),
    );
  }

  Widget _wrapCleanBottomGuard(bool clean, Widget child) {
    // 全屏级画面在控件背后铺满，显示控件时需拦截底栏空白区的视频手势；
    // 完整 / 精简级舞台只到进度条下沿，不需要整块拦截，避免挡住上方浮层。
    if (!clean) return child;
    return Listener(behavior: HitTestBehavior.opaque, child: child);
  }

  List<Widget> _buildPortraitChrome(
    BuildContext context,
    ThemeTokens t,
    VideoSeries series,
  ) {
    final p = t.player;
    final clean = _level == VideoClearLevel.clean;
    final showTop = !clean || _cleanControls;
    final showBottom = !clean || _cleanControls;
    final episodeTitle = series.episodeCount > 1
        ? '第 ${session.episodeIndex + 1} 集'
        : '';
    return [
      if (!clean || _cleanControls)
        VideoPortraitScrims(
          topHeight: p.topScrimHeight,
          bottomHeight: p.bottomScrimHeight,
        ),
      if (showTop)
        Positioned(
          key: const ValueKey('video-series-top'),
          left: 0,
          right: 0,
          top: 0,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            child: SafeArea(
              bottom: false,
              child: IgnorePointer(
                ignoring: _scrubbing,
                child: Opacity(
                  opacity: _scrubbing ? 0 : 1,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: t.metrics.sm,
                      vertical: t.metrics.xs,
                    ),
                    child: Row(
                      children: [
                        VideoChromeButton(
                          key: const ValueKey('video-series-back'),
                          icon: t.icons.arrowBack,
                          label: '返回',
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                        SizedBox(width: t.metrics.xs),
                        Expanded(
                          child: episodeTitle.isEmpty
                              ? const SizedBox.shrink()
                              : Text(
                                  episodeTitle,
                                  style: p.type.heading,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        ),
                        VideoChromeButton(
                          key: const ValueKey('video-series-lock'),
                          icon: t.icons.lock,
                          label: '锁定',
                          onTap: _lock,
                        ),
                        VideoChromeButton(
                          key: const ValueKey('video-series-more'),
                          icon: t.icons.more,
                          label: '更多',
                          onTap: () => unawaited(_openMore()),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      if (showTop)
        Positioned(
          top:
              MediaQuery.paddingOf(context).top +
              p.chromeTouchSize +
              t.metrics.sm,
          right: t.metrics.sm,
          child: VideoHudQuickBar(
            keyPrefix: 'video-series-top',
            controls: widget.prefs.hud.topRight,
            onControl: (control) => unawaited(_handleHudControl(control)),
          ),
        ),
      if (showBottom)
        Positioned(
          right: t.metrics.sm,
          bottom: t.metrics.tabBarHeight * 2.3 + p.actionTouchSize * 3.3,
          child: VideoHudQuickBar(
            keyPrefix: 'video-series-bottom',
            controls: widget.prefs.hud.bottomRight,
            onControl: (control) => unawaited(_handleHudControl(control)),
          ),
        ),
      if (_level == VideoClearLevel.full && !_scrubbing)
        Positioned(
          key: const ValueKey('video-series-rail'),
          right: t.metrics.sm,
          bottom: t.metrics.tabBarHeight * 2.3,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              VideoActionRailButton(
                key: const ValueKey('video-series-favorite'),
                icon: t.icons.favoriteFilled,
                label: session.isFavorite ? '已收藏' : '收藏',
                onTap: () => unawaited(_toggleFavorite()),
              ),
              SizedBox(height: t.metrics.xs),
              VideoActionRailButton(
                key: const ValueKey('video-series-share'),
                icon: t.icons.shareFilled,
                label: '分享',
                onTap: () => unawaited(_shareCurrent()),
              ),
            ],
          ),
        ),
      if (showBottom)
        Positioned(
          key: const ValueKey('video-series-bottom'),
          left: t.metrics.md,
          right: t.metrics.md,
          bottom: 0,
          child: _wrapCleanBottomGuard(
            clean,
            SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_level == VideoClearLevel.full)
                    IgnorePointer(
                      ignoring: _scrubbing,
                      child: Opacity(
                        opacity: _scrubbing ? 0 : 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(
                                right: p.actionTouchSize + t.metrics.sm,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    series.title,
                                    style: p.type.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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
                            SizedBox(height: t.metrics.sm),
                          ],
                        ),
                      ),
                    ),
                  VideoSeekBar(
                    key: const ValueKey('video-series-seek'),
                    session: session,
                    bookmarks: session.currentBookmarks,
                    chapters: session.chapters,
                    onInteracting: _setInteracting,
                    onScrubbingChanged: _setScrubbing,
                  ),
                  SizedBox(height: t.metrics.xs),
                  IgnorePointer(
                    ignoring: _scrubbing,
                    child: Opacity(
                      opacity: _scrubbing ? 0 : 1,
                      child: SizedBox(
                        height: p.compactBarHeight,
                        child: Row(
                          children: [
                            if (series.episodeCount > 1)
                              _buildEpisodePill(context, t, series),
                            const Spacer(),
                            if (clean)
                              VideoCompactIconButton(
                                key: const ValueKey(
                                  'video-series-exit-fullscreen',
                                ),
                                icon: PixelIcon(
                                  t.icons.fullscreenExit,
                                  size: p.chromeIconSize,
                                  color: p.foreground,
                                  shadows: p.iconShadows,
                                ),
                                label: '退出全屏',
                                onTap: _exitCleanLevel,
                              )
                            else
                              VideoCompactIconButton(
                                key: const ValueKey('video-series-clear'),
                                icon: VideoGlyphIcon(
                                  kind: _level == VideoClearLevel.full
                                      ? VideoGlyphKind.clearToLean
                                      : VideoGlyphKind.clearToClean,
                                  size: p.chromeIconSize,
                                  color: p.foreground,
                                  shadows: p.iconShadows,
                                ),
                                label: '清屏',
                                onTap: _cycleClearLevel,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ];
  }
}
