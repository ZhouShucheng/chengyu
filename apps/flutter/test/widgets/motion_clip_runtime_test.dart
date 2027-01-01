import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  const theme = DeepseekLightTheme();
  final base = theme.tokens.motion;

  MotionPreset clipPreset({
    List<MotionClip> clips = const [],
    Map<String, String> assignments = const {},
    Map<String, String> bindings = const {},
  }) => MotionPreset(
    id: 'clip-runtime',
    name: '成品测试',
    colorIndex: 1,
    events: snapshotMotionEvents(base),
    clips: clips,
    assignments: assignments,
    bindings: bindings,
  );

  const sinkClip = MotionClip(
    id: 'custom-clip-1',
    name: '只下沉',
    scope: MotionClipScope.control,
    durationMs: 260,
    curveKey: 'linear',
    layers: [MotionClipLayer(effect: MotionEffectKind.sink)],
  );

  testWidgets('操作成品、控件绑定与减少动画时长解析', (tester) async {
    final preset = clipPreset(
      clips: const [sinkClip],
      assignments: const {
        'homeCardOpen': 'builtin-enter-slide',
        'homeCardOpen.music': 'builtin-enter-pop',
        'drawerToggle': 'builtin-drawer-stagger',
      },
      bindings: const {'parse.submit': 'custom-clip-1'},
    );
    late MotionClip home;
    late MotionClip music;
    late MotionClip parseTile;
    late MotionClip drawer;
    late MotionClip? bound;
    late MotionClip? unbound;
    late Duration normalDuration;
    late Duration reducedDuration;
    await tester.pumpWidget(
      MotionScope(
        preset: preset,
        reduceMotion: false,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                home = effectiveOperationClip(
                  context,
                  MotionOperation.homeCardOpen,
                );
                music = effectiveCardOpenClip(context, tileId: 'music');
                parseTile = effectiveCardOpenClip(context, tileId: 'parse');
                drawer = effectiveOperationClip(
                  context,
                  MotionOperation.drawerToggle,
                );
                bound = bindingClipFor(context, 'parse.submit');
                unbound = bindingClipFor(context, 'home.tile.parse');
                normalDuration = motionClipDurationFor(context, bound!);
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(home.id, 'builtin-enter-slide');
    expect(music.id, 'builtin-enter-pop');
    expect(parseTile.id, 'builtin-enter-slide');
    expect(cardPressClipFor(music)!.id, 'builtin-enter-pop#card');
    expect(cardPressClipFor(music)!.scope, MotionClipScope.control);
    expect(
      cardPressClipFor(music)!.layers.single.effect,
      MotionEffectKind.press,
    );
    expect(drawer.id, 'builtin-drawer-stagger');
    expect(drawer.menuMorph, MotionMenuMorph.staggerFold);
    expect(bound!.id, 'custom-clip-1');
    expect(unbound, isNull);
    expect(normalDuration, const Duration(milliseconds: 260));

    await tester.pumpWidget(
      MotionScope(
        preset: preset,
        reduceMotion: true,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                reducedDuration = motionClipDurationFor(context, sinkClip);
                return const SizedBox(height: 1);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(reducedDuration, Duration.zero);
  });

  testWidgets('当前主题没有显式选择时默认对应内置弹起缩放、收拢成 X 与呼吸', (tester) async {
    late MotionClip home;
    late MotionClip drawer;
    late MotionClip loading;
    await tester.pumpWidget(
      AppThemeScope(
        theme: theme,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              home = effectiveOperationClip(
                context,
                MotionOperation.homeCardOpen,
              );
              drawer = effectiveOperationClip(
                context,
                MotionOperation.drawerToggle,
              );
              loading = effectiveOperationClip(
                context,
                MotionOperation.parseLoading,
              );
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(home.id, 'builtin-enter-pop');
    expect(home.scope, MotionClipScope.cardOpen);
    expect(home.cardLayers.single.effect, MotionEffectKind.press);
    expect(drawer.id, 'builtin-drawer-fold-x');
    expect(drawer.menuMorph, MotionMenuMorph.foldX);
    expect(loading.id, 'builtin-loading-breathe');
    expect(loading.scope, MotionClipScope.parsingCard);
    expect(loading.scope.isLoop, isTrue);
    expect(loading.layers.map((layer) => layer.effect), [
      MotionEffectKind.breathe,
      MotionEffectKind.borderPulse,
    ]);
  });

  testWidgets('解析中卡片按应用位置选择切换到流光扫过，旧结果卡选择安全回落', (tester) async {
    late MotionClip picked;
    late MotionClip stale;
    final preset = clipPreset(
      assignments: const {
        'parseLoading': 'builtin-loading-shimmer',
        'parseResult': 'builtin-result-rise',
      },
    );
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        preset: preset,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                picked = effectiveOperationClip(
                  context,
                  MotionOperation.parseLoading,
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(picked.id, 'builtin-loading-shimmer');
    expect(picked.scope, MotionClipScope.parsingCard);
    expect(picked.layers.single.effect, MotionEffectKind.shimmer);

    final stalePreset = clipPreset(
      assignments: const {'parseResult': 'builtin-result-rise'},
    );
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        preset: stalePreset,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                stale = effectiveOperationClip(
                  context,
                  MotionOperation.parseLoading,
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(stale.id, 'builtin-loading-breathe');
    expect(stale.scope, MotionClipScope.parsingCard);
  });

  testWidgets('推荐源点击默认飘雪，不随屏幕点击事件变化，可按位置指定烟花 / 无动效', (tester) async {
    Future<MotionClip> resolveWith(MotionPreset? preset) async {
      late MotionClip clip;
      await tester.pumpWidget(
        MotionScope(
          preset: preset,
          reduceMotion: false,
          child: AppThemeScope(
            theme: theme,
            child: MaterialApp(
              home: Builder(
                builder: (context) {
                  clip = effectiveOperationClip(
                    context,
                    MotionOperation.recommendSourceTap,
                  );
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return clip;
    }

    final plain = await resolveWith(null);
    expect(plain.id, 'builtin-tap-snow');
    expect(plain.scope, MotionClipScope.tapFeedback);
    expect(plain.layers.single.effect, MotionEffectKind.snow);
    expect(plain.durationMs, 900);

    // 事件配方把屏幕点击改成关闭 / 烟花，推荐源位置仍保持特殊位置默认飘雪。
    final events = {...snapshotMotionEvents(base)};
    events['screenTap'] = {
      'effect': 'none',
      'tier': 'soft',
      'duration': 0,
      'curve': 'easeOutCubic',
    };
    final changedEvent = clipPreset();
    final withChangedEvent = MotionPreset(
      id: changedEvent.id,
      name: changedEvent.name,
      colorIndex: changedEvent.colorIndex,
      events: events,
    );
    final stillSnow = await resolveWith(withChangedEvent);
    expect(stillSnow.id, 'builtin-tap-snow');
    expect(stillSnow.layers.single.effect, MotionEffectKind.snow);

    final fireworks = await resolveWith(
      clipPreset(
        assignments: const {'recommendSourceTap': 'builtin-tap-fireworks'},
      ),
    );
    expect(fireworks.id, 'builtin-tap-fireworks');
    expect(fireworks.layers.single.effect, MotionEffectKind.fireworks);

    final none = await resolveWith(
      clipPreset(assignments: const {'recommendSourceTap': 'builtin-tap-none'}),
    );
    expect(none.id, 'builtin-tap-none');
    expect(none.durationMs, 0);
    expect(none.layers.single.effect, MotionEffectKind.none);

    // 无效或作用域不匹配的选择安全回落默认飘雪。
    final stale = await resolveWith(
      clipPreset(
        assignments: const {'recommendSourceTap': 'builtin-enter-slide'},
      ),
    );
    expect(stale.id, 'builtin-tap-snow');

    const customTap = MotionClip(
      id: 'custom-tap',
      name: '飘雪回弹',
      scope: MotionClipScope.tapFeedback,
      durationMs: 640,
      curveKey: 'easeOutBack',
      layers: [
        MotionClipLayer(effect: MotionEffectKind.snow),
        MotionClipLayer(effect: MotionEffectKind.pop),
      ],
    );
    final custom = await resolveWith(
      clipPreset(
        clips: const [customTap],
        assignments: const {'recommendSourceTap': 'custom-tap'},
      ),
    );
    expect(custom.id, 'custom-tap');
    expect(custom.layers.map((layer) => layer.effect), [
      MotionEffectKind.snow,
      MotionEffectKind.pop,
    ]);
  });

  testWidgets('主题包声明的动画成品与操作选择优先于默认事件配方', (tester) async {
    final palette = ThemePalette.fromJson({
      ...theme.palette.toJson(),
      'motionEffects': <String, Object>{},
      'motionClips': [
        const MotionClip(
          id: 'theme-drawer',
          name: '主题抽屉',
          scope: MotionClipScope.drawer,
          menuMorph: MotionMenuMorph.staggerFold,
          layers: [
            MotionClipLayer(
              effect: MotionEffectKind.slideFade,
              params: {'dx': -1, 'dy': 0},
            ),
          ],
        ).toJson(),
      ],
      'motionAssignments': {'drawerToggle': 'theme-drawer'},
    })!;
    late MotionClip drawer;
    await tester.pumpWidget(
      AppThemeScope(
        theme: PaletteTheme(palette),
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              drawer = effectiveOperationClip(
                context,
                MotionOperation.drawerToggle,
              );
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(drawer.id, 'theme-drawer');
    expect(drawer.menuMorph, MotionMenuMorph.staggerFold);
  });

  testWidgets('MotionPress 按控件锚点读取整体按压动画，并回落到通用按钮绑定', (tester) async {
    final preset = clipPreset(
      clips: const [sinkClip],
      bindings: const {
        'parse.submit': 'custom-clip-1',
        'any.button': 'builtin-control-squish',
      },
    );
    await tester.pumpWidget(
      MotionScope(
        preset: preset,
        reduceMotion: true,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  MotionPress(
                    key: const ValueKey('press-parse'),
                    pressed: true,
                    motionId: 'parse.submit',
                    child: const Text('解析'),
                  ),
                  MotionPress(
                    key: const ValueKey('press-other'),
                    pressed: true,
                    child: const Text('其他'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('press-parse')),
        matching: find.byType(FractionalTranslation),
      ),
      findsOneWidget,
    );
    // 其他按钮没有专属绑定，回落到通用按钮的压扁动画（Transform.scale）。
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('press-other')),
        matching: find.byType(FractionalTranslation),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('press-other')),
        matching: find.byType(Transform),
      ),
      findsWidgets,
    );
  });

  testWidgets('首页卡片与侧边栏按应用位置选择的整体动画播放', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final preset = clipPreset(
      assignments: const {
        'homeCardOpen': 'builtin-enter-slide',
        'homeCardOpen.parse': 'builtin-enter-pop',
        'drawerToggle': 'builtin-drawer-stagger',
      },
    );
    await tester.pumpWidget(
      MotionScope(
        preset: preset,
        reduceMotion: false,
        child: AppThemeScope(
          theme: theme,
          child: const MaterialApp(home: AppShell()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 卡片按下动作来自该卡片打开成品里的卡片部分。
    MotionPress tilePress(String tileId) => tester.widget<MotionPress>(
      find.descendant(
        of: find.byKey(ValueKey('home-tile-$tileId')),
        matching: find.byType(MotionPress),
      ),
    );
    expect(tilePress('parse').motionClip?.id, 'builtin-enter-pop#card');
    expect(tilePress('ledger').motionClip?.id, 'builtin-enter-slide#card');

    // 解析卡片单独覆盖成「弹起缩放」：页面进入用缩放（Transform），不是上滑位移。
    await tester.tap(find.byKey(const ValueKey('home-tile-parse')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final parsePage = find.ancestor(
      of: find.text('分享链接'),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is MotionReplay &&
            widget.clipOperation == MotionOperation.homeCardOpen,
      ),
    );
    expect(
      find.descendant(of: parsePage.first, matching: find.byType(Transform)),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: parsePage.first,
        matching: find.byType(FractionalTranslation),
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();

    // 记账卡片没有单独覆盖，跟随默认「上滑淡入」。
    await tester.tap(find.byKey(const ValueKey('top-tab-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-tile-ledger')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final ledgerPage = find.ancestor(
      of: find.text('记账即将推出'),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is MotionReplay &&
            widget.clipOperation == MotionOperation.homeCardOpen,
      ),
    );
    expect(
      find.descendant(
        of: ledgerPage.first,
        matching: find.byType(FractionalTranslation),
      ),
      findsWidgets,
    );
    await tester.pumpAndSettle();

    // 回到首页打开侧边栏：错峰折叠形态与面板块共同按成品动画渲染。
    await tester.tap(find.byKey(const ValueKey('top-tab-1')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PixelMenuButton>(find.byKey(const ValueKey('open-menu')))
          .morph,
      MotionMenuMorph.staggerFold,
    );
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<PixelDrawer>(find.byType(PixelDrawer)).clip.id,
      'builtin-drawer-stagger',
    );
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
