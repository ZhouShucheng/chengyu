import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  testWidgets('轻提示退场按 surface.close 程序与独立时长播放', (tester) async {
    final base = defaultTheme.tokens.motion;
    final profile = snapshotMotionProfile(base)
        .withProgram(
          const MotionProgram(
            id: 'custom-open',
            name: '出现',
            durationMs: 40,
            curveKey: 'linear',
            layers: [MotionLayer(effect: MotionEffectKind.fade)],
          ),
        )
        .withProgram(
          const MotionProgram(
            id: 'custom-close',
            name: '退场',
            durationMs: 160,
            curveKey: 'linear',
            layers: [MotionLayer(effect: MotionEffectKind.slideFade)],
          ),
        )
        .withBinding(
          const MotionBinding(
            trigger: MotionTriggerKind.surfaceOpen,
            scope: MotionTargetScope.global(),
            match: {'surface': 'toast'},
            programId: 'custom-open',
          ),
        )
        .withBinding(
          const MotionBinding(
            trigger: MotionTriggerKind.surfaceClose,
            scope: MotionTargetScope.global(),
            match: {'surface': 'toast'},
            programId: 'custom-close',
          ),
        );
    final preset = MotionPreset(
      id: 'toast-close-test',
      name: '退场测试',
      colorIndex: 1,
      profile: profile,
    );
    late BuildContext hostContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        preset: preset,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    );
    showPixelToast(
      hostContext,
      '退场测试',
      animation: const PixelToastAnimation(
        holdDuration: Duration(milliseconds: 100),
      ),
    );
    await tester.pump();
    expect(find.byType(PixelToast), findsOneWidget);

    // 停留 100ms 后开始退场（160ms）；退场过程中保持可见。
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(PixelToast), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.byType(PixelToast), findsNothing);
  });
}
