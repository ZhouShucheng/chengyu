import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../ui/ui.dart';
import '../../widgets/music_artwork.dart';
import '../../session/music_track.dart';

/// 音乐播放页中心的黑胶唱机：唱片中心嵌封面，播放时缓慢旋转；
/// 减少动画或暂停时静止，唱臂固定。
class MusicTurntable extends StatefulWidget {
  const MusicTurntable({
    super.key,
    required this.track,
    required this.playing,
    required this.loading,
  });

  final MusicTrack track;
  final bool playing;
  final bool loading;

  @override
  State<MusicTurntable> createState() => _MusicTurntableState();
}

class _MusicTurntableState extends State<MusicTurntable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this);
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = context.tokens;
    _reduceMotion = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final period = t.motion.slow * 24;
    final changed = _spin.duration != period;
    if (changed) _spin.duration = period;
    if (_reduceMotion) {
      _spin.stop();
      _spin.value = 0;
    } else if (changed && _spin.isAnimating) {
      _spin.stop();
    }
    _syncSpin();
  }

  @override
  void didUpdateWidget(covariant MusicTurntable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.progressKey != widget.track.progressKey) {
      _spin.value = 0;
    }
    _syncSpin();
  }

  void _syncSpin() {
    final shouldSpin = widget.playing && !widget.loading && !_reduceMotion;
    final period = _spin.duration;
    if (!shouldSpin) {
      if (_spin.isAnimating) _spin.stop();
      return;
    }
    if (period == null || period <= Duration.zero) return;
    if (!_spin.isAnimating) _spin.repeat();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.max(
          0.0,
          math.min(constraints.maxWidth, constraints.maxHeight),
        );
        return Center(
          child: SizedBox(
            key: const ValueKey('music-turntable'),
            width: side,
            height: side,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: m.card,
                      borderRadius: t.metrics.panelRadius,
                      border: Border.all(
                        color: m.outline,
                        width: t.metrics.border / 2,
                      ),
                      boxShadow: [
                        if (!t.metrics.flat && t.metrics.shadow > 0)
                          BoxShadow(
                            color: m.shadow,
                            offset: Offset(t.metrics.shadow, t.metrics.shadow),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: side * 0.08,
                  top: side * 0.13,
                  width: side * 0.78,
                  height: side * 0.78,
                  child: RotationTransition(
                    key: const ValueKey('music-vinyl'),
                    turns: _spin,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          painter: _VinylPainter(
                            tokens: m,
                            borderWidth: t.metrics.border,
                          ),
                        ),
                        Center(
                          child: MusicArtwork(
                            track: widget.track,
                            circle: true,
                            size: side * 0.78 * 0.56,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _TonearmPainter(
                        tokens: m,
                        borderWidth: t.metrics.border,
                        shadowOffset: t.metrics.flat ? 0 : t.metrics.shadow,
                      ),
                    ),
                  ),
                ),
                if (widget.loading)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: Container(
                          width: t.metrics.buttonHeight,
                          height: t.metrics.buttonHeight,
                          padding: EdgeInsets.all(t.metrics.sm),
                          decoration: BoxDecoration(
                            color: m.surface,
                            shape: BoxShape.circle,
                          ),
                          child: CircularProgressIndicator(
                            strokeWidth: t.metrics.border,
                            color: m.played,
                          ),
                        ),
                      ),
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

class _VinylPainter extends CustomPainter {
  const _VinylPainter({required this.tokens, required this.borderWidth});

  final AppMusicPlayerTokens tokens;
  final double borderWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;
    canvas.drawCircle(center, radius, Paint()..color = tokens.disc);

    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..color = tokens.discGroove
      ..strokeWidth = math.max(borderWidth * 0.5, radius * 0.008);
    for (var index = 0; index < 9; index += 1) {
      final factor = 0.34 + index * 0.068;
      if (factor > 0.94) break;
      canvas.drawCircle(center, radius * factor, groove);
    }

    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..color = tokens.discRim
      ..strokeWidth = math.max(borderWidth, radius * 0.014);
    canvas.drawCircle(center, radius - rim.strokeWidth / 2, rim);
  }

  @override
  bool shouldRepaint(covariant _VinylPainter oldDelegate) =>
      oldDelegate.tokens != tokens || oldDelegate.borderWidth != borderWidth;
}

class _TonearmPainter extends CustomPainter {
  const _TonearmPainter({
    required this.tokens,
    required this.borderWidth,
    required this.shadowOffset,
  });

  final AppMusicPlayerTokens tokens;
  final double borderWidth;
  final double shadowOffset;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final pivot = Offset(w * 0.84, h * 0.21);
    final armPath = Path()
      ..moveTo(pivot.dx, pivot.dy)
      ..lineTo(w * 0.84, h * 0.53)
      ..quadraticBezierTo(w * 0.84, h * 0.66, w * 0.76, h * 0.75);
    final armWidth = math.max(borderWidth * 1.5, w * 0.011);

    if (shadowOffset > 0) {
      final shadow = armPath.shift(Offset(shadowOffset, shadowOffset));
      canvas.drawPath(
        shadow,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = tokens.shadow
          ..strokeWidth = armWidth
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.drawPath(
      armPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = tokens.arm
        ..strokeWidth = armWidth
        ..strokeCap = StrokeCap.round,
    );

    // 顶部配重。
    final weightRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.84, h * 0.085),
        width: w * 0.10,
        height: w * 0.06,
      ),
      Radius.circular(w * 0.016),
    );
    canvas.drawRRect(weightRect, Paint()..color = tokens.armWeight);
    canvas.drawRRect(
      weightRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = tokens.outline
        ..strokeWidth = borderWidth / 2,
    );

    // 转轴与内圈。
    canvas.drawCircle(pivot, w * 0.072, Paint()..color = tokens.surfaceAlt);
    canvas.drawCircle(
      pivot,
      w * 0.072,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = tokens.arm
        ..strokeWidth = borderWidth,
    );
    canvas.drawCircle(pivot, w * 0.03, Paint()..color = tokens.armWeight);

    // 唱头。
    canvas.save();
    canvas.translate(w * 0.755, h * 0.775);
    canvas.rotate(-0.55);
    final headRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w * 0.085, height: w * 0.038),
      Radius.circular(w * 0.018),
    );
    canvas.drawRRect(headRect, Paint()..color = tokens.surfaceAlt);
    canvas.drawRRect(
      headRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = tokens.arm
        ..strokeWidth = borderWidth,
    );
    canvas.drawCircle(
      Offset(0, 0),
      w * 0.011,
      Paint()..color = tokens.armWeight,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TonearmPainter oldDelegate) =>
      oldDelegate.tokens != tokens ||
      oldDelegate.borderWidth != borderWidth ||
      oldDelegate.shadowOffset != shadowOffset;
}
