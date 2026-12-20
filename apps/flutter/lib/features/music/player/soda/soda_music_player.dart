import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/ui.dart';
import '../../session/music_cover_color.dart';
import '../../session/music_format.dart';
import '../../session/music_session.dart';
import '../../session/music_track.dart';
import '../../widgets/music_artwork.dart';
import '../shared/music_player_style.dart';
import '../shared/music_player_widgets.dart';

/// 仿汽水音乐：全屏竖向滑动播放器。
///
/// 向上滑切下一首、向下滑切上一首，沿用会话的四态播放模式；feed 就是当前会话队列，
/// 不伪造在线推荐。整页背景由曲目封面主色派生并随滑动整屏切换；
/// 封面下两行放真实队列信息与续播 / 跳过 / 错误提示（不伪造歌词）。
class SodaMusicPlayerBody extends StatefulWidget {
  const SodaMusicPlayerBody({
    super.key,
    required this.session,
    required this.palette,
    required this.notice,
    required this.embedded,
    required this.onCollapse,
    required this.onOpenLibrary,
    required this.onOpenSearch,
    required this.onOpenLocal,
    required this.onOpenDownloaded,
    required this.onOpenMore,
    required this.onShowPlaceholder,
    required this.onToggleMode,
  });

  final MusicPlaybackSession session;
  final MusicPlayerPalette palette;

  /// 当前播放提示（续播、跳过、占位等），显示在封面下的第二行。
  final String? notice;

