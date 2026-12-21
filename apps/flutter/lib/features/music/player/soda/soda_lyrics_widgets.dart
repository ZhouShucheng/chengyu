import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../../capabilities/music_feed/music_feed_types.dart';
import '../../../../ui/ui.dart';
import '../../session/music_lyrics.dart';
import '../../session/music_session.dart';
import '../../session/music_track.dart';
import '../shared/music_player_style.dart';
import '../shared/music_player_widgets.dart';

/// 仿汽水播放页封面下的两行歌词：当前行 + 下一行，随播放自动向上滚动。
class SodaLyricStrip extends StatefulWidget {
  const SodaLyricStrip({
    super.key,
    required this.current,
    required this.state,
    required this.palette,
    required this.position,
    required this.onOpen,
    required this.onRetry,
  });

  final bool current;
  final MusicLyricsState state;
  final MusicPlayerPalette palette;
  final Duration position;
  final VoidCallback onOpen;
  final VoidCallback onRetry;

  @override
  State<SodaLyricStrip> createState() => _SodaLyricStripState();
}

class _SodaLyricStripState extends State<SodaLyricStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scroll;
  int _targetIndex = 0;
  bool _wasReady = false;
  Duration _scrollDuration = Duration.zero;
  Curve _scrollCurve = Curves.linear;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _scroll = AnimationController.unbounded(vsync: this);
    final lyrics = widget.state.lyrics;
    if (widget.state.status == MusicLyricsStatus.ready &&
        lyrics != null &&
        lyrics.lines.isNotEmpty) {
      final active = activeLyricIndex(lyrics.lines, widget.position);
      _targetIndex = active < 0 ? 0 : active;
      _scroll.value = _targetIndex.toDouble();
      _wasReady = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = context.tokens;
    _scrollDuration = t.motion.base;
    _scrollCurve = t.motion.standard;
    _reduceMotion =
        (MotionScope.maybeOf(context)?.reduceMotion ?? false) ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  }

  @override
  void didUpdateWidget(covariant SodaLyricStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final lyrics = widget.state.lyrics;
    final ready =
        widget.state.status == MusicLyricsStatus.ready &&
        lyrics != null &&
        lyrics.lines.isNotEmpty;
    if (!ready) {
      _wasReady = false;
      _scroll.stop();
      return;
    }
    final active = activeLyricIndex(lyrics.lines, widget.position);
    final target = active < 0 ? 0 : active;
    final lyricsChanged =
        !_wasReady || !identical(oldWidget.state.lyrics, lyrics);
    if (lyricsChanged || !widget.current) {
      _targetIndex = target;
      _scroll.value = target.toDouble();
      _wasReady = true;
      return;
    }
    if (target == _targetIndex) return;
    _targetIndex = target;
    final distance = (target - _scroll.value).abs();
    if (_reduceMotion || distance > 1.5) {
      _scroll.value = target.toDouble();
      return;
    }
    _scroll.animateTo(
      target.toDouble(),
      duration: _scrollDuration,
      curve: _scrollCurve,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    final lyric = t.soda.lyric;
    final currentHeight =
        (lyric.currentStyle.fontSize ?? 16) *
        (lyric.currentStyle.height ?? 1.35);
    final nextHeight =
        (lyric.nextStyle.fontSize ?? 15) * (lyric.nextStyle.height ?? 1.35);
    final rowHeight =
        (currentHeight > nextHeight ? currentHeight : nextHeight) +
        t.metrics.xs * 2;
    final verticalPadding = t.metrics.xs;
    final contentHeight = rowHeight * 2;
    final height = contentHeight + verticalPadding * 2;

    Widget frosted(Widget child) {
      return ClipRect(
        child: BackdropFilter(
          key: const ValueKey('soda-lyric-frost'),
          filter: ui.ImageFilter.blur(
            sigmaX: lyric.blurSigma,
            sigmaY: lyric.blurSigma,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 1.4,
                colors: [lyric.scrim, Colors.transparent],
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: verticalPadding),
              child: child,
            ),
          ),
        ),
      );
    }

    if (!widget.current) return SizedBox(height: height);

    final lyrics = widget.state.lyrics;
    if (widget.state.status == MusicLyricsStatus.ready &&
        lyrics != null &&
        lyrics.lines.isNotEmpty) {
      final lines = lyrics.lines;
      final active = activeLyricIndex(lines, widget.position);
      final started = active >= 0;
      final currentStyle = started ? lyric.currentStyle : lyric.nextStyle;
      final nextStyle = lyric.nextStyle;
      return Semantics(
        button: true,
        label: '查看歌词',
        child: GestureDetector(
          key: const ValueKey('soda-lyric-open'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpen,
          child: SizedBox(
            height: height,
            child: frosted(
              SizedBox(
                width: double.infinity,
                height: contentHeight,
                child: AnimatedBuilder(
                  animation: _scroll,
                  builder: (context, _) {
                    final offset = _scroll.value;
                    final first = offset.floor();
                    final start = first - 1 < 0 ? 0 : first - 1;
                    final end = first + 2 >= lines.length
                        ? lines.length - 1
                        : first + 2;
                    final rows = <Widget>[];
                    for (var i = start; i <= end; i += 1) {
                      final slot = i - offset;
                      final y = slot * rowHeight;
                      if (y >= contentHeight || y + rowHeight <= 0) continue;
                      final blend = slot.clamp(0.0, 1.0);
                      final style =
                          TextStyle.lerp(currentStyle, nextStyle, blend) ??
                          nextStyle;
                      rows.add(
                        Positioned(
                          top: y,
                          left: 0,
                          right: 0,
                          height: rowHeight,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              lines[i].text,
                              key: ValueKey('soda-lyric-row-$i'),
                              textAlign: TextAlign.left,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: style,
                            ),
                          ),
                        ),
                      );
                    }
                    return Stack(clipBehavior: Clip.hardEdge, children: rows);
                  },
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget child;
    if (widget.state.status == MusicLyricsStatus.error) {
      child = GestureDetector(
        key: const ValueKey('soda-lyric-retry'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onRetry,
        child: Text(
          '歌词加载失败，点按重试',
          key: const ValueKey('soda-lyric-line'),
          textAlign: TextAlign.left,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.type.caption.copyWith(color: palette.error),
        ),
      );
    } else if (widget.state.status == MusicLyricsStatus.empty) {
      child = Text(
        '暂无歌词',
        key: const ValueKey('soda-lyric-line'),
        textAlign: TextAlign.left,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: t.type.caption.copyWith(color: palette.muted),
      );
    } else {
      child = Text(
        '歌词加载中…',
        key: const ValueKey('soda-lyric-line'),
        textAlign: TextAlign.left,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: t.type.caption.copyWith(color: palette.muted),
      );
    }
    return SizedBox(
      height: height,
      child: frosted(Align(alignment: Alignment.centerLeft, child: child)),
    );
  }
}

/// 仿汽水全屏歌词面板：行级滚动、当前行高亮、自动居中与点按跳转。
class SodaLyricsOverlay extends StatefulWidget {
  const SodaLyricsOverlay({
    super.key,
    required this.session,
    required this.track,
    required this.palette,
    required this.lyrics,
    required this.onClose,
  });

  final MusicPlaybackSession session;
  final MusicTrack track;
  final MusicPlayerPalette palette;
  final MusicFeedLyrics? lyrics;
  final VoidCallback onClose;

  @override
  State<SodaLyricsOverlay> createState() => _SodaLyricsOverlayState();
}

class _SodaLyricsOverlayState extends State<SodaLyricsOverlay> {
  List<GlobalKey> _lineKeys = const [];
  int _activeIndex = -1;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChanged);
    _resetLines(scroll: false);
  }

  @override
  void didUpdateWidget(covariant SodaLyricsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionChanged);
      widget.session.addListener(_onSessionChanged);
    }
    if (!identical(oldWidget.lyrics, widget.lyrics)) {
      _resetLines(scroll: true);
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _resetLines({required bool scroll}) {
    final count = widget.lyrics?.lines.length ?? 0;
    _lineKeys = List.generate(count, (_) => GlobalKey());
    _activeIndex = _currentIndex();
    if (scroll) _scheduleScroll();
  }

  int _currentIndex() {
    final lyrics = widget.lyrics;
    if (lyrics == null || lyrics.lines.isEmpty) return -1;
    return activeLyricIndex(lyrics.lines, widget.session.position);
  }

  void _onSessionChanged() {
    final next = _currentIndex();
    if (next == _activeIndex) return;
    setState(() => _activeIndex = next);
    _scheduleScroll();
  }

  void _scheduleScroll() {
    if (_activeIndex < 0 || _activeIndex >= _lineKeys.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _lineKeys[_activeIndex].currentContext;
      if (target == null) return;
      final t = context.tokens;
      final reduceMotion = MotionScope.maybeOf(context)?.reduceMotion ?? false;
      Scrollable.ensureVisible(
        target,
        alignment: 0.42,
        duration: reduceMotion ? Duration.zero : t.motion.fast,
        curve: t.motion.standard,
      );
    });
  }

  void _seek(MusicFeedLyricLine line) {
    final duration = widget.session.duration;
    if (duration > Duration.zero && line.start >= duration) return;
    unawaited(widget.session.seek(line.start));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    final lines = widget.lyrics?.lines ?? const <MusicFeedLyricLine>[];
    return SizedBox.expand(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                palette.backgroundTop,
                palette.backgroundMiddle,
                palette.backgroundBottom,
              ],
              stops: const [0, 0.55, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: t.metrics.sm,
                    vertical: t.metrics.xs,
                  ),
                  child: Row(
                    children: [
                      MusicPlayerIconButton(
                        key: const ValueKey('soda-lyrics-close'),
                        icon: t.icons.close,
                        label: '关闭',
                        color: palette.foreground,
                        onTap: widget.onClose,
                      ),
                      Expanded(
                        child: Text(
                          '歌词',
                          key: const ValueKey('soda-lyrics-title'),
                          textAlign: TextAlign.center,
                          style: t.type.heading.copyWith(
                            color: palette.foreground,
                          ),
                        ),
                      ),
                      SizedBox(width: t.metrics.buttonHeight),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
                  child: Column(
                    children: [
                      Text(
                        widget.track.displayTitle,
                        key: const ValueKey('soda-lyrics-track-title'),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.type.label.copyWith(color: palette.foreground),
                      ),
                      SizedBox(height: t.metrics.xs / 2),
                      Text(
                        widget.track.displayArtist,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.type.caption.copyWith(color: palette.muted),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.sm),
                Expanded(
                  child: lines.isEmpty
                      ? Center(
                          child: Text(
                            '暂无歌词',
                            key: const ValueKey('soda-lyrics-empty'),
                            style: t.type.body.copyWith(color: palette.muted),
                          ),
                        )
                      : SingleChildScrollView(
                          key: const ValueKey('soda-lyrics-scroll'),
                          padding: EdgeInsets.fromLTRB(
                            t.metrics.xl,
                            t.metrics.lg,
                            t.metrics.xl,
                            t.metrics.xl * 2,
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < lines.length; i += 1)
                                KeyedSubtree(
                                  key: _lineKeys[i],
                                  child: _buildLine(
                                    context,
                                    i,
                                    lines[i],
                                    i == _activeIndex,
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLine(
    BuildContext context,
    int index,
    MusicFeedLyricLine line,
    bool active,
  ) {
    final t = context.tokens;
    final palette = widget.palette;
    final duration = widget.session.duration;
    final canSeek = duration <= Duration.zero || line.start < duration;
    return GestureDetector(
      key: ValueKey('soda-lyric-tap-$index'),
      behavior: HitTestBehavior.opaque,
      onTap: canSeek ? () => _seek(line) : null,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            line.text,
            key: ValueKey('soda-lyric-$index'),
            textAlign: TextAlign.center,
            style: (active ? t.type.heading : t.type.body).copyWith(
              color: active ? palette.foreground : palette.muted,
            ),
          ),
        ),
      ),
    );
  }
}
