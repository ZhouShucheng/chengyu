import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/playback/playback.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import 'video_hud_editor.dart';
import '../session/video_prefs_controller.dart';

/// 视频画面宽高比超过这个值按横屏片处理；正方形与未知都按竖屏。
const double _landscapeAspectThreshold = 1.02;

bool isLandscapeVideoAspect(double? aspect) =>
    aspect != null && aspect > _landscapeAspectThreshold;

String videoSpeedLabel(double speed) {
  final text = speed.toStringAsFixed(2);
  return '${text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}x';
}

/// 视频播放器专属矢量图标：全屏旋转提示与两级清屏递进。
enum VideoGlyphKind { fullscreenPortrait, clearToLean, clearToClean }

class VideoGlyphIcon extends StatelessWidget {
  const VideoGlyphIcon({
    super.key,
    required this.kind,
    required this.size,
    required this.color,
    this.shadows = const [],
  });

  final VideoGlyphKind kind;
  final double size;
  final Color color;
  final List<Shadow> shadows;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _VideoGlyphPainter(kind: kind, color: color, shadows: shadows),
      ),
    );
  }
}

class _VideoGlyphPainter extends CustomPainter {
  const _VideoGlyphPainter({
    required this.kind,
    required this.color,
    required this.shadows,
  });

  final VideoGlyphKind kind;
  final Color color;
  final List<Shadow> shadows;

  Paint _paint(Color color, {double width = 2.2}) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    for (final shadow in shadows) {
      canvas.save();
      canvas.scale(scale);
      canvas.translate(shadow.offset.dx / scale, shadow.offset.dy / scale);
      final paint = _paint(shadow.color)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          math.max(0.1, shadow.blurRadius / 2),
        );
      _draw(canvas, paint);
      canvas.restore();
    }
    canvas.save();
    canvas.scale(scale);
    _draw(canvas, _paint(color));
    canvas.restore();
  }

  void _draw(Canvas canvas, Paint paint) {
    switch (kind) {
      case VideoGlyphKind.fullscreenPortrait:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.2, 2.2, 10.8, 19.6),
            const Radius.circular(2),
          ),
          paint,
        );
        // 手机竖直居中，右侧圆角框下沉到下半部、底边接近手机底部。
        final right = Path()
          ..moveTo(16.6, 8.4)
          ..lineTo(19.4, 8.4)
          ..quadraticBezierTo(21, 8.4, 21, 10)
          ..lineTo(21, 18.2)
          ..quadraticBezierTo(21, 19.8, 19.4, 19.8)
          ..lineTo(16.6, 19.8);
        canvas.drawPath(right, paint);
      case VideoGlyphKind.clearToLean:
        _drawClearCorners(canvas, paint);
        canvas.drawLine(const Offset(8.2, 8.2), const Offset(15.8, 8.2), paint);
        canvas.drawLine(
          const Offset(8.2, 15.8),
          const Offset(15.8, 15.8),
          paint,
        );
      case VideoGlyphKind.clearToClean:
        _drawClearCorners(canvas, paint);
    }
  }

  /// 清屏两级共用的空心四角；完整级在四角内额外加顶部 / 底部短横线。
  void _drawClearCorners(Canvas canvas, Paint paint) {
    final corners = Path()
      ..moveTo(4, 9.4)
      ..lineTo(4, 5.6)
      ..lineTo(7.8, 5.6)
      ..moveTo(16.2, 5.6)
      ..lineTo(20, 5.6)
      ..lineTo(20, 9.4)
      ..moveTo(4, 14.6)
      ..lineTo(4, 18.4)
      ..lineTo(7.8, 18.4)
      ..moveTo(16.2, 18.4)
      ..lineTo(20, 18.4)
      ..lineTo(20, 14.6);
    canvas.drawPath(corners, paint);
  }

  @override
  bool shouldRepaint(covariant _VideoGlyphPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.color != color ||
        oldDelegate.shadows != shadows;
  }
}

/// 播放器画面缩放状态：双指缩放（1x–3x）与拖动平移，双击复位。
class VideoZoomController extends ChangeNotifier {
  static const double minScale = 1.0;
  static const double maxScale = 3.0;

  double _scale = 1.0;
  Offset _offset = Offset.zero;

  double get scale => _scale;
  Offset get offset => _offset;
  bool get isZoomed => _scale > 1.01;

  Matrix4 get matrix => Matrix4.identity()
    ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
    ..scaleByDouble(_scale, _scale, 1, 1);

  void reset() {
    if (_scale == 1.0 && _offset == Offset.zero) return;
    _scale = 1.0;
    _offset = Offset.zero;
    notifyListeners();
  }

  void applyScaleAt({
    required double factor,
    required Offset focal,
    required Offset focalDelta,
    required Size viewport,
  }) {
    if (viewport.isEmpty) return;
    final next = (_scale * factor).clamp(minScale, maxScale).toDouble();
    final center = Offset(viewport.width / 2, viewport.height / 2);
    final relative = focal - center - _offset;
    final ratio = next / _scale;
    final raw = focal + focalDelta - center - relative * ratio;
    _scale = next;
    _offset = _clamp(raw, next, viewport);
    if (_scale <= 1.001) {
      _scale = 1.0;
      _offset = Offset.zero;
    }
    notifyListeners();
  }

  void panBy(Offset delta, Size viewport) {
    if (!isZoomed || viewport.isEmpty) return;
    _offset = _clamp(_offset + delta, _scale, viewport);
    notifyListeners();
  }

  Offset _clamp(Offset raw, double scale, Size viewport) {
    final maxX = viewport.width * (scale - 1) / 2;
    final maxY = viewport.height * (scale - 1) / 2;
    return Offset(
      raw.dx.clamp(-maxX, maxX).toDouble(),
      raw.dy.clamp(-maxY, maxY).toDouble(),
    );
  }
}

/// 视频画面缩放层：双指缩放、缩放后单指拖动、双击复位由外层手势配合处理。
class VideoZoomLayer extends StatefulWidget {
  const VideoZoomLayer({
    super.key,
    required this.controller,
    required this.child,
    this.enabled = true,
    this.onMultiTouchChanged,
  });

  final VideoZoomController controller;
  final Widget child;
  final bool enabled;
  final ValueChanged<bool>? onMultiTouchChanged;

  @override
  State<VideoZoomLayer> createState() => _VideoZoomLayerState();
}

class _VideoZoomLayerState extends State<VideoZoomLayer> {
  final Map<int, Offset> _pointers = <int, Offset>{};
  double _lastDistance = 0;
  Offset _lastFocal = Offset.zero;
  bool _multiTouch = false;

