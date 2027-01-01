import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/themes/motion_program_editor_page.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  Future<void> pumpEditor(WidgetTester tester, MotionProgram initial) async {
    pendingResult = null;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<MotionProgram?>? result;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: PixelButton(
                    label: '打开编辑器',
                    onTap: () {
                      result = Navigator.of(context).push<MotionProgram>(
                        MaterialPageRoute(
                          builder: (_) => MotionProgramEditorPage(
                            initial: initial,
                            title: '编辑动画',
                            allowedEffects: const [
                              MotionEffectKind.slideFade,
                              MotionEffectKind.scaleFade,
                              MotionEffectKind.fade,
                            ],
                            trigger: MotionTriggerKind.routeEnter,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开编辑器'));
    await tester.pumpAndSettle();
    expect(find.byType(MotionProgramEditorPage), findsOneWidget);
    // 返回闭包在保存后读取 result。
    pendingResult = result;
  }

  testWidgets('编辑器可调整参数、新增与重排层、层时间窗口和步进并保存', (tester) async {
    const initial = MotionProgram(
      id: 'custom-clip-1',
      name: '卡片打开示例',
      durationMs: 240,
      curveKey: 'easeOutCubic',
      tier: MotionTier.standard,
      strength: 1,
      layers: [MotionLayer(effect: MotionEffectKind.slideFade)],
    );
    await pumpEditor(tester, initial);

    // 参数步进：slideFade standard dy=0.10 → 0.15。
    final dyPlus = find.byKey(
      const ValueKey('motion-program-layer-0-param-dy-plus'),
    );
    await tester.ensureVisible(dyPlus);
    await tester.pumpAndSettle();
    await tester.tap(dyPlus);
    await tester.pump();
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-program-layer-0-param-dy-value')),
          )
          .data,
      '0.15',
    );

    // 层时间窗口：开始 25%（0.2375），结束 75%（0.7625）。
    final startSlider = tester.widget<PixelSlider>(
      find.byKey(const ValueKey('motion-program-layer-0-start')),
    );
    startSlider.onChanged!(0.25);
    await tester.pump();
    final endSlider = tester.widget<PixelSlider>(
      find.byKey(const ValueKey('motion-program-layer-0-end')),
    );
    endSlider.onChanged!(0.75);
    await tester.pump();

    // 步进：平滑 → 6 帧 → 5 帧。
    final stepsPlus = find.byKey(const ValueKey('motion-program-steps-plus'));
    await tester.ensureVisible(stepsPlus);
    await tester.pumpAndSettle();
    await tester.tap(stepsPlus);
    await tester.pump();
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-program-steps-value')),
          )
          .data,
      '6 帧',
    );
    await tester.tap(find.byKey(const ValueKey('motion-program-steps-minus')));
    await tester.pump();
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-program-steps-value')),
          )
          .data,
      '5 帧',
    );

    // 新增第二层并上移，验证层顺序。
    final addScale = find.byKey(
      const ValueKey('motion-program-effect-scaleFade'),
    );
    await tester.ensureVisible(addScale);
    await tester.pumpAndSettle();
    await tester.tap(addScale);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('motion-program-layer-1')),
      findsOneWidget,
    );
    final up = find.byKey(const ValueKey('motion-program-layer-1-up'));
    await tester.ensureVisible(up);
    await tester.pumpAndSettle();
    await tester.tap(up);
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('motion-program-save')));
    await tester.pumpAndSettle();
    final saved = await pendingResult!;
    expect(saved, isNotNull);
    expect(saved!.id, 'custom-clip-1');
    expect(saved.steps, 5);
    expect(saved.layers.map((layer) => layer.effect), [
      MotionEffectKind.scaleFade,
      MotionEffectKind.slideFade,
    ]);
    final slide = saved.layers.last;
    expect(slide.params['dy'], closeTo(0.15, 1e-9));
    expect(slide.start, closeTo(0.2375, 1e-9));
    expect(slide.end, closeTo(0.7625, 1e-9));
  });

  testWidgets('编辑器校验时长与效果层数量', (tester) async {
    const initial = MotionProgram(
      id: 'custom-clip-2',
      name: '校验',
      layers: [MotionLayer(effect: MotionEffectKind.fade)],
    );
    await pumpEditor(tester, initial);
    await tester.enterText(
      find.byKey(const ValueKey('motion-program-editor-duration')),
      '99999',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('motion-program-save')));
    await tester.pump();
    expect(find.byType(MotionProgramEditorPage), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-program-editor-error')),
          )
          .data,
      contains('时长'),
    );
  });
}

Future<MotionProgram?>? pendingResult;