  /// true 表示嵌在底部「音乐」tab 里（无路由收起、显示音乐库入口）。
  final bool embedded;
  final VoidCallback onCollapse;
  final VoidCallback onOpenLibrary;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenLocal;
  final VoidCallback? onOpenDownloaded;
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
    }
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
    } else if (session.playMode != MusicPlayMode.sequential && length > 1) {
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
          session.playMode != MusicPlayMode.sequential) {
        unawaited(_wrapNext());
      }
      return false;
    }
    if (_overscroll <= -threshold) {
      _overscroll = 0;
      if (session.index <= 0 && session.playMode != MusicPlayMode.sequential) {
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
    final progress =
        t.metrics.buttonHeight + t.metrics.xs + _captionLineHeight(t);
    if (widget.embedded) {
      return progress +
          t.metrics.xs +
          t.metrics.tabBarHeight +
          t.metrics.border;
    }
    return progress + t.metrics.sm + t.metrics.buttonHeight * 2 + t.metrics.md;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final track = session.currentTrack;
    if (track == null) {
      final bottomReserve = widget.embedded
          ? t.metrics.tabBarHeight +
                t.metrics.border +
                MediaQuery.paddingOf(context).bottom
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
                  return _SodaPageBackdrop(
                    key: ValueKey('soda-page-${item.progressKey}'),
                    track: item,
                    child: SafeArea(
                      child: Padding(
                        padding: EdgeInsets.only(
                          top: topInset,
                          bottom: bottomInset,
                        ),
                        child: _SodaTrackPage(
                          track: item,
                          queueIndex: index,
                          queueLength: length,
                          current: current,
                          session: session,
                          palette: widget.palette,
                          notice: current ? widget.notice : null,
                          onShowPlaceholder: widget.onShowPlaceholder,
                          onOpenMore: widget.onOpenMore,
                        ),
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
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: widget.embedded
                    ? t.metrics.tabBarHeight + t.metrics.border
                    : 0,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildProgress(context),
                  if (!widget.embedded)
                    Padding(
                      padding: EdgeInsets.only(
                        top: t.metrics.sm,
                        bottom: t.metrics.md,
                      ),
                      child: _buildPlayButton(context),
                    )
                  else
                    SizedBox(height: t.metrics.xs),
                ],
              ),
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
    return Padding(
      padding: EdgeInsets.fromLTRB(
        t.metrics.sm,
        t.metrics.xs,
        t.metrics.sm,
        t.metrics.xs,
      ),
      child: Row(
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
            if (widget.onOpenLocal != null ||
                widget.onOpenDownloaded != null) ...[
              SizedBox(height: t.metrics.lg),
              Wrap(
                spacing: t.metrics.sm,
                runSpacing: t.metrics.sm,
                alignment: WrapAlignment.center,
                children: [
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

  Widget _buildProgress(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    final total = session.duration;
    final totalMs = total.inMilliseconds;
    final drag = _dragFraction;
    final fraction =
        drag ??
        (totalMs > 0
            ? (session.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
            : 0.0);
    final shown = drag != null && totalMs > 0
        ? Duration(milliseconds: (totalMs * drag).round())
        : session.position;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MusicPlayerProgressBar(
            key: const ValueKey('soda-progress'),
            value: fraction.toDouble(),
            enabled: total > Duration.zero && session.error == null,
            palette: palette,
            onChanged: _onProgressChanged,
            onChangeEnd: _onProgressEnd,
          ),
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
        ],
      ),
    );
  }
}

/// 每首歌的整屏封面渐变背景：上下滑动时和页面内容一起整屏滑动。
class _SodaPageBackdrop extends StatefulWidget {
  const _SodaPageBackdrop({
    super.key,
    required this.track,
    required this.child,
  });

  final MusicTrack track;
  final Widget child;

  @override
  State<_SodaPageBackdrop> createState() => _SodaPageBackdropState();
}

class _SodaPageBackdropState extends State<_SodaPageBackdrop> {
  Color? _color;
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
      _color = MusicCoverColorCache.peek(track);
      return;
    }
    _color = null;
    unawaited(
      MusicCoverColorCache.load(track).then((color) {
        if (!mounted || token != _token) return;
        setState(() => _color = color);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final palette = MusicPlayerPalette.fromSoda(t.soda);
    final color = _color;
    final dark = isDarkTokens(t);
    final backdrop = color == null
        ? null
        : coverBackdropColors(color, dark: dark);
    final top = backdrop?.top ?? palette.backgroundTop;
    final middle = backdrop?.middle ?? palette.backgroundMiddle;
    final bottom = backdrop?.bottom ?? palette.backgroundBottom;
    final glow = backdrop?.glow ?? palette.glow;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      key: ValueKey('soda-page-bg-${widget.track.progressKey}'),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [top, middle, bottom],
                          stops: const [0, 0.55, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      right: -width * 0.28,
                      top: -width * 0.18,
                      child: SizedBox(
                        width: width * 0.86,
                        height: width * 0.86,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [glow, Colors.transparent],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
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
    required this.queueIndex,
    required this.queueLength,
    required this.current,
    required this.session,
    required this.palette,
    required this.notice,
    required this.onShowPlaceholder,
    required this.onOpenMore,
  });

  final MusicTrack track;
  final int queueIndex;
  final int queueLength;
  final bool current;
  final MusicPlaybackSession session;
  final MusicPlayerPalette palette;
  final String? notice;
  final VoidCallback onShowPlaceholder;
  final VoidCallback onOpenMore;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final source = track.displaySource;
    final queueInfo =
        '${source.isEmpty ? '当前队列' : source} · ${queueIndex + 1} / $queueLength';
    final status = current && session.error == null ? (notice ?? '') : '';
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: t.metrics.xs),
          Expanded(
            child: Center(
              child: AspectRatio(aspectRatio: 1, child: _buildCover(context)),
            ),
          ),
          SizedBox(height: t.metrics.md),
          Text(
            queueInfo,
            key: const ValueKey('soda-queue-info'),
            style: t.type.caption.copyWith(color: palette.muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: t.metrics.xs),
          SizedBox(
            height:
                (t.type.caption.fontSize ?? 11) *
                (t.type.caption.height ?? 1.6),
            child: Text(
              status,
              key: const ValueKey('soda-notice-line'),
              style: t.type.caption.copyWith(color: palette.played),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(height: t.metrics.sm),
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
              if (source.isNotEmpty) ...[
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
                    source,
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
          SizedBox(height: t.metrics.sm),
          Row(
            children: [
              Expanded(
                child: MusicPlayerActionButton(
                  key: const ValueKey('soda-action-favorite'),
                  icon: t.icons.favorite,
                  label: '喜欢',
                  placeholder: true,
                  color: palette.muted,
                  onTap: onShowPlaceholder,
                ),
              ),
              Expanded(
                child: MusicPlayerActionButton(
                  key: const ValueKey('soda-action-comment'),
                  icon: t.icons.comment,
                  label: '评论',
                  placeholder: true,
                  color: palette.muted,
                  onTap: onShowPlaceholder,
                ),
              ),
              Expanded(
                child: MusicPlayerActionButton(
                  key: const ValueKey('soda-action-share'),
                  icon: t.icons.share,
                  label: '分享',
                  placeholder: true,
                  color: palette.muted,
                  onTap: onShowPlaceholder,
                ),
              ),
              Expanded(
                child: MusicPlayerActionButton(
                  key: const ValueKey('soda-more'),
                  icon: t.icons.more,
                  label: '更多',
                  color: palette.foreground,
                  onTap: onOpenMore,
                ),
              ),
            ],
          ),
          SizedBox(height: t.metrics.xs),
        ],
      ),
    );
  }

  Widget _buildCover(BuildContext context) {
    final t = context.tokens;
    if (current && session.error != null) {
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
              onTap: () => unawaited(session.retry()),
            ),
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