  @override
  void didUpdateWidget(covariant VideoZoomLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _pointers.isNotEmpty) {
      _clearPointers();
    }
  }

  @override
  void dispose() {
    if (_multiTouch) {
      widget.onMultiTouchChanged?.call(false);
    }
    super.dispose();
  }

  void _setMultiTouch(bool value) {
    if (_multiTouch == value) return;
    _multiTouch = value;
    widget.onMultiTouchChanged?.call(value);
  }

  void _clearPointers() {
    _pointers.clear();
    _lastDistance = 0;
    _lastFocal = Offset.zero;
    _setMultiTouch(false);
  }

  void _handleDown(PointerDownEvent event) {
    if (!widget.enabled) return;
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length == 2) {
      _beginTwoFinger();
    }
  }

  void _handleMove(PointerMoveEvent event, Size size) {
    if (!widget.enabled) return;
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length >= 2) {
      _setMultiTouch(true);
      final entries = _pointers.values.take(2).toList(growable: false);
      final distance = (entries[0] - entries[1]).distance;
      final focal = (entries[0] + entries[1]) / 2;
      if (_lastDistance > 0) {
        widget.controller.applyScaleAt(
          factor: distance / _lastDistance,
          focal: focal,
          focalDelta: focal - _lastFocal,
          viewport: size,
        );
      }
      _lastDistance = distance;
      _lastFocal = focal;
      return;
    }
    if (widget.controller.isZoomed) {
      widget.controller.panBy(event.localDelta, size);
    }
  }

  void _handleUp(PointerEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers.remove(event.pointer);
    if (_pointers.length >= 2) {
      _beginTwoFinger();
    } else {
      _lastDistance = 0;
      _lastFocal = Offset.zero;
      _setMultiTouch(false);
    }
  }

  void _beginTwoFinger() {
    final entries = _pointers.values.take(2).toList(growable: false);
    _lastDistance = (entries[0] - entries[1]).distance;
    _lastFocal = (entries[0] + entries[1]) / 2;
    _setMultiTouch(true);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _handleDown,
          onPointerMove: (event) => _handleMove(event, size),
          onPointerUp: _handleUp,
          onPointerCancel: _handleUp,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: widget.controller,
              child: widget.child,
              builder: (context, child) {
                return Transform(
                  key: const ValueKey('video-zoom-transform'),
                  transform: widget.controller.matrix,
                  alignment: Alignment.center,
                  child: child,
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// 控件锁定时显示的解锁按钮，覆盖在所有控件之上。
class VideoLockOverlay extends StatelessWidget {
  const VideoLockOverlay({super.key, required this.onUnlock});

  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return Positioned.fill(
      key: const ValueKey('video-lock-overlay'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: SafeArea(
          child: Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: EdgeInsets.only(right: t.metrics.md),
              child: Semantics(
                button: true,
                label: '解锁',
                child: GestureDetector(
                  key: const ValueKey('video-lock-unlock'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onUnlock,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: t.metrics.sm,
                      vertical: t.metrics.xs,
                    ),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: t.metrics.chipRadius,
                      border: Border.all(
                        color: p.surfaceAlt,
                        width: t.metrics.border,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PixelIcon(
                          t.icons.lock,
                          size: p.chromeIconSize,
                          color: p.foreground,
                          shadows: p.iconShadows,
                        ),
                        SizedBox(height: t.metrics.xs / 2),
                        Text('解锁', style: p.type.actionLabel),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 氛围模式背景：封面 / 缩略图模糊铺底 + 主色渐变 + 暗化遮罩。
class VideoAmbientBackdrop extends StatefulWidget {
  const VideoAmbientBackdrop({
    super.key,
    required this.session,
    required this.child,
  });

  final VideoFeedSession session;
  final Widget child;

  @override
  State<VideoAmbientBackdrop> createState() => _VideoAmbientBackdropState();
}

class _VideoAmbientBackdropState extends State<VideoAmbientBackdrop> {
  Uint8List? _bytes;
  String? _coverUrl;
  Color? _color;
  String? _requestedKey;
  int _generation = 0;
  bool _disposed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant VideoAmbientBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _resolve();
  }

  void _resolve() {
    final series = widget.session.currentSeries;
    if (series == null) return;
    final key = '${series.id}#${widget.session.episodeIndex}';
    if (_requestedKey == key) return;
    _requestedKey = key;
    final generation = ++_generation;
    _bytes = null;
    _color = null;
    _coverUrl = null;
    final cover = series.coverUrl?.trim();
    if (cover != null && cover.isNotEmpty) {
      _coverUrl = cover;
      final provider = NetworkImage(cover);
      unawaited(
        extractAmbientColorFromProvider(provider).then((color) {
          if (_disposed || generation != _generation) return;
          if (color != null && mounted) setState(() => _color = color);
        }),
      );
      return;
    }
    final controller = widget.session.controller;
    if (controller == null) return;
    unawaited(() async {
      Uint8List? bytes;
      try {
        bytes = await controller.loadVideoFrame(
          const Duration(milliseconds: 500),
          width: 128,
          height: 128,
        );
      } catch (_) {
        bytes = null;
      }
      if (_disposed || generation != _generation) return;
      if (bytes == null || bytes.isEmpty) return;
      if (mounted) setState(() => _bytes = bytes);
      final color = await extractAmbientColorFromBytes(bytes);
      if (_disposed || generation != _generation) return;
      if (color != null && mounted) {
        setState(() => _color = color);
      }
    }());
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final color = _color;
    final backdrop = color == null ? null : coverBackdropColors(color);
    final colors = backdrop == null
        ? <Color>[p.background, p.surface, p.background]
        : <Color>[backdrop.start, backdrop.middle, backdrop.finish];
    final begin = backdrop?.begin ?? Alignment.topCenter;
    final end = backdrop?.end ?? Alignment.bottomCenter;
    final blur = ui.ImageFilter.blur(
      sigmaX: p.ambientBlurSigma,
      sigmaY: p.ambientBlurSigma,
    );
    final coverUrl = _coverUrl;
    final bytes = _bytes;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: KeyedSubtree(
              key: const ValueKey('video-ambient-backdrop'),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: begin,
                        end: end,
                        colors: colors,
                      ),
                    ),
                  ),
                  if (bytes != null)
                    Opacity(
                      opacity: p.ambientOpacity,
                      child: ImageFiltered(
                        imageFilter: blur,
                        child: Image.memory(
                          bytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    )
                  else if (coverUrl != null)
                    Opacity(
                      opacity: p.ambientOpacity,
                      child: ImageFiltered(
                        imageFilter: blur,
                        child: Image.network(
                          coverUrl,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  DecoratedBox(
                    decoration: BoxDecoration(color: p.ambientScrim),
                  ),
                ],
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// 当前字幕内容浮层：不拦截播放手势，字号 / 样式 / 颜色 / 描边 / 阴影跟随偏好。
class VideoSubtitleOverlay extends StatelessWidget {
  const VideoSubtitleOverlay({
    super.key,
    required this.cues,
    required this.size,
    required this.style,
    this.cueDetails,
    this.options = const VideoSubtitleStyleSettings(),
    this.preview = false,
  });

  final List<String> cues;
  final VideoSubtitleSize size;
  final VideoSubtitleStyle style;
  final List<MediaSubtitleCue>? cueDetails;
  final VideoSubtitleStyleSettings options;
  final bool preview;

  Color _colorFor(ThemeTokens t, VideoSubtitleColor color) => switch (color) {
    VideoSubtitleColor.white => t.player.subtitleWhite,
    VideoSubtitleColor.yellow => t.player.subtitleYellow,
    VideoSubtitleColor.cyan => t.player.subtitleCyan,
    VideoSubtitleColor.green => t.player.subtitleGreen,
    VideoSubtitleColor.pink => t.player.subtitlePink,
  };

  TextStyle _baseStyle(ThemeTokens t) {
    final p = t.player;
    final base = switch (size) {
      VideoSubtitleSize.small => p.type.subtitleSmall,
      VideoSubtitleSize.medium => p.type.subtitleMedium,
      VideoSubtitleSize.large => p.type.subtitleLarge,
    };
    final scale = options.scale;
    final color = _colorFor(t, options.color);
    final shadows = <Shadow>[];
    if (options.outlineWidth > 0) {
      final width = options.outlineWidth;
      for (final offset in [
        Offset(-width, 0),
        Offset(width, 0),
        Offset(0, -width),
        Offset(0, width),
        Offset(-width * 0.7, -width * 0.7),
        Offset(width * 0.7, -width * 0.7),
        Offset(-width * 0.7, width * 0.7),
        Offset(width * 0.7, width * 0.7),
      ]) {
        shadows.add(Shadow(color: p.subtitleOutline, offset: offset));
      }
    }
    if (options.shadowOpacity > 0) {
      shadows.add(
        Shadow(
          color: p.subtitleShadow.withValues(alpha: options.shadowOpacity),
          offset: Offset(0, options.outlineWidth + 1),
          blurRadius: options.shadowOpacity * 6,
        ),
      );
    }
    var resolved = base.copyWith(
      color: color,
      fontSize: (base.fontSize ?? 0) * scale,
      fontWeight: options.bold ? FontWeight.bold : base.fontWeight,
      shadows: shadows.isEmpty ? base.shadows : shadows,
    );
    if (options.fontFamily.trim().isNotEmpty) {
      resolved = resolved.copyWith(fontFamily: options.fontFamily.trim());
    }
    return resolved;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final textStyle = _baseStyle(t);
    final details = cueDetails;
    final styled =
        details != null &&
        details.any(
          (cue) =>
              cue.foregroundColor != null ||
              cue.backgroundColor != null ||
              cue.bold ||
              cue.italic ||
              cue.underline,
        );
    final Widget text;
    if (styled) {
      final spans = <InlineSpan>[];
      for (var index = 0; index < details.length; index++) {
        final cue = details[index];
        var cueStyle = textStyle;
        final foreground = cue.foregroundColor;
        if (foreground != null) {
          cueStyle = cueStyle.copyWith(color: Color(foreground));
        }
        final background = cue.backgroundColor;
        if (background != null) {
          cueStyle = cueStyle.copyWith(backgroundColor: Color(background));
        }
        if (cue.bold) cueStyle = cueStyle.copyWith(fontWeight: FontWeight.bold);
        if (cue.italic) {
          cueStyle = cueStyle.copyWith(fontStyle: FontStyle.italic);
        }
        if (cue.underline) {
          cueStyle = cueStyle.copyWith(decoration: TextDecoration.underline);
        }
        if (index > 0) spans.add(const TextSpan(text: '\n'));
        spans.add(TextSpan(text: cue.text, style: cueStyle));
      }
      text = Text.rich(
        TextSpan(style: textStyle, children: spans),
        key: ValueKey(
          preview ? 'video-subtitle-preview-text' : 'video-subtitle-text',
        ),
        textAlign: TextAlign.center,
      );
    } else {
      text = Text(
        cues.join('\n'),
        key: ValueKey(
          preview ? 'video-subtitle-preview-text' : 'video-subtitle-text',
        ),
        textAlign: TextAlign.center,
        style: textStyle,
      );
    }
    final overlayKey = ValueKey(
      preview ? 'video-subtitle-preview-overlay' : 'video-subtitle-overlay',
    );
    if (style == VideoSubtitleStyle.outline) {
      return KeyedSubtree(key: overlayKey, child: text);
    }
    return Container(
      key: overlayKey,
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.sm,
        vertical: t.metrics.xs,
      ),
      decoration: BoxDecoration(
        color: p.tagBackground,
        borderRadius: t.metrics.chipRadius,
      ),
      child: text,
    );
  }
}

/// 共享播放舞台：按当前会话状态渲染视频 / 加载 / 错误与画面比例。
class VideoPlaybackStage extends StatelessWidget {
  const VideoPlaybackStage({
    super.key,
    required this.session,
    required this.prefs,
    this.zoom,
    this.zoomEnabled = true,
    this.onMultiTouchChanged,
    this.subtitleBottomInset,
    this.disableAmbient = false,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final VideoZoomController? zoom;
  final bool zoomEnabled;
  final ValueChanged<bool>? onMultiTouchChanged;
  final double? subtitleBottomInset;
  final bool disableAmbient;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    if (session.status == VideoFeedStatus.error) {
      return _buildError(context, t);
    }
    final controller = session.controller;
    if (controller == null) {
      return _buildBuffering(context, t);
    }
    final view = controller.buildVideoView(context);
    final aspect = controller.aspectRatio;
    final Widget content;
    if (aspect == null || aspect <= 0) {
      content = view;
    } else {
      final size = MediaQuery.sizeOf(context);
      final portraitViewport = size.height >= size.width;
      // 竖屏片默认铺满整屏，让顶部 / 底部控件直接浮在视频上；
      // 横屏片在竖屏页保持完整显示（不裁两侧），下方仍给「全屏观看」。
      final fit =
          portraitViewport &&
              isLandscapeVideoAspect(aspect) &&
              prefs.fit == VideoFitMode.cover
          ? VideoFitMode.contain
          : prefs.fit;
      content = switch (fit) {
        VideoFitMode.contain => Center(
          child: AspectRatio(aspectRatio: aspect, child: view),
        ),
        VideoFitMode.cover => ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(width: aspect * 1000, height: 1000, child: view),
          ),
        ),
        VideoFitMode.stretch => ClipRect(
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(width: aspect * 1000, height: 1000, child: view),
          ),
        ),
      };
    }
    Widget stage = prefs.mirror
        ? Transform.flip(
            key: const ValueKey('video-mirror'),
            flipX: true,
            child: content,
          )
        : content;
    final zoom = this.zoom;
    if (zoom != null) {
      stage = VideoZoomLayer(
        controller: zoom,
        enabled: zoomEnabled,
        onMultiTouchChanged: onMultiTouchChanged,
        child: stage,
      );
    }
    if (session.buffering) {
      stage = Stack(
        fit: StackFit.expand,
        children: [
          stage,
          Center(child: _BufferingIndicator(tokens: t)),
        ],
      );
    }
    final cues = session.renderedSubtitleCues;
    if (cues.isNotEmpty) {
      final options = prefs.subtitleOptions;
      stage = Stack(
        fit: StackFit.expand,
        children: [
          stage,
          Positioned(
            left: t.metrics.lg,
            right: t.metrics.lg,
            bottom:
                (subtitleBottomInset ?? p.subtitleControlsInset) +
                options.bottomOffset,
            child: IgnorePointer(
              child: Center(
                child: VideoSubtitleOverlay(
                  cues: [for (final cue in cues) cue.text],
                  cueDetails: cues,
                  size: prefs.subtitleSize,
                  style: prefs.subtitleStyle,
                  options: options,
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (!prefs.ambientMode || disableAmbient) return stage;
    return VideoAmbientBackdrop(
      session: session,
      child: Padding(
        padding: EdgeInsets.all(t.metrics.sm),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(p.ambientCornerRadius),
          child: stage,
        ),
      ),
    );
  }

  Widget _buildBuffering(BuildContext context, ThemeTokens t) {
    return Center(child: _BufferingIndicator(tokens: t));
  }

  Widget _buildError(BuildContext context, ThemeTokens t) {
    final p = t.player;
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
              session.error ?? '播放失败了。',
              style: p.type.meta,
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
}

class _BufferingIndicator extends StatelessWidget {
  const _BufferingIndicator({required this.tokens});

  final ThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    final p = tokens.player;
    return IgnorePointer(
      child: Column(
        key: const ValueKey('video-buffering-indicator'),
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: tokens.metrics.actionButtonHeight,
            height: tokens.metrics.actionButtonHeight,
            child: CircularProgressIndicator(
              strokeWidth: tokens.metrics.xs,
              valueColor: AlwaysStoppedAnimation<Color>(p.foreground),
            ),
          ),
          SizedBox(height: tokens.metrics.sm),
          Text('缓冲中…', style: p.type.meta),
        ],
      ),
    );
  }
}

/// 非当前页的占位（竖滑翻页只保留一个解码器）。
class VideoPagePlaceholder extends StatelessWidget {
  const VideoPagePlaceholder({super.key, required this.series});

  final VideoSeries series;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.metrics.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(
              t.icons.movie,
              size: t.metrics.actionButtonHeight,
              color: p.muted,
            ),
            SizedBox(height: t.metrics.md),
            Text(
              series.title,
              style: p.type.heading,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// 竖屏播放器顶部 / 底部渐变遮罩：用 Positioned 贴边，矮窗口也不溢出。
class VideoPortraitScrims extends StatelessWidget {
  const VideoPortraitScrims({
    super.key,
    required this.topHeight,
    required this.bottomHeight,
  });

  final double topHeight;
  final double bottomHeight;

  @override
  Widget build(BuildContext context) {
    final p = context.tokens.player;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: topHeight,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [p.topScrim, Colors.transparent],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              height: bottomHeight,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [p.bottomScrim, Colors.transparent],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 播放器浮层上的透明图标按钮（顶部栏、横屏底栏）。
class VideoChromeButton extends StatelessWidget {
  const VideoChromeButton({
    super.key,
    required ThemeIcon icon,
    required this.label,
    required this.onTap,
    this.showLabel = false,
    this.labelText,
    this.iconSize,
  }) : themeIcon = icon,
       customIcon = null;

  const VideoChromeButton.custom({
    super.key,
    required Widget icon,
    required this.label,
    required this.onTap,
    this.showLabel = false,
    this.labelText,
    this.iconSize,
  }) : customIcon = icon,
       themeIcon = null;

  final ThemeIcon? themeIcon;
  final Widget? customIcon;
  final String label;
  final VoidCallback? onTap;
  final bool showLabel;
  final String? labelText;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final icon =
        customIcon ??
        PixelIcon(
          themeIcon!,
          size: iconSize ?? p.chromeIconSize,
          color: p.foreground,
          shadows: p.iconShadows,
        );
    final child = showLabel
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              SizedBox(width: t.metrics.xs),
              Text(labelText ?? label, style: p.type.chromeLabel),
            ],
          )
        : icon;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: p.chromeTouchSize,
            minHeight: p.chromeTouchSize,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
            child: Center(widthFactor: 1, heightFactor: 1, child: child),
          ),
        ),
      ),
    );
  }
}

/// 紧凑操作行里的纯图标按钮：44dp 触控区，无文字，用于清屏 / 退出全屏。
class VideoCompactIconButton extends StatelessWidget {
  const VideoCompactIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.tokens.player;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: p.compactBarHeight,
          height: p.compactBarHeight,
          child: Center(child: icon),
        ),
      ),
    );
  }
}

/// 红果式纯白操作按钮：透明底、实心纯白大图标、下面一行白色粗字。
class VideoActionRailButton extends StatelessWidget {
  const VideoActionRailButton({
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
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: p.actionTouchSize,
            minHeight: p.actionTouchSize,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: t.metrics.xs,
              vertical: t.metrics.xs / 2,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PixelIcon(
                  icon,
                  size: p.actionIconSize,
                  color: p.foreground,
                  shadows: p.iconShadows,
                ),
                SizedBox(height: t.metrics.xs / 2),
                Text(
                  label,
                  style: p.type.actionLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 视频画面上的半透明深色标签（集数、路径 / 时长 / 分辨率等）。
class VideoPlayerTag extends StatelessWidget {
  const VideoPlayerTag(this.label, {super.key, this.style});

  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.sm,
        vertical: t.metrics.xs / 2,
      ),
      decoration: BoxDecoration(
        color: p.tagBackground,
        borderRadius:
            t.metrics.chipRadius ?? t.metrics.badgeRadius ?? BorderRadius.zero,
      ),
      child: Text(
        label,
        style: style ?? p.type.tag,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// 推荐流顶部正中「推荐源 / 当前来源」两行文字按钮（与音乐 tab 一致）。
class VideoSourceSwitchButton extends StatelessWidget {
  const VideoSourceSwitchButton({
    super.key,
    required this.sourceName,
    required this.onTap,
  });

  final String sourceName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return Semantics(
      button: true,
      label: '推荐源，当前$sourceName',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: p.chromeTouchSize,
            maxWidth: t.metrics.popoverWidth * 0.5,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: t.metrics.sm,
              vertical: t.metrics.xs / 2,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '推荐源',
                  style: p.type.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: t.metrics.xs / 2),
                Text(
                  sourceName,
                  key: const ValueKey('video-source-name'),
                  style: p.type.sourceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 横屏片在竖屏页画面下方的「全屏观看」按钮。
class VideoFullscreenPill extends StatelessWidget {
  const VideoFullscreenPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return Semantics(
      button: true,
      label: '全屏观看',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.md,
            vertical: t.metrics.sm,
          ),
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
              VideoGlyphIcon(
                key: const ValueKey('video-fullscreen-glyph'),
                kind: VideoGlyphKind.fullscreenPortrait,
                size: p.chromeIconSize - t.metrics.xs,
                color: p.foreground,
                shadows: p.iconShadows,
              ),
              SizedBox(width: t.metrics.xs),
              Text('全屏观看', style: p.type.chromeLabel),
            ],
          ),
        ),
      ),
    );
  }
}

/// 中央播放 / 暂停 / 重播按钮：红果式纯白实心图标，无深色圆底 / 描边。
///
/// 不传 [onTap] 时只是视觉提示，点击穿过它交给下面的播放器手势；全屏级控件
/// 显示时传入 [onTap]，按钮自己消费点击并支持播放中的暂停图标。
class VideoCenterPlayButton extends StatelessWidget {
  const VideoCenterPlayButton({
    super.key,
    required this.replay,
    this.playing = false,
    this.onTap,
  });

  final bool replay;
  final bool playing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final interactive = onTap != null;
    final icon = !interactive
        ? (replay ? t.icons.replay : t.icons.playRounded)
        : playing
        ? t.icons.pauseRounded
        : (replay ? t.icons.replay : t.icons.playRounded);
    final label = interactive && playing ? '暂停' : (replay ? '重播' : '播放');
    final glyph = PixelIcon(
      icon,
      size: p.centerPlaySize,
      color: p.foreground,
      shadows: p.iconShadows,
    );
    // 非交互时只是视觉提示：不自己接手势，点击穿过它交给下面的播放器手势，
    // 这样暂停时从画面正中上下滑切集不会被按钮挡住。
    if (!interactive) {
      return Semantics(
        button: true,
        label: label,
        child: IgnorePointer(child: glyph),
      );
    }
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(padding: EdgeInsets.all(t.metrics.sm), child: glyph),
      ),
    );
  }
}

/// 共享可交互进度条：点击跳转并播放、直接拖动跟手、长按放大并显示预览小图。
///
/// 竖屏推荐流 / 竖屏整剧页 / 横屏叠层共用这一套；画面其它区域的左右拖 seek、
/// 双击 ±10 秒、长按 2x 由外层手势处理，进度条自己消费掉落在条上的手势。
class VideoSeekBar extends StatefulWidget {
  const VideoSeekBar({
    super.key,
    required this.session,
    this.showTimeRow = false,
    this.bookmarks = const <VideoBookmark>[],
    this.chapters = const <VideoChapter>[],
    this.onInteracting,
    this.onScrubbingChanged,
  });

  final VideoFeedSession session;

  /// 在进度条下方显示当前时间 / 总时长（竖屏推荐流）。
  final bool showTimeRow;

  /// 当前集的播放标记（在进度条上绘制标记点）。
  final List<VideoBookmark> bookmarks;

  /// 本地内嵌章节（在进度条上绘制章节点）。
  final List<VideoChapter> chapters;

  /// 交互开始 / 结束回调：横屏用来暂停 / 恢复自动隐藏。
  final ValueChanged<bool>? onInteracting;

  /// 长按预览开始 / 结束回调：页面据此临时隐藏其它浮层。
  final ValueChanged<bool>? onScrubbingChanged;

  @override
  State<VideoSeekBar> createState() => _VideoSeekBarState();
}

class _VideoSeekBarState extends State<VideoSeekBar> {
  static const int _frameBucketMs = 500;
  static const int _frameCacheLimit = 24;
  static const double _longPressDeadZone = 3;

  final Map<int, Uint8List> _frameCache = <int, Uint8List>{};
  MediaPlaybackController? _frameController;
  int _frameGeneration = 0;
  bool _frameLoading = false;
  Duration? _pendingFrameTarget;
  Uint8List? _previewBytes;

  bool _expanded = false;
  bool _wasPlaying = false;
  Future<void>? _pauseFuture;
  double? _targetRatio;
  Duration? _targetDuration;
  double? _longPressBaseRatio;
  Duration? _longPressBaseDuration;
  double _longPressAnchorDx = 0;

  void _syncController() {
    final controller = widget.session.controller;
    if (identical(controller, _frameController)) return;
    _frameController = controller;
    _frameGeneration += 1;
    _frameCache.clear();
    _previewBytes = null;
    _pendingFrameTarget = null;
    _frameLoading = false;
  }

  int _bucket(Duration value) => value.inMilliseconds ~/ _frameBucketMs;

  double _ratioOf(Duration position, Duration total) {
    if (total <= Duration.zero) return 0;
    return (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
  }

  double _ratioAt(double dx, double width, double inset) {
    final span = width - inset * 2;
    if (span <= 0) return 0;
    return ((dx - inset) / span).clamp(0.0, 1.0);
  }

  Duration _durationAt(Duration total, double ratio) =>
      Duration(milliseconds: (total.inMilliseconds * ratio).round());

  void _rememberFrame(Duration target, Uint8List bytes) {
    final bucket = _bucket(target);
    _frameCache.remove(bucket);
    _frameCache[bucket] = bytes;
    while (_frameCache.length > _frameCacheLimit) {
      _frameCache.remove(_frameCache.keys.first);
    }
  }

  void _requestFrame(Duration target) {
    if (!_expanded) return;
    if (_frameCache.containsKey(_bucket(target))) return;
    final controller = widget.session.controller;
    if (controller == null) return;
    if (_frameLoading) {
      _pendingFrameTarget = target;
      return;
    }
    final generation = _frameGeneration;
    _frameLoading = true;
    final aspect = widget.session.aspectRatio ?? 16 / 9;
    final longest = context.tokens.player.seekPreviewSampleSize.round();
    final width = (aspect >= 1 ? longest : longest * aspect).round().clamp(
      64,
      1280,
    );
    final height = (aspect >= 1 ? longest / aspect : longest).round().clamp(
      64,
      1280,
    );
    unawaited(() async {
      Uint8List? bytes;
      try {
        bytes = await controller.loadVideoFrame(
          target,
          width: width,
          height: height,
        );
      } catch (_) {
        bytes = null;
      }
      if (!mounted || generation != _frameGeneration) return;
      _frameLoading = false;
      if (bytes != null) {
        _rememberFrame(target, bytes);
        final current = _targetDuration;
        if (_expanded &&
            current != null &&
            _bucket(current) == _bucket(target)) {
          setState(() => _previewBytes = bytes);
        }
      }
      final pending = _pendingFrameTarget;
      _pendingFrameTarget = null;
      if (_expanded && pending != null && _bucket(pending) != _bucket(target)) {
        _requestFrame(pending);
      }
    }());
  }

  void _beginScrub() {
    _wasPlaying = widget.session.playing;
    if (_wasPlaying) {
      _pauseFuture = widget.session.pause();
    } else {
      _pauseFuture = null;
    }
    widget.onInteracting?.call(true);
  }

  Future<void> _waitPause() async {
    final pause = _pauseFuture;
    _pauseFuture = null;
    if (pause == null) return;
    try {
      await pause;
    } catch (_) {
      // 暂停失败不阻塞跳转
    }
  }

  Future<void> _handleTap(Offset local, double width, double inset) async {
    final total = widget.session.duration;
    if (total <= Duration.zero) return;
    final target = _durationAt(total, _ratioAt(local.dx, width, inset));
    widget.onInteracting?.call(true);
    try {
      await widget.session.seek(target);
      if (!widget.session.playing) {
        await widget.session.togglePlay();
      }
    } finally {
      widget.onInteracting?.call(false);
    }
  }

  Duration _clampDuration(Duration value, Duration total) {
    if (value < Duration.zero) return Duration.zero;
    if (value > total) return total;
    return value;
  }

  void _startDirectDrag(Offset local, double width, double inset) {
    final total = widget.session.duration;
    if (total <= Duration.zero) return;
    final ratio = _ratioAt(local.dx, width, inset);
    _beginScrub();
    setState(() {
      _expanded = false;
      _longPressBaseRatio = null;
      _longPressBaseDuration = null;
      _targetRatio = ratio;
      _targetDuration = _durationAt(total, ratio);
    });
  }

  void _startLongPress(Offset local, double width, double inset) {
    final total = widget.session.duration;
    if (total <= Duration.zero) return;
    // 长按只进入预览并暂停，不把目标跳到手指落点；目标先停在当前播放位置，
    // 之后只有左右滑动的相对位移才改变目标。
    final position = _clampDuration(widget.session.position, total);
    final ratio = _ratioOf(position, total);
    _beginScrub();
    setState(() {
      _expanded = true;
      _longPressBaseRatio = ratio;
      _longPressBaseDuration = position;
      _longPressAnchorDx = local.dx;
      _targetRatio = ratio;
      _targetDuration = position;
      _previewBytes = _frameCache[_bucket(position)];
    });
    widget.onScrubbingChanged?.call(true);
    _requestFrame(position);
  }

  /// 未长按的直接横向拖动：目标按手指绝对位置跟手。
  void _updateDirectTarget(Offset local, double width, double inset) {
    if (_expanded || _targetRatio == null) return;
    final total = widget.session.duration;
    if (total <= Duration.zero) return;
    final ratio = _ratioAt(local.dx, width, inset);
    final target = _durationAt(total, ratio);
    if (ratio == _targetRatio && target == _targetDuration) return;
    setState(() {
      _targetRatio = ratio;
      _targetDuration = target;
    });
  }

  /// 长按预览中的横向滑动：以按住瞬间为起点，左右位移按进度条宽度折算时长。
  void _updateLongPressTarget(Offset local, double width, double inset) {
    if (!_expanded) return;
    final total = widget.session.duration;
    final baseRatio = _longPressBaseRatio;
    final baseDuration = _longPressBaseDuration;
    if (total <= Duration.zero || baseRatio == null || baseDuration == null) {
      return;
    }
    final span = width - inset * 2;
    if (span <= 0) return;
    final dx = local.dx - _longPressAnchorDx;
    final ratio = dx.abs() <= _longPressDeadZone
        ? baseRatio
        : (baseRatio + dx / span).clamp(0.0, 1.0);
    final target = _durationAt(total, ratio);
    if (ratio == _targetRatio && target == _targetDuration) return;
    final cached = _frameCache[_bucket(target)];
    setState(() {
      _targetRatio = ratio;
      _targetDuration = target;
      if (cached != null) _previewBytes = cached;
    });
    _requestFrame(target);
  }

  Future<void> _finishScrub() async {
    final target = _targetDuration;
    if (_targetRatio == null || target == null) return;
    final wasPlaying = _wasPlaying;
    final wasScrubbing = _expanded;
    final baseDuration = _longPressBaseDuration;
    // 长按后完全没滑出目标（或滑回原点）：不提交 seek，只退出预览并恢复原播放态。
    final skipSeek =
        wasScrubbing && baseDuration != null && target == baseDuration;
    _wasPlaying = false;
    await _waitPause();
    if (!skipSeek) {
      await widget.session.seek(target);
    }
    if (wasPlaying && mounted && !widget.session.playing) {
      await widget.session.togglePlay();
    }
    if (!mounted) return;
    setState(() {
      _expanded = false;
      _targetRatio = null;
      _targetDuration = null;
      _longPressBaseRatio = null;
      _longPressBaseDuration = null;
      _longPressAnchorDx = 0;
    });
    if (wasScrubbing) widget.onScrubbingChanged?.call(false);
    widget.onInteracting?.call(false);
  }

  Future<void> _cancelScrub() async {
    if (_targetRatio == null) return;
    final wasPlaying = _wasPlaying;
    final wasScrubbing = _expanded;
    _wasPlaying = false;
    await _waitPause();
    if (wasPlaying && mounted && !widget.session.playing) {
      await widget.session.togglePlay();
    }
    if (!mounted) return;
    setState(() {
      _expanded = false;
      _targetRatio = null;
      _targetDuration = null;
      _longPressBaseRatio = null;
      _longPressBaseDuration = null;
      _longPressAnchorDx = 0;
    });
    if (wasScrubbing) widget.onScrubbingChanged?.call(false);
    widget.onInteracting?.call(false);
  }

  Widget _buildPreview(BuildContext context, ThemeTokens t, double maxWidth) {
    final p = t.player;
    final duration = widget.session.duration;
    final target = _targetDuration ?? widget.session.position;
    final aspect = widget.session.aspectRatio ?? 16 / 9;
    var previewWidth = math.min(p.seekPreviewMaxWidth, maxWidth);
    var previewHeight = previewWidth / aspect;
    if (previewHeight > p.seekPreviewMaxHeight) {
      previewHeight = p.seekPreviewMaxHeight;
      previewWidth = previewHeight * aspect;
    }
    final placeholder = Center(
      child: PixelIcon(t.icons.movie, size: t.metrics.icon, color: p.muted),
    );
    final bytes = _previewBytes;
    return Column(
      key: const ValueKey('video-seek-preview'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: previewWidth,
          height: previewHeight,
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(p.seekPreviewRadius),
            border: Border.all(color: p.track, width: p.seekPreviewBorderWidth),
          ),
          clipBehavior: Clip.antiAlias,
          child: bytes == null
              ? placeholder
              : Image.memory(
                  bytes,
                  key: const ValueKey('video-seek-preview-image'),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => placeholder,
                ),
        ),
        SizedBox(height: t.metrics.sm),
        Text.rich(
          key: const ValueKey('video-seek-preview-time'),
          TextSpan(
            children: [
              TextSpan(text: formatVideoClock(target), style: p.type.scrubTime),
              TextSpan(
                text: '/${formatVideoClock(duration)}',
                style: p.type.scrubTotal,
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    _syncController();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final inset = math.max(p.seekThumbSize, p.seekExpandedThumbWidth) / 2;
        final duration = widget.session.duration;
        final currentRatio = _ratioOf(widget.session.position, duration);
        final active = _targetRatio != null;
        final targetRatio = _targetRatio ?? currentRatio;
        final buffered = <_SeekRange>[];
        if (duration > Duration.zero) {
          for (final range in widget.session.bufferedRanges) {
            final start = _ratioOf(range.start, duration);
            final end = _ratioOf(range.end, duration);
            if (end > start) buffered.add(_SeekRange(start: start, end: end));
          }
        }
        final preview = _expanded ? _buildPreview(context, t, width) : null;
        final bookmarkRatios = <double>[];
        if (duration > Duration.zero) {
          for (final bookmark in widget.bookmarks) {
            bookmarkRatios.add(_ratioOf(bookmark.position, duration));
          }
        }
        final chapterRatios = <double>[];
        if (duration > Duration.zero) {
          for (final chapter in widget.chapters) {
            if (chapter.start <= Duration.zero) continue;
            final ratio = _ratioOf(chapter.start, duration);
            if (ratio > 0 && ratio < 1) chapterRatios.add(ratio);
          }
        }
        final bar = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            unawaited(_handleTap(details.localPosition, width, inset));
          },
          onHorizontalDragStart: (details) {
            _startDirectDrag(details.localPosition, width, inset);
          },
          onHorizontalDragUpdate: (details) {
            _updateDirectTarget(details.localPosition, width, inset);
          },
          onHorizontalDragEnd: (_) => unawaited(_finishScrub()),
          onHorizontalDragCancel: () => unawaited(_cancelScrub()),
          onLongPressStart: (details) {
            _startLongPress(details.localPosition, width, inset);
          },
          onLongPressMoveUpdate: (details) {
            _updateLongPressTarget(details.localPosition, width, inset);
          },
          onLongPressEnd: (_) => unawaited(_finishScrub()),
          onLongPressCancel: () => unawaited(_cancelScrub()),
          child: SizedBox(
            width: width,
            height: p.seekTouchHeight,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: _expanded ? 1 : 0),
              duration: t.motion.fast,
              curve: Curves.easeOut,
              builder: (context, expansion, _) {
                return CustomPaint(
                  key: const ValueKey('video-seek-track'),
                  painter: _VideoSeekPainter(
                    currentRatio: currentRatio,
                    targetRatio: targetRatio,
                    active: active,
                    expansion: expansion,
                    inset: inset,
                    track: p.track,
                    // 已缓冲段深一档，已播放段与长按目标区间使用主题强调色。
                    buffered: p.buffered,
                    bufferedRanges: buffered,
                    played: t.colors.accent,
                    range: t.colors.accent,
                    thumb: p.thumb,
                    normalHeight: p.seekNormalHeight,
                    expandedHeight: p.seekExpandedHeight,
                    thumbSize: p.seekThumbSize,
                    expandedThumbWidth: p.seekExpandedThumbWidth,
                    expandedThumbHeight: p.seekExpandedThumbHeight,
                    markerWidth: p.seekMarkerWidth,
                    markerHeight: p.seekMarkerHeight,
                    bookmarks: bookmarkRatios,
                    bookmark: p.seekBookmark,
                    bookmarkWidth: p.seekBookmarkWidth,
                    bookmarkHeight: p.seekBookmarkHeight,
                    chapters: chapterRatios,
                    chapter: p.seekChapter,
                    chapterWidth: p.seekChapterWidth,
                    chapterHeight: p.seekChapterHeight,
                  ),
                );
              },
            ),
          ),
        );
        return SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  bar,
                  if (preview != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: p.seekTouchHeight + t.metrics.sm,
                      child: IgnorePointer(child: preview),
                    ),
                ],
              ),
              if (widget.showTimeRow && !_expanded) ...[
                SizedBox(height: t.metrics.xs),
                Row(
                  children: [
                    Text(
                      formatVideoClock(widget.session.position),
                      style: p.type.time,
                    ),
                    const Spacer(),
                    Text(formatVideoClock(duration), style: p.type.time),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SeekRange {
  const _SeekRange({required this.start, required this.end});

  final double start;
  final double end;
}

class _VideoSeekPainter extends CustomPainter {
  const _VideoSeekPainter({
    required this.currentRatio,
    required this.targetRatio,
    required this.active,
    required this.expansion,
    required this.inset,
    required this.track,
    required this.buffered,
    required this.bufferedRanges,
    required this.played,
    required this.range,
    required this.thumb,
    required this.normalHeight,
    required this.expandedHeight,
    required this.thumbSize,
    required this.expandedThumbWidth,
    required this.expandedThumbHeight,
    required this.markerWidth,
    required this.markerHeight,
    required this.bookmarks,
    required this.bookmark,
    required this.bookmarkWidth,
    required this.bookmarkHeight,
    this.chapters = const <double>[],
    this.chapter,
    this.chapterWidth = 2,
    this.chapterHeight = 8,
  });

  final double currentRatio;
  final double targetRatio;
  final bool active;
  final double expansion;
  final double inset;
  final Color track;
  final Color buffered;
  final List<_SeekRange> bufferedRanges;
  final Color played;
  final Color range;
  final Color thumb;
  final double normalHeight;
  final double expandedHeight;
  final double thumbSize;
  final double expandedThumbWidth;
  final double expandedThumbHeight;
  final double markerWidth;
  final double markerHeight;
  final List<double> bookmarks;
  final Color bookmark;
  final double bookmarkWidth;
  final double bookmarkHeight;
  final List<double> chapters;
  final Color? chapter;
  final double chapterWidth;
  final double chapterHeight;

  double _lerp(double a, double b) => a + (b - a) * expansion;

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final span = math.max(0.0, size.width - inset * 2);
    double xOf(double ratio) => inset + ratio * span;
    final trackHeight = _lerp(normalHeight, expandedHeight);
    final rect = Rect.fromLTWH(
      0,
      centerY - trackHeight / 2,
      size.width,
      trackHeight,
    );
    final trackRRect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(trackHeight / 2),
    );
    final currentX = xOf(currentRatio);
    final targetX = xOf(targetRatio);
    canvas.save();
    canvas.clipRRect(trackRRect);
    canvas.drawRect(rect, Paint()..color = track);
    final bufferedPaint = Paint()..color = buffered;
    for (final bufferedRange in bufferedRanges) {
      final left = xOf(bufferedRange.start);
      final right = xOf(bufferedRange.end);
      if (right > left) {
        canvas.drawRect(
          Rect.fromLTRB(left, rect.top, right, rect.bottom),
          bufferedPaint,
        );
      }
    }
    canvas.drawRect(
      Rect.fromLTRB(0, rect.top, currentX, rect.bottom),
      Paint()..color = played,
    );
    if (active && (targetX - currentX).abs() > 0.5) {
      final left = math.min(currentX, targetX);
      final right = math.max(currentX, targetX);
      canvas.drawRect(
        Rect.fromLTRB(left, rect.top, right, rect.bottom),
        Paint()..color = range,
      );
    }
    canvas.restore();
    final chapterColor = chapter;
    if (chapterColor != null && chapters.isNotEmpty) {
      final chapterPaint = Paint()..color = chapterColor;
      for (final ratio in chapters) {
        final x = xOf(ratio.clamp(0.0, 1.0));
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, centerY),
            width: chapterWidth,
            height: math.min(size.height, chapterHeight + trackHeight / 2),
          ),
          Radius.circular(chapterWidth / 2),
        );
        canvas.drawRRect(rect, chapterPaint);
      }
    }
    if (bookmarks.isNotEmpty) {
      final bookmarkPaint = Paint()..color = bookmark;
      for (final ratio in bookmarks) {
        final x = xOf(ratio.clamp(0.0, 1.0));
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, centerY),
            width: bookmarkWidth,
            height: _lerp(bookmarkHeight, bookmarkHeight + trackHeight),
          ),
          Radius.circular(bookmarkWidth / 2),
        );
        canvas.drawRRect(rect, bookmarkPaint);
      }
    }
    if (active) {
      final markerH = _lerp(trackHeight, markerHeight);
      final markerRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(currentX, centerY),
          width: markerWidth,
          height: markerH,
        ),
        Radius.circular(markerWidth / 2),
      );
      canvas.drawRRect(markerRect, Paint()..color = thumb);
    }
    final thumbW = _lerp(thumbSize, expandedThumbWidth);
    final thumbH = _lerp(thumbSize, expandedThumbHeight);
    final thumbRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(targetX, centerY),
        width: thumbW,
        height: thumbH,
      ),
      Radius.circular(math.min(thumbW, thumbH) / 2),
    );
    canvas.drawRRect(thumbRect, Paint()..color = thumb);
  }

  @override
  bool shouldRepaint(covariant _VideoSeekPainter oldDelegate) {
    return oldDelegate.currentRatio != currentRatio ||
        oldDelegate.targetRatio != targetRatio ||
        oldDelegate.active != active ||
        oldDelegate.expansion != expansion ||
        oldDelegate.inset != inset ||
        oldDelegate.track != track ||
        oldDelegate.buffered != buffered ||
        !_sameRanges(oldDelegate.bufferedRanges, bufferedRanges) ||
        oldDelegate.played != played ||
        oldDelegate.range != range ||
        oldDelegate.thumb != thumb ||
        oldDelegate.normalHeight != normalHeight ||
        oldDelegate.expandedHeight != expandedHeight ||
        oldDelegate.thumbSize != thumbSize ||
        oldDelegate.expandedThumbWidth != expandedThumbWidth ||
        oldDelegate.expandedThumbHeight != expandedThumbHeight ||
        oldDelegate.markerWidth != markerWidth ||
        oldDelegate.markerHeight != markerHeight ||
        oldDelegate.bookmark != bookmark ||
        oldDelegate.bookmarkWidth != bookmarkWidth ||
        oldDelegate.bookmarkHeight != bookmarkHeight ||
        oldDelegate.chapter != chapter ||
        oldDelegate.chapterWidth != chapterWidth ||
        oldDelegate.chapterHeight != chapterHeight ||
        !_sameValues(oldDelegate.bookmarks, bookmarks) ||
        !_sameValues(oldDelegate.chapters, chapters);
  }

  static bool _sameValues(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameRanges(List<_SeekRange> a, List<_SeekRange> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].start != b[i].start || a[i].end != b[i].end) return false;
    }
    return true;
  }
}

