import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../ui/ui.dart';
import '../../session/music_format.dart';
import 'music_player_style.dart';

/// 仿汽水音乐倍速弹窗的刻度滑杆：胶囊轨道 + 均匀刻度 + 竖向圆角滑块。
///
/// 数值范围 0.5–2.0，拖动 / 点击吸附到 0.1 步进；显示位置按实际倍速连续绘制，
/// 因此经典模式留下的 0.75x / 1.25x 等值也能准确落在刻度之间。
class MusicSpeedSlider extends StatelessWidget {
  const MusicSpeedSlider({
    super.key,
    required this.value,
    required this.palette,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final MusicPlayerPalette palette;
  final ValueChanged<double> onChanged;
  final VoidCallback onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final clamped = value.clamp(musicSpeedMin, musicSpeedMax).toDouble();
    final fraction =
        (clamped - musicSpeedMin) / (musicSpeedMax - musicSpeedMin);
    final capsuleHeight = t.metrics.buttonHeight + t.metrics.sm;
    final thumbWidth = t.metrics.sm;
    final thumbHeight = t.metrics.buttonHeight;
    final inset = thumbWidth / 2 + t.metrics.xs;
    final tickCount =
        ((musicSpeedMax - musicSpeedMin) / musicSpeedStep).round() + 1;
    final nextUp = quantizeMusicSpeed(clamped + musicSpeedStep);
    final nextDown = quantizeMusicSpeed(clamped - musicSpeedStep);

    void commit(double speed) {
      onChanged(quantizeMusicSpeed(speed));
      onChangeEnd();
    }

    return Semantics(
      slider: true,
      label: '播放倍速',
      value: formatMusicSpeed(clamped),
      increasedValue: formatMusicSpeed(nextUp),
      decreasedValue: formatMusicSpeed(nextDown),
      onIncrease: () => commit(nextUp),
      onDecrease: () => commit(nextDown),
      child: SizedBox(
        height: capsuleHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final usable = width - inset * 2;
            double speedAt(double dx) {
              if (usable <= 0) return clamped;
              final position = ((dx - inset) / usable).clamp(0.0, 1.0);
              return musicSpeedMin + position * (musicSpeedMax - musicSpeedMin);
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                onChanged(
                  quantizeMusicSpeed(speedAt(details.localPosition.dx)),
                );
                onChangeEnd();
              },
              onHorizontalDragStart: (details) => onChanged(
                quantizeMusicSpeed(speedAt(details.localPosition.dx)),
              ),
              onHorizontalDragUpdate: (details) => onChanged(
                quantizeMusicSpeed(speedAt(details.localPosition.dx)),
              ),
              onHorizontalDragEnd: (_) => onChangeEnd(),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: t.metrics.buttonRadius,
                        border: Border.all(
                          color: palette.outline,
                          width: t.metrics.border / 2,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: inset,
                    right: inset,
                    top: 0,
                    bottom: 0,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < tickCount; i += 1)
                          Container(
                            width: t.metrics.border,
                            height: t.metrics.sm,
                            decoration: BoxDecoration(
                              color: palette.track,
                              borderRadius: t.metrics.chipRadius,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: inset + usable * fraction - thumbWidth / 2,
                    child: Container(
                      width: thumbWidth,
                      height: thumbHeight,
                      decoration: BoxDecoration(
                        color: palette.played,
                        borderRadius: t.metrics.chipRadius,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 播放器舞台背景：主题渐变 + 顶部柔光，不按封面动态取色。
class MusicPlayerBackdrop extends StatelessWidget {
  const MusicPlayerBackdrop({super.key, required this.palette});

  final MusicPlayerPalette palette;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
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
                          colors: [palette.glow, Colors.transparent],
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
    );
  }
}

class MusicPlayerProgressBar extends StatelessWidget {
  const MusicPlayerProgressBar({
    super.key,
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.onChangeEnd,
    required this.palette,
    this.height,
  });

  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final VoidCallback onChangeEnd;
  final MusicPlayerPalette palette;

  /// 触控区高度；为空时使用 `metrics.buttonHeight`。
  final double? height;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final clamped = value.clamp(0.0, 1.0).toDouble();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        double fraction(double dx) =>
            width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0).toDouble();
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: enabled
              ? (details) {
                  onChanged(fraction(details.localPosition.dx));
                  onChangeEnd();
                }
              : null,
          onHorizontalDragStart: enabled
              ? (details) => onChanged(fraction(details.localPosition.dx))
              : null,
          onHorizontalDragUpdate: enabled
              ? (details) => onChanged(fraction(details.localPosition.dx))
              : null,
          onHorizontalDragEnd: enabled ? (_) => onChangeEnd() : null,
          child: SizedBox(
            height: height ?? t.metrics.buttonHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: t.metrics.xs,
                  decoration: BoxDecoration(
                    color: palette.progressTrack,
                    borderRadius: t.metrics.borderRadiusScaled(0.35),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: clamped,
                    child: Container(
                      height: t.metrics.xs,
                      decoration: BoxDecoration(
                        color: palette.progressPlayed,
                        borderRadius: t.metrics.borderRadiusScaled(0.35),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(clamped * 2 - 1, 0),
                  child: Container(
                    width: t.metrics.iconSmall,
                    height: t.metrics.iconSmall,
                    decoration: BoxDecoration(
                      color: palette.progressThumb,
                      shape: BoxShape.circle,
                      boxShadow: [
                        if (!t.metrics.flat && palette.progressThumbGlow.a > 0)
                          BoxShadow(
                            color: palette.progressThumbGlow,
                            blurRadius: t.metrics.md,
                            spreadRadius: t.metrics.xs / 2,
                          ),
                      ],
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

/// 统一音乐页「推荐」tab 顶部正中的推荐源按钮：只显示当前来源文字，
/// 无箭头、胶囊底与描边；文字使用交互色并保持水平居中，按下时给按压态
/// 与轻触觉反馈，提示可点击切换。
class MusicPlayerSourceButton extends StatefulWidget {
  const MusicPlayerSourceButton({
    super.key,
    required this.sourceName,
    required this.onTap,
    required this.palette,
  });

  final String sourceName;
  final VoidCallback onTap;
  final MusicPlayerPalette palette;

  @override
  State<MusicPlayerSourceButton> createState() =>
      _MusicPlayerSourceButtonState();
}

class _MusicPlayerSourceButtonState extends State<MusicPlayerSourceButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _handleTap() {
    unawaited(HapticFeedback.selectionClick());
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: _handleTap,
      child: SizedBox(
        height: t.metrics.buttonHeight + t.metrics.xs * 2,
        child: Center(
          widthFactor: 1,
          child: AnimatedContainer(
            duration: t.motion.fast,
            curve: t.motion.standard,
            height: t.metrics.buttonHeight,
            padding: EdgeInsets.symmetric(horizontal: t.metrics.lg),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _pressed ? palette.accentSoft : Colors.transparent,
              borderRadius: t.metrics.chipRadius,
            ),
            child: Text(
              widget.sourceName,
              key: const ValueKey('soda-source-name'),
              style: t.type.label.copyWith(color: palette.played),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      label: '推荐源，当前${widget.sourceName}，点按切换',
      child: MotionPress(pressed: _pressed, child: button),
    );
  }
}

class MusicPlayerIconButton extends StatelessWidget {
  const MusicPlayerIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.color,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: t.metrics.buttonHeight,
          height: t.metrics.buttonHeight,
          child: Center(
            child: PixelIcon(
              icon,
              size: t.metrics.icon + t.metrics.sm,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

class MusicPlayerActionButton extends StatelessWidget {
  const MusicPlayerActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.color,
    this.placeholder = false,
    this.showLabel = true,
    this.iconSize,
    this.size,
    this.iconAlignment = Alignment.center,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final bool placeholder;

  /// 是否在图标下方显示文案；仿汽水操作行只显示图标。
  final bool showLabel;
  final double? iconSize;

  /// 无文案模式下的方形触控区边长。
  final double? size;

  /// 无文案模式下图标在触控区内的对齐方式（左 / 右对齐便于与封面边框对齐）。
  final AlignmentGeometry iconAlignment;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final shown = color;
    final glyph = iconSize ?? t.metrics.icon + t.metrics.xs;
    final body = showLabel
        ? Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PixelIcon(icon, size: glyph, color: shown),
                SizedBox(height: t.metrics.xs / 2),
                Text(
                  label,
                  style: t.type.caption.copyWith(color: shown),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        : SizedBox(
            width: size ?? glyph + t.metrics.xs * 2,
            height: size ?? glyph + t.metrics.xs * 2,
            child: Align(
              alignment: iconAlignment,
              child: PixelIcon(icon, size: glyph, color: shown),
            ),
          );
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: body,
      ),
    );
  }
}

class MusicPlayerTransportButton extends StatelessWidget {
  const MusicPlayerTransportButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.color,
    required this.activeColor,
    this.active = false,
    this.size,
    this.iconSize,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final Color activeColor;
  final bool active;
  final double? size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final side = size ?? t.metrics.actionButtonHeight;
    final glyph = iconSize ?? t.metrics.icon + t.metrics.md + t.metrics.sm;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: side,
          height: side,
          child: Center(
            child: PixelIcon(
              icon,
              size: glyph,
              color: active ? activeColor : color,
            ),
          ),
        ),
      ),
    );
  }
}

class MusicPlayerPlayButton extends StatelessWidget {
  const MusicPlayerPlayButton({
    super.key,
    required this.icon,
    required this.label,
    required this.error,
    required this.onTap,
    required this.palette,
  });

  final ThemeIcon icon;
  final String label;
  final bool error;
  final VoidCallback onTap;
  final MusicPlayerPalette palette;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = t.metrics.buttonHeight * 2;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: error ? palette.surface : palette.played,
            shape: BoxShape.circle,
            border: error
                ? Border.all(color: palette.error, width: t.metrics.border)
                : null,
            boxShadow: [
              if (!error && !t.metrics.flat)
                BoxShadow(
                  color: palette.playGlow,
                  blurRadius: t.metrics.lg,
                  spreadRadius: t.metrics.xs / 2,
                ),
            ],
          ),
          child: PixelIcon(
            icon,
            size: t.metrics.buttonHeight + t.metrics.md,
            color: error ? palette.error : palette.playForeground,
          ),
        ),
      ),
    );
  }
}

class MusicPlayerCircleButton extends StatelessWidget {
  const MusicPlayerCircleButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.small = false,
    required this.palette,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback? onTap;
  final bool small;
  final MusicPlayerPalette palette;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = small
        ? t.metrics.buttonHeight - t.metrics.sm
        : t.metrics.buttonHeight;
    final button = Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: palette.surface,
            shape: BoxShape.circle,
            border: Border.all(
              color: palette.outline,
              width: t.metrics.border / 2,
            ),
          ),
          child: PixelIcon(
            icon,
            size: small ? t.metrics.iconSmall : t.metrics.icon,
            color: palette.foreground,
          ),
        ),
      ),
    );
    return onTap == null
        ? Opacity(opacity: t.metrics.disabledOpacity, child: button)
        : button;
  }
}

class MusicPlayerPillButton extends StatelessWidget {
  const MusicPlayerPillButton({
    super.key,
    required this.label,
    this.icon,
    required this.onTap,
    required this.palette,
  });

