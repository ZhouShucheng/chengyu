import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/features/themes/theme_ai_prompt.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  test('AI 主题提示词包含样式约束、必填颜色与完整动画白名单', () {
    final prompt = buildThemeAiPrompt();
    for (final token in const [
      'chengyu-theme',
      '你是「成屿」App 的主题设计师',
      '```json',
      'FusionPixel',
      'sans-serif',
      'flat: true',
      'fontScale',
      'backgroundMotion',
      '玻璃',
      'progress.change 用 fill',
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
    for (final entry in motionGlobalTriggerEntries) {
      final line = lines.firstWhere(
        (item) => item.startsWith('- ${entry.key}（'),
        orElse: () => '',
      );
      expect(line, isNotEmpty, reason: entry.key);
    }
    final emptyLine = lines.firstWhere(
      (item) => item.startsWith('- empty.reveal（'),
    );
    expect(emptyLine, contains('空状态出现'));
    expect(emptyLine, contains('唱片声波 builtin.empty.musicRecord'));
    for (final visual in MotionVisualKind.values) {
      expect(prompt, contains('${visual.label} ${visual.key}'));
    }
    for (final effect in MotionEffectKind.values) {
      expect(prompt, contains(effect.key));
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