/// 居中轻提示（±10 秒、倍速、横屏切集）。
class VideoHud extends StatelessWidget {
  const VideoHud({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return IgnorePointer(
      child: Center(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.lg,
            vertical: t.metrics.sm,
          ),
          decoration: BoxDecoration(
            color: p.hudBackground,
            borderRadius:
                t.metrics.chipRadius ??
                t.metrics.badgeRadius ??
                BorderRadius.zero,
          ),
          child: Text(text, style: p.type.hud),
        ),
      ),
    );
  }
}

/// 右上 / 右下 HUD 快捷槽：只显示图标，语义标签保留控件名。
class VideoHudQuickBar extends StatelessWidget {
  const VideoHudQuickBar({
    super.key,
    required this.controls,
    required this.onControl,
    required this.keyPrefix,
  });

  final List<VideoHudControl> controls;
  final ValueChanged<VideoHudControl> onControl;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (controls.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final control in controls)
          VideoChromeButton(
            key: ValueKey('$keyPrefix-hud-${control.name}'),
            icon: videoHudControlIcon(t, control),
            label: control.label,
            onTap: () => onControl(control),
          ),
      ],
    );
  }
}

/// 横屏全屏叠层：顶部返回 / 标题 / 锁定 / 更多，底部播放、时间、进度、收藏、分享。
///
/// 控件是否显示由调用方管理（含自动隐藏与暂停保持）；这里只摆控件。
class VideoLandscapeOverlay extends StatelessWidget {
  const VideoLandscapeOverlay({
    super.key,
    required this.session,
    required this.title,
    this.episodeLabel,
    required this.onExit,
    required this.onMore,
    this.onLock,
    required this.onToggleFavorite,
    required this.onShare,
    required this.onSeekingChanged,
    required this.scrubbing,
    required this.onScrubbingChanged,
  });

