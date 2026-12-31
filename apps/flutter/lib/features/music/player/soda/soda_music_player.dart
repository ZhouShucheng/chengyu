import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/ui.dart';
import '../../../../capabilities/system/system_navigation.dart';
import '../../../platform_login/platform_login_page.dart';
import '../../session/music_cover_color.dart';
import '../../session/music_format.dart';
import '../../session/music_lyrics.dart';
import '../../session/music_recommendation_controller.dart';
import '../../session/music_session.dart';
import '../../session/music_track.dart';
import '../../session/bilibili_account_library_controller.dart';
import '../../session/youtube_account_library_controller.dart';
import '../../session/netease_account_library_controller.dart';
import '../../session/qq_account_library_controller.dart';
import '../../session/soda_account_library_controller.dart';
import '../../widgets/music_artwork.dart';
import '../../widgets/bilibili_account_dialogs.dart';
import '../../widgets/youtube_account_dialogs.dart';
import '../../widgets/netease_account_dialogs.dart';
import '../../widgets/qq_account_dialogs.dart';
import '../../widgets/soda_account_dialogs.dart';
import '../shared/music_player_style.dart';
import '../shared/music_player_source_picker.dart';
import '../shared/music_player_widgets.dart';
import 'soda_lyrics_widgets.dart';

/// 仿汽水音乐：全屏竖向滑动播放器。
///
/// 向上滑切下一首、向下滑切上一首，沿用会话的四态播放模式；feed 就是当前会话队列，
/// 不伪造在线推荐。整页背景由曲目封面主色派生并随滑动整屏切换；
/// 封面下依次是两行真实歌词、歌名与续播 / 跳过 / 错误提示；汽水曲目可点按歌词打开
/// 全屏歌词面板，本地 / 自定义曲目不显示歌词区。
class SodaMusicPlayerBody extends StatefulWidget {
  const SodaMusicPlayerBody({
    super.key,
    required this.session,
    required this.palette,
    required this.notice,
    required this.embedded,
    this.active = true,
    this.bottomOverlayInset = 0,
    required this.onCollapse,
    required this.onOpenLibrary,
    required this.onOpenSearch,
    required this.onOpenLocal,
    required this.onOpenDownloaded,
    this.recommendations,
    this.sodaLibrary,
    this.onOpenRecommendationSettings,
    this.onOpenSourcePicker,
    required this.onOpenLyrics,
    required this.onOpenMore,
    required this.onShowPlaceholder,
    required this.onToggleMode,
  });

  final MusicPlaybackSession session;
  final MusicPlayerPalette palette;

  /// 当前播放提示（续播、跳过、占位等），显示在歌手下方。
  final String? notice;

  /// true 表示嵌在底部「音乐」tab 里（无路由收起、显示音乐库入口）。
  final bool embedded;

  /// 嵌在音乐 tab 时是否真正可见（当前选中音乐 tab 且没有二级页面遮挡）。
  final bool active;

  /// 嵌在仿汽水音乐 tab 时底部被普通播放器迷你条占用的高度。
  final double bottomOverlayInset;
  final VoidCallback onCollapse;
  final VoidCallback onOpenLibrary;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenLocal;
  final VoidCallback? onOpenDownloaded;
  final MusicRecommendationController? recommendations;
  final SodaAccountLibraryController? sodaLibrary;
  final VoidCallback? onOpenRecommendationSettings;
  final VoidCallback? onOpenSourcePicker;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenMore;
  final VoidCallback onShowPlaceholder;
  final VoidCallback onToggleMode;

  @override
  State<SodaMusicPlayerBody> createState() => _SodaMusicPlayerBodyState();
}

class _SodaMusicPlayerBodyState extends State<SodaMusicPlayerBody> {
  MusicPlaybackSession get session => widget.session;

  late PageController _controller;
  int _lastPage = 0;
  int _knownLength = 0;
  double _overscroll = 0;
  bool _wrapping = false;
  double? _dragFraction;
  bool _autoStartRequested = false;

  int _clampPage(int index, int length) {
    if (length <= 0) return 0;
    return index.clamp(0, length - 1);
  }

  @override
  void initState() {
    super.initState();
    _knownLength = session.queue.length;
    _lastPage = _clampPage(session.index, _knownLength);
    _controller = PageController(initialPage: _lastPage);
    session.addListener(_onSessionChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoStart());
  }

