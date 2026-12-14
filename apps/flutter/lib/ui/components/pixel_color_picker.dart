import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../primitives/pixel_controls.dart';
import '../theme/color_overrides.dart';
import '../theme/app_theme.dart';
import 'pixel_dialog.dart';

/// 主题色取色器：色相条 + 饱和度 / 明度面板 + 十六进制输入。
///
/// 渐变色属于「内容色」，不随主题令牌变化；容器、文字、间距仍只读 [AppTheme]。
Future<Color?> showPixelColorPicker(
  BuildContext context, {
  required Color initial,
}) {
  final value = ValueNotifier<Color>(initial);
  return showPixelDialog<Color>(
    context: context,
    title: '选择主题色',
    body: (_) => PixelColorPicker(value: value),
    actions: [
      const PixelDialogAction<Color>(label: '取消'),
      PixelDialogAction<Color>(
        label: '确定',
        primary: true,
        resolve: () => value.value,
      ),
    ],
  ).whenComplete(value.dispose);
}

class PixelColorPicker extends StatefulWidget {
  const PixelColorPicker({super.key, required this.value});

  final ValueNotifier<Color> value;

  @override
  State<PixelColorPicker> createState() => _PixelColorPickerState();
}

class _PixelColorPickerState extends State<PixelColorPicker> {
  late HSVColor _hsv;
  late final TextEditingController _hex;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.value.value);
    _hex = TextEditingController(text: colorHex(_hsv.toColor()));
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _emit(HSVColor hsv, {bool syncHex = true}) {
    final color = hsv.toColor();
    setState(() {
      _hsv = hsv;
      widget.value.value = color;
      if (syncHex) _hex.text = colorHex(color);
    });
  }

  void _updateSv(Offset position, Size size) {
    if (size.isEmpty) return;
    final saturation = (position.dx / size.width).clamp(0.0, 1.0);
    final value = 1 - (position.dy / size.height).clamp(0.0, 1.0);
    _emit(_hsv.withSaturation(saturation).withValue(value));
  }

  void _updateHue(Offset position, Size size) {
    if (size.isEmpty) return;
    final ratio = (position.dx / size.width).clamp(0.0, 1.0);
    _emit(_hsv.withHue(ratio * 360));
  }

  void _onHex(String text) {
    final color = parseHexColor(text);
    if (color == null) return;
    _emit(HSVColor.fromColor(color), syncHex: false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final radius = t.metrics.fieldRadius?.topLeft.x ?? 0;
    final ringWidth = t.metrics.border + 1;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: '饱和度与明度',
            child: SizedBox(
              height: t.metrics.coverThumb * 2,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  return GestureDetector(
                    key: const ValueKey('accent-sv'),
                    behavior: HitTestBehavior.opaque,
                    onPanDown: (details) =>
                        _updateSv(details.localPosition, size),
                    onPanUpdate: (details) =>
                        _updateSv(details.localPosition, size),
                    child: CustomPaint(
                      painter: _SvPainter(
                        hue: _hsv.hue,
                        saturation: _hsv.saturation,
                        value: _hsv.value,
                        radius: radius,
                        ringOuter: t.colors.panel,
                        ringInner: t.colors.text,
                        ringWidth: ringWidth,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SizedBox(height: t.metrics.md),
          Semantics(
            label: '色相',
            child: SizedBox(
              height: t.metrics.progressHeight * 2,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  return GestureDetector(
                    key: const ValueKey('accent-hue'),
                    behavior: HitTestBehavior.opaque,
                    onPanDown: (details) =>
                        _updateHue(details.localPosition, size),
                    onPanUpdate: (details) =>
                        _updateHue(details.localPosition, size),
                    child: CustomPaint(
                      painter: _HuePainter(
                        hue: _hsv.hue,
                        radius: radius,
                        ringOuter: t.colors.panel,
                        ringInner: t.colors.text,
                        ringWidth: ringWidth,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SizedBox(height: t.metrics.md),
          Row(
            children: [
              Container(
                width: t.metrics.buttonHeight,
                height: t.metrics.buttonHeight,
                decoration: BoxDecoration(
                  color: _hsv.toColor(),
                  borderRadius: t.metrics.buttonRadius,
                  border: Border.all(
                    color: t.colors.frame,
                    width: t.metrics.border,
                  ),
                ),
              ),
              SizedBox(width: t.metrics.sm),
              Expanded(
                child: PixelTextField(
                  controller: _hex,
                  hint: '#RRGGBB',
                  onChanged: _onHex,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 饱和度（横向）/ 明度（纵向）面板。
class _SvPainter extends CustomPainter {
  _SvPainter({
    required this.hue,
    required this.saturation,
    required this.value,
    required this.radius,
    required this.ringOuter,
    required this.ringInner,
    required this.ringWidth,
  });

  final double hue;
  final double saturation;
  final double value;
  final double radius;
  final Color ringOuter;
  final Color ringInner;
  final double ringWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.save();
    canvas.clipRRect(rrect);
    final white = HSVColor.fromAHSV(1, 0, 0, 1).toColor();
    final pure = HSVColor.fromAHSV(1, hue, 1, 1).toColor();
    final black = HSVColor.fromAHSV(1, 0, 0, 0).toColor();
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(rect.topLeft, rect.topRight, [
          white,
          pure,
        ]),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomLeft, [
          black.withValues(alpha: 0),
          black,
        ]),
    );
    canvas.restore();
    final x = (saturation * size.width).clamp(0.0, size.width);
    final y = ((1 - value) * size.height).clamp(0.0, size.height);
    _paintThumb(canvas, Offset(x, y));
  }

  void _paintThumb(Canvas canvas, Offset center) {
    final r = ringWidth * 3;
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth * 2
        ..color = ringOuter,
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth
        ..color = ringInner,
    );
  }

  @override
  bool shouldRepaint(_SvPainter old) =>
      old.hue != hue ||
      old.saturation != saturation ||
      old.value != value ||
      old.radius != radius ||
      old.ringOuter != ringOuter ||
      old.ringInner != ringInner ||
      old.ringWidth != ringWidth;
}

/// 色相条。
class _HuePainter extends CustomPainter {
  _HuePainter({
    required this.hue,
    required this.radius,
    required this.ringOuter,
    required this.ringInner,
    required this.ringWidth,
  });

  final double hue;
  final double radius;
  final Color ringOuter;
  final Color ringInner;
  final double ringWidth;

  static const _stops = <double>[0, 1 / 6, 2 / 6, 3 / 6, 4 / 6, 5 / 6, 1];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.save();
    canvas.clipRRect(rrect);
    final colors = [
      for (var index = 0; index < 7; index += 1)
        HSVColor.fromAHSV(1, (index * 60) % 360, 1, 1).toColor(),
    ];
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.centerLeft,
          rect.centerRight,
          colors,
          _stops,
        ),
    );
    canvas.restore();
    final x = (hue / 360 * size.width).clamp(0.0, size.width);
    _paintThumb(canvas, Offset(x, size.height / 2));
  }

  void _paintThumb(Canvas canvas, Offset center) {
    final r = sizeOfThumb;
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth * 2
        ..color = ringOuter,
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth
        ..color = ringInner,
    );
  }

  double get sizeOfThumb => ringWidth * 3;

  @override
  bool shouldRepaint(_HuePainter old) =>
      old.hue != hue ||
      old.radius != radius ||
      old.ringOuter != ringOuter ||
      old.ringInner != ringInner ||
      old.ringWidth != ringWidth;
}