  final VideoFeedSession session;
  final String title;
  final String? episodeLabel;
  final VoidCallback onExit;
  final VoidCallback onMore;
  final VoidCallback? onLock;
  final VoidCallback onToggleFavorite;
  final VoidCallback onShare;
  final ValueChanged<bool> onSeekingChanged;
  final bool scrubbing;
  final ValueChanged<bool> onScrubbingChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final duration = session.duration;
    final position = session.position;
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
              const Spacer(),
              Container(
                height: t.metrics.homeHeaderHeight * 2.5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [p.bottomScrim, Colors.transparent],
                  ),
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: t.metrics.md,
              vertical: t.metrics.sm,
            ),
            child: Column(
              children: [
                IgnorePointer(
                  ignoring: scrubbing,
                  child: Opacity(
                    opacity: scrubbing ? 0 : 1,
                    child: Row(
                      children: [
                        VideoChromeButton(
                          key: const ValueKey('video-landscape-exit'),
                          icon: t.icons.arrowBack,
                          label: '返回',
                          onTap: onExit,
                        ),
                        SizedBox(width: t.metrics.xs),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  title,
                                  style: p.type.heading,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (episodeLabel != null) ...[
                                SizedBox(width: t.metrics.sm),
                                Text(
                                  episodeLabel!,
                                  style: p.type.meta,
                                  maxLines: 1,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (onLock != null)
                          VideoChromeButton(
                            key: const ValueKey('video-landscape-lock'),
                            icon: t.icons.lock,
                            label: '锁定',
                            onTap: onLock,
                          ),
                        VideoChromeButton(
                          key: const ValueKey('video-landscape-more'),
                          icon: t.icons.more,
                          label: '更多',
                          onTap: onMore,
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    IgnorePointer(
                      ignoring: scrubbing,
                      child: Opacity(
                        opacity: scrubbing ? 0 : 1,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            VideoChromeButton(
                              key: const ValueKey('video-landscape-play'),
                              icon: session.playing
                                  ? t.icons.pauseRounded
                                  : (session.completed
                                        ? t.icons.replay
                                        : t.icons.playRounded),
                              label: session.playing ? '暂停' : '播放',
                              onTap: () => unawaited(session.togglePlay()),
                            ),
                            SizedBox(width: t.metrics.xs),
                            Text(
                              formatVideoClock(position),
                              style: p.type.time,
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: t.metrics.sm),
                    Expanded(
                      child: VideoSeekBar(
                        key: const ValueKey('video-landscape-seek'),
                        session: session,
                        bookmarks: session.currentBookmarks,
                        chapters: session.chapters,
                        onInteracting: onSeekingChanged,
                        onScrubbingChanged: onScrubbingChanged,
                      ),
                    ),
                    SizedBox(width: t.metrics.sm),
                    IgnorePointer(
                      ignoring: scrubbing,
                      child: Opacity(
                        opacity: scrubbing ? 0 : 1,
                        child: Text(
                          formatVideoClock(duration),
                          style: p.type.time,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: t.metrics.xs),
                IgnorePointer(
                  ignoring: scrubbing,
                  child: Opacity(
                    opacity: scrubbing ? 0 : 1,
                    child: Row(
                      children: [
                        VideoActionRailButton(
                          key: const ValueKey('video-landscape-favorite'),
                          icon: t.icons.favoriteFilled,
                          label: session.isFavorite ? '已收藏' : '收藏',
                          onTap: onToggleFavorite,
                        ),
                        SizedBox(width: t.metrics.md),
                        VideoActionRailButton(
                          key: const ValueKey('video-landscape-share'),
                          icon: t.icons.shareFilled,
                          label: '分享',
                          onTap: onShare,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
