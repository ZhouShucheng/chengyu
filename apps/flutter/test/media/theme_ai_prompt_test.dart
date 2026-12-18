import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/features/themes/theme_ai_prompt.dart';
import 'package:toolbox_app/ui/motion/effects/motion_effect_kind.dart';
import 'package:toolbox_app/ui/motion/events/motion_event.dart';

void main() {
  test('AI 主题提示词包含样式约束、必填颜色与完整动画白名单', () {
    final prompt = buildThemeAiPrompt();
    for (final token in const [
      'toolbox-theme',
      '你是「成屿」App 的主题设计师',
      '```json',
      'FusionPixel',
      'sans-serif',
      'flat: true',
      'fontScale',
      'backgroundMotion',
      '玻璃',
      'progressUpdate 用 fill',
    ]) {
      expect(prompt, contains(token), reason: token);
    }
    for (final color in const [
      'page',
      'pageDot',
      'panel',
      'panelDot',
      'sunk',
      'sunkDot',
      'field',
      'fieldDot',
      'frame',
      'shade',
      'focus',
      'accent',
      'accentDark',
      'success',
      'danger',
      'text',
      'muted',
      'label',
    ]) {
      expect(prompt, contains(color), reason: color);
    }
    final lines = prompt.split('\n');
    for (final event in MotionEvent.values) {
      final line = lines.firstWhere(
        (item) => item.startsWith('- ${event.key}（'),
        orElse: () => '',
      );
      expect(line, isNotEmpty, reason: event.key);
      for (final effect in MotionEffectKind.values) {
        if (event.allowedEffects.contains(effect)) {
          expect(
            line,
            contains(effect.key),
            reason: '${event.key}: ${effect.key}',
          );
        }
      }
    }
    for (final entry in motionEffectParams.entries) {
      if (entry.value.isEmpty) continue;
      for (final key in entry.value) {
        expect(
          prompt,
          contains('${entry.key.key} {'),
          reason: '${entry.key.key} params',
        );
        expect(prompt, contains(key), reason: '${entry.key.key}.$key');
      }
    }
    expect(prompt, isNot(contains('radial')));
  });
}