  void _maybeAutoStart() {
    if (!mounted || !widget.embedded || !widget.active) return;
    final rec = widget.recommendations;
    if (rec == null || !rec.ready) return;
    if (!rec.configured) {
      // 自定义源未配置完整时不自动加载；补全配置后也不在后台突然启动，
      // 等用户点按「为你推荐」或重新进入音乐 tab。
      _autoStartRequested = true;
      return;
    }
    // 已经是当前来源的推荐流时保留当前窗口与暂停位置。
    if (session.isFeedQueue && rec.active) {
      _autoStartRequested = true;
      return;
    }
    // 推荐流会话只承载推荐队列；旧的普通队列 / 会话快照队列丢弃并重新生成。
    if (session.hasTrack && !session.restoredFromSnapshot) {
      _autoStartRequested = true;
      return;
    }
    if (_autoStartRequested) return;
    if (rec.loading) {
      _autoStartRequested = true;
      return;
    }
    _autoStartRequested = true;
    unawaited(_startRecommendationFeed(rec));
  }

  Future<void> _startRecommendationFeed(
    MusicRecommendationController rec,
  ) async {
    // 清空旧快照 / 非推荐队列，再重新生成 9 首推荐流（普通播放器有歌时由控制器
    // 只加载暂停态，不抢播放）。
    if (session.hasTrack && !session.isFeedQueue) {
      await session.close();
      if (!mounted) return;
    }
    await rec.startFresh();
  }