  final String label;
  final ThemeIcon? icon;
  final VoidCallback onTap;
  final MusicPlayerPalette palette;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: t.metrics.buttonHeight,
        padding: EdgeInsets.symmetric(horizontal: t.metrics.md),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: t.metrics.buttonRadius,
          border: Border.all(
            color: palette.outline,
            width: t.metrics.border / 2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              PixelIcon(
                icon!,
                size: t.metrics.iconSmall,
                color: palette.played,
              ),
              SizedBox(width: t.metrics.xs),
            ],
            Text(
              label,
              style: t.type.button.copyWith(color: palette.foreground),
            ),
          ],
        ),
      ),
    );
  }
}

class MusicPlayerOptionRow extends StatelessWidget {
  const MusicPlayerOptionRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.palette,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final MusicPlayerPalette palette;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: t.type.body.copyWith(
                  color: selected ? palette.played : palette.foreground,
                ),
              ),
            ),
            if (selected)
              PixelIcon(
                t.icons.check,
                size: t.metrics.icon,
                color: palette.played,
              ),
          ],
        ),
      ),
    );
  }
}

class MusicPlayerInfoRow extends StatelessWidget {
  const MusicPlayerInfoRow({
    super.key,
    required this.label,
    required this.value,
    required this.palette,
  });

