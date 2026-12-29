import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';
import 'video_player_panels.dart';
import 'video_player_widgets.dart';

/// 竖屏清屏等级：完整（图1）→ 精简（图2）→ 全清（只剩视频）。
enum _SeriesClearLevel { full, lean, clean }

/// 默认竖屏整剧播放器：除推荐流外的所有视频入口都走这里。
///
/// - 一进入锁竖屏 + 沉浸式，不按片源比例自动旋转。
/// - 竖屏三级清屏循环；等级 1、2 单击暂停 / 继续，等级 3 单击只弹「退出全屏」。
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
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final PlayerSystem? system;
  final MediaShare? share;

  /// 从推荐流进入时为 true：退出整剧页要回到推荐流的竖屏，而不是放开旋转。
  final bool keepPortraitOnExit;

  @override
  State<VideoSeriesPlayer> createState() => _VideoSeriesPlayerState();
}

class _VideoSeriesPlayerState extends State<VideoSeriesPlayer>
    with WidgetsBindingObserver {
  static const Duration _landscapeAutoHide = Duration(seconds: 3);
  static const Duration _hudHold = Duration(milliseconds: 900);
  static const Duration _episodeHudHold = Duration(seconds: 1);

  late final PageController _pageController;
  late final PlayerSystem _system;
  late final MediaShare _share;

  VideoFeedSession get session => widget.session;

  int _episodePage = 0;
  bool _syncing = false;
  _SeriesClearLevel _level = _SeriesClearLevel.full;
  bool _exitPrompt = false;
  bool _landscape = false;
  bool _landscapeControls = true;
  bool _scrubbing = false;
  bool _interacting = false;
  bool _wasPlaying = false;
  Timer? _landscapeHideTimer;
  String? _hud;
  Timer? _hudTimer;
  Duration _dragBase = Duration.zero;
  double _dragWidth = 1;
  double _dragDx = 0;
  bool _dragging = false;
  double? _boostRestore;
  bool _doubleTapLeft = false;
  Duration? _sleepRemaining;
  DateTime? _sleepEndsAt;
  Timer? _sleepTicker;
  late int _lastEpisode;

  @override
  void initState() {
    super.initState();
    _system = widget.system ?? createPlayerSystem();
    _share = widget.share ?? createMediaShare();
    _episodePage = session.episodeIndex;
    _lastEpisode = session.episodeIndex;
    _pageController = PageController(initialPage: _episodePage);
    session.addListener(_onSessionChanged);
    WidgetsBinding.instance.addObserver(this);
    _wasPlaying = session.playing;
    unawaited(_system.lockPortrait());
    unawaited(_system.setImmersive(true));
    if (widget.prefs.sleepTimerMinutes > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _startSleepCountdown(widget.prefs.sleepTimerMinutes);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(session.pause());
    }
  }

  Future<void> _restoreSystemOnExit() async {
    await _system.setImmersive(false);
    if (widget.keepPortraitOnExit) {
      await _system.lockPortrait();
    } else {
      await _system.restoreOrientation();
    }
  }

  @override
  void dispose() {
    session.removeListener(_onSessionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _landscapeHideTimer?.cancel();
    _hudTimer?.cancel();
    _sleepTicker?.cancel();
    _pageController.dispose();
    unawaited(_restoreSystemOnExit());
    unawaited(_system.resetBrightness().catchError((Object _) {}));
    super.dispose();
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
    if (status == VideoFeedStatus.error) {
      _landscapeHideTimer?.cancel();
      _landscapeControls = true;
      return;
    }
    if (playing) {
      if (_landscapeControls) _restartLandscapeHide();
      return;
    }
    if (stopped) {
      final series = session.currentSeries;
      final autoNext =
          session.completed &&
          series != null &&
          session.episodeIndex < series.episodeCount - 1;
      if (!autoNext) {
        _landscapeHideTimer?.cancel();
        _landscapeControls = true;
      }
    }
  }

  void _onPageChanged(int page) {
    _episodePage = page;
    if (_syncing) return;
    if (page == session.episodeIndex) return;
    unawaited(session.setEpisode(page));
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
      setState(() {
        _landscapeControls = false;
        _exitPrompt = false;
      });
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
    if (!_landscape) return;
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
    if (_landscape) {
      _toggleLandscapeControls();
      return;
    }
    if (_level == _SeriesClearLevel.clean) {
      if (!_exitPrompt) setState(() => _exitPrompt = true);
      return;
    }
    unawaited(session.togglePlay());
  }

  void _cycleClearLevel() {
    if (_landscape) return;
    setState(() {
      _exitPrompt = false;
      _level = switch (_level) {
        _SeriesClearLevel.full => _SeriesClearLevel.lean,
        _SeriesClearLevel.lean => _SeriesClearLevel.clean,
        _SeriesClearLevel.clean => _SeriesClearLevel.full,
      };
    });
  }

  void _exitCleanMode() {
    setState(() {
      _exitPrompt = false;
      _level = _SeriesClearLevel.full;
    });
  }

  void _showHud(String text, {Duration duration = _hudHold}) {
    _hudTimer?.cancel();
    setState(() => _hud = text);
    _hudTimer = Timer(duration, () {
      if (mounted) setState(() => _hud = null);
    });
  }

  Future<void> _seekBy(int seconds) async {
    if (seconds < 0 && session.position == Duration.zero) return;
    final target = session.position + Duration(seconds: seconds);
    await session.seek(target);
    _showHud(seconds < 0 ? '-${seconds.abs()} 秒' : '+$seconds 秒');
    if (_landscape) _landscapeTouch();
  }

  void _dragStart(DragStartDetails details) {
    _dragging = true;
    _dragBase = session.position;
    _dragDx = 0;
    _dragWidth = math.max(1.0, context.size?.width ?? 1.0);
    _landscapeHideTimer?.cancel();
  }

  void _dragUpdate(DragUpdateDetails details) {
    _dragDx += details.delta.dx;
    final total = session.duration;
    final span = total > Duration.zero ? total : const Duration(minutes: 2);
    final delta = Duration(
      milliseconds: (span.inMilliseconds * _dragDx / _dragWidth).round(),
    );
    final target = _dragBase + delta;
    _showHud(
      '${formatVideoClock(target < Duration.zero ? Duration.zero : target)} / '
      '${formatVideoClock(total)}',
    );
  }

  Future<void> _dragEnd(DragEndDetails details) async {
    if (!_dragging) return;
    _dragging = false;
    final total = session.duration;
    final span = total > Duration.zero ? total : const Duration(minutes: 2);
    final delta = Duration(
      milliseconds: (span.inMilliseconds * _dragDx / _dragWidth).round(),
    );
    await session.seek(_dragBase + delta);
    if (_landscape) _restartLandscapeHide();
  }

  void _boostStart(LongPressStartDetails details) {
    if (_boostRestore != null) return;
    _boostRestore = widget.prefs.speed;
    unawaited(session.setSpeed(2));
    _showHud('2x 倍速中');
    if (_landscape) _landscapeHideTimer?.cancel();
  }

  void _boostEnd(LongPressEndDetails details) {
    final restore = _boostRestore;
    _boostRestore = null;
    if (restore == null) return;
    unawaited(session.setSpeed(restore));
    _showHud('${videoSpeedLabel(restore)} 倍速');
    if (_landscape) _restartLandscapeHide();
  }

  Future<void> _openMore() async {
    _landscapeHideTimer?.cancel();
    if (_landscape && !_landscapeControls) {
      setState(() => _landscapeControls = true);
    }
    await showVideoMorePanel(
      context: context,
      session: session,
      prefs: widget.prefs,
      system: _system,
      localSource: session.currentSeries?.sourceLabel != '红果短剧',
      sleepMinutes: widget.prefs.sleepTimerMinutes,
      sleepRemaining: _sleepRemaining,
      onSleepTimerChanged: _applySleepTimer,
      onShowInfo: () => unawaited(_showInfo()),
    );
    if (!mounted) return;
    if (_landscape) _landscapeTouch();
  }

  Future<void> _openEpisodes() async {
    final series = session.currentSeries;
    if (series == null || series.episodeCount <= 1) return;
    await showVideoEpisodeSheet(
      context: context,
      series: series,
      current: session.episodeIndex,
      onSelected: (index) => unawaited(session.setEpisode(index)),
    );
    if (mounted && _landscape) _landscapeTouch();
  }

  Future<void> _showInfo() async {
    final series = session.currentSeries;
    if (series == null) return;
    final rows = <(String, String)>[
      ('名称', series.title),
      if ((series.folder ?? '').isNotEmpty) ('文件夹', series.folder!),
      if (series.duration > Duration.zero)
        ('时长', formatVideoClock(series.duration)),
      if (series.resolutionLabel.isNotEmpty) ('分辨率', series.resolutionLabel),
      ('位置', series.location.isContentUri ? '系统媒体库' : series.location.value),
    ];
    await showPixelDialog<void>(
      context: context,
      title: '文件信息',
      actions: const [PixelDialogAction<void>(label: '关闭')],
      body: (dialogContext) {
        final t = dialogContext.tokens;
        return Column(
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
                      width: t.metrics.selectAllButton,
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
        );
      },
    );
  }

  Future<void> _shareCurrent() async {
    final series = session.currentSeries;
    if (series == null) return;
    if (!_share.supported) {
      showPixelToast(context, '当前平台不支持分享文件');
      return;
    }
    try {
      await _share.shareFile(series.location, title: series.title);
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
    _sleepTicker?.cancel();
    _sleepTicker = null;
    _sleepEndsAt = null;
    if (minutes <= 0) {
      if (mounted) setState(() => _sleepRemaining = null);
      return;
    }
    _startSleepCountdown(minutes);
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
    if (_landscape) return;
    _landscapeHideTimer?.cancel();
    await _system.lockLandscape();
    await _system.setImmersive(true);
    if (!mounted) return;
    setState(() {
      _landscape = true;
      _landscapeControls = true;
      _scrubbing = false;
      _interacting = false;
      _exitPrompt = false;
      _wasPlaying = session.playing;
    });
    _restartLandscapeHide();
  }

  Future<void> _exitLandscape() async {
    if (!_landscape) return;
    _landscapeHideTimer?.cancel();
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

  double? _pillTop(BuildContext context, BoxConstraints constraints) {
    if (_level == _SeriesClearLevel.clean ||
        !isLandscapeVideoAspect(session.aspectRatio)) {
      return null;
    }
    final t = context.tokens;
    final aspect = session.aspectRatio!;
    final videoHeight = constraints.maxWidth / aspect;
    final top = (constraints.maxHeight - videoHeight) / 2 + videoHeight;
    final belowVideo = top + t.metrics.sm;
    final bottomReserve =
        MediaQuery.paddingOf(context).bottom + t.metrics.tabBarHeight * 2.4;
    final maxTop = constraints.maxHeight - bottomReserve;
    final minTop = t.metrics.homeHeaderHeight * 2;
    return belowVideo.clamp(minTop, math.max(minTop, maxTop));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final series = session.currentSeries;
    return PopScope(
      canPop: !_landscape,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _landscape) unawaited(_exitLandscape());
      },
      child: ColoredBox(
        color: p.background,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final pillTop = !_landscape && series != null
                ? _pillTop(context, constraints)
                : null;
            final pageCount = series == null ? 1 : series.episodeCount;
            return Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _handleSurfaceTap,
                  onDoubleTapDown: (details) {
                    _doubleTapLeft =
                        details.localPosition.dx <
                        MediaQuery.sizeOf(context).width / 2;
                  },
                  onDoubleTap: () =>
                      unawaited(_seekBy(_doubleTapLeft ? -10 : 10)),
                  onLongPressStart: _boostStart,
                  onLongPressEnd: _boostEnd,
                  onHorizontalDragStart: _dragStart,
                  onHorizontalDragUpdate: _dragUpdate,
                  onHorizontalDragEnd: _dragEnd,
                  child: PageView.builder(
                    key: const ValueKey('video-series-pages'),
                    scrollDirection: Axis.vertical,
                    physics: pageCount > 1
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
                              )
                            : VideoPagePlaceholder(series: series),
                      );
                    },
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
                if (!_landscape && series != null)
                  ..._buildPortraitChrome(context, t, series),
                if (_landscape && _landscapeControls && series != null)
                  VideoLandscapeOverlay(
                    session: session,
                    title: series.title,
                    episodeLabel: series.episodeCount > 1
                        ? '第 ${session.episodeIndex + 1} 集'
                        : null,
                    onExit: () => unawaited(_exitLandscape()),
                    onMore: () => unawaited(_openMore()),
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
                if (!_landscape &&
                    series != null &&
                    _level != _SeriesClearLevel.clean &&
                    !_scrubbing &&
                    !_interacting &&
                    _showCenterPlay)
                  Center(
                    child: VideoCenterPlayButton(
                      key: const ValueKey('video-series-play'),
                      replay: session.completed,
                    ),
                  ),
                if (!_landscape &&
                    _level == _SeriesClearLevel.clean &&
                    _exitPrompt)
                  _buildExitPrompt(context, t),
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

  List<Widget> _buildPortraitChrome(
    BuildContext context,
    ThemeTokens t,
    VideoSeries series,
  ) {
    final p = t.player;
    final showTop = _level != _SeriesClearLevel.clean;
    final showBottom = _level != _SeriesClearLevel.clean;
    final title = series.episodeCount > 1
        ? '第 ${session.episodeIndex + 1} 集'
        : series.title;
    return [
      if (showTop && showBottom)
        VideoPortraitScrims(
          topHeight: p.topScrimHeight,
          bottomHeight: p.bottomScrimHeight,
        ),
      if (showTop && !_scrubbing)
        Positioned(
          key: const ValueKey('video-series-top'),
          left: t.metrics.sm,
          right: t.metrics.sm,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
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
                    child: Text(
                      title,
                      style: p.type.heading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  VideoChromeButton(
                    key: const ValueKey('video-series-speed'),
                    icon: t.icons.speed,
                    label: '倍速',
                    labelText: widget.prefs.speed == 1
                        ? '倍速'
                        : videoSpeedLabel(widget.prefs.speed),
                    showLabel: true,
                    onTap: () => unawaited(_openMore()),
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
      if (_level == _SeriesClearLevel.full && !_scrubbing)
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
          bottom: t.metrics.md,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_level == _SeriesClearLevel.full)
                  IgnorePointer(
                    ignoring: _scrubbing,
                    child: Opacity(
                      opacity: _scrubbing ? 0 : 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            series.title,
                            style: p.type.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (series.subtitle.isNotEmpty) ...[
                            SizedBox(height: t.metrics.xs),
                            VideoPlayerTag(series.subtitle, style: p.type.meta),
                          ],
                          SizedBox(height: t.metrics.sm),
                        ],
                      ),
                    ),
                  ),
                VideoSeekBar(
                  key: const ValueKey('video-series-seek'),
                  session: session,
                  onInteracting: _setInteracting,
                  onScrubbingChanged: _setScrubbing,
                ),
                SizedBox(height: t.metrics.sm),
                IgnorePointer(
                  ignoring: _scrubbing,
                  child: Opacity(
                    opacity: _scrubbing ? 0 : 1,
                    child: Row(
                      children: [
                        if (series.episodeCount > 1)
                          Expanded(
                            child: GestureDetector(
                              key: const ValueKey('video-series-episodes'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => unawaited(_openEpisodes()),
                              child: Container(
                                height: t.metrics.buttonHeight,
                                padding: EdgeInsets.symmetric(
                                  horizontal: t.metrics.md,
                                ),
                                decoration: BoxDecoration(
                                  color: p.surface,
                                  borderRadius: t.metrics.panelRadius,
                                  border: Border.all(
                                    color: p.surfaceAlt,
                                    width: t.metrics.border,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '选集 · 共 ${series.episodeCount} 集',
                                        style: p.type.chromeLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    PixelIcon(
                                      t.icons.expandMore,
                                      size: p.chromeIconSize - t.metrics.xs,
                                      color: p.foreground,
                                      shadows: p.iconShadows,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        else
                          const Spacer(),
                        if (series.episodeCount > 1)
                          SizedBox(width: t.metrics.sm),
                        VideoChromeButton.custom(
                          key: const ValueKey('video-series-clear'),
                          icon: VideoGlyphIcon(
                            kind: _level == _SeriesClearLevel.full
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
              ],
            ),
          ),
        ),
    ];
  }

  Widget _buildExitPrompt(BuildContext context, ThemeTokens t) {
    final p = t.player;
    return Positioned.fill(
      child: GestureDetector(
        key: const ValueKey('video-series-exit-prompt'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _exitPrompt = false),
        child: ColoredBox(
          color: p.background.withValues(alpha: 0.55),
          child: Center(
            child: GestureDetector(
              key: const ValueKey('video-series-exit-fullscreen'),
              behavior: HitTestBehavior.opaque,
              onTap: _exitCleanMode,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: t.metrics.lg,
                  vertical: t.metrics.md,
                ),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: t.metrics.panelRadius,
                  border: Border.all(
                    color: p.foreground,
                    width: t.metrics.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PixelIcon(
                      t.icons.fullscreenExit,
                      size: t.metrics.icon,
                      color: p.foreground,
                    ),
                    SizedBox(width: t.metrics.sm),
                    Text('退出全屏', style: p.type.chromeLabel),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
