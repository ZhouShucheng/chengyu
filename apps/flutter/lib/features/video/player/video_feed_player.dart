import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';
import 'video_player_panels.dart';

/// 竖滑视频播放器：一屏一部剧，上下滑换剧。
///
/// 同时只保留当前一项的播放控制器；切页先释放旧的再打开新的。
/// 手势分工：上下滑归 `PageView`，tap / 双击 / 水平拖 / 长按归这里，
/// 因此不做垂直拖亮度音量（那会和翻页抢手势）。
class VideoFeedPlayer extends StatefulWidget {
  const VideoFeedPlayer({
    super.key,
    required this.session,
    required this.prefs,
    this.system,
    this.share,
    this.embedded = false,
    this.active = true,
    this.bottomInset = 0,
    this.onHome,
    this.onSearch,
    this.onOpenSource,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final PlayerSystem? system;
  final MediaShare? share;

  /// true 表示嵌在视频 tab 里；false 表示独立路由（下载历史 / 本地视频库）。
  final bool embedded;
  final bool active;

  /// 底部 tab 栏占用的高度（嵌入式时进度条要在它上面）。
  final double bottomInset;

  /// 回视频首页；独立路由时为 null，顶部换成返回键。
  final VoidCallback? onHome;
  final VoidCallback? onSearch;
  final VoidCallback? onOpenSource;

  @override
  State<VideoFeedPlayer> createState() => _VideoFeedPlayerState();
}

class _VideoFeedPlayerState extends State<VideoFeedPlayer>
    with WidgetsBindingObserver {
  static const Duration _autoHide = Duration(seconds: 3);
  static const Duration _hudHold = Duration(milliseconds: 900);

  late final PageController _pageController;
  late final PlayerSystem _system;
  late final MediaShare _share;

  VideoFeedSession get session => widget.session;

  int _page = 0;
  bool _syncing = false;
  bool _chromeVisible = true;
  bool _clearScreen = false;
  Timer? _hideTimer;
  String? _hud;
  Timer? _hudTimer;
  Duration _dragBase = Duration.zero;
  double _dragWidth = 1;
  double _dragDx = 0;
  bool _dragging = false;
  double? _boostRestore;
  bool _landscape = false;
  Duration? _sleepRemaining;
  DateTime? _sleepEndsAt;
  Timer? _sleepTicker;

  @override
  void initState() {
    super.initState();
    _system = widget.system ?? createPlayerSystem();
    _share = widget.share ?? createMediaShare();
    _page = session.index;
    _pageController = PageController(initialPage: _page);
    session.addListener(_onSessionChanged);
    WidgetsBinding.instance.addObserver(this);
    _restartAutoHide();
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
    }
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionChanged);
      widget.session.addListener(_onSessionChanged);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(session.pause());
    }
  }

  @override
  void dispose() {
    session.removeListener(_onSessionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _sleepTicker?.cancel();
    _pageController.dispose();
    if (_landscape) {
      unawaited(_restoreOrientation());
    }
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
    setState(() {});
  }

  void _onPageChanged(int page) {
    _page = page;
    if (_syncing) return;
    unawaited(session.jumpTo(page, play: true));
    _revealChrome();
  }

  void _revealChrome() {
    if (_clearScreen) return;
    setState(() => _chromeVisible = true);
    _restartAutoHide();
  }

  void _restartAutoHide() {
    _hideTimer?.cancel();
    if (!session.playing) return;
    _hideTimer = Timer(_autoHide, () {
      if (!mounted || !session.playing) return;
      setState(() => _chromeVisible = false);
    });
  }

  void _toggleChrome() {
    if (_clearScreen) {
      setState(() {
        _clearScreen = false;
        _chromeVisible = true;
      });
      _restartAutoHide();
      return;
    }
    if (_chromeVisible) {
      _hideTimer?.cancel();
      setState(() => _chromeVisible = false);
    } else {
      _revealChrome();
    }
  }

  void _showHud(String text) {
    _hudTimer?.cancel();
    setState(() => _hud = text);
    _hudTimer = Timer(_hudHold, () {
      if (mounted) setState(() => _hud = null);
    });
  }

  Future<void> _seekBy(int seconds) async {
    if (seconds < 0 && session.position == Duration.zero) return;
    final target = session.position + Duration(seconds: seconds);
    await session.seek(target);
    _showHud(seconds < 0 ? '-${seconds.abs()} 秒' : '+$seconds 秒');
  }

  void _dragStart(DragStartDetails details) {
    _dragging = true;
    _dragBase = session.position;
    _dragDx = 0;
    _dragWidth = math.max(1.0, context.size?.width ?? 1.0);
    _hideTimer?.cancel();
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
    _restartAutoHide();
  }

  void _boostStart(LongPressStartDetails details) {
    if (_boostRestore != null) return;
    _boostRestore = widget.prefs.speed;
    unawaited(session.setSpeed(2));
    _showHud('2x 倍速中');
  }

  void _boostEnd(LongPressEndDetails details) {
    final restore = _boostRestore;
    _boostRestore = null;
    if (restore == null) return;
    unawaited(session.setSpeed(restore));
    _showHud('${_speedLabel(restore)} 倍速');
  }

  Future<void> _openMore() async {
    _hideTimer?.cancel();
    await showVideoMorePanel(
      context: context,
      session: session,
      prefs: widget.prefs,
      system: _system,
      localSource: session.currentSeries?.sourceLabel != '红果短剧',
      sleepMinutes: widget.prefs.sleepTimerMinutes,
      sleepRemaining: _sleepRemaining,
      onSleepTimerChanged: _applySleepTimer,
      onLandscape: () => unawaited(_enterLandscape()),
      onClearScreen: () {
        setState(() {
          _clearScreen = true;
          _chromeVisible = false;
        });
      },
      onShowInfo: () => unawaited(_showInfo()),
    );
    if (mounted) _restartAutoHide();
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
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (!mounted) return;
    setState(() {
      _landscape = true;
      _chromeVisible = false;
      _clearScreen = false;
    });
  }

  Future<void> _exitLandscape() async {
    await _restoreOrientation();
    if (!mounted) return;
    setState(() {
      _landscape = false;
      _chromeVisible = true;
    });
    _restartAutoHide();
  }

  Future<void> _restoreOrientation() async {
    await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  String _speedLabel(double speed) {
    final text = speed.toStringAsFixed(2);
    return '${text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}x';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final series = session.currentSeries;
    final showChrome =
        !_clearScreen && _chromeVisible && !_landscape && series != null;
    return PopScope(
      canPop: !_landscape,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _landscape) unawaited(_exitLandscape());
      },
      child: ColoredBox(
        color: p.background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleChrome,
              onDoubleTapDown: (details) {
                _doubleTapLeft =
                    details.localPosition.dx <
                    MediaQuery.sizeOf(context).width / 2;
              },
              onDoubleTap: () => unawaited(_seekBy(_doubleTapLeft ? -10 : 10)),
              onLongPressStart: _boostStart,
              onLongPressEnd: _boostEnd,
              onHorizontalDragStart: _dragStart,
              onHorizontalDragUpdate: _dragUpdate,
              onHorizontalDragEnd: _dragEnd,
              child: PageView.builder(
                key: const ValueKey('video-feed-pages'),
                scrollDirection: Axis.vertical,
                controller: _pageController,
                itemCount: session.queue.length,
                onPageChanged: _onPageChanged,
                itemBuilder: (context, index) => _buildPage(context, index),
              ),
            ),
            if (_landscape)
              Positioned(
                right: t.metrics.md,
                top: t.metrics.md,
                child: SafeArea(
                  child: _FeedIconButton(
                    icon: t.icons.fullscreenExit,
                    label: '退出全屏',
                    onTap: () => unawaited(_exitLandscape()),
                  ),
                ),
              ),
            if (showChrome) _buildChrome(context, t, series),
            if (_hud != null)
              IgnorePointer(
                child: Center(
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: t.metrics.lg,
                      vertical: t.metrics.sm,
                    ),
                    decoration: BoxDecoration(
                      color: p.hudBackground,
                      borderRadius: t.metrics.chipRadius,
                    ),
                    child: Text(
                      _hud!,
                      style: t.type.label.copyWith(color: p.hudForeground),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool _doubleTapLeft = false;

  Widget _buildPage(BuildContext context, int index) {
    final series = session.queue[index];
    final current = index == session.index;
    final t = context.tokens;
    return ColoredBox(
      key: ValueKey('video-feed-page-$index'),
      color: t.player.background,
      child: current
          ? _buildSurface(context)
          : _buildPlaceholder(context, series),
    );
  }

  Widget _buildSurface(BuildContext context) {
    final t = context.tokens;
    if (session.status == VideoFeedStatus.error) {
      return _buildError(context);
    }
    final controller = session.controller;
    if (controller == null) {
      return Center(
        child: Text(
          '加载中…',
          style: t.type.caption.copyWith(color: t.player.muted),
        ),
      );
    }
    final view = controller.buildVideoView(context);
    final aspect = controller.aspectRatio;
    if (aspect == null || aspect <= 0) return view;
    switch (widget.prefs.fit) {
      case VideoFitMode.contain:
        return Center(
          child: AspectRatio(aspectRatio: aspect, child: view),
        );
      case VideoFitMode.cover:
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(width: aspect * 1000, height: 1000, child: view),
          ),
        );
      case VideoFitMode.stretch:
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(width: aspect * 1000, height: 1000, child: view),
          ),
        );
    }
  }

  Widget _buildPlaceholder(BuildContext context, VideoSeries series) {
    final t = context.tokens;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PixelIcon(
            t.icons.movie,
            size: t.metrics.actionButtonHeight,
            color: t.player.muted,
          ),
          SizedBox(height: t.metrics.md),
          Text(
            series.title,
            style: t.type.heading.copyWith(color: t.player.foreground),
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildError(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.metrics.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(
              t.icons.info,
              size: t.metrics.actionButtonHeight,
              color: t.player.error,
            ),
            SizedBox(height: t.metrics.md),
            Text(
              session.error ?? '播放失败了。',
              style: t.type.body.copyWith(color: t.player.foreground),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: t.metrics.lg),
            PixelButton(
              label: '重试',
              compact: true,
              onTap: () => unawaited(session.retry()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChrome(BuildContext context, ThemeTokens t, VideoSeries series) {
    final p = t.player;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: Column(
            children: [
              Container(
                height: t.metrics.homeHeaderHeight * 2,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [p.topScrim, Colors.transparent],
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: t.metrics.sm,
          right: t.metrics.sm,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.only(top: t.metrics.sm),
              child: Row(
                children: [
                  _FeedIconButton(
                    key: const ValueKey('video-feed-home'),
                    icon: widget.onHome != null
                        ? t.icons.home
                        : t.icons.arrowBack,
                    label: widget.onHome != null ? '视频首页' : '返回',
                    onTap:
                        widget.onHome ?? () => Navigator.of(context).maybePop(),
                  ),
                  SizedBox(width: t.metrics.md),
                  Expanded(
                    child: Text(
                      series.sourceLabel,
                      style: t.type.label.copyWith(color: p.foreground),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.onSearch != null)
                    _FeedIconButton(
                      icon: t.icons.search,
                      label: '搜索',
                      onTap: widget.onSearch!,
                    ),
                  SizedBox(width: t.metrics.xs),
                  _FeedIconButton(
                    key: const ValueKey('video-feed-source'),
                    icon: t.icons.tune,
                    label: '推荐源',
                    onTap: widget.onOpenSource,
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: t.metrics.sm,
          bottom: t.metrics.tabBarHeight * 2,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _FeedRailButton(
                key: const ValueKey('video-feed-favorite'),
                icon: session.isFavorite
                    ? t.icons.favoriteFilled
                    : t.icons.favorite,
                label: session.isFavorite ? '取消收藏' : '收藏',
                onTap: () => unawaited(_toggleFavorite()),
              ),
              SizedBox(height: t.metrics.md),
              _FeedRailButton(
                key: const ValueKey('video-feed-share'),
                icon: t.icons.share,
                label: '分享',
                onTap: () => unawaited(_shareCurrent()),
              ),
              SizedBox(height: t.metrics.md),
              _FeedRailButton(
                key: const ValueKey('video-feed-more'),
                icon: t.icons.more,
                label: '更多',
                onTap: () => unawaited(_openMore()),
              ),
            ],
          ),
        ),
        Positioned(
          left: t.metrics.md,
          right: t.metrics.tabBarHeight * 1.6,
          bottom: widget.bottomInset + t.metrics.md,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (series.episodeCount > 1)
                Padding(
                  padding: EdgeInsets.only(bottom: t.metrics.xs),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => unawaited(_openEpisodes()),
                    child: PixelChip(label: '共 ${series.episodeCount} 集 · 选集'),
                  ),
                ),
              Text(
                series.title,
                style: t.type.heading.copyWith(color: p.foreground),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (series.subtitle.isNotEmpty) ...[
                SizedBox(height: t.metrics.xs),
                Text(
                  series.subtitle,
                  style: t.type.caption.copyWith(color: p.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              SizedBox(height: t.metrics.sm),
              _buildProgress(context, t),
              if (session.queue.length > 1 && session.index == 0) ...[
                SizedBox(height: t.metrics.xs),
                Text('上滑看下一个', style: t.type.caption.copyWith(color: p.muted)),
              ],
            ],
          ),
        ),
        if (!session.playing && session.status == VideoFeedStatus.ready)
          Center(
            child: GestureDetector(
              key: const ValueKey('video-feed-play'),
              behavior: HitTestBehavior.opaque,
              onTap: () => unawaited(session.togglePlay()),
              child: Container(
                width: t.metrics.actionButtonHeight,
                height: t.metrics.actionButtonHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.surface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: p.foreground,
                    width: t.metrics.border,
                  ),
                ),
                child: PixelIcon(
                  session.completed ? t.icons.replay10 : t.icons.playRounded,
                  size: t.metrics.icon * 2,
                  color: p.foreground,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildProgress(BuildContext context, ThemeTokens t) {
    final p = t.player;
    final duration = session.duration;
    final ratio = duration > Duration.zero
        ? (session.position.inMilliseconds / duration.inMilliseconds).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: t.metrics.badgeRadius ?? BorderRadius.zero,
          child: SizedBox(
            height: t.metrics.progressHeight / 2,
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: p.track)),
                FractionallySizedBox(
                  widthFactor: ratio,
                  child: ColoredBox(color: p.played),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: t.metrics.xs),
        Row(
          children: [
            Text(
              formatVideoClock(session.position),
              style: t.type.micro.copyWith(color: p.muted),
            ),
            const Spacer(),
            Text(
              formatVideoClock(duration),
              style: t.type.micro.copyWith(color: p.muted),
            ),
          ],
        ),
      ],
    );
  }
}

class _FeedIconButton extends StatelessWidget {
  const _FeedIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: t.metrics.buttonHeight,
          height: t.metrics.buttonHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: t.metrics.buttonRadius,
            border: Border.all(color: p.surfaceAlt, width: t.metrics.border),
          ),
          child: PixelIcon(icon, size: t.metrics.icon, color: p.foreground),
        ),
      ),
    );
  }
}

class _FeedRailButton extends StatelessWidget {
  const _FeedRailButton({
    super.key,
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
    final p = t.player;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: t.metrics.actionButtonHeight,
          height: t.metrics.actionButtonHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.surface,
            shape: BoxShape.circle,
            border: Border.all(color: p.surfaceAlt, width: t.metrics.border),
          ),
          child: PixelIcon(
            icon,
            size: t.metrics.icon + t.metrics.xs,
            color: p.foreground,
          ),
        ),
      ),
    );
  }
}