  final String label;
  final String value;
  final MusicPlayerPalette palette;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.metrics.xs / 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: t.metrics.colorLabelWidth,
            child: Text(
              label,
              style: t.type.caption.copyWith(color: palette.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: t.type.body.copyWith(color: palette.foreground),
            ),
          ),
        ],
      ),
    );
  }
}

/// 底部浮层轻提示（续播、自动跳过、占位提示），不占布局高度。
class MusicPlayerNoticeOverlay extends StatelessWidget {
  const MusicPlayerNoticeOverlay({
    super.key,
    required this.notice,
    required this.palette,
  });

  final String notice;
  final MusicPlayerPalette palette;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Positioned.fill(
      child: IgnorePointer(
        child: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                t.metrics.xl,
                0,
                t.metrics.xl,
                t.metrics.lg + t.metrics.buttonHeight * 2 + t.metrics.sm,
              ),
              child: Container(
                key: const ValueKey('music-notice'),
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width - t.metrics.xl * 2,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: t.metrics.md,
                  vertical: t.metrics.xs,
                ),
                decoration: BoxDecoration(
                  color: palette.noticeBackground,
                  borderRadius: t.metrics.chipRadius,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PixelIcon(
                      t.icons.info,
                      size: t.metrics.iconSmall,
                      color: palette.played,
                    ),
                    SizedBox(width: t.metrics.xs),
                    Flexible(
                      child: Text(
                        notice,
                        style: t.type.caption.copyWith(
                          color: palette.noticeForeground,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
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