  @override
  void didUpdateWidget(covariant SodaMusicPlayerBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionChanged);
      widget.session.addListener(_onSessionChanged);
      _knownLength = session.queue.length;
      _lastPage = _clampPage(session.index, _knownLength);
      _controller.dispose();
      _controller = PageController(initialPage: _lastPage);
      _autoStartRequested = false;
    }
    if (widget.active && !oldWidget.active) {
      _autoStartRequested = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoStart());
  }

  @override
  void dispose() {
    session.removeListener(_onSessionChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    final length = session.queue.length;
    if (length != _knownLength) {
      _knownLength = length;
      if (mounted) setState(() {});
    }
    if (length <= 0 || !_controller.hasClients) return;
    _syncToSession();
  }

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _syncToSession() {
    final length = session.queue.length;
    if (length <= 0 || !_controller.hasClients) return;
    final target = _clampPage(session.index, length);
    final current = (_controller.page ?? _lastPage.toDouble()).round();
    if (current == target) {
      _lastPage = target;
      return;
    }
    _lastPage = target;
    final adjacent = (target - current).abs() == 1;
    if (!adjacent || _reduceMotion) {
      _controller.jumpToPage(target);
    } else {
      final t = context.tokens;
      unawaited(
        _controller.animateToPage(
          target,
          duration: t.motion.base,
          curve: t.motion.standard,
        ),
      );
    }
  }

  void _onPageChanged(int page) {
    final length = session.queue.length;
    if (length <= 0) return;
    final previous = _lastPage;
    _lastPage = page;
    if (page == session.index) return;
    if (page > previous) {
      unawaited(_stepNext());
    } else {
      unawaited(_stepPrevious());
    }
  }

  Future<void> _stepNext() async {
    final before = session.index;
    await session.skipNext();
    if (!mounted) return;
    // 单曲循环下滑仍切下一首；无法切歌时回到当前曲目。
    if (session.index == before) _syncToSession();
  }

  Future<void> _stepPrevious() async {
    final length = session.queue.length;
    if (length <= 0) return;
    final before = session.index;
    if (session.index > 0) {
      await session.jumpTo(session.index - 1);
    } else if (!session.isFeedQueue &&
        session.playMode != MusicPlayMode.sequential &&
        length > 1) {
      await session.jumpTo(length - 1);
    }
    if (!mounted) return;
    if (session.index == before) _syncToSession();
  }

  bool _onOverscroll(OverscrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (_wrapping) return false;
    final length = session.queue.length;
    if (length <= 1) return false;
    _overscroll += notification.overscroll;
    final threshold = context.tokens.metrics.buttonHeight * 3;
    if (_overscroll >= threshold) {
      _overscroll = 0;
      if (session.index >= length - 1 &&
          !session.isFeedQueue &&
          session.playMode != MusicPlayMode.sequential) {
        unawaited(_wrapNext());
      }
      return false;
    }
    if (_overscroll <= -threshold) {
      _overscroll = 0;
      if (session.index <= 0 &&
          !session.isFeedQueue &&
          session.playMode != MusicPlayMode.sequential) {
        unawaited(_wrapPrevious());
      }
    }
    return false;
  }

  bool _onScrollEnd(ScrollEndNotification notification) {
    _overscroll = 0;
    return false;
  }

  Future<void> _wrapNext() async {
    if (_wrapping) return;
    _wrapping = true;
    await session.skipNext();
    if (mounted) _syncToSession();
    _wrapping = false;
  }

  Future<void> _wrapPrevious() async {
    if (_wrapping) return;
    _wrapping = true;
    final length = session.queue.length;
    await session.jumpTo(length - 1);
    if (mounted) _syncToSession();
    _wrapping = false;
  }

  Future<void> _seekToFraction(double fraction) async {
    final total = session.duration;
    if (total <= Duration.zero) {
      if (mounted) setState(() => _dragFraction = null);
      return;
    }
    final target = Duration(
      milliseconds: (total.inMilliseconds * fraction.clamp(0.0, 1.0)).round(),
    );
    await session.seek(target);
    if (mounted) setState(() => _dragFraction = null);
  }

  void _onProgressChanged(double value) {
    setState(() => _dragFraction = value.clamp(0.0, 1.0));
  }

  void _onProgressEnd() {
    final fraction = _dragFraction;
    if (fraction == null) return;
    unawaited(_seekToFraction(fraction));
  }

  double _captionLineHeight(ThemeTokens t) =>
      (t.type.caption.fontSize ?? 11) * (t.type.caption.height ?? 1.6);

  double _chromeTopHeight(ThemeTokens t) =>
      t.metrics.buttonHeight + t.metrics.xs * 2;

  double _chromeBottomHeight(ThemeTokens t) {
    // 仿汽水音乐 tab 内进度条属于每一页（随整屏滑动），底部只为 tab 栏留白；
    // 全屏路由仍是固定底栏（进度条 + 播放键），页面只让出固定底栏高度。
    if (widget.embedded) {
      return t.metrics.tabBarHeight + widget.bottomOverlayInset;
    }
    final progress =
        _captionLineHeight(t) + t.metrics.xs / 2 + t.soda.progressTouchHeight;
    return progress + t.metrics.sm + t.metrics.buttonHeight * 2 + t.metrics.md;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final track = session.currentTrack;
    if (track == null) {
      final bottomReserve = widget.embedded
          ? t.metrics.tabBarHeight +
                MediaQuery.paddingOf(context).bottom +
                widget.bottomOverlayInset
          : 0.0;
      return Stack(
        fit: StackFit.expand,
        children: [
          MusicPlayerBackdrop(palette: widget.palette),
          SafeArea(
            bottom: !widget.embedded,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomReserve),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTopBar(context),
                  Expanded(child: _buildEmpty(context)),
                ],
              ),
            ),
          ),
        ],
      );
    }
    final topInset = _chromeTopHeight(t);
    final bottomInset = _chromeBottomHeight(t);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: NotificationListener<OverscrollNotification>(
            onNotification: _onOverscroll,
            child: NotificationListener<ScrollEndNotification>(
              onNotification: _onScrollEnd,
              child: PageView.builder(
                key: const ValueKey('soda-feed'),
                scrollDirection: Axis.vertical,
                controller: _controller,
                itemCount: session.queue.length,
                onPageChanged: _onPageChanged,
                itemBuilder: (context, index) {
                  final length = session.queue.length;
                  if (length <= 0) return const SizedBox.shrink();
                  final item = session.queue[index];
                  final current = index == session.index;
                  final rec = widget.recommendations;
                  String? feedStatus;
                  VoidCallback? feedStatusTap;
                  if (current &&
                      rec != null &&
                      rec.active &&
                      !rec.isLocalSource) {
                    final lastIndex = length - 1;
                    if (rec.moreError != null && index >= lastIndex - 2) {
                      feedStatus = '${rec.moreError} · 点按重试';
                      feedStatusTap = () => unawaited(rec.retryMore());
                    } else if (index == lastIndex) {
                      if (rec.loadingMore) {
                        feedStatus = '正在加载更多推荐…';
                      } else if (!rec.hasMore) {
                        feedStatus = '没有更多推荐了';
                      }
                    }
                  }
                  final entryKey = session.queueEntryKeyAt(index);
                  final lyricsCapable = rec?.supportsLyricsFor(item) ?? false;
                  final lyricsState = current && lyricsCapable
                      ? rec?.lyricsFor(item)
                      : null;
                  final page = _SodaTrackPage(
                    track: item,
                    current: current,
                    session: session,
                    palette: widget.palette,
                    notice: current ? widget.notice : null,
                    feedStatus: feedStatus,
                    onFeedStatusTap: feedStatusTap,
                    lyricsCapable: lyricsCapable,
                    lyricsState: lyricsState,
                    sodaLibrary: widget.sodaLibrary,
                    onOpenLyrics: current && lyricsCapable
                        ? widget.onOpenLyrics
                        : null,
                    onRetryLyrics: current && lyricsCapable && rec != null
                        ? () => unawaited(rec.retryLyrics(item))
                        : null,
                    onShowPlaceholder: widget.onShowPlaceholder,
                    onOpenMore: widget.onOpenMore,
                  );
                  return _SodaPageBackdrop(
                    key: ValueKey('soda-page-$entryKey'),
                    entryKey: entryKey,
                    track: item,
                    child: SafeArea(
                      child: Padding(
                        padding: EdgeInsets.only(
                          top: topInset,
                          bottom: bottomInset,
                        ),
                        child: widget.embedded
                            ? Column(
                                children: [
                                  Expanded(child: page),
                                  _buildProgress(
                                    context,
                                    track: item,
                                    current: current,
                                  ),
                                  SizedBox(height: t.metrics.xs),
                                ],
                              )
                            : page,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SafeArea(bottom: false, child: _buildTopBar(context)),
        ),
        if (!widget.embedded)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildProgress(context, track: track, current: true),
                  Padding(
                    padding: EdgeInsets.only(
                      top: t.metrics.sm,
                      bottom: t.metrics.md,
                    ),
                    child: _buildPlayButton(context),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPlayButton(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    final hasError = session.error != null;
    return MusicPlayerPlayButton(
      key: const ValueKey('soda-play'),
      icon: hasError
          ? t.icons.refresh
          : (session.playing ? t.icons.pauseRounded : t.icons.playRounded),
      label: hasError ? '重试' : (session.playing ? '暂停' : '播放'),
      error: hasError,
      palette: palette,
      onTap: hasError
          ? () => unawaited(session.retry())
          : () => unawaited(session.togglePlay()),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    final rec = widget.recommendations;
    final showSource = widget.embedded && rec != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        t.metrics.sm,
        t.metrics.xs,
        t.metrics.sm,
        t.metrics.xs,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              if (widget.embedded)
                MusicPlayerIconButton(
                  key: const ValueKey('soda-library'),
                  icon: t.icons.playlist,
                  label: '音乐库',
                  color: palette.foreground,
                  onTap: widget.onOpenLibrary,
                )
              else
                MusicPlayerIconButton(
                  key: const ValueKey('soda-collapse'),
                  icon: t.icons.expandMore,
                  label: '收起',
                  color: palette.foreground,
                  onTap: widget.onCollapse,
                ),
              const Spacer(),
              if (widget.onOpenSearch != null)
                MusicPlayerIconButton(
                  key: const ValueKey('soda-search'),
                  icon: t.icons.search,
                  label: '搜索',
                  color: palette.foreground,
                  onTap: widget.onOpenSearch!,
                ),
              MusicPlayerIconButton(
                key: const ValueKey('soda-mode-toggle'),
                icon: t.icons.tune,
                label: '切换听歌模式',
                color: palette.foreground,
                onTap: widget.onToggleMode,
              ),
            ],
          ),
          if (showSource)
            MusicPlayerSourceButton(
              key: const ValueKey('soda-source-switch'),
              title: '推荐源',
              sourceName: rec.currentSourceInfo.name,
              palette: palette,
              onTap:
                  widget.onOpenSourcePicker ??
                  () => unawaited(showMusicFeedSourcePicker(context, rec)),
            ),
        ],
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: t.metrics.coverThumb * 1.4,
              height: t.metrics.coverThumb * 1.4,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: t.metrics.panelRadius,
                border: Border.all(
                  color: palette.outline,
                  width: t.metrics.border / 2,
                ),
              ),
              child: PixelIcon(
                t.icons.music,
                size: t.metrics.icon * 2,
                color: palette.muted,
              ),
            ),
            SizedBox(height: t.metrics.lg),
            Text(
              '还没有可播放的歌曲',
              key: const ValueKey('soda-empty-title'),
              style: t.type.heading.copyWith(color: palette.foreground),
            ),
            SizedBox(height: t.metrics.xs),
            Text(
              '从本地音乐或已下载音乐里选一首开始播放',
              style: t.type.caption.copyWith(color: palette.muted),
              textAlign: TextAlign.center,
            ),
            if (widget.recommendations != null) ...[
              if (widget.recommendations!.loading) ...[
                SizedBox(height: t.metrics.sm),
                Text(
                  '正在加载推荐歌曲…',
                  key: const ValueKey('soda-recommend-loading'),
                  style: t.type.caption.copyWith(color: palette.played),
                  textAlign: TextAlign.center,
                ),
              ] else if (widget.recommendations!.error != null &&
                  widget.recommendations!.status ==
                      MusicRecommendationStatus.error) ...[
                SizedBox(height: t.metrics.sm),
                Text(
                  widget.recommendations!.error!,
                  key: const ValueKey('soda-recommend-error'),
                  style: t.type.caption.copyWith(color: palette.error),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
            if (widget.onOpenLocal != null ||
                widget.onOpenDownloaded != null ||
                widget.recommendations != null ||
                widget.onOpenRecommendationSettings != null) ...[
              SizedBox(height: t.metrics.lg),
              Wrap(
                spacing: t.metrics.sm,
                runSpacing: t.metrics.sm,
                alignment: WrapAlignment.center,
                children: [
                  if (widget.recommendations != null &&
                      widget.recommendations!.configured &&
                      !widget.recommendations!.isLocalSource)
                    MusicPlayerPillButton(
                      key: const ValueKey('soda-empty-recommend'),
                      label: '为你推荐',
                      icon: t.icons.flame,
                      palette: palette,
                      onTap: () => unawaited(
                        widget.recommendations!.startFresh(autoPlay: true),
                      ),
                    )
                  else if (widget.recommendations != null &&
                      !widget.recommendations!.configured &&
                      widget.onOpenRecommendationSettings != null)
                    MusicPlayerPillButton(
                      key: const ValueKey('soda-empty-configure-recommend'),
                      label: '配置推荐音源',
                      icon: t.icons.flame,
                      palette: palette,
                      onTap: widget.onOpenRecommendationSettings!,
                    ),
                  if (widget.onOpenLocal != null)
                    MusicPlayerPillButton(
                      key: const ValueKey('soda-empty-local'),
                      label: '本地音乐',
                      icon: t.icons.folder,
                      palette: palette,
                      onTap: widget.onOpenLocal!,
                    ),
                  if (widget.onOpenDownloaded != null)
                    MusicPlayerPillButton(
                      key: const ValueKey('soda-empty-downloaded'),
                      label: '已下载音乐',
                      icon: t.icons.download,
                      palette: palette,
                      onTap: widget.onOpenDownloaded!,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProgress(
    BuildContext context, {
    required MusicTrack track,
    required bool current,
  }) {
    final t = context.tokens;
    final palette = widget.palette;
    // 非当前页属于它自己的曲目：只显示自己的时长与 0 进度，跟随页面一起滑动。
    final total = current
        ? session.duration
        : (track.duration ?? Duration.zero);
    final totalMs = total.inMilliseconds;
    final drag = current ? _dragFraction : null;
    final fraction =
        drag ??
        (current && totalMs > 0
            ? (session.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
            : 0.0);
    final shown = current
        ? (drag != null && totalMs > 0
              ? Duration(milliseconds: (totalMs * drag).round())
              : session.position)
        : Duration.zero;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                formatMusicClock(shown),
                key: const ValueKey('soda-elapsed'),
                style: t.type.caption.copyWith(color: palette.foreground),
              ),
              const Spacer(),
              Text(
                formatMusicClock(total),
                key: const ValueKey('soda-total'),
                style: t.type.caption.copyWith(color: palette.muted),
              ),
            ],
          ),
          SizedBox(height: t.metrics.xs / 2),
          MusicPlayerProgressBar(
            key: const ValueKey('soda-progress'),
            value: fraction.toDouble(),
            enabled: current && total > Duration.zero && session.error == null,
            palette: palette,
            height: t.soda.progressTouchHeight,
            onChanged: _onProgressChanged,
            onChangeEnd: _onProgressEnd,
          ),
        ],
      ),
    );
  }
}

/// 每首歌的整屏封面渐变背景：上下滑动时和页面内容一起整屏滑动。
class _SodaPageBackdrop extends StatefulWidget {
  const _SodaPageBackdrop({
    super.key,
    required this.entryKey,
    required this.track,
    required this.child,
  });

  final String entryKey;
  final MusicTrack track;
  final Widget child;

  @override
  State<_SodaPageBackdrop> createState() => _SodaPageBackdropState();
}

class _SodaPageBackdropState extends State<_SodaPageBackdrop> {
  MusicCoverProfile? _profile;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _SodaPageBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.progressKey != widget.track.progressKey ||
        oldWidget.track.cover != widget.track.cover) {
      _resolve();
    }
  }

  void _resolve() {
    final track = widget.track;
    final token = ++_token;
    if (MusicCoverColorCache.contains(track)) {
      _profile = MusicCoverColorCache.peekProfile(track);
      return;
    }
    _profile = null;
    unawaited(
      MusicCoverColorCache.loadProfile(track).then((profile) {
        if (!mounted || token != _token) return;
        setState(() => _profile = profile);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final palette = MusicPlayerPalette.fromSoda(t.soda);
    final profile = _profile;
    final backdrop = profile == null
        ? null
        : coverBackdropColors(
            profile.ambient,
            lightDirection: profile.lightDirection,
          );
    final start = backdrop?.start ?? palette.backgroundTop;
    final middle = backdrop?.middle ?? palette.backgroundMiddle;
    final finish = backdrop?.finish ?? palette.backgroundBottom;
    final begin = backdrop?.begin ?? Alignment.topCenter;
    final end = backdrop?.end ?? Alignment.bottomCenter;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              key: ValueKey('soda-page-bg-${widget.entryKey}'),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: begin,
                  end: end,
                  colors: [start, middle, finish],
                  stops: const [0, 0.55, 1],
                ),
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _SodaTrackPage extends StatelessWidget {
  const _SodaTrackPage({
    required this.track,
    required this.current,
    required this.session,
    required this.palette,
    required this.notice,
    this.feedStatus,
    this.onFeedStatusTap,
    required this.lyricsCapable,
    this.lyricsState,
    this.onOpenLyrics,
    this.onRetryLyrics,
    this.sodaLibrary,
    required this.onShowPlaceholder,
    required this.onOpenMore,
  });

  final MusicTrack track;
  final bool current;
  final MusicPlaybackSession session;
  final MusicPlayerPalette palette;
  final String? notice;
  final String? feedStatus;
  final VoidCallback? onFeedStatusTap;
  final bool lyricsCapable;
  final MusicLyricsState? lyricsState;
  final VoidCallback? onOpenLyrics;
  final VoidCallback? onRetryLyrics;
  final SodaAccountLibraryController? sodaLibrary;
  final VoidCallback onShowPlaceholder;
  final VoidCallback onOpenMore;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final qqLibrary = QqAccountLibraryScope.maybeOf(context);
    final neteaseLibrary = NeteaseAccountLibraryScope.maybeOf(context);
    final bilibiliLibrary = BilibiliAccountLibraryScope.maybeOf(context);
    final youtubeLibrary = YoutubeAccountLibraryScope.maybeOf(context);
    final source = track.displaySource;
    final preview = track.remote?.preview == true;
    final showSourceTag = preview || !track.isRemote;
    final sourceLabel = preview ? '试听' : source;
    final status = current && session.error == null
        ? (feedStatus ?? notice ?? '')
        : '';
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: t.metrics.xs),
          Expanded(
            child: Center(
              child: AspectRatio(
                key: const ValueKey('soda-cover'),
                aspectRatio: 1,
                child: _buildCover(context),
              ),
            ),
          ),
          SizedBox(height: t.metrics.md),
          if (lyricsCapable) ...[
            SodaLyricStrip(
              current: current,
              state: lyricsState ?? const MusicLyricsState.idle(),
              palette: palette,
              position: current ? session.position : Duration.zero,
              onOpen: onOpenLyrics ?? () {},
              onRetry: onRetryLyrics ?? () {},
            ),
            SizedBox(height: t.metrics.sm),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  track.displayTitle,
                  key: const ValueKey('soda-title'),
                  style: t.type.heading.copyWith(color: palette.foreground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (showSourceTag && sourceLabel.isNotEmpty) ...[
                SizedBox(width: t.metrics.sm),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: t.metrics.sm,
                    vertical: t.metrics.xs / 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.accentSoft,
                    borderRadius: t.metrics.chipRadius,
                  ),
                  child: Text(
                    sourceLabel,
                    key: const ValueKey('soda-source-tag'),
                    style: t.type.micro.copyWith(color: palette.played),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: t.metrics.xs / 2),
          Text(
            track.displayArtist,
            style: t.type.body.copyWith(color: palette.muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (status.isNotEmpty) ...[
            SizedBox(height: t.metrics.xs),
            SizedBox(
              height:
                  (t.type.caption.fontSize ?? 11) *
                  (t.type.caption.height ?? 1.6),
              child: Builder(
                builder: (context) {
                  final text = Text(
                    status,
                    key: const ValueKey('soda-notice-line'),
                    style: t.type.caption.copyWith(
                      color: onFeedStatusTap == null
                          ? palette.played
                          : palette.error,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  );
                  final onTap = onFeedStatusTap;
                  if (onTap == null) return text;
                  return GestureDetector(
                    key: const ValueKey('soda-feed-status'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onTap,
                    child: text,
                  );
                },
              ),
            ),
          ],
          SizedBox(height: t.metrics.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListenableBuilder(
                    listenable:
                        track.remote?.sourceId == 'netease' &&
                            neteaseLibrary != null
                        ? neteaseLibrary
                        : track.remote?.sourceId == 'qq' && qqLibrary != null
                        ? qqLibrary
                        : track.remote?.sourceId == 'soda' &&
                              sodaLibrary != null
                        ? sodaLibrary!
                        : track.remote?.sourceId == 'bilibili' &&
                              bilibiliLibrary != null
                        ? bilibiliLibrary
                        : track.remote?.sourceId == 'youtube' &&
                              youtubeLibrary != null
                        ? youtubeLibrary
                        : session.taste,
                    builder: (context, _) {
                      final remote = track.remote;
                      final isSodaRemote =
                          remote != null && remote.sourceId == 'soda';
                      final isQqRemote =
                          remote != null && remote.sourceId == 'qq';
                      final isNeteaseRemote =
                          remote != null && remote.sourceId == 'netease';
                      final isBilibiliRemote =
                          remote != null && remote.sourceId == 'bilibili';
                      final isYoutubeRemote =
                          remote != null && remote.sourceId == 'youtube';
                      final canSyncSoda = isSodaRemote && sodaLibrary != null;
                      final canSyncQq = isQqRemote && qqLibrary != null;
                      final canSyncNetease =
                          isNeteaseRemote && neteaseLibrary != null;
                      final canSyncBilibili =
                          isBilibiliRemote && bilibiliLibrary != null;
                      final canSyncYoutube =
                          isYoutubeRemote && youtubeLibrary != null;
                      final favorite = isNeteaseRemote
                          ? (neteaseLibrary?.isFavorite(track) ??
                                remote.collected)
                          : isQqRemote
                          ? (qqLibrary?.isFavorite(track) ?? remote.collected)
                          : isSodaRemote
                          ? (sodaLibrary?.isFavorite(track) ?? remote.collected)
                          : isBilibiliRemote
                          ? (bilibiliLibrary?.isFavorite(track) ??
                                remote.collected)
                          : isYoutubeRemote
                          ? (youtubeLibrary?.isFavorite(track) ??
                                remote.collected)
                          : (!track.isRemote &&
                                session.taste.isFavorite(track.progressKey));
                      final pending = isNeteaseRemote
                          ? (neteaseLibrary?.isFavoritePending(remote.id) ??
                                false)
                          : isQqRemote
                          ? (qqLibrary?.isFavoritePending(remote.id) ?? false)
                          : isSodaRemote
                          ? (sodaLibrary?.isFavoritePending(remote.id) ?? false)
                          : isBilibiliRemote
                          ? (bilibiliLibrary?.isFavoritePending(remote.id) ??
                                false)
                          : isYoutubeRemote &&
                                (youtubeLibrary?.isFavoritePending(remote.id) ??
                                    false);
                      return MusicPlayerActionButton(
                        key: const ValueKey('soda-action-favorite'),
                        icon: t.icons.sodaFavorite,
                        label: favorite ? '已喜欢' : '喜欢',
                        showLabel: false,
                        iconAlignment: Alignment.centerLeft,
                        size: t.soda.actionButtonSize,
                        iconSize: t.soda.actionIconSize,
                        placeholder:
                            track.isRemote &&
                            !canSyncSoda &&
                            !canSyncQq &&
                            !canSyncNetease &&
                            !canSyncBilibili &&
                            !canSyncYoutube,
                        color: favorite ? palette.played : palette.foreground,
                        onTap: () {
                          if (isNeteaseRemote) {
                            if (neteaseLibrary == null) {
                              onShowPlaceholder();
                              return;
                            }
                            if (pending) return;
                            unawaited(
                              toggleNeteaseAccountFavorite(
                                context,
                                neteaseLibrary,
                                track,
                              ),
                            );
                            return;
                          }
                          if (isQqRemote) {
                            if (qqLibrary == null) {
                              onShowPlaceholder();
                              return;
                            }
                            if (pending) return;
                            unawaited(
                              toggleQqAccountFavorite(
                                context,
                                qqLibrary,
                                track,
                              ),
                            );
                            return;
                          }
                          if (isSodaRemote) {
                            if (sodaLibrary == null) {
                              onShowPlaceholder();
                              return;
                            }
                            if (pending) return;
                            unawaited(
                              toggleSodaAccountFavorite(
                                context,
                                sodaLibrary!,
                                track,
                              ),
                            );
                            return;
                          }
                          if (isBilibiliRemote) {
                            if (bilibiliLibrary == null) {
                              onShowPlaceholder();
                              return;
                            }
                            if (pending) return;
                            unawaited(
                              toggleBilibiliAccountFavorite(
                                context,
                                bilibiliLibrary,
                                track,
                              ),
                            );
                            return;
                          }
                          if (isYoutubeRemote) {
                            if (youtubeLibrary == null) {
                              onShowPlaceholder();
                              return;
                            }
                            if (pending) return;
                            unawaited(
                              toggleYoutubeAccountFavorite(
                                context,
                                youtubeLibrary,
                                track,
                              ),
                            );
                            return;
                          }
                          if (track.isRemote) {
                            onShowPlaceholder();
                            return;
                          }
                          unawaited(session.taste.toggleFavorite(track));
                        },
                      );
                    },
                  ),
                  SizedBox(width: t.soda.actionGap),
                  MusicPlayerActionButton(
                    key: const ValueKey('soda-action-comment'),
                    icon: t.icons.sodaComment,
                    label: '评论',
                    showLabel: false,
                    iconAlignment: Alignment.centerLeft,
                    size: t.soda.actionButtonSize,
                    iconSize: t.soda.actionIconSize,
                    placeholder: true,
                    color: palette.foreground,
                    onTap: onShowPlaceholder,
                  ),
                  SizedBox(width: t.soda.actionGap),
                  MusicPlayerActionButton(
                    key: const ValueKey('soda-action-share'),
                    icon: t.icons.sodaShare,
                    label: '分享',
                    showLabel: false,
                    iconAlignment: Alignment.centerLeft,
                    size: t.soda.actionButtonSize,
                    iconSize: t.soda.actionIconSize,
                    placeholder: true,
                    color: palette.foreground,
                    onTap: onShowPlaceholder,
                  ),
                ],
              ),
              MusicPlayerActionButton(
                key: const ValueKey('soda-more'),
                icon: t.icons.sodaMore,
                label: '更多',
                showLabel: false,
                iconAlignment: Alignment.centerRight,
                size: t.soda.actionButtonSize,
                iconSize: t.soda.actionIconSize,
                color: palette.muted,
                onTap: onOpenMore,
              ),
            ],
          ),
          SizedBox(height: t.metrics.xs),
        ],
      ),
    );
  }

  Future<void> _retryFromError() async {
    await session.retry();
  }

  /// 站内无法播放时交给系统浏览器打开 YouTube 页面。
  Future<void> _openInBrowser(BuildContext context, String videoId) async {
    final opened = await createSystemNavigation().openExternalUrl(
      'https://www.youtube.com/watch?v=$videoId',
    );
    if (opened) return;
    if (!context.mounted) return;
    showPixelToast(context, '当前平台不支持打开链接');
  }

  Widget _buildCover(BuildContext context) {
    final t = context.tokens;
    if (current && session.error != null) {
      final remote = session.currentTrack?.remote;
      final youtubeId = remote?.sourceId == 'youtube' ? remote!.id.trim() : '';
      return Container(
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: t.metrics.lg),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: t.metrics.panelRadius,
          border: Border.all(
            color: palette.outline,
            width: t.metrics.border / 2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(
              t.icons.error,
              size: t.metrics.icon + t.metrics.sm,
              color: palette.error,
            ),
            SizedBox(height: t.metrics.sm),
            Text(
              session.error!,
              style: t.type.body.copyWith(color: palette.foreground),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: t.metrics.md),
            MusicPlayerPillButton(
              key: const ValueKey('soda-retry'),
              label: '重试',
              icon: t.icons.refresh,
              palette: palette,
              onTap: () => unawaited(_retryFromError()),
            ),
            if (session.errorAction ==
                MusicPlaybackErrorAction.platformLogin) ...[
              SizedBox(height: t.metrics.sm),
              MusicPlayerPillButton(
                key: const ValueKey('soda-open-playback-settings'),
                label: '去设置',
                icon: t.icons.settings,
                palette: palette,
                onTap: () => unawaited(openPlatformLoginPage(context)),
              ),
            ],
            if (youtubeId.isNotEmpty) ...[
              SizedBox(height: t.metrics.sm),
              MusicPlayerPillButton(
                key: const ValueKey('soda-open-youtube'),
                label: '在浏览器打开',
                icon: t.icons.link,
                palette: palette,
                onTap: () => unawaited(_openInBrowser(context, youtubeId)),
              ),
            ],
          ],
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: t.metrics.panelRadius,
        boxShadow: [
          if (!t.metrics.flat)
            BoxShadow(
              color: palette.shadow,
              offset: Offset(t.metrics.shadow, t.metrics.shadow),
            ),
        ],
      ),
      child: MusicArtwork(
        track: track,
        radius: t.metrics.panelRadius ?? BorderRadius.zero,
        fit: BoxFit.cover,
        background: palette.surfaceAlt,
        borderColor: palette.outline,
        placeholderColor: palette.muted,
      ),
    );
  }
}
